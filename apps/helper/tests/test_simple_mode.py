"""Abbas Buddy v1.2 Simple Mode: auto-connect (laptop) + QR connect (phone).

No pairing code in normal use: the laptop browser connects by itself
(loopback only) and a phone connects by scanning the QR code. The
advanced pairing code and multi-device tokens keep working underneath.
"""

import json
import time

import pytest
from fastapi.testclient import TestClient

from screenvault_helper import downloads, main
from screenvault_helper.main import app

SECRET = "test-connect-secret-0123456789abcdef"

local_client = TestClient(app, client=("127.0.0.1", 50000))
lan_client = TestClient(app, client=("192.168.1.50", 50000))
default_client = TestClient(app)  # host "testclient": not loopback


@pytest.fixture(autouse=True)
def isolated(monkeypatch, tmp_path):
    monkeypatch.setenv("ABBAS_BUDDY_STATE_FILE", str(tmp_path / "helper-state.json"))
    monkeypatch.setenv(
        "ABBAS_BUDDY_DOWNLOADS_STATE_FILE", str(tmp_path / "downloads-state.json")
    )
    monkeypatch.setenv("ABBAS_BUDDY_PAIRING_CODE", "123456")
    monkeypatch.setenv("ABBAS_BUDDY_CONNECT_SECRET", SECRET)
    monkeypatch.delenv("ABBAS_BUDDY_HOST", raising=False)
    main.pairing.reset_code()
    main.pairing.reset_connect_secret()
    main.pairing.reset_rate_limits()
    downloads.manager._loaded_path = None
    yield tmp_path
    downloads.manager._loaded_path = None


