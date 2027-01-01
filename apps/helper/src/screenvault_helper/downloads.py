"""Abbas Buddy download engine: jobs, settings, persistence and updates.

Private, personal use only. The laptop is the engine; a paired phone is
a controller on the same Wi-Fi. Jobs/settings persist to
``~/.abbas-buddy/downloads-state.json`` (migrated from ``~/.screenvault``;
override with ``ABBAS_BUDDY_DOWNLOADS_STATE_FILE``) and files are written
only inside the configured download folder.
"""

from __future__ import annotations

import json
import os
import shutil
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
from urllib.parse import parse_qs, urlparse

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
        return "This video is private, so Abbas Buddy cannot analyse it."
    if "sign in" in message or "age" in message or "restricted" in message:
        return "Preview could not load, but you can still download."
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
        return "Abbas Buddy cannot write to the download folder. Choose another folder in Settings."
    if "requested format is not available" in message or "format is not available" in message:
        return "That quality is not available for this video. Try again and Abbas Buddy will use the best available quality."
    if "private" in message:
        return "This video is private, so it cannot be downloaded."
    if "sign in" in message or "age" in message or "restricted" in message:
        return "YouTube would not allow this video after trying every way. It may need an account with access to it."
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
        "download_dir": str(Path.home() / "Downloads" / "Abbas Buddy"),
        "default_max_height": 1080,
        "quality_mode": "tv-mp4",
        "include_subtitles": True,
        "include_thumbnail": True,
        "concurrent_downloads": 2,
    }



# -- download engine reliability (v1.3.1) ----------------------------------
# YouTube now requires a JavaScript runtime (Deno preferred, Node named
# explicitly) plus the yt-dlp-ejs challenge solver, and many formats need a
# PO token. All of that is set up invisibly by the installer; the user only
# pastes a link and presses Download.

def find_js_runtimes() -> dict[str, dict[str, str]]:
    """Locate Deno/Node so yt-dlp can solve YouTube's JS challenges."""
    runtimes: dict[str, dict[str, str]] = {}
    candidates = {
        "deno": [shutil.which("deno"), str(Path.home() / ".deno" / "bin" / "deno.exe"),
                 str(Path.home() / ".deno" / "bin" / "deno")],
        "node": [shutil.which("node"),
                 str(Path(os.environ.get("ProgramFiles", "C:/Program Files")) / "nodejs" / "node.exe")],
    }
    for name, paths in candidates.items():
        for path in paths:
            if path and Path(path).exists():
                runtimes[name] = {"path": str(path)}
                break
    return runtimes


def bgutil_server_home() -> Path | None:
    """PO-token provider script folder prepared by the installer, if present."""
    home = Path.home() / ".abbas-buddy" / "bgutil-ytdlp-pot-provider" / "server"
    if (home / "build" / "generate_once.js").exists() or (home / "src" / "generate_once.ts").exists():
        return home
    return None


def common_engine_options() -> dict[str, Any]:
    """Options shared by analysis and download so formats always match."""
    options: dict[str, Any] = {
        "js_runtimes": find_js_runtimes(),
        "remote_components": ["ejs:npm"],
        "socket_timeout": 30,
        "retries": 5,
        "fragment_retries": 5,
        "extractor_retries": 3,
    }
    extractor_args: dict[str, dict[str, list[str]]] = {}
    pot_home = bgutil_server_home()
    if pot_home is not None:
        extractor_args["youtubepot-bgutilscript"] = {"server_home": [str(pot_home)]}
    if extractor_args:
        options["extractor_args"] = extractor_args
    return options


