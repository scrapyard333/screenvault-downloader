"""Local-only ScreenVault helper API.

Step 4 added secure pairing and authenticated YouTube link analysis.
Step 5 adds the download queue, settings and update check (see
``downloads.py``). The server binds to localhost only.
"""

from __future__ import annotations

import hashlib
import hmac
import json
import os
import secrets
import time
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

import uvicorn
import yt_dlp
from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, JSONResponse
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
PLAYLIST_ENTRY_LIMIT = 100
YOUTUBE_HOSTS = downloads.YOUTUBE_HOSTS


def _state_file() -> Path:
    override = os.getenv("SCREENVAULT_STATE_FILE")
    if override:
        return Path(override).expanduser()
    return Path.home() / ".screenvault" / "helper-state.json"


def _hash_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


class PairingManager:
    """One-time pairing code plus a persisted hashed bearer token."""

    def __init__(self) -> None:
        self.reset_code()

    def reset_code(self) -> None:
        override = os.getenv("SCREENVAULT_PAIRING_CODE", "").strip()
        self.code = (
            override
            if len(override) == 6 and override.isdigit()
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

    def _load_state(self) -> dict[str, Any]:
        try:
            data = json.loads(_state_file().read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            return {}
        return data if isinstance(data, dict) else {}

    @property
    def token_hash(self) -> str | None:
        value = self._load_state().get("token_hash")
        return value if isinstance(value, str) and value else None

    @property
    def paired(self) -> bool:
        return self.token_hash is not None

    def pair(self, supplied_code: str) -> str:
        if not self.code_active or time.time() >= self.expires_at:
            self.code_active = False
            raise HTTPException(
                status_code=410,
                detail="This pairing code has expired. Restart the helper to get a new code.",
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

        token = secrets.token_urlsafe(32)
        state_file = _state_file()
        state_file.parent.mkdir(parents=True, exist_ok=True)
        state_file.write_text(
            json.dumps(
                {"token_hash": _hash_token(token), "paired_at": int(time.time())},
                indent=2,
            )
            + "\n",
            encoding="utf-8",
        )
        try:
            state_file.chmod(0o600)
        except OSError:
            pass
        self.code_active = False
        return token

    def verify_token(self, token: str) -> bool:
        stored = self.token_hash
        return bool(stored) and hmac.compare_digest(_hash_token(token), stored)


pairing = PairingManager()

app = FastAPI(
    title="ScreenVault Helper",
    version=__version__,
    description="Private helper running on Kian's other laptop.",
)

allowed_origins = [
    origin.strip()
    for origin in os.getenv(
        "SCREENVAULT_ALLOWED_ORIGINS",
        "http://localhost:3000,http://127.0.0.1:3000",
    ).split(",")
    if origin.strip()
]
app.add_middleware(
    CORSMiddleware,
    allow_origins=allowed_origins,
    allow_credentials=False,
    allow_methods=["GET", "POST", "PUT", "DELETE"],
    allow_headers=["Authorization", "Content-Type"],
    # Lets an allowed HTTPS origin (the future Vercel UI) pass Chrome's
    # Private Network Access preflight when calling this localhost helper.
    allow_private_network=True,
)


class PairRequest(BaseModel):
    code: str = Field(min_length=6, max_length=6)


class AnalyseRequest(BaseModel):
    url: str = Field(min_length=1, max_length=2048)


def require_auth(authorization: str | None = Header(default=None)) -> None:
    scheme, _, token = (authorization or "").partition(" ")
    if scheme.lower() != "bearer" or not token or not pairing.verify_token(token):
        raise HTTPException(
            status_code=401,
            detail="Pair this browser with the helper first.",
            headers={"WWW-Authenticate": "Bearer"},
        )


@app.get("/health")
def health() -> dict[str, object]:
    return {
        "status": "ok",
        "service": "screenvault-helper",
        "version": __version__,
        "localOnly": True,
        "paired": pairing.paired,
        "pairingCodeActive": pairing.code_is_active,
    }


@app.get("/pairing/status")
def pairing_status() -> dict[str, object]:
    return {
        "paired": pairing.paired,
        "codeActive": pairing.code_is_active,
        "codeExpiresInSeconds": pairing.expires_in_seconds,
        "version": __version__,
    }


@app.post("/pair")
def pair(request: PairRequest) -> dict[str, object]:
    token = pairing.pair(request.code)
    return {"token": token, "paired": True, "version": __version__}


@app.get("/capabilities")
def capabilities() -> dict[str, object]:
    return {
        "resolutions": [2160, 1440, 1080, 720, 480, 360],
        "qualityModes": ["tv-mp4", "maximum", "audio-only"],
        "features": [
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
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "extract_flat": "in_playlist",
        "ignoreerrors": False,
        "socket_timeout": 20,
    }
    try:
        with yt_dlp.YoutubeDL(options) as ydl:
            info = ydl.extract_info(url, download=False)
    except (DownloadError, ExtractorError) as exc:
        raise HTTPException(status_code=422, detail=_friendly_extract_error(exc)) from None
    except Exception as exc:  # yt-dlp can surface network errors in several forms.
        raise HTTPException(status_code=422, detail=_friendly_extract_error(exc)) from None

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

LANDING_HTML = """<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>ScreenVault Helper</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>body{font-family:system-ui,sans-serif;margin:3rem auto;max-width:34rem;padding:0 1rem;line-height:1.6;color:#17202a}
.card{border:1px solid #d5dbdb;border-radius:16px;padding:1.5rem 2rem}h1{margin-top:0}
a{color:#1a5276;font-weight:600}</style></head>
<body><div class="card">
<h1>ScreenVault Helper is running</h1>
<p>Good news — the helper on this laptop is working. Keep this helper window
open while you use ScreenVault.</p>
<p><strong>Need the pairing code?</strong> Look at the black helper window on
this laptop: the 6-digit code is printed there. For your safety it is never
shown on a web page.</p>
<p>Next, open ScreenVault in your browser:<br>
<a href="http://localhost:3000">http://localhost:3000</a></p>
</div></body></html>"""


@app.get("/", response_class=HTMLResponse)
def landing() -> str:
    return LANDING_HTML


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
def list_downloads() -> dict[str, Any]:
    return {"jobs": downloads.manager.list_jobs()}


@app.get("/downloads/{job_id}", dependencies=[Depends(require_auth)])
def get_download(job_id: str) -> dict[str, Any]:
    return downloads.manager.get_job(job_id)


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
    """Run the helper on localhost only and show the pairing code."""

    port = int(os.getenv("SCREENVAULT_HELPER_PORT", "8765"))
    print("\nScreenVault Helper is starting on this laptop only.")
    print(f"Helper page: http://127.0.0.1:{port}/")
    print(f"Health check: http://127.0.0.1:{port}/health")
    print("\n  PAIRING CODE: " + pairing.code)
    print("  Enter this code in ScreenVault within 10 minutes.")
    print("  Keep this window open while using ScreenVault.\n")
    uvicorn.run(
        "screenvault_helper.main:app",
        host="127.0.0.1",
        port=port,
        reload=False,
    )


if __name__ == "__main__":
    run()