def auth(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


def auto_connect(name: str | None = None) -> dict:
    response = local_client.post("/connect/auto", json={"device_name": name})
    assert response.status_code == 200, response.text
    return response.json()


def qr_connect(name: str | None = None, secret: str = SECRET) -> dict:
    response = lan_client.post(
        "/connect/qr", json={"secret": secret, "device_name": name}
    )
    assert response.status_code == 200, response.text
    return response.json()


# -- auto-connect (laptop) ---------------------------------------------------


def test_auto_connect_loopback_allowed():
    payload = auto_connect("Laptop · Windows Chrome")
    assert payload["paired"] is True
    assert payload["connection"] == "auto"
    assert payload["version"] == "1.5.0"
    assert payload["token"]
    device = payload["device"]
    assert device["name"] == "Laptop · Windows Chrome"
    assert device["id"] and device["created_at"] and device["last_seen_at"]
    # Token works immediately, no code typed.
    assert (
        local_client.get("/devices", headers=auth(payload["token"])).status_code
        == 200
    )


def test_auto_connect_without_body_or_name():
    response = local_client.post("/connect/auto")
    assert response.status_code == 200, response.text
    assert response.json()["device"]["name"] == "This laptop"
    response = local_client.post("/connect/auto", json={})
    assert response.status_code == 200, response.text


def test_auto_connect_lan_denied_even_with_forwarded_for_spoof():
    response = lan_client.post("/connect/auto", json={"device_name": "Phone"})
    assert response.status_code == 403
    assert isinstance(response.json()["detail"], str)
    # X-Forwarded-For must never let a LAN device claim to be the laptop.
    spoofed = lan_client.post(
        "/connect/auto",
        json={},
        headers={"X-Forwarded-For": "127.0.0.1", "X-Real-IP": "127.0.0.1"},
    )
    assert spoofed.status_code == 403
    assert default_client.post("/connect/auto", json={}).status_code == 403
    # Nothing was connected by the denied attempts.
    assert main.pairing.device_count == 0


def test_auto_connect_rate_limited():
    for _ in range(main.AUTO_CONNECT_LIMIT):
        assert local_client.post("/connect/auto", json={}).status_code == 200
    assert local_client.post("/connect/auto", json={}).status_code == 429


# -- QR connect (phone) ------------------------------------------------------


def test_qr_connect_success_and_reusable_for_second_device():
    phone = qr_connect("Mobile · Android Chrome")
    assert phone["paired"] is True
    assert phone["connection"] == "qr"
    assert phone["version"] == "1.5.0"
    assert phone["device"]["name"] == "Mobile · Android Chrome"

    # Same QR secret again within its lifetime: a second device connects.
    tablet = qr_connect("Tablet")
    assert tablet["device"]["id"] != phone["device"]["id"]
    for token in (phone["token"], tablet["token"]):
        assert lan_client.get("/devices", headers=auth(token)).status_code == 200


def test_qr_connect_wrong_secret_401():
    response = lan_client.post("/connect/qr", json={"secret": "not-the-secret"})
    assert response.status_code == 401
    assert main.pairing.device_count == 0


def test_qr_connect_expired_secret_410():
    main.pairing.connect_secret_expires_at = time.time() - 1
    response = lan_client.post("/connect/qr", json={"secret": SECRET})
    assert response.status_code == 410


def test_qr_failed_attempts_rate_limited_but_successes_are_not():
    # Successful reuse never counts toward the failure limit.
    for _ in range(main.QR_FAILURE_LIMIT + 5):
        assert (
            lan_client.post("/connect/qr", json={"secret": SECRET}).status_code
            == 200
        )
    main.pairing.reset_rate_limits()
    for _ in range(main.QR_FAILURE_LIMIT):
        assert (
            lan_client.post("/connect/qr", json={"secret": "wrong"}).status_code
            == 401
        )
    assert (
        lan_client.post("/connect/qr", json={"secret": "wrong"}).status_code == 429
    )


def test_expired_secret_regenerates_on_connect_url_fetch(monkeypatch):
    monkeypatch.setattr(main, "lan_ipv4_addresses", lambda: ["192.168.1.20"])
    main.pairing.connect_secret_expires_at = time.time() - 1
    payload = local_client.get("/mobile/connect-url").json()
    assert SECRET not in payload["connect_url"]  # fresh secret was generated
    assert 0 < payload["expires_in_seconds"] <= main.CONNECT_SECRET_TTL_SECONDS
    new_secret = payload["connect_url"].split("connect=", 1)[1]
    # Old secret no longer works; the regenerated one does.
    assert (
        lan_client.post("/connect/qr", json={"secret": SECRET}).status_code == 401
    )
    assert (
        lan_client.post("/connect/qr", json={"secret": new_secret}).status_code
        == 200
    )


# -- secret never leaks ------------------------------------------------------


def test_secret_absent_from_mobile_info_and_state_file(monkeypatch, isolated):
    monkeypatch.setattr(main, "lan_ipv4_addresses", lambda: ["192.168.1.20"])
    info = lan_client.get("/mobile/info")
    assert info.status_code == 200
    assert SECRET not in info.text
    assert "connect=" not in info.text
    payload = info.json()
    assert payload["pairing_required"] is False
    assert payload["connection"] == "qr-or-auto"
    assert any("already connected" in line for line in payload["instructions"])
    assert any("Save to phone" in line for line in payload["instructions"])

    auto_connect("Laptop")
    qr_connect("Phone")
    state = (isolated / "helper-state.json").read_text()
    assert SECRET not in state  # secret is memory-only, never persisted
    json.loads(state)  # state file still valid


def test_health_reports_simple_mode():
    payload = lan_client.get("/health").json()
    assert payload["simpleMode"] is True
    assert payload["version"] == "1.5.0"
    assert SECRET not in json.dumps(payload)


# -- QR image + connect URL gating -------------------------------------------


def test_qr_svg_gating(monkeypatch):
    monkeypatch.setattr(main, "lan_ipv4_addresses", lambda: ["192.168.1.20"])
    # Unknown LAN device: never served the QR (it encodes the secret).
    assert lan_client.get("/mobile/qr.svg").status_code == 403
    assert (
        lan_client.get(
            "/mobile/qr.svg", headers=auth("not-a-real-token")
        ).status_code
        == 403
    )
    # Laptop itself: fine.
    qr = local_client.get("/mobile/qr.svg")
    assert qr.status_code == 200
    assert qr.headers["content-type"].startswith("image/svg+xml")
    assert b"<svg" in qr.content
    # Already-connected device (e.g. Settings on the phone): fine.
    token = auto_connect("Laptop")["token"]
    assert lan_client.get("/mobile/qr.svg", headers=auth(token)).status_code == 200
    # No LAN address: 404 (existing behaviour).
    monkeypatch.setattr(main, "lan_ipv4_addresses", lambda: [])
    assert local_client.get("/mobile/qr.svg").status_code == 404


def test_connect_url_gating_and_shape(monkeypatch):
    monkeypatch.setattr(main, "lan_ipv4_addresses", lambda: ["192.168.1.20"])
    assert lan_client.get("/mobile/connect-url").status_code == 403

    payload = local_client.get("/mobile/connect-url").json()
    assert payload["phone_url"] == "http://192.168.1.20:3000"
    assert (
        payload["connect_url"]
        == f"http://192.168.1.20:3000/?connect={SECRET}"
    )
    assert 0 < payload["expires_in_seconds"] <= main.CONNECT_SECRET_TTL_SECONDS

    token = qr_connect("Phone")["token"]
    authed = lan_client.get("/mobile/connect-url", headers=auth(token))
    assert authed.status_code == 200
    assert authed.json()["connect_url"] == payload["connect_url"]

    monkeypatch.setattr(main, "lan_ipv4_addresses", lambda: [])
    assert local_client.get("/mobile/connect-url").status_code == 404


# -- multi-device + landing --------------------------------------------------


def test_auto_and_qr_devices_work_together():
    laptop = auto_connect("Laptop")
    phone = qr_connect("Phone")
    for token in (laptop["token"], phone["token"]):
        devices = lan_client.get("/devices", headers=auth(token)).json()["devices"]
        assert len(devices) == 2
    assert lan_client.get("/health").json()["deviceCount"] == 2
    # Revoking the phone keeps the laptop connected.
    lan_client.delete(
        f"/devices/{phone['device']['id']}", headers=auth(laptop["token"])
    )
    assert lan_client.get("/devices", headers=auth(phone["token"])).status_code == 401
    assert (
        lan_client.get("/devices", headers=auth(laptop["token"])).status_code == 200
    )


def test_landing_simple_mode_wording(monkeypatch):
    monkeypatch.setattr(main, "lan_ipv4_addresses", lambda: ["192.168.1.20"])
    local = local_client.get("/")
    assert "Scan with your phone — it opens already connected" in local.text
    assert "/mobile/qr.svg" in local.text
    assert "http://192.168.1.20:3000" in local.text
    assert "Connected devices" in local.text
    assert "http://localhost:3000" in local.text
    # Pairing code only inside the small Advanced section at the bottom.
    assert "123456" in local.text
    assert local.text.index("Advanced") < local.text.index("123456")
    assert SECRET not in local.text

    lan = lan_client.get("/")
    assert "scan the QR code shown on the laptop" in lan.text
    assert "already connected" in lan.text
    assert "123456" not in lan.text
    assert SECRET not in lan.text
