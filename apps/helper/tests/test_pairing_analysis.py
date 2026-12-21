import hashlib
import json
import time

import pytest
from fastapi.testclient import TestClient

from screenvault_helper import main
from screenvault_helper.main import app

client = TestClient(app)


@pytest.fixture(autouse=True)
def isolated_pairing(monkeypatch, tmp_path):
    monkeypatch.setenv("SCREENVAULT_STATE_FILE", str(tmp_path / "helper-state.json"))
    monkeypatch.setenv("SCREENVAULT_PAIRING_CODE", "123456")
    main.pairing.reset_code()
    yield tmp_path


def pair() -> str:
    response = client.post("/pair", json={"code": "123456"})
    assert response.status_code == 200
    return response.json()["token"]


def test_pairing_success_stores_only_token_hash(isolated_pairing) -> None:
    token = pair()
    state = json.loads((isolated_pairing / "helper-state.json").read_text())
    assert state["devices"][0]["token_hash"] == hashlib.sha256(token.encode()).hexdigest()
    assert token not in json.dumps(state)
    health = client.get("/health").json()
    assert health["paired"] is True and health["deviceCount"] == 1
    assert health["product"] == "Abbas Buddy"
    # After pairing, a NEW code is generated for the next device; the old
    # code no longer works.
    assert main.pairing.code != "123456"
    assert client.post("/pair", json={"code": "123456"}).status_code == 401


def test_pairing_wrong_code_and_attempt_limit() -> None:
    for _ in range(4):
        assert client.post("/pair", json={"code": "000000"}).status_code == 401
    assert client.post("/pair", json={"code": "000000"}).status_code == 429
    assert client.post("/pair", json={"code": "123456"}).status_code == 410


def test_pairing_code_expires(monkeypatch) -> None:
    monkeypatch.setattr(main.pairing, "expires_at", time.time() - 1)
    response = client.post("/pair", json={"code": "123456"})
    assert response.status_code == 410
    assert "expired" in response.json()["detail"]


def test_analyse_requires_auth() -> None:
    response = client.post("/analyse", json={"url": "https://youtu.be/abc123"})
    assert response.status_code == 401


def test_analyse_rejects_non_youtube_url() -> None:
    token = pair()
    response = client.post(
        "/analyse",
        json={"url": "https://example.com/video"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert response.status_code == 422
    assert "YouTube" in response.json()["detail"]


class FakeYoutubeDL:
    def __init__(self, options):
        self.options = options

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def extract_info(self, url, download=False):
        assert download is False
        return {
            "id": "abc123",
            "title": "Test video",
            "channel": "Test channel",
            "uploader": "Test channel",
            "duration": 372,
            "thumbnail": "https://i.ytimg.com/vi/abc123/hqdefault.jpg",
            "webpage_url": "https://www.youtube.com/watch?v=abc123",
            "view_count": 12345,
            "upload_date": "20261222",
            "subtitles": {"en": [{}], "ur": [{}]},
            "automatic_captions": {"en": [{}]},
            "formats": [
                {
                    "format_id": "sb0",
                    "ext": "mhtml",
                    "vcodec": "none",
                    "acodec": "none",
                    "format_note": "storyboard",
                    "protocol": "mhtml",
                },
                {
                    "format_id": "137",
                    "ext": "mp4",
                    "width": 1920,
                    "height": 1080,
                    "fps": 30,
                    "vcodec": "avc1.640028",
                    "acodec": "none",
                    "filesize_approx": 50_000_000,
                    "vbr": 2500,
                    "protocol": "https",
                },
                {
                    "format_id": "22",
                    "ext": "mp4",
                    "width": 1280,
                    "height": 720,
                    "fps": 30,
                    "vcodec": "avc1.64001F",
                    "acodec": "mp4a.40.2",
                    "filesize": 25_000_000,
                    "tbr": 1200,
                    "protocol": "https",
                },
                {
                    "format_id": "248",
                    "ext": "webm",
                    "width": 1920,
                    "height": 1080,
                    "fps": 30,
                    "vcodec": "vp9",
                    "acodec": "none",
                    "protocol": "https",
                },
                {
                    "format_id": "140",
                    "ext": "m4a",
                    "vcodec": "none",
                    "acodec": "mp4a.40.2",
                    "abr": 128,
                    "protocol": "https",
                },
            ],
        }


def test_analyse_maps_real_formats(monkeypatch) -> None:
    monkeypatch.setattr(main.yt_dlp, "YoutubeDL", FakeYoutubeDL)
    token = pair()
    response = client.post(
        "/analyse",
        json={"url": "https://www.youtube.com/watch?v=abc123"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert response.status_code == 200
    payload = response.json()
    assert payload["kind"] == "video"
    assert payload["title"] == "Test video"
    assert payload["subtitles"] == ["en", "ur"]
    formats = {item["format_id"]: item for item in payload["formats"]}
    assert "sb0" not in formats
    assert formats["137"]["height"] == 1080
    assert formats["137"]["tv_compatible"] is True
    assert formats["22"]["height"] == 720
    assert formats["22"]["tv_compatible"] is True
    assert formats["248"]["tv_compatible"] is False
    assert formats["140"]["has_audio"] is True
    assert formats["140"]["has_video"] is False


class FakePlaylistYoutubeDL(FakeYoutubeDL):
    def extract_info(self, url, download=False):
        return {
            "_type": "playlist",
            "id": "PL123",
            "title": "Test playlist",
            "playlist_count": 2,
            "entries": [
                {"id": "one", "title": "One", "duration": 60},
                {"id": "two", "title": "Two", "duration": 90, "url": "https://youtu.be/two"},
            ],
        }


def test_analyse_playlist_summary(monkeypatch) -> None:
    monkeypatch.setattr(main.yt_dlp, "YoutubeDL", FakePlaylistYoutubeDL)
    token = pair()
    response = client.post(
        "/analyse",
        json={"url": "https://www.youtube.com/playlist?list=PL123"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert response.status_code == 200
    payload = response.json()
    assert payload["kind"] == "playlist"
    assert payload["entry_count"] == 2
    assert payload["entries"][0]["url"] == "https://www.youtube.com/watch?v=one"
