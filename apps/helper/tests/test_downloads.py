import json
import time
from pathlib import Path
from urllib.parse import parse_qs, urlparse

import pytest
from fastapi.testclient import TestClient
from yt_dlp.utils import DownloadError

from screenvault_helper import downloads, main
from screenvault_helper.main import app

client = TestClient(app)


def video_id_from(url: str) -> str:
    parsed = urlparse(url)
    query = parse_qs(parsed.query)
    if query.get("v"):
        return query["v"][0]
    return parsed.path.strip("/").split("/")[-1] or "unknown"


class FakeYoutubeDL:
    """Mocked yt-dlp: metadata instantly, downloads driven by class vars."""

    behavior = "complete"  # complete | block | fail
    fail_message = "ffmpeg not found"
    last_options = None

    def __init__(self, options):
        self.options = options
        FakeYoutubeDL.last_options = options

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def extract_info(self, url, download=False):
        video_id = video_id_from(url)
        if "unavailable" in url:
            raise DownloadError("Video unavailable")
        info = {
            "id": video_id,
            "title": f"Video {video_id}",
            "duration": 120,
            "thumbnail": f"https://i.ytimg.com/vi/{video_id}/hqdefault.jpg",
            "webpage_url": url,
        }
        if not download:
            return info
        hooks = self.options.get("progress_hooks") or []
        for hook in hooks:
            hook({"status": "downloading", "downloaded_bytes": 50, "total_bytes": 100,
                  "speed": 1024, "eta": 5})
        if FakeYoutubeDL.behavior == "block":
            while True:  # until pause/cancel raises inside the hook
                for hook in hooks:
                    hook({"status": "downloading", "downloaded_bytes": 60,
                          "total_bytes": 100, "speed": 1024, "eta": 4})
                time.sleep(0.01)
        if FakeYoutubeDL.behavior == "fail":
            raise DownloadError(FakeYoutubeDL.fail_message)
        for hook in hooks:
            hook({"status": "finished", "downloaded_bytes": 100, "total_bytes": 100})
        folder = Path(self.options["outtmpl"]).parent
        folder.mkdir(parents=True, exist_ok=True)
        output = folder / f"Video {video_id} [{video_id}].mp4"
        output.write_bytes(b"fake video")
        info["requested_downloads"] = [{"filepath": str(output)}]
        return info

    def prepare_filename(self, info):
        return str(Path(self.options["outtmpl"]).parent / f"{info['title']} [{info['id']}].webm")


@pytest.fixture(autouse=True)
def isolated(monkeypatch, tmp_path):
    monkeypatch.setenv("SCREENVAULT_STATE_FILE", str(tmp_path / "helper-state.json"))
    monkeypatch.setenv("SCREENVAULT_DOWNLOADS_STATE_FILE", str(tmp_path / "downloads-state.json"))
    monkeypatch.setenv("SCREENVAULT_PAIRING_CODE", "123456")
    main.pairing.reset_code()
    FakeYoutubeDL.behavior = "complete"
    FakeYoutubeDL.fail_message = "ffmpeg not found"
    monkeypatch.setattr(main.yt_dlp, "YoutubeDL", FakeYoutubeDL)
    token = client.post("/pair", json={"code": "123456"}).json()["token"]
    headers = {"Authorization": f"Bearer {token}"}
    response = client.put(
        "/settings", json={"download_dir": str(tmp_path / "downloads")}, headers=headers
    )
    assert response.status_code == 200
    yield {"headers": headers, "tmp": tmp_path}


def create(headers, url="https://www.youtube.com/watch?v=abc123", **overrides):
    payload = {
        "url": url,
        "format_id": None,
        "max_height": 1080,
        "quality_mode": "tv-mp4",
        "include_subtitles": True,
        "include_thumbnail": True,
        "rights_confirmed": True,
    }
    payload.update(overrides)
    return client.post("/downloads", json=payload, headers=headers)


def wait_state(headers, job_id, states, timeout=5.0):
    deadline = time.time() + timeout
    job = None
    while time.time() < deadline:
        job = client.get(f"/downloads/{job_id}", headers=headers).json()
        if job["state"] in states:
            return job
        time.sleep(0.02)
    raise AssertionError(f"job stuck in {job and job['state']}, wanted {states}")


# -- format selection ---------------------------------------------------------
def _options(**job_overrides):
    job = {
        "format_id": None, "max_height": 720, "quality_mode": "tv-mp4",
        "include_subtitles": True, "include_thumbnail": True,
    }
    job.update(job_overrides)
    settings = downloads.default_settings()
    settings["download_dir"] = "/tmp/screenvault-test"
    return downloads.build_ydl_options(job, settings, lambda status: None)