# One job, several invisible strategies. The user sees "Trying another
# way..." and never touches a setting.
DOWNLOAD_STRATEGIES: list[dict[str, Any]] = [
    {"name": "default", "player_client": None, "impersonate": False, "format_level": 0},
    {"name": "impersonate", "player_client": None, "impersonate": True, "format_level": 0},
    {"name": "tv-clients", "player_client": ["tv", "android_vr"], "impersonate": False, "format_level": 1},
    {"name": "mobile-clients", "player_client": ["mweb", "web_safari"], "impersonate": True, "format_level": 1},
    {"name": "embedded-clients", "player_client": ["web_embedded", "android", "ios"], "impersonate": True, "format_level": 1},
    {"name": "any-format", "player_client": None, "impersonate": True, "format_level": 2},
    {"name": "safe-720p", "player_client": ["tv", "android_vr", "mweb"], "impersonate": False, "format_level": 3},
]


def available_browsers() -> list[str]:
    """Browsers installed on this laptop whose own YouTube session can be
    reused invisibly (yt-dlp cookiesfrombrowser). No password is asked or
    stored by Abbas Buddy; locked/unreadable profiles are skipped silently
    by the strategy ladder."""
    home = Path.home()
    local = Path(os.environ.get("LOCALAPPDATA") or home / "AppData" / "Local")
    roaming = Path(os.environ.get("APPDATA") or home / "AppData" / "Roaming")
    candidates = {
        "chrome": [local / "Google" / "Chrome" / "User Data",
                   home / ".config" / "google-chrome",
                   home / "Library" / "Application Support" / "Google" / "Chrome"],
        "edge": [local / "Microsoft" / "Edge" / "User Data",
                 home / ".config" / "microsoft-edge",
                 home / "Library" / "Application Support" / "Microsoft Edge"],
        "firefox": [roaming / "Mozilla" / "Firefox" / "Profiles",
                    home / ".mozilla" / "firefox",
                    home / "Library" / "Application Support" / "Firefox" / "Profiles"],
        "brave": [local / "BraveSoftware" / "Brave-Browser" / "User Data",
                  home / ".config" / "BraveSoftware" / "Brave-Browser",
                  home / "Library" / "Application Support" / "BraveSoftware" / "Brave-Browser"],
    }
    return [name for name, paths in candidates.items()
            if any(path.exists() for path in paths)]


def all_strategies() -> list[dict[str, Any]]:
    """Anonymous strategies first, then the user's own browser session."""
    strategies = [dict(item) for item in DOWNLOAD_STRATEGIES]
    for browser in available_browsers():
        strategies.append({"name": f"browser-{browser}", "player_client": None,
                           "impersonate": True, "format_level": 1,
                           "cookiesfrombrowser": browser})
        strategies.append({"name": f"browser-{browser}-tv",
                           "player_client": ["tv", "android_vr", "mweb"],
                           "impersonate": False, "format_level": 2,
                           "cookiesfrombrowser": browser})
    return strategies


_HARD_UNAVAILABLE = ("private video", "this video is private", "copyright",
                     "not available in your country", "blocked in your country",
                     "video unavailable", "has been removed", "does not exist",
                     "no longer available")
_NON_RETRYABLE = _HARD_UNAVAILABLE + ("no space", "disk full", "errno 28",
                  "permission", "errno 13", "access is denied", "ffmpeg", "ffprobe")


def is_hard_unavailable(exc: Exception) -> bool:
    message = str(exc).lower()
    if "sign in" in message or "not a bot" in message:
        return False
    return any(word in message for word in _HARD_UNAVAILABLE)


def is_retryable_download_error(exc: Exception) -> bool:
    message = str(exc).lower()
    if any(word in message for word in _NON_RETRYABLE):
        return False
    return any(word in message for word in (
        "403", "429", "forbidden", "not a bot", "format is not available",
        "requested format", "no video formats", "sabr", "po token", "pot",
        "sign in", "age", "restricted", "login", "cookies", "dpapi",
        "timed out", "timeout", "connection", "network",
        "subtitle", "thumbnail", "unable to download", "http error",
    )) or True  # unknown errors also get the full ladder before failing


