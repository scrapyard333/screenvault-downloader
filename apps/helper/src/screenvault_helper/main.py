"""Abbas Buddy helper API (internal package name: screenvault_helper).

Simple Mode (v1.2): the laptop browser connects by itself (loopback
auto-connect) and a phone connects by scanning a QR code — no pairing
code to type in normal use. The 6-digit pairing code remains only as an
advanced fallback. Each device still gets its own token (multi-device),
so laptop + mobile work together and revoking one never breaks another.
Also: authenticated YouTube link analysis, download queue, settings and
update check. Binds to localhost by default; Mobile Mode binds to the
home Wi-Fi (0.0.0.0) so a connected phone on the same network can
control it. Never expose this helper directly to the internet.
"""

from __future__ import annotations

import hashlib
import hmac
import ipaddress
import json
import os
import secrets
import shutil
import socket
import time
import uuid
from pathlib import Path
from typing import Any
from urllib.parse import quote, urlparse

import uvicorn
import yt_dlp
from fastapi import Depends, FastAPI, Header, HTTPException, Query, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, Response
from pydantic import BaseModel, Field
from yt_dlp.utils import DownloadError, ExtractorError

from screenvault_helper import __version__
from screenvault_helper import downloads
from screenvault_helper.downloads import (  # noqa: F401  (re-exported)
    DuplicateJobError,
    _friendly_extract_error,
    validate_youtube_url,
)

PAIRING_CODE_TTL_SECONDS = 10 * 60
MAX_PAIRING_ATTEMPTS = 5
# Simple Mode: QR connect secret lifetime and abuse limits.
CONNECT_SECRET_TTL_SECONDS = 30 * 60
AUTO_CONNECT_LIMIT = 20
AUTO_CONNECT_WINDOW_SECONDS = 10 * 60
QR_FAILURE_LIMIT = 20
QR_FAILURE_WINDOW_SECONDS = 10 * 60
PLAYLIST_ENTRY_LIMIT = 100
YOUTUBE_HOSTS = downloads.YOUTUBE_HOSTS


def _env(*names: str) -> str | None:
    for name in names:
        value = os.getenv(name)
        if value:
            return value
    return None


def _migrate_state_file(new_path: Path, legacy_path: Path) -> Path:
    """Copy (never move) legacy ~/.screenvault state to ~/.abbas-buddy."""
    if not new_path.exists() and legacy_path.exists():
        try:
            new_path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(legacy_path, new_path)
            try:
                new_path.chmod(0o600)
            except OSError:
                pass
        except OSError:
            pass
    return new_path


def _state_file() -> Path:
    override = _env("ABBAS_BUDDY_STATE_FILE", "SCREENVAULT_STATE_FILE")
    if override:
        return Path(override).expanduser()
    return _migrate_state_file(
        Path.home() / ".abbas-buddy" / "helper-state.json",
        Path.home() / ".screenvault" / "helper-state.json",
    )


def _hash_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def _public_device(device: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": device["id"],
        "name": device.get("name") or "Paired device",
        "created_at": device.get("created_at"),
        "last_seen_at": device.get("last_seen_at"),
    }


