from fastapi.testclient import TestClient

from screenvault_helper import main
from screenvault_helper.main import app

client = TestClient(app)


def test_health_is_local_only(monkeypatch, tmp_path) -> None:
    monkeypatch.setenv("SCREENVAULT_STATE_FILE", str(tmp_path / "state.json"))
    response = client.get("/health")
    assert response.status_code == 200
    payload = response.json()
    assert payload["status"] == "ok"
    assert payload["service"] == "screenvault-helper"
    assert payload["version"] == "1.5.0"
    assert payload["localOnly"] is True
    assert payload["simpleMode"] is True
    assert payload["paired"] is False
    assert "token" not in payload


def test_capabilities_include_requested_resolutions() -> None:
    response = client.get("/capabilities")
    assert response.status_code == 200
    payload = response.json()
    assert 1080 in payload["resolutions"]
    assert 720 in payload["resolutions"]
    assert "tv-mp4" in payload["qualityModes"]
    assert payload["pairing"] == "available"


def test_private_network_preflight_is_allowed() -> None:
    response = client.options(
        "/analyse",
        headers={
            "Origin": "http://localhost:3000",
            "Access-Control-Request-Method": "POST",
            "Access-Control-Request-Headers": "authorization,content-type",
            "Access-Control-Request-Private-Network": "true",
        },
    )
    assert response.status_code == 200
    assert response.headers["access-control-allow-private-network"] == "true"
    assert main.__version__ == "1.5.0"