class _JobLogger:
    """yt-dlp logger writing a detailed per-job log for diagnosis."""

    def __init__(self, path: Path) -> None:
        self.path = path
        try:
            path.parent.mkdir(parents=True, exist_ok=True)
        except OSError:
            pass

    def _write(self, level: str, message: str) -> None:
        try:
            with self.path.open("a", encoding="utf-8") as handle:
                handle.write(f"[{_now()}] {level}: {message}\n")
        except OSError:
            pass

    def debug(self, message: str) -> None:
        self._write("debug", message)

    def info(self, message: str) -> None:
        self._write("info", message)

    def warning(self, message: str) -> None:
        self._write("warning", message)

    def error(self, message: str) -> None:
        self._write("error", message)


def job_log_path(job_id: str) -> Path:
    return Path.home() / ".abbas-buddy" / "logs" / f"job-{job_id}.log"


def update_download_engine() -> dict[str, Any]:
    """Upgrade yt-dlp + solver + PO-token plugin in place. One button."""
    result = subprocess.run(
        [sys.executable, "-m", "pip", "install", "-U",
         "yt-dlp[default,curl-cffi]", "bgutil-ytdlp-pot-provider"],
        capture_output=True, text=True, timeout=600,
    )
    if result.returncode != 0:
        raise HTTPException(status_code=502, detail=(
            "The download engine could not be updated. Check your internet, then try again."))
    version = subprocess.run(
        [sys.executable, "-c", "import yt_dlp; print(yt_dlp.version.__version__)"],
        capture_output=True, text=True, timeout=60,
    ).stdout.strip()
    return {"updated": True, "engine_version": version or None,
            "message": "Download engine updated. Restart Abbas Buddy (Stop, then double-click the icon) to use it."}

def apply_strategy(options: dict[str, Any], strategy: dict[str, Any]) -> dict[str, Any]:
    options = dict(options)
    if strategy.get("impersonate"):
        try:
            from yt_dlp.networking.impersonate import ImpersonateTarget
            options["impersonate"] = ImpersonateTarget.from_str("chrome")
        except Exception:
            pass
    if strategy.get("player_client"):
        args = dict(options.get("extractor_args") or {})
        args["youtube"] = {"player_client": list(strategy["player_client"])}
        options["extractor_args"] = args
    if strategy.get("cookiesfrombrowser"):
        options["cookiesfrombrowser"] = (str(strategy["cookiesfrombrowser"]),)
    return options


def extract_with_strategies(url: str, base_options: dict[str, Any]) -> dict[str, Any]:
    """Try every invisible strategy; only hard-unavailable fails fast."""
    last_exc: Exception | None = None
    for strategy in all_strategies():
        try:
            with yt_dlp.YoutubeDL(apply_strategy(base_options, strategy)) as ydl:
                info = ydl.extract_info(url, download=False)
            if info:
                return info
            last_exc = DownloadError("YouTube returned no information")
        except Exception as exc:  # cookie/DPAPI/locked-profile errors included
            last_exc = exc
            if is_hard_unavailable(exc):
                break
    raise HTTPException(status_code=422,
                        detail=_friendly_extract_error(last_exc or Exception())) from None


def video_id_from_url(url: str) -> str | None:
    parsed = urlparse(url)
    if (parsed.hostname or "").endswith("youtu.be"):
        return parsed.path.strip("/").split("/")[0] or None
    values = parse_qs(parsed.query).get("v")
    if values:
        return values[0]
    parts = [part for part in parsed.path.split("/") if part]
    if len(parts) >= 2 and parts[0] in {"shorts", "live", "embed"}:
        return parts[1]
    return None