def test_format_strings_per_mode():
    tv = _options()
    assert tv["format"] == (
        "bestvideo[height<=720][vcodec^=avc1]+bestaudio[acodec^=mp4a]"
        "/bestvideo[height<=720][ext=mp4]+bestaudio[ext=m4a]"
        "/best[height<=720][vcodec^=avc1][acodec^=mp4a]"
        "/best[height<=720][ext=mp4]"
    )
    assert tv["merge_output_format"] == "mp4"
    assert tv["continuedl"] is True and tv["nooverwrites"] is True
    assert tv["windowsfilenames"] is True
    assert tv["outtmpl"].endswith("%(title).180B [%(id)s].%(ext)s")
    assert tv["writesubtitles"] and tv["writeautomaticsub"] and tv["writethumbnail"]
    keys = [pp["key"] for pp in tv["postprocessors"]]
    assert keys == ["FFmpegEmbedSubtitle", "EmbedThumbnail", "FFmpegMetadata"]

    maximum = _options(quality_mode="maximum", max_height=2160)
    assert maximum["format"] == "bestvideo[height<=2160]+bestaudio/best[height<=2160]"
    assert maximum["merge_output_format"] == "mkv"

    audio = _options(quality_mode="audio-only")
    assert audio["format"] == "bestaudio[acodec^=mp4a]/bestaudio/best"
    assert "merge_output_format" not in audio
    assert "writesubtitles" not in audio  # subtitles never break audio-only
    audio_keys = [pp["key"] for pp in audio["postprocessors"]]
    assert audio_keys[0] == "FFmpegExtractAudio"
    assert "FFmpegEmbedSubtitle" not in audio_keys

    exact = _options(format_id="137")
    assert exact["format"] == "137+bestaudio[acodec^=mp4a]/137+bestaudio[ext=m4a]/137"
    exact_audio = _options(format_id="140", quality_mode="audio-only")
    assert exact_audio["format"] == "140/bestaudio/best"


def test_tv_mode_never_allows_unrestricted_audio_at_any_level():
    # Regression: Opus-in-MP4 plays on laptop/phone but TVs drop the audio.
    for strategy in downloads.DOWNLOAD_STRATEGIES:
        job = {"format_id": "137", "max_height": 1080, "quality_mode": "tv-mp4",
               "include_subtitles": False, "include_thumbnail": False}
        opts = downloads.build_ydl_options(job, downloads.default_settings(),
                                           lambda s: None, strategy=strategy)
        assert "+bestaudio/" not in opts["format"] and not opts["format"].endswith("+bestaudio")
        assert "mp4a" in opts["format"] or "m4a" in opts["format"]


# -- lifecycle ----------------------------------------------------------------
def test_download_lifecycle_completes(isolated):
    headers = isolated["headers"]
    response = create(headers)
    assert response.status_code == 201
    job = response.json()
    assert job["video_id"] == "abc123" and job["title"] == "Video abc123"
    assert job["duplicate"] is False and job["created_at"]
    done = wait_state(headers, job["id"], {"complete"})
    assert done["progress_percent"] == 100.0
    assert done["output_filename"] == "Video abc123 [abc123].mp4"
    assert Path(done["output_path"]).exists()
    assert done["completed_at"] and done["error"] is None
    listing = client.get("/downloads", headers=headers).json()["jobs"]
    assert listing[0]["id"] == job["id"]


def test_rights_and_auth_required(isolated):
    headers = isolated["headers"]
    assert create(headers, rights_confirmed=False).status_code == 422
    assert client.post("/downloads", json={"url": "https://youtu.be/x", "rights_confirmed": True}).status_code == 401
    assert client.get("/downloads").status_code == 401
    assert client.get("/settings").status_code == 401
    assert client.get("/updates").status_code == 401
    assert create(headers, url="https://example.com/v").status_code == 422
    assert create(headers, max_height=999).status_code == 422
    assert create(headers, url="https://www.youtube.com/watch?v=unavailable").status_code == 422


def test_pause_then_resume(isolated):
    headers = isolated["headers"]
    FakeYoutubeDL.behavior = "block"
    job = create(headers).json()
    wait_state(headers, job["id"], {"downloading"})
    assert client.post(f"/downloads/{job['id']}/pause", headers=headers).status_code == 200
    paused = wait_state(headers, job["id"], {"paused"})
    assert paused["downloaded_bytes"] >= 50
    FakeYoutubeDL.behavior = "complete"
    assert client.post(f"/downloads/{job['id']}/resume", headers=headers).json()["state"] == "queued"
    assert wait_state(headers, job["id"], {"complete"})["state"] == "complete"
    # Invalid transitions are friendly conflicts.
    assert client.post(f"/downloads/{job['id']}/pause", headers=headers).status_code == 409
    assert client.post(f"/downloads/{job['id']}/resume", headers=headers).status_code == 409


