"""Abbas Buddy v1.1: multi-device pairing, Mobile Mode, save-to-phone."""

import hashlib
import json

import pytest
from fastapi.testclient import TestClient

from screenvault_helper import downloads, main
from screenvault_helper.main import app

client = TestClient(app)
local_client = TestClient(app, client=("127.0.0.1", 50000))


@pytest.fixture(autouse=True)
def isolated(monkeypatch, tmp_path):
    monkeypatch.setenv("ABBAS_BUDDY_STATE_FILE", str(tmp_path / "helper-state.json"))
    monkeypatch.setenv("ABBAS_BUDDY_DOWNLOADS_STATE_FILE", str(tmp_path / "downloads-state.json"))
    monkeypatch.setenv("ABBAS_BUDDY_PAIRING_CODE", "123456")
    monkeypatch.delenv("ABBAS_BUDDY_HOST", raising=False)
    main.pairing.reset_code()
    downloads.manager._loaded_path = None
    yield tmp_path
    downloads.manager._loaded_path = None


def pair_device(name: str) -> dict:
    response = client.post(
        "/pair", json={"code": main.pairing.code, "device_name": name}
    )
    assert response.status_code == 200, response.text
    return response.json()


def auth(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


def test_laptop_and_mobile_pair_together_without_conflict():
    laptop = pair_device("Laptop · Windows Chrome")
    # A fresh code was generated, so the phone can pair in the same session.
    mobile = pair_device("Mobile · Android Chrome")
    assert laptop["device"]["name"].startswith("Laptop")
    assert mobile["device"]["id"] != laptop["device"]["id"]

    # Both tokens work at the same time.
    for token in (laptop["token"], mobile["token"]):
        assert client.get("/devices", headers=auth(token)).status_code == 200
        assert client.get("/downloads", headers=auth(token)).status_code == 200

    devices = client.get("/devices", headers=auth(mobile["token"])).json()["devices"]
    assert len(devices) == 2
    current = [d for d in devices if d["current"]]
    assert len(current) == 1 and current[0]["name"].startswith("Mobile")
    assert all("token" not in d and "token_hash" not in d for d in devices)
    assert client.get("/health").json()["deviceCount"] == 2


def test_revoking_one_device_keeps_the_other():
    laptop = pair_device("Laptop")
    mobile = pair_device("Mobile")
    response = client.delete(
        f"/devices/{mobile['device']['id']}", headers=auth(laptop["token"])
    )
    assert response.status_code == 200
    assert client.get("/devices", headers=auth(mobile["token"])).status_code == 401
    assert client.get("/devices", headers=auth(laptop["token"])).status_code == 200
    # Unknown device -> 404; unauthenticated -> 401.
    assert client.delete("/devices/nope", headers=auth(laptop["token"])).status_code == 404
    assert client.get("/devices").status_code == 401


def test_legacy_single_token_state_migrates(isolated):
    token = "legacy-token-value"
    (isolated / "helper-state.json").write_text(
        json.dumps(
            {
                "token_hash": hashlib.sha256(token.encode()).hexdigest(),
                "paired_at": 1700000000,
            }
        )
    )
    devices = client.get("/devices", headers=auth(token)).json()["devices"]
    assert len(devices) == 1
    assert devices[0]["current"] is True
    # State was rewritten in the new multi-device format.
    state = json.loads((isolated / "helper-state.json").read_text())
    assert "devices" in state and "token_hash" not in state


def test_state_dir_migration_copies_legacy(monkeypatch, tmp_path):
    home = tmp_path / "home"
    legacy = home / ".screenvault"
    legacy.mkdir(parents=True)
    (legacy / "helper-state.json").write_text('{"devices": []}')
    monkeypatch.delenv("ABBAS_BUDDY_STATE_FILE")
    monkeypatch.delenv("SCREENVAULT_STATE_FILE", raising=False)
    monkeypatch.setattr(main.Path, "home", classmethod(lambda cls: home))
    result = main._state_file()
    assert result == home / ".abbas-buddy" / "helper-state.json"
    assert result.read_text() == '{"devices": []}'
    assert (legacy / "helper-state.json").exists()  # copied, not moved


def test_lan_cors_allows_private_origins_only():
    for origin, allowed in [
        ("http://192.168.1.20:3000", True),
        ("http://10.0.0.5:3000", True),
        ("http://172.16.0.9:3000", True),
        ("http://172.32.0.9:3000", False),  # not private
        ("http://8.8.8.8:3000", False),  # public
        ("http://192.168.1.20:9999", False),  # wrong port
        ("https://evil.example.com", False),
    ]:
        response = client.options(
            "/downloads",
            headers={
                "Origin": origin,
                "Access-Control-Request-Method": "GET",
                "Access-Control-Request-Headers": "authorization",
            },
        )
        has = response.headers.get("access-control-allow-origin") == origin
        assert has is allowed, origin


def test_mobile_info_and_qr(monkeypatch):
    monkeypatch.setattr(main, "lan_ipv4_addresses", lambda: ["192.168.1.20"])
    info = client.get("/mobile/info").json()
    assert info["product"] == "Abbas Buddy"
    assert info["lan_urls"] == ["http://192.168.1.20:3000"]
    # Simple Mode: no pairing code needed; QR (phone) or auto (laptop).
    assert info["pairing_required"] is False
    assert info["connection"] == "qr-or-auto"
    assert "123456" not in json.dumps(info)  # never leaks the code

    # QR encodes the connect secret: laptop/connected devices only.
    assert client.get("/mobile/qr.svg").status_code == 403  # LAN, no auth
    qr = local_client.get("/mobile/qr.svg")
    assert qr.status_code == 200
    assert qr.headers["content-type"].startswith("image/svg+xml")
    assert b"<svg" in qr.content

    monkeypatch.setattr(main, "lan_ipv4_addresses", lambda: [])
    assert local_client.get("/mobile/qr.svg").status_code == 404
    assert client.get("/mobile/info").json()["lan_urls"] == []


def test_landing_shows_code_only_on_laptop(monkeypatch):
    monkeypatch.setattr(main, "lan_ipv4_addresses", lambda: ["192.168.1.20"])
    local = local_client.get("/")
    assert "Abbas Buddy Helper is running" in local.text
    assert "123456" in local.text
    assert "/mobile/qr.svg" in local.text
    assert "http://192.168.1.20:3000" in local.text

    lan = client.get("/")  # testclient host is not loopback
    assert "Abbas Buddy Helper is running" in lan.text
    assert "123456" not in lan.text


def _completed_job(tmp_path, name="video [abc].mp4", content=b"0123456789"):
    folder = tmp_path / "Abbas Buddy"
    folder.mkdir(exist_ok=True)
    target = folder / name
    target.write_bytes(content)
    downloads.manager.update_settings({"download_dir": str(folder)})
    with downloads.manager._lock:
        downloads.manager._ensure_loaded()
        downloads.manager._jobs["job1"] = {
            "id": "job1",
            "state": "complete",
            "output_path": str(target),
            "output_filename": name,
            "created_at": "2026-12-22T00:00:00Z",
        }
        downloads.manager._persist_locked()
    return target


def test_save_to_phone_file_endpoint(isolated):
    mobile = pair_device("Mobile")
    _completed_job(isolated)
    # Auth required.
    assert client.get("/downloads/job1/file").status_code == 401
    response = client.get("/downloads/job1/file", headers=auth(mobile["token"]))
    assert response.status_code == 200
    assert response.content == b"0123456789"
    assert "attachment" in response.headers["content-disposition"]
    # Range request (resumable save on phones).
    ranged = client.get(
        "/downloads/job1/file",
        headers={**auth(mobile["token"]), "Range": "bytes=2-5"},
    )
    assert ranged.status_code == 206
    assert ranged.content == b"2345"


def test_file_endpoint_guards(isolated):
    laptop = pair_device("Laptop")
    _completed_job(isolated)
    with downloads.manager._lock:
        downloads.manager._jobs["job1"]["output_path"] = "/etc/hostname"
    assert (
        client.get("/downloads/job1/file", headers=auth(laptop["token"])).status_code
        == 403
    )
    with downloads.manager._lock:
        downloads.manager._jobs["job1"]["state"] = "downloading"
    assert (
        client.get("/downloads/job1/file", headers=auth(laptop["token"])).status_code
        == 409
    )
    assert (
        client.get("/downloads/missing/file", headers=auth(laptop["token"])).status_code
        == 404
    )


def test_downloads_pagination(isolated):
    laptop = pair_device("Laptop")
    with downloads.manager._lock:
        downloads.manager._ensure_loaded()
        for i in range(5):
            downloads.manager._jobs[f"j{i}"] = {
                "id": f"j{i}",
                "state": "complete",
                "created_at": f"2026-12-22T00:00:0{i}Z",
            }
    page = client.get(
        "/downloads?limit=2&offset=1", headers=auth(laptop["token"])
    ).json()
    assert page["total"] == 5 and page["limit"] == 2 and page["offset"] == 1
    assert len(page["jobs"]) == 2
    default = client.get("/downloads", headers=auth(laptop["token"])).json()
    assert default["limit"] == 100 and len(default["jobs"]) == 5