def build_ydl_options(
    job: dict[str, Any],
    settings: dict[str, Any],
    progress_hook: Callable[[dict[str, Any]], None],
    postprocessor_hook: Callable[[dict[str, Any]], None] | None = None,
    strategy: dict[str, Any] | None = None,
    logger: Any | None = None,
    strip_extras: bool = False,
) -> dict[str, Any]:
    """Build yt-dlp options for a job. Pure, so format strings are unit-tested."""
    height = int(job["max_height"])
    mode = job["quality_mode"]
    strategy = strategy or DOWNLOAD_STRATEGIES[0]
    level = int(strategy.get("format_level") or 0)
    format_id = (job.get("format_id") or "").strip() or None
    if level >= 1:
        format_id = None  # exact format refused; fall back to quality chain
    if level >= 3:
        height = min(height, 720)
    download_dir = Path(settings["download_dir"]).expanduser()

    # v1.7.0: EVERY video mode is TV-safe. "Maximum" used to produce
    # MKV + Opus/AV1/VP9, which plays on a laptop/phone but is silent
    # (or unplayable) on a TV/LCD - that is exactly how the audio bug
    # kept coming back even after TV mode was fixed. There is now no
    # mode, exact-format pick, retry level or saved setting that can
    # select a non-H.264 video or non-AAC audio stream. Maximum simply
    # means the highest TV-safe MP4 at or below the chosen height.
    tv_chain = (
        f"bestvideo[height<={height}][fps<=30][vcodec^=avc1]+bestaudio[acodec=mp4a.40.2]"
        f"/bestvideo[height<={height}][vcodec^=avc1]+bestaudio[acodec=mp4a.40.2]"
        f"/bestvideo[height<={height}][vcodec^=avc1]+bestaudio[acodec^=mp4a]"
        f"/best[height<={height}][vcodec^=avc1][acodec^=mp4a]"
    )
    if mode == "audio-only":
        format_selector = f"{format_id}/bestaudio/best" if format_id else "bestaudio[acodec^=mp4a]/bestaudio/best"
    elif format_id:
        # Exact pick: still pair AAC audio, never the format alone
        # (it may be video-only = silent, or carry Opus). If the picked
        # video is not H.264, post-download normalisation re-encodes it.
        format_selector = (f"{format_id}+bestaudio[acodec=mp4a.40.2]"
                           f"/{format_id}+bestaudio[acodec^=mp4a]"
                           f"/{tv_chain}")
    else:
        format_selector = tv_chain

    # NEVER embed subtitles/thumbnail/metadata into the video file:
    # embedded mov_text + attached-picture streams and a moov atom
    # pushed to the end of the file make some TVs/LCDs refuse the
    # audio (or the file). Subtitles/thumbnail stay as sidecar files.
    # The finished file is normalised to exactly one H.264 video +
    # one AAC-LC audio stream, moov first, before it can complete.
    postprocessors: list[dict[str, Any]] = []
    if mode == "audio-only":
        postprocessors.append(
            {"key": "FFmpegExtractAudio", "preferredcodec": "m4a", "preferredquality": "0"}
        )

    options: dict[str, Any] = {
        **common_engine_options(),
        "format": format_selector,
        "outtmpl": str(download_dir / "%(title).180B [%(id)s].%(ext)s"),
        "continuedl": True,
        "nooverwrites": True,
        "restrictfilenames": True,
        "windowsfilenames": True,
        "quiet": logger is None,
        "no_warnings": logger is None,
        "verbose": logger is not None,
        "noprogress": True,
        "progress_hooks": [progress_hook],
        "postprocessors": postprocessors,
    }
    if postprocessor_hook is not None:
        options["postprocessor_hooks"] = [postprocessor_hook]
    if logger is not None:
        options["logger"] = logger
    options = apply_strategy(options, strategy)
    if mode != "audio-only":
        options["merge_output_format"] = "mp4"
    ffmpeg = _find_tool("ffmpeg")
    if ffmpeg:
        # Explicit path: a helper launched from an old Explorer session
        # may have a stale PATH without the winget FFmpeg folder.
        options["ffmpeg_location"] = str(Path(ffmpeg).parent)
    if job.get("include_subtitles") and mode != "audio-only" and not strip_extras:
        options.update(
            {
                "writesubtitles": True,
                "writeautomaticsub": True,
                "subtitleslangs": ["en", "en-orig"],
                "subtitlesformat": "srt/best",
            }
        )
    if job.get("include_thumbnail") and not strip_extras:
        options["writethumbnail"] = True
    return options


