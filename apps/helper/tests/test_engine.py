"""v1.3.1 download-engine reliability: strategies, fallbacks, retry rules."""

from pathlib import Path

import pytest
from yt_dlp.utils import DownloadError

from screenvault_helper import downloads


def _job(**overrides):
    job = {
        "max_height": 1080,
        "quality_mode": "tv-mp4",
        "format_id": "137",
        "include_subtitles": True,
        "include_thumbnail": True,
    }
    job.update(overrides)
    return job


def _settings(tmp_path):
    return {**downloads.default_settings(), "download_dir": str(tmp_path)}


def test_common_engine_options_include_js_runtime_and_ejs(monkeypatch):
    monkeypatch.setattr(downloads.shutil, "which", lambda name: f"/usr/bin/{name}")
    monkeypatch.setattr(downloads.Path, "exists", lambda self: True)
    options = downloads.common_engine_options()
    assert options["js_runtimes"]["node"]["path"] == "/usr/bin/node"
    assert options["js_runtimes"]["deno"]["path"] == "/usr/bin/deno"
    assert "ejs:npm" in options["remote_components"]


def test_strategy_format_fallback_chain(tmp_path):
    settings = _settings(tmp_path)
    level0 = downloads.build_ydl_options(
        _job(), settings, lambda s: None, strategy=downloads.DOWNLOAD_STRATEGIES[0])
    assert level0["format"].startswith("137+bestaudio[acodec=mp4a.40.2]")

    level1 = downloads.build_ydl_options(
        _job(), settings, lambda s: None, strategy=downloads.DOWNLOAD_STRATEGIES[2])
    assert "137" not in level1["format"]
    assert "height<=1080" in level1["format"] and "[ext=mp4]" not in level1["format"]
    assert level1["extractor_args"]["youtube"]["player_client"] == ["tv", "android_vr"]

    level3 = downloads.build_ydl_options(
        _job(), settings, lambda s: None, strategy=downloads.DOWNLOAD_STRATEGIES[6])
    assert "height<=720" in level3["format"]


def test_impersonate_strategy_sets_chrome(tmp_path):
    options = downloads.build_ydl_options(
        _job(), _settings(tmp_path), lambda s: None,
        strategy=downloads.DOWNLOAD_STRATEGIES[1])
    # curl-cffi installed via yt-dlp[curl-cffi]; target must be present.
    assert "impersonate" in options


def test_strip_extras_removes_subtitle_and_thumbnail(tmp_path):
    options = downloads.build_ydl_options(
        _job(), _settings(tmp_path), lambda s: None, strip_extras=True)
    keys = [pp["key"] for pp in options["postprocessors"]]
    assert "FFmpegEmbedSubtitle" not in keys
    assert "EmbedThumbnail" not in keys
    assert "writesubtitles" not in options
    assert "writethumbnail" not in options


@pytest.mark.parametrize("message,expected", [
    ("HTTP Error 403: Forbidden", True),
    ("Sign in to confirm you're not a bot", True),
    ("Requested format is not available", True),
    ("This video is private", False),
    ("Sign in to confirm your age", True),
    ("not available in your country", False),
    ("ffmpeg not found", False),
    ("No space left on device", False),
])
def test_retryable_classification(message, expected):
    assert downloads.is_retryable_download_error(DownloadError(message)) is expected


class FlakyYoutubeDL:
    """Fails with 403 for the first N download attempts, then succeeds."""

    failures_left = 2
    attempts = 0

    def __init__(self, options):
        self.options = options

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def extract_info(self, url, download=False):
        info = {"id": "abc123", "title": "Video abc123", "duration": 60,
                "thumbnail": None, "webpage_url": url}
        if not download:
            return info
        FlakyYoutubeDL.attempts += 1
        if FlakyYoutubeDL.failures_left > 0:
            FlakyYoutubeDL.failures_left -= 1
            raise DownloadError("HTTP Error 403: Forbidden")
        folder = Path(self.options["outtmpl"]).parent
        folder.mkdir(parents=True, exist_ok=True)
        output = folder / "Video abc123 [abc123].mp4"
        output.write_bytes(b"fake")
        info["requested_downloads"] = [{"filepath": str(output)}]
        return info

    def prepare_filename(self, info):
        return str(Path(self.options["outtmpl"]).parent / "x.webm")