def test_cancel_then_retry(isolated):
    headers = isolated["headers"]
    FakeYoutubeDL.behavior = "block"
    job = create(headers).json()
    wait_state(headers, job["id"], {"downloading"})
    client.post(f"/downloads/{job['id']}/cancel", headers=headers)
    wait_state(headers, job["id"], {"cancelled"})
    FakeYoutubeDL.behavior = "complete"
    client.post(f"/downloads/{job['id']}/retry", headers=headers)
    wait_state(headers, job["id"], {"complete"})


def test_failed_job_friendly_error_and_retry(isolated):
    headers = isolated["headers"]
    FakeYoutubeDL.behavior = "fail"
    job = create(headers).json()
    failed = wait_state(headers, job["id"], {"failed"})
    assert "FFmpeg" in failed["error"]
    FakeYoutubeDL.behavior = "complete"
    client.post(f"/downloads/{job['id']}/retry", headers=headers)
    done = wait_state(headers, job["id"], {"complete"})
    assert done["error"] is None


def test_duplicate_409_and_force(isolated):
    headers = isolated["headers"]
    job = create(headers).json()
    wait_state(headers, job["id"], {"complete"})
    duplicate = create(headers)
    assert duplicate.status_code == 409
    assert duplicate.json()["existing_job_id"] == job["id"]
    forced = create(headers, force=True)
    assert forced.status_code == 201
    assert forced.json()["duplicate"] is True
    wait_state(headers, forced.json()["id"], {"complete"})
    # A different height is not a duplicate.
    other = create(headers, max_height=720)
    assert other.status_code == 201
    wait_state(headers, other.json()["id"], {"complete"})


def test_delete_removes_record_only(isolated):
    headers = isolated["headers"]
    job = create(headers).json()
    done = wait_state(headers, job["id"], {"complete"})
    assert client.delete(f"/downloads/{job['id']}", headers=headers).json()["deleted"] is True
    assert client.get(f"/downloads/{job['id']}", headers=headers).status_code == 404
    assert Path(done["output_path"]).exists()  # the file itself is kept


def test_list_newest_first(isolated):
    headers = isolated["headers"]
    first = create(headers, url="https://youtu.be/first1").json()
    wait_state(headers, first["id"], {"complete"})
    second = create(headers, url="https://youtu.be/second2").json()
    wait_state(headers, second["id"], {"complete"})
    ids = [j["id"] for j in client.get("/downloads", headers=headers).json()["jobs"]]
    assert ids == [second["id"], first["id"]]


# -- batch --------------------------------------------------------------------
def test_batch_items_partial_errors(isolated):
    headers = isolated["headers"]
    response = client.post(
        "/downloads/batch",
        json={
            "rights_confirmed": True,
            "items": [
                {"url": "https://youtu.be/good1", "max_height": 720, "quality_mode": "tv-mp4"},
                {"url": "https://example.com/nope"},
                {"url": "https://www.youtube.com/watch?v=unavailable"},
            ],
        },
        headers=headers,
    )
    assert response.status_code == 200
    payload = response.json()
    assert len(payload["jobs"]) == 1 and len(payload["errors"]) == 2
    wait_state(headers, payload["jobs"][0]["id"], {"complete"})


def test_batch_urls_shape(isolated):
    headers = isolated["headers"]
    response = client.post(
        "/downloads/batch",
        json={
            "urls": ["https://youtu.be/one1", "https://youtu.be/two2"],
            "max_height": 480, "quality_mode": "audio-only", "rights_confirmed": True,
        },
        headers=headers,
    )
    payload = response.json()
    assert len(payload["jobs"]) == 2 and payload["errors"] == []
    for job in payload["jobs"]:
        assert job["quality_mode"] == "audio-only" and job["max_height"] == 480
        wait_state(headers, job["id"], {"complete"})
    empty = client.post("/downloads/batch", json={"rights_confirmed": True}, headers=headers)
    assert empty.status_code == 422