# -- TV compatibility verification & repair --------------------------------
# Selection alone is a promise; this is the proof. Every TV-mode file is
# probed after download. H.264 + AAC-LC stereo <=48kHz passes untouched
# (zero quality loss). Anything else (Opus/VP9/AV1/HE-AAC/surround) is
# repaired in place: video copied if already H.264, audio converted to
# AAC-LC. A file with no audio stream is an error, never "complete".

def _find_tool(name: str) -> str | None:
    found = shutil.which(name)
    if found:
        return found
    local = Path(os.environ.get("LOCALAPPDATA") or Path.home() / "AppData" / "Local")
    candidates = [
        Path(os.environ.get("ProgramFiles", "C:/Program Files")) / "ffmpeg" / "bin" / f"{name}.exe",
        Path.home() / "scoop" / "shims" / f"{name}.exe",
        local / "Microsoft" / "WinGet" / "Links" / f"{name}.exe",
        Path("C:/ProgramData/chocolatey/bin") / f"{name}.exe",
    ]
    # winget installs Gyan.FFmpeg under WinGet\Packages\Gyan.FFmpeg_*\
    # ffmpeg-<version>-full_build\bin and only updates PATH for new
    # sessions; a helper started from the desktop shortcut can miss it.
    winget_packages = local / "Microsoft" / "WinGet" / "Packages"
    if winget_packages.is_dir():
        candidates.extend(sorted(winget_packages.glob(f"Gyan.FFmpeg*/**/bin/{name}.exe")))
        candidates.extend(sorted(winget_packages.glob(f"*ffmpeg*/**/bin/{name}.exe")))
    for candidate in candidates:
        if candidate.exists():
            return str(candidate)
    return None


def probe_streams(path: Path) -> list[dict[str, Any]]:
    ffprobe = _find_tool("ffprobe")
    if not ffprobe:
        raise DownloadError("ffprobe not found - cannot verify TV audio")
    result = subprocess.run(
        [ffprobe, "-v", "error", "-show_streams", "-of", "json", str(path)],
        capture_output=True, text=True, timeout=120)
    if result.returncode != 0:
        raise DownloadError(f"ffprobe could not read the downloaded file: {result.stderr.strip()[:200]}")
    return json.loads(result.stdout or "{}").get("streams") or []


def _fps(stream: dict[str, Any]) -> float:
    for key in ("avg_frame_rate", "r_frame_rate"):
        raw = str(stream.get(key) or "")
        if "/" in raw:
            num, _, den = raw.partition("/")
            try:
                if float(den):
                    return float(num) / float(den)
            except ValueError:
                pass
    return 0.0


def tv_compatible(streams: list[dict[str, Any]]) -> bool:
    """Strict TV/LCD criteria - every one must hold.

    Exactly one video + one audio stream (no embedded subtitles or
    attached-picture thumbnail), H.264 Baseline/Main/High level <=4.1,
    yuv420p 8-bit, <=1920x1080, <=30fps, AAC-LC 48kHz stereo.
    Anything looser is how silent-on-TV files kept shipping.
    """
    videos = [x for x in streams if x.get("codec_type") == "video"
              and not (x.get("disposition") or {}).get("attached_pic")]
    audios = [x for x in streams if x.get("codec_type") == "audio"]
    others = [x for x in streams if x.get("codec_type") not in ("video", "audio")
              or (x.get("disposition") or {}).get("attached_pic")]
    if len(videos) != 1 or len(audios) != 1 or others:
        return False
    video, audio = videos[0], audios[0]
    return (
        video.get("codec_name") == "h264"
        and str(video.get("profile") or "").lower() in {"baseline", "constrained baseline", "main", "high"}
        and int(video.get("level") or 41) <= 41
        and str(video.get("pix_fmt") or "yuv420p") == "yuv420p"
        and int(video.get("width") or 0) <= 1920
        and int(video.get("height") or 0) <= 1080
        and _fps(video) <= 30.01
        and audio.get("codec_name") == "aac"
        and str(audio.get("profile") or "LC").upper() in {"LC", "AAC LC"}
        and int(audio.get("channels") or 0) == 2
        and int(audio.get("sample_rate") or 0) == 48000
    )