def test_job_retries_strategies_until_success(monkeypatch, tmp_path):
    monkeypatch.setenv("ABBAS_BUDDY_DOWNLOADS_STATE_FILE", str(tmp_path / "state.json"))
    monkeypatch.setattr(downloads.yt_dlp, "YoutubeDL", FlakyYoutubeDL)
    monkeypatch.setattr(downloads, "job_log_path", lambda job_id: tmp_path / "job.log")
    monkeypatch.setattr(downloads, "ensure_tv_compatible", lambda path, audio_only=False: path)
    FlakyYoutubeDL.failures_left = 2
    FlakyYoutubeDL.attempts = 0
    manager = downloads.JobManager()
    manager.update_settings({"download_dir": str(tmp_path / "dl")})
    job = manager.create_job({
        "url": "https://www.youtube.com/watch?v=abc123",
        "rights_confirmed": True, "max_height": 1080, "quality_mode": "tv-mp4",
    })
    import time
    deadline = time.time() + 10
    while time.time() < deadline:
        current = manager.get_job(job["id"])
        if current["state"] in ("complete", "failed"):
            break
        time.sleep(0.05)
    assert current["state"] == "complete", current
    assert FlakyYoutubeDL.attempts == 3
    assert (tmp_path / "job.log").exists()


class LadderYoutubeDL:
    calls = []
    def __init__(self, options): self.options = options
    def __enter__(self): return self
    def __exit__(self, *args): return False
    def extract_info(self, url, download=False):
        LadderYoutubeDL.calls.append(self.options)
        if len(LadderYoutubeDL.calls) < 3:
            raise DownloadError("Sign in to confirm you're not a bot")
        return {"id": "abc123", "title": "OK", "formats": []}

def test_analysis_ladder_retries_signin(monkeypatch):
    monkeypatch.setattr(downloads, "available_browsers", lambda: [])
    monkeypatch.setattr(downloads.yt_dlp, "YoutubeDL", LadderYoutubeDL)
    LadderYoutubeDL.calls = []
    info = downloads.extract_with_strategies("https://youtu.be/abc123", {})
    assert info["title"] == "OK" and len(LadderYoutubeDL.calls) == 3

class CookieYoutubeDL:
    seen = []
    def __init__(self, options): self.options = options
    def __enter__(self): return self
    def __exit__(self, *args): return False
    def extract_info(self, url, download=False):
        CookieYoutubeDL.seen.append(self.options.get("cookiesfrombrowser"))
        if not self.options.get("cookiesfrombrowser"):
            raise DownloadError("Sign in to confirm your age")
        if self.options["cookiesfrombrowser"] == ("chrome",):
            raise Exception("Failed to decrypt cookie with DPAPI")
        return {"id": "abc123", "title": "From browser session", "formats": []}

def test_cookie_fallback_skips_locked_browser(monkeypatch):
    monkeypatch.setattr(downloads, "available_browsers", lambda: ["chrome", "edge"])
    monkeypatch.setattr(downloads.yt_dlp, "YoutubeDL", CookieYoutubeDL)
    CookieYoutubeDL.seen = []
    info = downloads.extract_with_strategies("https://youtu.be/abc123", {})
    assert info["title"] == "From browser session"
    assert ("chrome",) in CookieYoutubeDL.seen and ("edge",) in CookieYoutubeDL.seen

def test_direct_job_queues_when_metadata_fails(monkeypatch, tmp_path):
    monkeypatch.setenv("ABBAS_BUDDY_DOWNLOADS_STATE_FILE", str(tmp_path / "state.json"))
    def fail(url): raise downloads.HTTPException(status_code=422, detail="Preview could not load, but you can still download.")
    monkeypatch.setattr(downloads, "extract_metadata", fail)
    manager = downloads.JobManager()
    monkeypatch.setattr(manager._executor, "submit", lambda *a, **k: None)
    job = manager.create_job({"url": "https://www.youtube.com/watch?v=abc123",
        "rights_confirmed": True, "max_height": 1080, "quality_mode": "tv-mp4", "format_id": None})
    assert job["state"] == "queued" and job["video_id"] == "abc123" and job["format_id"] is None
