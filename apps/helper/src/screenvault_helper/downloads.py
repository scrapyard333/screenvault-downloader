"""Step 5 download engine: jobs, settings, persistence and updates.

Private, personal use only. Everything here runs on Kian's own laptop:
jobs and settings persist to ``~/.screenvault/downloads-state.json``
(override with ``SCREENVAULT_DOWNLOADS_STATE_FILE``) and files are written
only inside the configured download folder.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime
from pathlib import Path
from typing import Any, Callable
from urllib.parse import urlparse

import yt_dlp
from fastapi import HTTPException
from yt_dlp.utils import DownloadCancelled, DownloadError, ExtractorError

from screenvault_helper import __version__

ALLOWED_HEIGHTS = [2160, 1440, 1080, 720, 480, 360]
QUALITY_MODES = ("tv-mp4", "maximum", "audio-only")
ACTIVE_STATES = ("queued", "downloading", "merging")
GITHUB_REPO = "scrapyard333/screenvault-downloader"

YOUTUBE_HOSTS = {
    "youtube.com",
    "www.youtube.com",
    "m.youtube.com",
    "music.youtube.com",
    "youtu.be",
}


def _now() -> str:
    return datetime.now(UTC).isoformat().replace("+00:00", "Z")


def validate_youtube_url(url: str) -> str:
    cleaned = (url or "").strip()
    parsed = urlparse(cleaned)
    host = (parsed.hostname or "").lower()
    if parsed.scheme not in {"http", "https"} or host not in YOUTUBE_HOSTS:
        raise HTTPException(
            status_code=422,
            detail="Paste a valid YouTube, YouTube Music or youtu.be link.",
        )
    if host == "youtu.be" and not parsed.path.strip("/"):
        raise HTTPException(status_code=422, detail="That youtu.be link is missing a video ID.")
    return cleaned


def _friendly_extract_error(exc: Exception) -> str:
    message = str(exc).lower()
    if "private" in message:
        return "This video is private, so ScreenVault cannot analyse it."
    if "sign in" in message or "age" in message or "restricted" in message:
        return "YouTube requires sign-in or age verification for this video, so it cannot be analysed here."
    if "copyright" in message or "blocked" in message or "not available in your country" in message:
        return "This video is blocked or unavailable in your region."
    if "unavailable" in message or "removed" in message or "does not exist" in message:
        return "This video is unavailable or has been removed."
    if "playlist" in message:
        return "This playlist could not be read. Check the link and try again."
    return "YouTube could not analyse this link. Check it and try again."


def friendly_download_error(exc: Exception) -> str:
    message = str(exc).lower()
    if "ffmpeg" in message or "ffprobe" in message:
        return (
            "FFmpeg is needed to merge video and audio but was not found. "
            "Install FFmpeg, then press Retry."
        )
    if "no space" in message or "disk full" in message or "errno 28" in message:
        return "Your disk is full. Free some space, then press Retry."
    if "permission" in message or "errno 13" in message or "access is denied" in message:
        return "ScreenVault cannot write to the download folder. Choose another folder in Settings."
    if "requested format is not available" in message or "format is not available" in message:
        return "That quality is not available for this video. Analyse the link again and pick another quality."
    if "private" in message:
        return "This video is private, so it cannot be downloaded."
    if "sign in" in message or "age" in message or "restricted" in message:
        return "YouTube requires sign-in or age verification for this video, so it cannot be downloaded here."
    if "copyright" in message or "blocked" in message or "not available in your country" in message:
        return "This video is blocked or unavailable in your region."
    if "unavailable" in message or "removed" in message or "does not exist" in message:
        return "This video is unavailable or has been removed."
    if any(word in message for word in ("timed out", "timeout", "connection", "network", "urlopen", "eof occurred")):
        return "The connection dropped during the download. Check your internet, then press Retry — it will continue where it stopped."
    if "http error 403" in message or "http error 429" in message:
        return "YouTube temporarily refused the download. Wait a few minutes, then press Retry."
    return "The download failed. Press Retry, or analyse the link again to check it still works."


class DuplicateJobError(Exception):
    def __init__(self, existing_job_id: str) -> None:
        super().__init__("You already downloaded this video in this quality.")
        self.existing_job_id = existing_job_id


class _PauseRequested(Exception):
    """Raised inside the progress hook to stop yt-dlp while keeping .part."""


def default_settings() -> dict[str, Any]:
    return {
        "download_dir": str(Path.home() / "Downloads" / "ScreenVault"),
        "default_max_height": 1080,
        "quality_mode": "tv-mp4",
        "include_subtitles": True,
        "include_thumbnail": True,
        "concurrent_downloads": 2,
    }


def build_ydl_options(
    job: dict[str, Any],
    settings: dict[str, Any],
    progress_hook: Callable[[dict[str, Any]], None],
    postprocessor_hook: Callable[[dict[str, Any]], None] | None = None,
) -> dict[str, Any]:
    """Build yt-dlp options for a job. Pure, so format strings are unit-tested."""
    height = int(job["max_height"])
    mode = job["quality_mode"]
    format_id = (job.get("format_id") or "").strip() or None
    download_dir = Path(settings["download_dir"]).expanduser()

    if mode == "audio-only":
        format_selector = f"{format_id}/bestaudio/best" if format_id else "bestaudio[acodec^=mp4a]/bestaudio/best"
    elif format_id:
        # The chosen format may already contain audio; fall back to it alone.
        format_selector = f"{format_id}+bestaudio/{format_id}"
    elif mode == "tv-mp4":
        format_selector = (
            f"bestvideo[height<={height}][vcodec^=avc1]+bestaudio[acodec^=mp4a]"
            f"/best[height<={height}][ext=mp4]/best[height<={height}]"
        )
    else:  # maximum
        format_selector = f"bestvideo[height<={height}]+bestaudio/best[height<={height}]"

    postprocessors: list[dict[str, Any]] = []
    if mode == "audio-only":
        postprocessors.append(
            {"key": "FFmpegExtractAudio", "preferredcodec": "m4a", "preferredquality": "0"}
        )
    if job.get("include_subtitles") and mode != "audio-only":
        postprocessors.append({"key": "FFmpegEmbedSubtitle", "already_have_subtitle": False})
    if job.get("include_thumbnail"):
        postprocessors.append({"key": "EmbedThumbnail", "already_have_thumbnail": False})
    postprocessors.append({"key": "FFmpegMetadata", "add_metadata": True})

    options: dict[str, Any] = {
        "format": format_selector,
        "outtmpl": str(download_dir / "%(title).180B [%(id)s].%(ext)s"),
        "continuedl": True,
        "nooverwrites": True,
        "restrictfilenames": True,
        "windowsfilenames": True,
        "quiet": True,
        "no_warnings": True,
        "noprogress": True,
        "socket_timeout": 30,
        "retries": 3,
        "fragment_retries": 3,
        "progress_hooks": [progress_hook],
        "postprocessors": postprocessors,
    }
    if postprocessor_hook is not None:
        options["postprocessor_hooks"] = [postprocessor_hook]
    if mode == "tv-mp4":
        options["merge_output_format"] = "mp4"
    elif mode == "maximum":
        options["merge_output_format"] = "mkv"
    if job.get("include_subtitles") and mode != "audio-only":
        options.update(
            {
                "writesubtitles": True,
                "writeautomaticsub": True,
                "subtitleslangs": ["en", "en-orig"],
                "subtitlesformat": "srt/best",
            }
        )
    if job.get("include_thumbnail"):
        options["writethumbnail"] = True
    return options


def extract_metadata(url: str) -> dict[str, Any]:
    """Synchronous pre-extract so a job knows its video id/title up front."""
    options = {
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "extract_flat": False,
        "ignoreerrors": False,
        "socket_timeout": 20,
        "noplaylist": True,
    }
    try:
        with yt_dlp.YoutubeDL(options) as ydl:
            info = ydl.extract_info(url, download=False)
    except (DownloadError, ExtractorError) as exc:
        raise HTTPException(status_code=422, detail=_friendly_extract_error(exc)) from None
    except Exception as exc:
        raise HTTPException(status_code=422, detail=_friendly_extract_error(exc)) from None
    if not info or not info.get("id"):
        raise HTTPException(status_code=422, detail="YouTube returned no information for this link.")
    if info.get("_type") == "playlist" or isinstance(info.get("entries"), list):
        raise HTTPException(
            status_code=422,
            detail="That is a playlist link. Use the playlist/batch option so each video becomes its own download.",
        )
    return info


def _downloads_state_file() -> Path:
    override = os.getenv("SCREENVAULT_DOWNLOADS_STATE_FILE")
    if override:
        return Path(override).expanduser()
    return Path.home() / ".screenvault" / "downloads-state.json"


class JobManager:
    """Thread-safe job store + download workers with pause/cancel/resume."""

    def __init__(self) -> None:
        self._lock = threading.RLock()
        self._executor = ThreadPoolExecutor(max_workers=3, thread_name_prefix="screenvault-dl")
        self._loaded_path: Path | None = None
        self._settings: dict[str, Any] = default_settings()
        self._jobs: dict[str, dict[str, Any]] = {}
        self._events: dict[str, dict[str, threading.Event]] = {}
        self._generation: dict[str, int] = {}
        self._last_progress_persist: dict[str, float] = {}
        self._active = 0

    # -- persistence -------------------------------------------------------
    def _ensure_loaded(self) -> None:
        path = _downloads_state_file()
        if self._loaded_path == path:
            return
        self._loaded_path = path
        self._settings = default_settings()
        self._jobs = {}
        self._events = {}
        self._generation = {}
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            return
        if not isinstance(data, dict):
            return
        if isinstance(data.get("settings"), dict):
            merged = default_settings()
            merged.update({k: v for k, v in data["settings"].items() if k in merged})
            self._settings = merged
        for raw in data.get("jobs") or []:
            if not isinstance(raw, dict) or not raw.get("id"):
                continue
            job = dict(raw)
            # A job that was mid-flight when the helper stopped is resumable.
            if job.get("state") in ACTIVE_STATES:
                job["state"] = "paused"
                job["speed_bps"] = None
                job["eta_seconds"] = None
            self._jobs[job["id"]] = job
            self._events[job["id"]] = {"pause": threading.Event(), "cancel": threading.Event()}

    def _persist_locked(self) -> None:
        path = _downloads_state_file()
        self._loaded_path = path
        payload = {
            "settings": self._settings,
            "jobs": sorted(self._jobs.values(), key=lambda j: j.get("created_at") or ""),
        }
        try:
            path.parent.mkdir(parents=True, exist_ok=True)
            tmp = path.with_suffix(".tmp")
            tmp.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
            tmp.replace(path)
            try:
                path.chmod(0o600)
            except OSError:
                pass
        except OSError:
            # Persistence must never break a download in progress.
            pass

    def _update_locked(self, job: dict[str, Any], persist: bool = True, **changes: Any) -> None:
        job.update(changes)
        job["updated_at"] = _now()
        if persist:
            self._persist_locked()

    # -- settings ----------------------------------------------------------
    def get_settings(self) -> dict[str, Any]:
        with self._lock:
            self._ensure_loaded()
            return dict(self._settings)

    def update_settings(self, changes: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            self._ensure_loaded()
            clean = {k: v for k, v in changes.items() if v is not None}
            if "default_max_height" in clean and clean["default_max_height"] not in ALLOWED_HEIGHTS:
                raise HTTPException(
                    status_code=422,
                    detail=f"Choose a height from: {', '.join(str(h) for h in ALLOWED_HEIGHTS)}.",
                )
            if "quality_mode" in clean and clean["quality_mode"] not in QUALITY_MODES:
                raise HTTPException(status_code=422, detail="Choose tv-mp4, maximum or audio-only.")
            if "concurrent_downloads" in clean and not 1 <= int(clean["concurrent_downloads"]) <= 3:
                raise HTTPException(status_code=422, detail="Concurrent downloads must be between 1 and 3.")
            if "download_dir" in clean:
                folder = Path(str(clean["download_dir"])).expanduser()
                if folder.exists() and not folder.is_dir():
                    raise HTTPException(status_code=422, detail="That download path is a file, not a folder.")
                try:
                    folder.mkdir(parents=True, exist_ok=True)
                except OSError:
                    raise HTTPException(
                        status_code=422, detail="That folder could not be created. Choose another folder."
                    ) from None
                clean["download_dir"] = str(folder)
            self._settings.update(clean)
            self._persist_locked()
            return dict(self._settings)

    # -- job creation ------------------------------------------------------
    def create_job(self, request: dict[str, Any]) -> dict[str, Any]:
        if not request.get("rights_confirmed"):
            raise HTTPException(
                status_code=422,
                detail="Confirm you have the right to download this video for personal use first.",
            )
        url = validate_youtube_url(str(request.get("url") or ""))
        settings = self.get_settings()
        max_height = int(request.get("max_height") or settings["default_max_height"])
        if max_height not in ALLOWED_HEIGHTS:
            raise HTTPException(
                status_code=422,
                detail=f"Choose a height from: {', '.join(str(h) for h in ALLOWED_HEIGHTS)}.",
            )
        quality_mode = request.get("quality_mode") or settings["quality_mode"]
        if quality_mode not in QUALITY_MODES:
            raise HTTPException(status_code=422, detail="Choose tv-mp4, maximum or audio-only.")
        format_id = (str(request["format_id"]).strip() if request.get("format_id") else None) or None
        include_subtitles = request.get("include_subtitles")
        include_thumbnail = request.get("include_thumbnail")

        info = extract_metadata(url)
        video_id = str(info["id"])

        with self._lock:
            self._ensure_loaded()
            existing = next(
                (
                    j
                    for j in self._jobs.values()
                    if j.get("state") == "complete"
                    and j.get("video_id") == video_id
                    and (j.get("format_id") or None) == format_id
                    and j.get("quality_mode") == quality_mode
                    and int(j.get("max_height") or 0) == max_height
                ),
                None,
            )
            if existing is not None and not request.get("force"):
                raise DuplicateJobError(existing["id"])
            now = _now()
            job: dict[str, Any] = {
                "id": uuid.uuid4().hex,
                "url": url,
                "video_id": video_id,
                "title": info.get("title") or "Untitled video",
                "thumbnail": info.get("thumbnail"),
                "duration": info.get("duration"),
                "format_id": format_id,
                "max_height": max_height,
                "quality_mode": quality_mode,
                "include_subtitles": settings["include_subtitles"] if include_subtitles is None else bool(include_subtitles),
                "include_thumbnail": settings["include_thumbnail"] if include_thumbnail is None else bool(include_thumbnail),
                "state": "queued",
                "progress_percent": 0.0,
                "downloaded_bytes": 0,
                "total_bytes": None,
                "speed_bps": None,
                "eta_seconds": None,
                "output_path": None,
                "output_filename": None,
                "error": None,
                "duplicate": existing is not None,
                "created_at": now,
                "updated_at": now,
                "completed_at": None,
            }
            self._jobs[job["id"]] = job
            self._events[job["id"]] = {"pause": threading.Event(), "cancel": threading.Event()}
            self._generation[job["id"]] = self._generation.get(job["id"], 0) + 1
            generation = self._generation[job["id"]]
            self._persist_locked()
            snapshot = dict(job)
        self._executor.submit(self._run_job, snapshot["id"], generation)
        return snapshot

    # -- queries / transitions ---------------------------------------------
    def list_jobs(self) -> list[dict[str, Any]]:
        with self._lock:
            self._ensure_loaded()
            jobs = sorted(self._jobs.values(), key=lambda j: j.get("created_at") or "", reverse=True)
            return [dict(j) for j in jobs]

    def get_job(self, job_id: str) -> dict[str, Any]:
        with self._lock:
            self._ensure_loaded()
            job = self._jobs.get(job_id)
            if job is None:
                raise HTTPException(status_code=404, detail="That download was not found.")
            return dict(job)

    def _job_locked(self, job_id: str) -> dict[str, Any]:
        self._ensure_loaded()
        job = self._jobs.get(job_id)
        if job is None:
            raise HTTPException(status_code=404, detail="That download was not found.")
        return job

    def pause(self, job_id: str) -> dict[str, Any]:
        with self._lock:
            job = self._job_locked(job_id)
            if job["state"] == "paused":
                return dict(job)
            if job["state"] not in ACTIVE_STATES:
                raise HTTPException(status_code=409, detail=f"A {job['state']} download cannot be paused.")
            self._events[job_id]["pause"].set()
            if job["state"] == "queued":
                self._update_locked(job, state="paused", speed_bps=None, eta_seconds=None)
            return dict(job)

    def cancel(self, job_id: str) -> dict[str, Any]:
        with self._lock:
            job = self._job_locked(job_id)
            if job["state"] == "cancelled":
                return dict(job)
            if job["state"] == "complete":
                raise HTTPException(status_code=409, detail="A completed download cannot be cancelled.")
            self._events[job_id]["cancel"].set()
            self._events[job_id]["pause"].clear()
            if job["state"] in ("queued", "paused", "failed"):
                self._update_locked(job, state="cancelled", speed_bps=None, eta_seconds=None)
            return dict(job)

    def _requeue(self, job_id: str, allowed: tuple[str, ...], verb: str) -> dict[str, Any]:
        with self._lock:
            job = self._job_locked(job_id)
            if job["state"] not in allowed:
                raise HTTPException(status_code=409, detail=f"A {job['state']} download cannot be {verb}.")
            self._events[job_id] = {"pause": threading.Event(), "cancel": threading.Event()}
            self._generation[job_id] = self._generation.get(job_id, 0) + 1
            generation = self._generation[job_id]
            self._update_locked(
                job, state="queued", error=None, completed_at=None,
                speed_bps=None, eta_seconds=None,
            )
            snapshot = dict(job)
        self._executor.submit(self._run_job, job_id, generation)
        return snapshot

    def resume(self, job_id: str) -> dict[str, Any]:
        return self._requeue(job_id, ("paused",), "resumed")

    def retry(self, job_id: str) -> dict[str, Any]:
        return self._requeue(job_id, ("failed", "cancelled", "paused"), "retried")

    def delete(self, job_id: str) -> dict[str, Any]:
        with self._lock:
            job = self._job_locked(job_id)
            self._generation[job_id] = self._generation.get(job_id, 0) + 1
            events = self._events.pop(job_id, None)
            if events is not None:
                events["cancel"].set()
            del self._jobs[job_id]
            self._persist_locked()
            return {"deleted": True, "id": job["id"]}

    # -- worker ------------------------------------------------------------
    def _run_job(self, job_id: str, generation: int) -> None:
        # Wait for a concurrency slot (settings can change while queued).
        while True:
            with self._lock:
                self._ensure_loaded()
                job = self._jobs.get(job_id)
                if job is None or self._generation.get(job_id) != generation:
                    return  # superseded by a resume/retry/delete
                events = self._events.get(job_id)
                if events is None:
                    return
                if events["cancel"].is_set():
                    if job["state"] not in ("cancelled", "complete"):
                        self._update_locked(job, state="cancelled", speed_bps=None, eta_seconds=None)
                    return
                if events["pause"].is_set():
                    if job["state"] == "queued":
                        self._update_locked(job, state="paused", speed_bps=None, eta_seconds=None)
                    return
                if self._active < int(self._settings["concurrent_downloads"]):
                    self._active += 1
                    break
            time.sleep(0.05)
        try:
            self._download(job_id, events)
        finally:
            with self._lock:
                self._active = max(0, self._active - 1)

    def _download(self, job_id: str, events: dict[str, threading.Event]) -> None:
        with self._lock:
            job = self._jobs.get(job_id)
            if job is None:
                return
            settings = dict(self._settings)
            self._update_locked(job, state="downloading", error=None)
            snapshot = dict(job)

        def progress_hook(status: dict[str, Any]) -> None:
            if events["cancel"].is_set():
                raise DownloadCancelled("Cancelled by user")
            if events["pause"].is_set():
                raise _PauseRequested()
            with self._lock:
                current = self._jobs.get(job_id)
                if current is None:
                    raise DownloadCancelled("Deleted")
                if status.get("status") == "downloading":
                    downloaded = int(status.get("downloaded_bytes") or 0)
                    total = status.get("total_bytes") or status.get("total_bytes_estimate")
                    percent = (downloaded / total * 100) if total else current.get("progress_percent") or 0.0
                    now = time.monotonic()
                    persist = now - self._last_progress_persist.get(job_id, 0.0) >= 1.0
                    if persist:
                        self._last_progress_persist[job_id] = now
                    self._update_locked(
                        current,
                        persist=persist,
                        state="downloading",
                        downloaded_bytes=downloaded,
                        total_bytes=int(total) if total else None,
                        progress_percent=round(min(100.0, float(percent)), 2),
                        speed_bps=status.get("speed"),
                        eta_seconds=status.get("eta"),
                    )
                elif status.get("status") == "finished":
                    self._update_locked(
                        current, state="merging", progress_percent=100.0,
                        speed_bps=None, eta_seconds=None,
                    )

        def postprocessor_hook(status: dict[str, Any]) -> None:
            if status.get("status") == "started":
                with self._lock:
                    current = self._jobs.get(job_id)
                    if current is not None and current["state"] not in ("complete",):
                        self._update_locked(current, state="merging")

        options = build_ydl_options(snapshot, settings, progress_hook, postprocessor_hook)
        try:
            Path(settings["download_dir"]).expanduser().mkdir(parents=True, exist_ok=True)
            with yt_dlp.YoutubeDL(options) as ydl:
                info = ydl.extract_info(snapshot["url"], download=True)
                output_path = self._output_path(ydl, info, snapshot, settings)
        except _PauseRequested:
            with self._lock:
                current = self._jobs.get(job_id)
                if current is not None:
                    self._update_locked(current, state="paused", speed_bps=None, eta_seconds=None)
            return
        except DownloadCancelled:
            with self._lock:
                current = self._jobs.get(job_id)
                if current is not None:
                    state = "paused" if events["pause"].is_set() and not events["cancel"].is_set() else "cancelled"
                    self._update_locked(current, state=state, speed_bps=None, eta_seconds=None)
            return
        except Exception as exc:  # DownloadError and friends -> friendly text.
            with self._lock:
                current = self._jobs.get(job_id)
                if current is None:
                    return
                if events["cancel"].is_set():
                    self._update_locked(current, state="cancelled", speed_bps=None, eta_seconds=None)
                elif events["pause"].is_set():
                    self._update_locked(current, state="paused", speed_bps=None, eta_seconds=None)
                else:
                    self._update_locked(
                        current, state="failed", error=friendly_download_error(exc),
                        speed_bps=None, eta_seconds=None,
                    )
            return

        with self._lock:
            current = self._jobs.get(job_id)
            if current is None:
                return
            if events["cancel"].is_set():
                self._update_locked(current, state="cancelled", speed_bps=None, eta_seconds=None)
                return
            total = current.get("total_bytes")
            self._update_locked(
                current,
                state="complete",
                progress_percent=100.0,
                downloaded_bytes=total or current.get("downloaded_bytes") or 0,
                speed_bps=None,
                eta_seconds=None,
                output_path=str(output_path) if output_path else None,
                output_filename=output_path.name if output_path else None,
                error=None,
                completed_at=_now(),
            )

    @staticmethod
    def _output_path(
        ydl: Any, info: dict[str, Any] | None, job: dict[str, Any], settings: dict[str, Any]
    ) -> Path | None:
        if not info:
            return None
        for entry in info.get("requested_downloads") or []:
            if isinstance(entry, dict) and entry.get("filepath"):
                return Path(entry["filepath"])
        for key in ("filepath", "_filename"):
            if info.get(key):
                return Path(info[key])
        try:
            prepared = Path(ydl.prepare_filename(info))
        except Exception:
            return None
        # Merging / audio extraction changes the final extension.
        if job["quality_mode"] == "tv-mp4":
            return prepared.with_suffix(".mp4")
        if job["quality_mode"] == "maximum":
            return prepared.with_suffix(".mkv")
        if job["quality_mode"] == "audio-only":
            return prepared.with_suffix(".m4a")
        return prepared


manager = JobManager()


# -- opening files (mockable in tests) --------------------------------------
def open_path(path: Path) -> None:
    if sys.platform.startswith("win"):
        os.startfile(path)  # type: ignore[attr-defined]  # Windows only.
    elif sys.platform == "darwin":
        subprocess.Popen(["open", str(path)])
    else:
        subprocess.Popen(["xdg-open", str(path)])


def open_job_path(job_id: str, folder: bool) -> dict[str, Any]:
    job = manager.get_job(job_id)
    if job["state"] != "complete" or not job.get("output_path"):
        raise HTTPException(status_code=409, detail="This download is not complete yet.")
    download_dir = Path(manager.get_settings()["download_dir"]).expanduser().resolve()
    target = Path(job["output_path"]).expanduser().resolve()
    if not target.is_relative_to(download_dir):
        raise HTTPException(status_code=403, detail="That file is outside the ScreenVault download folder.")
    if not target.exists():
        raise HTTPException(status_code=404, detail="The downloaded file could not be found. It may have been moved.")
    open_path(target.parent if folder else target)
    return {"opened": True}


# -- folder picker (mockable in tests) --------------------------------------
def pick_folder_dialog(initial: str) -> str | None:
    import tkinter
    from tkinter import filedialog

    root = tkinter.Tk()
    root.withdraw()
    root.attributes("-topmost", True)
    try:
        chosen = filedialog.askdirectory(initialdir=initial, title="Choose the ScreenVault download folder")
    finally:
        root.destroy()
    return chosen or None


# -- update check ------------------------------------------------------------
def fetch_latest_release() -> str:
    request = urllib.request.Request(
        f"https://api.github.com/repos/{GITHUB_REPO}/releases/latest",
        headers={"Accept": "application/vnd.github+json", "User-Agent": "ScreenVault-Helper"},
    )
    with urllib.request.urlopen(request, timeout=5) as response:
        payload = json.loads(response.read().decode("utf-8"))
    tag = str(payload.get("tag_name") or "").strip().lstrip("vV")
    if not tag:
        raise ValueError("No release tag")
    return tag


def _version_tuple(version: str) -> tuple[int, ...]:
    parts = []
    for chunk in version.split("."):
        digits = "".join(c for c in chunk if c.isdigit())
        parts.append(int(digits) if digits else 0)
    return tuple(parts)


def check_updates() -> dict[str, Any]:
    base: dict[str, Any] = {
        "current_version": __version__,
        "latest_version": None,
        "update_available": False,
        "status": "unavailable",
        "message": (
            "Update check is unavailable right now. The ScreenVault repository is "
            "private, so GitHub will not share release information without sign-in. "
            "Your helper keeps working as normal."
        ),
    }
    try:
        latest = fetch_latest_release()
    except Exception:
        return base
    available = _version_tuple(latest) > _version_tuple(__version__)
    return {
        "current_version": __version__,
        "latest_version": latest,
        "update_available": available,
        "status": "ok",
        "message": (
            f"ScreenVault Helper {latest} is available. Ask Muse to update it when you are ready."
            if available
            else "You are using the latest ScreenVault Helper."
        ),
    }