def _moov_first(path: Path) -> bool:
    """True when the moov atom sits before mdat (faststart)."""
    try:
        with path.open("rb") as handle:
            head = handle.read(8 * 1024 * 1024)
    except OSError:
        return False
    moov, mdat = head.find(b"moov"), head.find(b"mdat")
    return moov != -1 and (mdat == -1 or moov < mdat)


def _video_copy_safe(video: dict[str, Any] | None) -> bool:
    if not video or video.get("codec_name") != "h264":
        return False
    return (
        str(video.get("profile") or "").lower() in {"baseline", "constrained baseline", "main", "high"}
        and int(video.get("level") or 41) <= 41
        and str(video.get("pix_fmt") or "yuv420p") == "yuv420p"
        and int(video.get("width") or 0) <= 1920
        and int(video.get("height") or 0) <= 1080
        and _fps(video) <= 30.01
    )


def ensure_tv_compatible(path: Path, audio_only: bool = False) -> Path:
    """Normalise EVERY finished download to strict TV-safe form, then prove it.

    Always runs (never "looks fine, skip"): audio is re-encoded to
    AAC-LC 48kHz stereo, extra streams are stripped, moov is moved
    first, and video is copied only when already strict-safe H.264,
    otherwise re-encoded High@L4.1 yuv420p <=30fps <=1080p. The file
    is probed again afterwards; anything not strict-safe is an error
    and the job retries another way - it is never marked complete.
    """
    if path is None or not Path(path).is_file():
        raise DownloadError("Download finished but no file was produced")
    path = Path(path)
    streams = probe_streams(path)
    audio = next((x for x in streams if x.get("codec_type") == "audio"), None)
    if audio is None:
        raise DownloadError("Downloaded file has no audio stream - trying another way")
    ffmpeg = _find_tool("ffmpeg")
    if not ffmpeg:
        raise DownloadError("ffmpeg not found - cannot make TV-safe audio")
    final = path.with_suffix(".m4a" if audio_only else ".mp4")
    repaired = path.with_name(path.stem + ".tvfix" + final.suffix)
    if audio_only:
        args = [ffmpeg, "-y", "-v", "error", "-i", str(path),
                "-map", "0:a:0", "-vn",
                "-c:a", "aac", "-profile:a", "aac_low", "-b:a", "192k",
                "-ar", "48000", "-ac", "2", "-movflags", "+faststart", str(repaired)]
    else:
        video = next((x for x in streams if x.get("codec_type") == "video"
                      and not (x.get("disposition") or {}).get("attached_pic")), None)
        if video is None:
            raise DownloadError("Downloaded file has no video stream - trying another way")
        if _video_copy_safe(video):
            video_args = ["-c:v", "copy"]
        else:
            video_args = ["-vf", "scale='min(1920,iw)':'min(1080,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2,fps=30",
                          "-c:v", "libx264", "-preset", "medium", "-crf", "18",
                          "-maxrate", "12M", "-bufsize", "24M",
                          "-pix_fmt", "yuv420p", "-profile:v", "high", "-level:v", "4.1"]
        args = [ffmpeg, "-y", "-v", "error", "-i", str(path),
                "-map", "0:v:0", "-map", "0:a:0", *video_args,
                "-c:a", "aac", "-profile:a", "aac_low", "-b:a", "192k",
                "-ar", "48000", "-ac", "2", "-movflags", "+faststart",
                "-brand", "isom", str(repaired)]
    result = subprocess.run(args, capture_output=True, text=True, timeout=3600)
    if result.returncode != 0 or not repaired.is_file():
        repaired.unlink(missing_ok=True)
        raise DownloadError(f"ffmpeg TV-safe conversion failed: {result.stderr.strip()[:200]}")
    check = probe_streams(repaired)
    if audio_only:
        audios = [x for x in check if x.get("codec_type") == "audio"]
        ok = (len(check) == 1 and len(audios) == 1
              and audios[0].get("codec_name") == "aac"
              and str(audios[0].get("profile") or "LC").upper() in {"LC", "AAC LC"}
              and int(audios[0].get("channels") or 0) == 2
              and int(audios[0].get("sample_rate") or 0) == 48000)
    else:
        ok = tv_compatible(check) and _moov_first(repaired)
    if not ok:
        repaired.unlink(missing_ok=True)
        raise DownloadError("TV-safe conversion did not produce strict H.264 + AAC-LC - trying another way")
    repaired.replace(final)
    if final != path:
        path.unlink(missing_ok=True)
    return final