class PairingManager:
    """Connected devices, Simple Mode connect secret, advanced pairing code.

    Each device (laptop browser, phone, ...) gets its own token, so
    connecting or revoking one device never breaks another. Only SHA-256
    token hashes are persisted. Devices connect three ways, all through
    add_device(): loopback auto-connect (laptop), QR connect secret
    (phone), or the advanced 6-digit pairing code (fallback). The QR
    secret is generated fresh on helper start, lives only in memory
    (plaintext is needed to build the QR URL; verification compares
    SHA-256 hashes), expires after 30 minutes, and is reusable within
    that window so more than one phone can scan the same QR code.
    """

    def __init__(self) -> None:
        self._auto_connect_log: dict[str, list[float]] = {}
        self._qr_failure_log: dict[str, list[float]] = {}
        self.reset_code()
        self.reset_connect_secret()

    def reset_code(self, force_random: bool = False) -> None:
        override = (_env("ABBAS_BUDDY_PAIRING_CODE", "SCREENVAULT_PAIRING_CODE") or "").strip()
        self.code = (
            override
            if not force_random and len(override) == 6 and override.isdigit()
            else f"{secrets.randbelow(1_000_000):06d}"
        )
        self.expires_at = time.time() + PAIRING_CODE_TTL_SECONDS
        self.failed_attempts = 0
        self.code_active = True

    @property
    def code_is_active(self) -> bool:
        return self.code_active and time.time() < self.expires_at

    @property
    def expires_in_seconds(self) -> int:
        if not self.code_is_active:
            return 0
        return max(0, int(self.expires_at - time.time()))

    # -- Simple Mode QR connect secret (memory only, never persisted) --

    def reset_connect_secret(self, force_random: bool = False) -> None:
        override = (
            _env("ABBAS_BUDDY_CONNECT_SECRET", "SCREENVAULT_CONNECT_SECRET") or ""
        ).strip()
        self._connect_secret = (
            override if override and not force_random else secrets.token_urlsafe(32)
        )
        self._connect_secret_hash = _hash_token(self._connect_secret)
        self.connect_secret_expires_at = time.time() + CONNECT_SECRET_TTL_SECONDS

    def rotate_connect_secret(self) -> str:
        """Generate a brand-new QR secret (invalidates the previous QR)."""
        self.reset_connect_secret(force_random=True)
        return self._connect_secret

    @property
    def connect_secret_is_active(self) -> bool:
        return time.time() < self.connect_secret_expires_at

    @property
    def connect_secret_expires_in_seconds(self) -> int:
        if not self.connect_secret_is_active:
            return 0
        return max(0, int(self.connect_secret_expires_at - time.time()))

    def ensure_connect_secret(self) -> str:
        """Current QR secret, regenerated first if it has expired.

        Called whenever the laptop asks for the QR code / connect URL, so
        a helper left running for hours still hands out a working QR.
        """
        if not self.connect_secret_is_active:
            self.rotate_connect_secret()
        return self._connect_secret

    # -- Rate limits (per client IP, sliding window) --

    @staticmethod
    def _pruned(log: dict[str, list[float]], key: str, window: float) -> list[float]:
        cutoff = time.time() - window
        entries = [stamp for stamp in log.get(key, []) if stamp > cutoff]
        log[key] = entries
        return entries

    def reset_rate_limits(self) -> None:
        self._auto_connect_log.clear()
        self._qr_failure_log.clear()

    def _load_state(self) -> dict[str, Any]:
        try:
            data = json.loads(_state_file().read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            return {}
        return data if isinstance(data, dict) else {}

    def _save_devices(self, devices: list[dict[str, Any]]) -> None:
        state_file = _state_file()
        state_file.parent.mkdir(parents=True, exist_ok=True)
        state_file.write_text(
            json.dumps({"devices": devices}, indent=2) + "\n", encoding="utf-8"
        )
        try:
            state_file.chmod(0o600)
        except OSError:
            pass

    def devices(self) -> list[dict[str, Any]]:
        state = self._load_state()
        raw = state.get("devices")
        if isinstance(raw, list):
            return [d for d in raw if isinstance(d, dict) and d.get("id") and d.get("token_hash")]
        # Legacy v1.0 single-token state -> migrate to one device.
        legacy_hash = state.get("token_hash")
        if isinstance(legacy_hash, str) and legacy_hash:
            migrated = [{
                "id": uuid.uuid4().hex,
                "name": "Laptop (paired before v1.1)",
                "token_hash": legacy_hash,
                "created_at": state.get("paired_at"),
                "last_seen_at": state.get("paired_at"),
            }]
            try:
                self._save_devices(migrated)
            except OSError:
                pass
            return migrated
        return []

    @property
    def paired(self) -> bool:
        return bool(self.devices())

    @property
    def device_count(self) -> int:
        return len(self.devices())

    def add_device(
        self, device_name: str | None = None, default_name: str = "Paired device"
    ) -> tuple[str, dict[str, Any]]:
        """Create a device with its own token. Shared by auto/QR/pair."""
        token = secrets.token_urlsafe(32)
        now = int(time.time())
        name = (device_name or "").strip()[:80] or default_name
        device = {
            "id": uuid.uuid4().hex,
            "name": name,
            "token_hash": _hash_token(token),
            "created_at": now,
            "last_seen_at": now,
        }
        self._save_devices([*self.devices(), device])
        return token, _public_device(device)

    def auto_connect(
        self, client_ip: str, device_name: str | None = None
    ) -> tuple[str, dict[str, Any]]:
        """Loopback-only auto-connect (the endpoint enforces loopback)."""
        entries = self._pruned(
            self._auto_connect_log, client_ip, AUTO_CONNECT_WINDOW_SECONDS
        )
        if len(entries) >= AUTO_CONNECT_LIMIT:
            raise HTTPException(
                status_code=429,
                detail="Too many connection attempts. Wait a few minutes and try again.",
            )
        entries.append(time.time())
        return self.add_device(device_name, default_name="This laptop")

    def connect_with_qr(
        self, client_ip: str, supplied_secret: str, device_name: str | None = None
    ) -> tuple[str, dict[str, Any]]:
        """Connect a phone that scanned the QR code. Secret is reusable
        until it expires; only failed attempts count toward the limit,
        so legitimate reuse is never locked out by successful scans."""
        failures = self._pruned(
            self._qr_failure_log, client_ip, QR_FAILURE_WINDOW_SECONDS
        )
        if len(failures) >= QR_FAILURE_LIMIT:
            raise HTTPException(
                status_code=429,
                detail="Too many incorrect connection attempts. Wait a few minutes, "
                "then scan the QR code on the laptop again.",
            )
        if not self.connect_secret_is_active:
            raise HTTPException(
                status_code=410,
                detail="This QR code has expired. Look at the laptop for a fresh "
                "QR code and scan it again.",
            )
        candidate = _hash_token((supplied_secret or "").strip())
        if not hmac.compare_digest(candidate, self._connect_secret_hash):
            failures.append(time.time())
            raise HTTPException(
                status_code=401,
                detail="That connect link is not valid. Scan the QR code "
                "shown on the laptop again.",
            )
        return self.add_device(device_name, default_name="Phone")

    def pair(self, supplied_code: str, device_name: str | None = None) -> tuple[str, dict[str, Any]]:
        if not self.code_active or time.time() >= self.expires_at:
            self.code_active = False
            raise HTTPException(
                status_code=410,
                detail="This pairing code has expired. Look at the Abbas Buddy helper "
                "window on the laptop for the current code, or restart the helper.",
            )
        if not hmac.compare_digest(supplied_code.strip(), self.code):
            self.failed_attempts += 1
            if self.failed_attempts >= MAX_PAIRING_ATTEMPTS:
                self.code_active = False
                raise HTTPException(
                    status_code=429,
                    detail="Too many incorrect pairing attempts. Restart the helper to get a new code.",
                )
            raise HTTPException(status_code=401, detail="Incorrect pairing code.")

        token, device = self.add_device(device_name)
        # Fresh code so the next device can pair in the same session
        # without restarting the helper.
        self.reset_code(force_random=True)
        print(f"\n  A device connected: {device['name']}")
        print(f"  Advanced pairing code (only if a device asks): {self.code}\n")
        return token, device

    def verify_token(self, token: str) -> dict[str, Any] | None:
        candidate = _hash_token(token)
        devices = self.devices()
        for device in devices:
            if hmac.compare_digest(candidate, str(device.get("token_hash") or "")):
                now = int(time.time())
                if now - int(device.get("last_seen_at") or 0) >= 60:
                    device["last_seen_at"] = now
                    try:
                        self._save_devices(devices)
                    except OSError:
                        pass
                return _public_device(device)
        return None

    def list_devices(self, current_id: str | None) -> list[dict[str, Any]]:
        return [
            {**_public_device(d), "current": d["id"] == current_id}
            for d in self.devices()
        ]

    def revoke(self, device_id: str) -> bool:
        devices = self.devices()
        remaining = [d for d in devices if d["id"] != device_id]
        if len(remaining) == len(devices):
            return False
        self._save_devices(remaining)
        return True


pairing = PairingManager()

app = FastAPI(
    title="Abbas Buddy Helper",
    version=__version__,
    description="Private helper running on Kian's laptop; paired phone controls it over home Wi-Fi.",
)

allowed_origins = [
    origin.strip()
    for origin in (
        _env("ABBAS_BUDDY_ALLOWED_ORIGINS", "SCREENVAULT_ALLOWED_ORIGINS")
        or "http://localhost:3000,http://127.0.0.1:3000"
    ).split(",")
    if origin.strip()
]
# Mobile Mode: the web UI served from the laptop's LAN address (port 3000)
# on private home networks only. Public origins are never allowed by regex.
LAN_ORIGIN_REGEX = (
    r"http://(localhost|127\.0\.0\.1"
    r"|192\.168\.\d{1,3}\.\d{1,3}"
    r"|10\.\d{1,3}\.\d{1,3}\.\d{1,3}"
    r"|172\.(1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3}):3000"
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=allowed_origins,
    allow_origin_regex=LAN_ORIGIN_REGEX,
    allow_credentials=False,
    allow_methods=["GET", "POST", "PUT", "DELETE"],
    allow_headers=["Authorization", "Content-Type", "Range"],
    expose_headers=["Content-Disposition", "Content-Range", "Accept-Ranges"],
    # Lets an allowed HTTPS origin (the future Vercel UI) pass Chrome's
    # Private Network Access preflight when calling this local helper.
    allow_private_network=True,
)


def helper_host() -> str:
    return (_env("ABBAS_BUDDY_HOST", "SCREENVAULT_HOST") or "127.0.0.1").strip()


def helper_port() -> int:
    return int(_env("ABBAS_BUDDY_HELPER_PORT", "SCREENVAULT_HELPER_PORT") or "8765")


def lan_ipv4_addresses() -> list[str]:
    """Private LAN IPv4 addresses of this laptop (best effort, deduped)."""
    found: list[str] = []

    def add(ip: str) -> None:
        try:
            addr = ipaddress.ip_address(ip)
        except ValueError:
            return
        if addr.version == 4 and addr.is_private and not addr.is_loopback and ip not in found:
            found.append(ip)

    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.connect(("8.8.8.8", 80))
            add(sock.getsockname()[0])
    except OSError:
        pass
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            add(info[4][0])
    except OSError:
        pass
    return found


def phone_urls() -> list[str]:
    return [f"http://{ip}:3000" for ip in lan_ipv4_addresses()]


class PairRequest(BaseModel):
    code: str = Field(min_length=6, max_length=6)
    device_name: str | None = Field(default=None, max_length=80)


class AutoConnectRequest(BaseModel):
    device_name: str | None = Field(default=None, max_length=80)


class QrConnectRequest(BaseModel):
    secret: str = Field(min_length=1, max_length=256)
    device_name: str | None = Field(default=None, max_length=80)


class AnalyseRequest(BaseModel):
    url: str = Field(min_length=1, max_length=2048)


def _client_ip(request: Request) -> str:
    return request.client.host if request.client else ""


def _is_loopback(request: Request) -> bool:
    """True only for a direct loopback connection from the laptop itself.

    X-Forwarded-For is deliberately ignored: a LAN device must never be
    able to claim it is the laptop by sending a header.
    """
    host = _client_ip(request)
    if host in ("localhost", "::1"):
        return True
    try:
        return ipaddress.ip_address(host).is_loopback
    except ValueError:
        return False


def _require_loopback_or_auth(request: Request, authorization: str | None) -> None:
    """Gate for QR/connect-URL: laptop itself, or an already-connected device."""
    if _is_loopback(request):
        return
    scheme, _, token = (authorization or "").partition(" ")
    if scheme.lower() == "bearer" and token and pairing.verify_token(token):
        return
    raise HTTPException(
        status_code=403,
        detail="Open this on the laptop, or connect this device first by "
        "scanning the QR code shown on the laptop.",
    )


def _connect_urls() -> tuple[str, str] | None:
    """(phone_url, connect_url) for the first LAN address, or None.

    Regenerates the QR secret first if it has expired, so the QR code
    and Settings copy-link always work on a long-running helper.
    """
    urls = phone_urls()
    if not urls:
        return None
    secret = pairing.ensure_connect_secret()
    return urls[0], f"{urls[0]}/?connect={quote(secret, safe='')}"


def require_auth(authorization: str | None = Header(default=None)) -> dict[str, Any]:
    scheme, _, token = (authorization or "").partition(" ")
    device = pairing.verify_token(token) if scheme.lower() == "bearer" and token else None
    if device is None:
        raise HTTPException(
            status_code=401,
            detail="Pair this device with the Abbas Buddy helper first.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return device


@app.get("/health")
def health() -> dict[str, object]:
    return {
        "status": "ok",
        "product": "Abbas Buddy",
        "service": "screenvault-helper",
        "version": __version__,
        "localOnly": helper_host() in ("127.0.0.1", "localhost"),
        "mobileMode": helper_host() == "0.0.0.0",
        "paired": pairing.paired,
        "deviceCount": pairing.device_count,
        "pairingCodeActive": pairing.code_is_active,
        "simpleMode": True,
    }


@app.get("/pairing/status")
def pairing_status() -> dict[str, object]:
    return {
        "paired": pairing.paired,
        "deviceCount": pairing.device_count,
        "codeActive": pairing.code_is_active,
        "codeExpiresInSeconds": pairing.expires_in_seconds,
        "version": __version__,
    }


@app.post("/pair")
def pair(request: PairRequest) -> dict[str, object]:
    token, device = pairing.pair(request.code, request.device_name)
    return {"token": token, "paired": True, "version": __version__, "device": device}


@app.post("/connect/auto")
def connect_auto(
    request: Request, payload: AutoConnectRequest | None = None
) -> dict[str, object]:
    """Simple Mode: the laptop browser connects by itself.

    Allowed ONLY from loopback (the laptop itself); a phone/LAN device
    must scan the QR code instead.
    """
    if not _is_loopback(request):
        raise HTTPException(
            status_code=403,
            detail="This device cannot connect by itself. Scan the QR code "
            "shown on the laptop — Abbas Buddy will open already connected.",
        )
    token, device = pairing.auto_connect(
        _client_ip(request), payload.device_name if payload else None
    )
    return {
        "token": token,
        "paired": True,
        "version": __version__,
        "device": device,
        "connection": "auto",
    }


@app.post("/connect/qr")
def connect_qr(request: Request, payload: QrConnectRequest) -> dict[str, object]:
    """Simple Mode: a phone that scanned the QR code connects itself."""
    token, device = pairing.connect_with_qr(
        _client_ip(request), payload.secret, payload.device_name
    )
    return {
        "token": token,
        "paired": True,
        "version": __version__,
        "device": device,
        "connection": "qr",
    }


@app.get("/devices")
def list_devices(device: dict[str, Any] = Depends(require_auth)) -> dict[str, object]:
    return {"devices": pairing.list_devices(device["id"])}


@app.delete("/devices/{device_id}")
def revoke_device(
    device_id: str, device: dict[str, Any] = Depends(require_auth)
) -> dict[str, object]:
    if not pairing.revoke(device_id):
        raise HTTPException(status_code=404, detail="That paired device was not found.")
    return {"deleted": True, "id": device_id, "revoked_current": device_id == device["id"]}


@app.get("/mobile/info")
def mobile_info() -> dict[str, object]:
    """No secrets: how to reach Abbas Buddy from a phone on the same Wi-Fi.

    Never contains the QR connect secret or connect URL — those are only
    handed out by /mobile/qr.svg and /mobile/connect-url to the laptop
    itself or an already-connected device.
    """
    urls = phone_urls()
    return {
        "product": "Abbas Buddy",
        "version": __version__,
        "lan_urls": urls,
        "helper_urls": [f"http://{ip}:{helper_port()}" for ip in lan_ipv4_addresses()],
        "pairing_required": False,
        "connection": "qr-or-auto",
        "mobile_mode": helper_host() == "0.0.0.0",
        "instructions": [
            "Keep the laptop on, awake and connected to your home Wi-Fi.",
            "Connect your phone to the same Wi-Fi network.",
            "Scan the QR code shown on the laptop with your phone camera.",
            "Abbas Buddy opens on your phone already connected — no code to type.",
            "Download on the laptop engine, then tap Save to phone.",
        ],
    }


@app.get("/mobile/connect-url")
def mobile_connect_url(
    request: Request, authorization: str | None = Header(default=None)
) -> dict[str, object]:
    """Phone + connect URLs for the Settings QR / copy-link.

    Laptop itself or an already-connected device only.
    """
    _require_loopback_or_auth(request, authorization)
    urls = _connect_urls()
    if urls is None:
        raise HTTPException(
            status_code=404,
            detail="No home Wi-Fi address found yet. Connect the laptop to Wi-Fi and try again.",
        )
    phone_url, connect_url = urls
    return {
        "phone_url": phone_url,
        "connect_url": connect_url,
        "expires_in_seconds": pairing.connect_secret_expires_in_seconds,
    }


@app.get("/mobile/qr.svg")
def mobile_qr(
    request: Request, authorization: str | None = Header(default=None)
) -> Response:
    """QR code that opens Abbas Buddy on a phone already connected.

    Laptop itself or an already-connected device only — the QR encodes
    the connect secret, so it is never served to an unknown LAN device.
    """
    _require_loopback_or_auth(request, authorization)
    urls = _connect_urls()
    if urls is None:
        raise HTTPException(
            status_code=404,
            detail="No home Wi-Fi address found yet. Connect the laptop to Wi-Fi and try again.",
        )
    try:
        import segno
    except ImportError:
        raise HTTPException(status_code=501, detail="QR code support is not installed.") from None
    import io

    buffer = io.BytesIO()
    segno.make(urls[1], error="m").save(buffer, kind="svg", scale=6, border=2)
    return Response(content=buffer.getvalue(), media_type="image/svg+xml")


@app.get("/capabilities")
def capabilities() -> dict[str, object]:
    return {
        "resolutions": [2160, 1440, 1080, 720, 480, 360],
        "qualityModes": ["tv-mp4", "maximum", "audio-only"],
        "features": [
            "simple-mode",
            "auto-connect",
            "qr-connect",
            "secure-pairing",
            "link-preview",
            "format-list",
            "playlist-preview",
            "download-queue",
            "pause-resume-cancel-retry",
            "batch-and-playlists",
            "subtitles-and-thumbnail",
            "history-and-settings",
            "update-notifications",
            "mobile-mode",
            "multi-device-pairing",
            "save-to-phone",
        ],
        "pairing": "available",
    }




def _codec(value: Any) -> str | None:
    if not value or value == "none":
        return None
    return str(value)


def map_format(raw: dict[str, Any]) -> dict[str, Any] | None:
    ext = str(raw.get("ext") or "").lower()
    note = str(raw.get("format_note") or "").lower()
    protocol = str(raw.get("protocol") or "")
    vcodec = _codec(raw.get("vcodec"))
    acodec = _codec(raw.get("acodec"))
    has_video = vcodec is not None
    has_audio = acodec is not None

    # Storyboards and manifest-only entries are not downloadable media.
    if ext == "mhtml" or "storyboard" in note or protocol == "mhtml":
        return None
    if not has_video and not has_audio:
        return None

    tv_compatible = bool(
        has_video
        and ext == "mp4"
        and vcodec
        and vcodec.startswith("avc1")
        and (acodec is None or acodec.startswith("mp4a"))
    )
    return {
        "format_id": str(raw.get("format_id") or ""),
        "ext": ext or None,
        "container": ext or None,
        "width": raw.get("width"),
        "height": raw.get("height"),
        "fps": raw.get("fps"),
        "vcodec": vcodec,
        "acodec": acodec,
        "filesize": raw.get("filesize"),
        "filesize_approx": raw.get("filesize_approx"),
        "tbr": raw.get("tbr"),
        "abr": raw.get("abr"),
        "vbr": raw.get("vbr"),
        "protocol": protocol or None,
        "has_video": has_video,
        "has_audio": has_audio,
        "tv_compatible": tv_compatible,
        "format_note": raw.get("format_note"),
    }


def _format_sort_key(item: dict[str, Any]) -> tuple[float, float, float, float]:
    size = item.get("filesize") or item.get("filesize_approx") or 0
    return (
        float(item.get("height") or 0),
        float(item.get("fps") or 0),
        float(item.get("tbr") or 0),
        float(size or 0),
    )




def _entry_url(entry: dict[str, Any]) -> str | None:
    url = entry.get("webpage_url") or entry.get("url")
    if isinstance(url, str) and url.startswith(("http://", "https://")):
        return url
    video_id = entry.get("id")
    return f"https://www.youtube.com/watch?v={video_id}" if video_id else None


def analyse_url(url: str) -> dict[str, Any]:
    options: dict[str, Any] = {
        **downloads.common_engine_options(),
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "extract_flat": "in_playlist",
        "ignoreerrors": False,
        "socket_timeout": 20,
    }
    info = downloads.extract_with_strategies(url, options)

    if not info:
        raise HTTPException(status_code=422, detail="YouTube returned no information for this link.")

    if info.get("_type") == "playlist" or isinstance(info.get("entries"), list):
        raw_entries = [entry for entry in info.get("entries") or [] if isinstance(entry, dict)]
        entries = [
            {
                "id": entry.get("id"),
                "title": entry.get("title") or "Untitled video",
                "duration": entry.get("duration"),
                "url": _entry_url(entry),
            }
            for entry in raw_entries[:PLAYLIST_ENTRY_LIMIT]
        ]
        return {
            "kind": "playlist",
            "id": info.get("id"),
            "title": info.get("title") or "YouTube playlist",
            "channel": info.get("channel") or info.get("uploader"),
            "webpage_url": info.get("webpage_url") or url,
            "entry_count": info.get("playlist_count") or len(raw_entries),
            "entries": entries,
            "entries_truncated": len(raw_entries) > PLAYLIST_ENTRY_LIMIT,
        }

    formats = [
        mapped
        for raw in info.get("formats") or []
        if isinstance(raw, dict) and (mapped := map_format(raw)) is not None
    ]
    formats.sort(key=_format_sort_key, reverse=True)
    subtitles = sorted((info.get("subtitles") or {}).keys())
    automatic_captions = sorted((info.get("automatic_captions") or {}).keys())
    return {
        "kind": "video",
        "id": info.get("id"),
        "title": info.get("title") or "Untitled video",
        "channel": info.get("channel") or info.get("uploader"),
        "uploader": info.get("uploader"),
        "duration": info.get("duration"),
        "thumbnail": info.get("thumbnail"),
        "webpage_url": info.get("webpage_url") or url,
        "view_count": info.get("view_count"),
        "upload_date": info.get("upload_date"),
        "subtitles": subtitles,
        "automatic_captions": automatic_captions,
        "formats": formats,
    }


@app.post("/analyse", dependencies=[Depends(require_auth)])
def analyse(request: AnalyseRequest) -> dict[str, Any]:
    return analyse_url(validate_youtube_url(request.url))


# ---------------------------------------------------------------------------
# Step 5: landing page, downloads, settings, updates
# ---------------------------------------------------------------------------

@app.get("/", response_class=HTMLResponse)
def landing(request: Request) -> str:
    """Helper landing page (Simple Mode).

    On the laptop itself (loopback): the phone QR code first — scanning
    it opens Abbas Buddy already connected — with the advanced pairing
    code tucked away at the bottom. A phone/LAN visitor only gets
    instructions to scan the QR shown on the laptop; never a code or
    secret.
    """
    urls = phone_urls()
    phone = urls[0] if urls else None
    if _is_loopback(request):
        qr_block = (
            "<p><strong>Scan with your phone — it opens already connected</strong> "
            "(same Wi-Fi, no code to type):<br>"
            "<img src='/mobile/qr.svg' alt='QR code to open Abbas Buddy on your phone' "
            "width='180' height='180'><br>"
            f"Phone address: <a href='{phone}'>{phone}</a></p>"
            if phone
            else "<p>Connect this laptop to your home Wi-Fi to get a phone "
            "address and QR code.</p>"
        )
        code_block = (
            "<details><summary>Advanced</summary>"
            "<p>Pairing code (only if a device asks for one): "
            f"<strong style='letter-spacing:.2em'>{pairing.code}</strong><br>"
            f"Valid for about {max(1, pairing.expires_in_seconds // 60)} more minutes. "
            "You normally never need this — the laptop connects by itself and "
            "the phone connects by scanning the QR code above.</p></details>"
            if pairing.code_is_active
            else "<details><summary>Advanced</summary>"
            "<p>The advanced pairing code has expired. Restart the helper if "
            "a device asks for one; normal laptop and phone use needs no code."
            "</p></details>"
        )
        body = qr_block + (
            "<p>Open Abbas Buddy on this laptop — it connects by itself:<br>"
            "<a href='http://localhost:3000'>http://localhost:3000</a></p>"
            f"<p>Connected devices: <strong>{pairing.device_count}</strong>. "
            "Laptop and phone can be connected at the same time; they share "
            "one queue.</p>"
        ) + code_block
    else:
        body = (
            "<p>Good news — the Abbas Buddy helper on the laptop is reachable "
            "from this device.</p>"
            "<p>To use Abbas Buddy here, scan the QR code shown on the laptop "
            "with your phone camera (same Wi-Fi). Abbas Buddy will open "
            "already connected — there is no code to type.</p>"
        )
    return f"""<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>Abbas Buddy Helper</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>body{{font-family:system-ui,sans-serif;margin:3rem auto;max-width:34rem;padding:0 1rem;line-height:1.6;color:#17202a}}
.card{{border:1px solid #d5dbdb;border-radius:16px;padding:1.5rem 2rem}}h1{{margin-top:0}}
a{{color:#1a5276;font-weight:600}}details{{margin-top:1.5rem;color:#566573;font-size:.9rem}}</style></head>
<body><div class="card">
<h1>Abbas Buddy Helper is running</h1>
<p>Keep this helper window open on the laptop while you use Abbas Buddy
on the laptop or your phone.</p>
{body}
</div></body></html>"""


class DownloadRequest(BaseModel):
    url: str = Field(min_length=1, max_length=2048)
    format_id: str | None = None
    max_height: int | None = None
    quality_mode: str | None = None
    include_subtitles: bool | None = None
    include_thumbnail: bool | None = None
    rights_confirmed: bool = False
    force: bool = False


class BatchRequest(BaseModel):
    items: list[DownloadRequest] | None = None
    urls: list[str] | None = None
    format_id: str | None = None
    max_height: int | None = None
    quality_mode: str | None = None
    include_subtitles: bool | None = None
    include_thumbnail: bool | None = None
    rights_confirmed: bool = False
    force: bool = False


class SettingsRequest(BaseModel):
    download_dir: str | None = None
    default_max_height: int | None = None
    quality_mode: str | None = None
    include_subtitles: bool | None = None
    include_thumbnail: bool | None = None
    concurrent_downloads: int | None = None


@app.post("/downloads", status_code=201, dependencies=[Depends(require_auth)])
def create_download(request: DownloadRequest) -> Any:
    try:
        return downloads.manager.create_job(request.model_dump())
    except DuplicateJobError as exc:
        return JSONResponse(
            status_code=409,
            content={
                "detail": "You already downloaded this video in this quality. "
                "Open it from your history, or download again if you really want another copy.",
                "existing_job_id": exc.existing_job_id,
            },
        )


@app.post("/downloads/batch", dependencies=[Depends(require_auth)])
def create_batch(request: BatchRequest) -> dict[str, Any]:
    items: list[dict[str, Any]] = []
    if request.items:
        for item in request.items:
            data = item.model_dump()
            if not data.get("rights_confirmed"):
                data["rights_confirmed"] = request.rights_confirmed
            items.append(data)
    if request.urls:
        common = {
            "format_id": request.format_id,
            "max_height": request.max_height,
            "quality_mode": request.quality_mode,
            "include_subtitles": request.include_subtitles,
            "include_thumbnail": request.include_thumbnail,
            "rights_confirmed": request.rights_confirmed,
            "force": request.force,
        }
        items.extend({"url": url, **common} for url in request.urls)
    if not items:
        raise HTTPException(status_code=422, detail="Add at least one video link to download.")
    jobs: list[dict[str, Any]] = []
    errors: list[dict[str, str]] = []
    for item in items:
        try:
            jobs.append(downloads.manager.create_job(item))
        except DuplicateJobError:
            errors.append(
                {"url": str(item.get("url") or ""), "error": "Already downloaded in this quality."}
            )
        except HTTPException as exc:
            errors.append({"url": str(item.get("url") or ""), "error": str(exc.detail)})
    return {"jobs": jobs, "errors": errors}


@app.get("/downloads", dependencies=[Depends(require_auth)])
def list_downloads(
    limit: int = Query(default=100, ge=1, le=500),
    offset: int = Query(default=0, ge=0),
) -> dict[str, Any]:
    jobs = downloads.manager.list_jobs()
    return {
        "jobs": jobs[offset : offset + limit],
        "total": len(jobs),
        "limit": limit,
        "offset": offset,
    }


@app.get("/downloads/{job_id}", dependencies=[Depends(require_auth)])
def get_download(job_id: str) -> dict[str, Any]:
    return downloads.manager.get_job(job_id)


@app.get("/downloads/{job_id}/file", dependencies=[Depends(require_auth)])
def download_job_file(job_id: str) -> FileResponse:
    """Save-to-phone: stream a completed file to the paired device."""
    path = downloads.completed_job_file(job_id)
    return FileResponse(
        path,
        filename=path.name,
        media_type="application/octet-stream",
        headers={"Content-Disposition": f'attachment; filename="{path.name}"'},
    )


@app.post("/downloads/{job_id}/cancel", dependencies=[Depends(require_auth)])
def cancel_download(job_id: str) -> dict[str, Any]:
    return downloads.manager.cancel(job_id)


@app.post("/downloads/{job_id}/pause", dependencies=[Depends(require_auth)])
def pause_download(job_id: str) -> dict[str, Any]:
    return downloads.manager.pause(job_id)


@app.post("/downloads/{job_id}/resume", dependencies=[Depends(require_auth)])
def resume_download(job_id: str) -> dict[str, Any]:
    return downloads.manager.resume(job_id)


@app.post("/downloads/{job_id}/retry", dependencies=[Depends(require_auth)])
def retry_download(job_id: str) -> dict[str, Any]:
    return downloads.manager.retry(job_id)


@app.delete("/downloads/{job_id}", dependencies=[Depends(require_auth)])
def delete_download(job_id: str) -> dict[str, Any]:
    return downloads.manager.delete(job_id)


@app.post("/downloads/{job_id}/open-file", dependencies=[Depends(require_auth)])
def open_download_file(job_id: str) -> dict[str, Any]:
    return downloads.open_job_path(job_id, folder=False)


@app.post("/downloads/{job_id}/open-folder", dependencies=[Depends(require_auth)])
def open_download_folder(job_id: str) -> dict[str, Any]:
    return downloads.open_job_path(job_id, folder=True)


@app.get("/settings", dependencies=[Depends(require_auth)])
def get_settings() -> dict[str, Any]:
    return downloads.manager.get_settings()


@app.post("/engine/update", dependencies=[Depends(require_auth)])
def update_engine() -> dict[str, Any]:
    return downloads.update_download_engine()


@app.put("/settings", dependencies=[Depends(require_auth)])
def put_settings(request: SettingsRequest) -> dict[str, Any]:
    return downloads.manager.update_settings(request.model_dump())


@app.post("/settings/pick-folder", dependencies=[Depends(require_auth)])
def pick_folder() -> dict[str, Any]:
    current = downloads.manager.get_settings()["download_dir"]
    try:
        chosen = downloads.pick_folder_dialog(current)
    except Exception:
        raise HTTPException(
            status_code=501,
            detail="The folder picker is not available on this laptop. "
            "Type the folder path in Settings instead.",
        ) from None
    if not chosen:
        return {"download_dir": current}
    updated = downloads.manager.update_settings({"download_dir": chosen})
    return {"download_dir": updated["download_dir"]}


@app.get("/updates", dependencies=[Depends(require_auth)])
def updates() -> dict[str, Any]:
    return downloads.check_updates()


def run() -> None:
    """Run the helper and show simple laptop + phone guidance.

    Default binds to localhost only. Mobile Mode (Start-AbbasBuddy.bat)
    sets ABBAS_BUDDY_HOST=0.0.0.0 so a phone on the same home Wi-Fi can
    connect by scanning the QR code. Never port-forward this helper to
    the internet.
    """

    host = helper_host()
    port = helper_port()
    print("\nAbbas Buddy is ready.")
    print("  On this laptop, open: http://localhost:3000")
    print("  (It connects by itself — nothing to type.)")
    print(f"  Helper page: http://127.0.0.1:{port}/")
    if host == "0.0.0.0":
        urls = phone_urls()
        print("  On your phone (same Wi-Fi): scan the QR code on the helper")
        print("  page above — Abbas Buddy opens already connected.")
        if urls:
            print(f"  Phone address: {urls[0]}")
        else:
            print("  Connect this laptop to Wi-Fi to get the phone address.")
        print("  If Windows asks, allow Abbas Buddy on Private networks only.")
    else:
        print("  For your phone too, use Start-AbbasBuddy.bat (laptop + phone together).")
    print(f"  Advanced pairing code (only if a device asks): {pairing.code}")
    print("  Keep this window open while using Abbas Buddy.\n")
    uvicorn.run(
        "screenvault_helper.main:app",
        host=host,
        port=port,
        reload=False,
    )


if __name__ == "__main__":
    run()