# -- settings -----------------------------------------------------------------
def test_settings_validation_and_persistence(isolated):
    headers, tmp = isolated["headers"], isolated["tmp"]
    assert client.put("/settings", json={"default_max_height": 999}, headers=headers).status_code == 422
    assert client.put("/settings", json={"concurrent_downloads": 9}, headers=headers).status_code == 422
    assert client.put("/settings", json={"concurrent_downloads": 0}, headers=headers).status_code == 422
    assert client.put("/settings", json={"quality_mode": "weird"}, headers=headers).status_code == 422
    file_path = tmp / "a-file"
    file_path.write_text("x")
    assert client.put("/settings", json={"download_dir": str(file_path)}, headers=headers).status_code == 422

    updated = client.put(
        "/settings",
        json={"default_max_height": 720, "concurrent_downloads": 3, "quality_mode": "maximum"},
        headers=headers,
    ).json()
    assert updated["default_max_height"] == 720 and updated["concurrent_downloads"] == 3
    state = json.loads((tmp / "downloads-state.json").read_text())
    assert state["settings"]["quality_mode"] == "maximum"
    # Simulate a helper restart: state reloads from disk.
    downloads.manager._loaded_path = None
    reloaded = client.get("/settings", headers=headers).json()
    assert reloaded["default_max_height"] == 720


def test_restart_turns_active_jobs_paused(isolated):
    headers, tmp = isolated["headers"], isolated["tmp"]
    job = create(headers).json()
    wait_state(headers, job["id"], {"complete"})
    state_file = tmp / "downloads-state.json"
    state = json.loads(state_file.read_text())
    state["jobs"][0]["state"] = "downloading"
    state_file.write_text(json.dumps(state))
    downloads.manager._loaded_path = None
    reloaded = client.get(f"/downloads/{job['id']}", headers=headers).json()
    assert reloaded["state"] == "paused"


def test_pick_folder(isolated, monkeypatch):
    headers, tmp = isolated["headers"], isolated["tmp"]
    chosen = tmp / "chosen"
    monkeypatch.setattr(downloads, "pick_folder_dialog", lambda initial: str(chosen))
    response = client.post("/settings/pick-folder", headers=headers)
    assert response.json()["download_dir"] == str(chosen)
    assert chosen.is_dir()

    def unavailable(initial):
        raise RuntimeError("no display")

    monkeypatch.setattr(downloads, "pick_folder_dialog", unavailable)
    assert client.post("/settings/pick-folder", headers=headers).status_code == 501


# -- open file/folder ---------------------------------------------------------
def test_open_file_and_folder_guard(isolated, monkeypatch):
    headers = isolated["headers"]
    opened = []
    monkeypatch.setattr(downloads, "open_path", lambda path: opened.append(Path(path)))
    job = create(headers).json()
    done = wait_state(headers, job["id"], {"complete"})
    assert client.post(f"/downloads/{job['id']}/open-file", headers=headers).json() == {"opened": True}
    assert opened[-1] == Path(done["output_path"]).resolve()
    assert client.post(f"/downloads/{job['id']}/open-folder", headers=headers).json() == {"opened": True}
    assert opened[-1] == Path(done["output_path"]).resolve().parent
    # A tampered path outside the download folder is refused.
    downloads.manager._jobs[job["id"]]["output_path"] = "/etc/passwd"
    assert client.post(f"/downloads/{job['id']}/open-file", headers=headers).status_code == 403


def test_open_incomplete_job_conflict(isolated):
    headers = isolated["headers"]
    FakeYoutubeDL.behavior = "block"
    job = create(headers).json()
    wait_state(headers, job["id"], {"downloading"})
    assert client.post(f"/downloads/{job['id']}/open-file", headers=headers).status_code == 409
    client.post(f"/downloads/{job['id']}/cancel", headers=headers)
    wait_state(headers, job["id"], {"cancelled"})


# -- updates + landing --------------------------------------------------------
def test_updates_unavailable_is_honest(isolated, monkeypatch):
    def boom():
        raise OSError("404 private repo")

    monkeypatch.setattr(downloads, "fetch_latest_release", boom)
    payload = client.get("/updates", headers=isolated["headers"]).json()
    assert payload["current_version"] == "1.5.0"
    assert payload["latest_version"] is None
    assert payload["update_available"] is False
    assert payload["status"] == "unavailable"


def test_updates_available(isolated, monkeypatch):
    monkeypatch.setattr(downloads, "fetch_latest_release", lambda: "1.5.1")
    payload = client.get("/updates", headers=isolated["headers"]).json()
    assert payload["status"] == "ok"
    assert payload["latest_version"] == "1.5.1"
    assert payload["update_available"] is True


def test_landing_page_never_shows_code(isolated):
    response = client.get("/")
    assert response.status_code == 200
    assert "Abbas Buddy Helper is running" in response.text
    assert "123456" not in response.text