def extract_metadata(url: str) -> dict[str, Any]:
    """Synchronous pre-extract so a job knows its video id/title up front."""
    options = {
        **common_engine_options(),
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "extract_flat": False,
        "ignoreerrors": False,
        "socket_timeout": 20,
        "noplaylist": True,
    }
    info = extract_with_strategies(url, options)
    if not info or not info.get("id"):
        raise HTTPException(status_code=422, detail="YouTube returned no information for this link.")
    if info.get("_type") == "playlist" or isinstance(info.get("entries"), list):
        raise HTTPException(
            status_code=422,
            detail="That is a playlist link. Use the playlist/batch option so each video becomes its own download.",
        )
    return info


def _downloads_state_file() -> Path:
    override = os.getenv("ABBAS_BUDDY_DOWNLOADS_STATE_FILE") or os.getenv(
        "SCREENVAULT_DOWNLOADS_STATE_FILE"
    )
    if override:
        return Path(override).expanduser()
    new_path = Path.home() / ".abbas-buddy" / "downloads-state.json"
    legacy_path = Path.home() / ".screenvault" / "downloads-state.json"
    if not new_path.exists() and legacy_path.exists():
        try:
            new_path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(legacy_path, new_path)
            new_path.chmod(0o600)
        except OSError:
            pass
    return new_path


class JobManager:
    """Thread-safe job store + download workers with pause/cancel/resume."""

    def __init__(self) -> None:
        self._lock = threading.RLock()
        self._executor = ThreadPoolExecutor(max_workers=3, thread_name_prefix="abbas-buddy-dl")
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

        try:
            info = extract_metadata(url)
        except HTTPException as exc:
            detail = str(exc.detail).lower()
            if any(word in detail for word in ("playlist", "private", "unavailable", "removed", "blocked")):
                raise
            # Preview/metadata must never block a download: queue it anyway
            # and let the download ladder fetch title/details itself.
            info = {"id": video_id_from_url(url) or uuid.uuid4().hex,
                    "title": "Your video", "thumbnail": None, "duration": None}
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
                "status_message": None,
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

        logger = _JobLogger(job_log_path(job_id))
        output_path = None
        last_exc: Exception | None = None
        strip_extras = False
        try:
            Path(settings["download_dir"]).expanduser().mkdir(parents=True, exist_ok=True)
            strategies = all_strategies()
            for attempt, strategy in enumerate(strategies):
                if events["cancel"].is_set():
                    raise DownloadCancelled("Cancelled by user")
                if events["pause"].is_set():
                    raise _PauseRequested()
                if attempt > 0:
                    with self._lock:
                        current = self._jobs.get(job_id)
                        if current is not None:
                            self._update_locked(
                                current, state="downloading",
                                status_message="YouTube refused that way - trying another way...",
                                speed_bps=None, eta_seconds=None)
                    logger.info(f"Strategy {attempt + 1}/{len(strategies)}: {strategy['name']}")
                options = build_ydl_options(
                    snapshot, settings, progress_hook, postprocessor_hook,
                    strategy=strategy, logger=logger, strip_extras=strip_extras)
                try:
                    with yt_dlp.YoutubeDL(options) as ydl:
                        info = ydl.extract_info(snapshot["url"], download=True)
                        output_path = self._output_path(ydl, info, snapshot, settings)
                    # Proof, not promise, in EVERY mode: normalise to
                    # strict TV-safe H.264 + AAC-LC (or AAC-LC m4a)
                    # and probe it before this job may complete.
                    output_path = ensure_tv_compatible(
                        output_path, audio_only=snapshot["quality_mode"] == "audio-only")
                    last_exc = None
                    break
                except (_PauseRequested, DownloadCancelled):
                    raise
                except Exception as exc:
                    last_exc = exc
                    logger.error(f"Strategy {strategy['name']} failed: {exc}")
                    if any(w in str(exc).lower() for w in ("subtitle", "thumbnail")):
                        strip_extras = True  # extras must never fail the video
                    if not is_retryable_download_error(exc):
                        break
            if last_exc is not None:
                raise last_exc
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
                        current, state="failed", error=friendly_download_error(exc), status_message=None,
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
                title=(info.get("title") if isinstance(info, dict) and info.get("title") else current.get("title")),
                video_id=(str(info.get("id")) if isinstance(info, dict) and info.get("id") else current.get("video_id")),
                thumbnail=(info.get("thumbnail") if isinstance(info, dict) else current.get("thumbnail")),
                duration=(info.get("duration") if isinstance(info, dict) else current.get("duration")),
                output_path=str(output_path) if output_path else None,
                output_filename=output_path.name if output_path else None,
                error=None,
                status_message=None,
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
        if job["quality_mode"] in ("tv-mp4", "maximum"):
            return prepared.with_suffix(".mp4")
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
        raise HTTPException(status_code=403, detail="That file is outside the Abbas Buddy download folder.")
    if not target.exists():
        raise HTTPException(status_code=404, detail="The downloaded file could not be found. It may have been moved.")
    open_path(target.parent if folder else target)
    return {"opened": True}


def completed_job_file(job_id: str) -> Path:
    """Path of a completed download, guarded to the download folder.

    Used by Save to phone. Raises friendly HTTP errors otherwise.
    """
    job = manager.get_job(job_id)
    if job["state"] != "complete" or not job.get("output_path"):
        raise HTTPException(status_code=409, detail="This download is not complete yet.")
    download_dir = Path(manager.get_settings()["download_dir"]).expanduser().resolve()
    target = Path(job["output_path"]).expanduser().resolve()
    if not target.is_relative_to(download_dir):
        raise HTTPException(status_code=403, detail="That file is outside the Abbas Buddy download folder.")
    if not target.is_file():
        raise HTTPException(status_code=404, detail="The downloaded file could not be found. It may have been moved.")
    return target


# -- folder picker (mockable in tests) --------------------------------------
def pick_folder_dialog(initial: str) -> str | None:
    import tkinter
    from tkinter import filedialog

    root = tkinter.Tk()
    root.withdraw()
    root.attributes("-topmost", True)
    try:
        chosen = filedialog.askdirectory(initialdir=initial, title="Choose the Abbas Buddy download folder")
    finally:
        root.destroy()
    return chosen or None


# -- update check ------------------------------------------------------------
def fetch_latest_release() -> str:
    request = urllib.request.Request(
        f"https://api.github.com/repos/{GITHUB_REPO}/releases/latest",
        headers={"Accept": "application/vnd.github+json", "User-Agent": "AbbasBuddy-Helper"},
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
            "Update check is unavailable right now. The Abbas Buddy repository is "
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
            f"Abbas Buddy {latest} is available. Ask Muse to update it when you are ready."
            if available
            else "You are using the latest Abbas Buddy."
        ),
    }
