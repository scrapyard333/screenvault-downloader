from fastapi.testclient import TestClient

from screenvault_helper.main import app

client = TestClient(app)


def test_health_is_local_only() -> None:
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {
        "status": "ok",
        "service": "screenvault-helper",
        "version": "0.1.0",
        "localOnly": True,
    }


def test_capabilities_include_requested_resolutions() -> None:
    response = client.get("/capabilities")
    assert response.status_code == 200
    payload = response.json()
    assert 1080 in payload["resolutions"]
    assert 720 in payload["resolutions"]
    assert "tv-mp4" in payload["qualityModes"]
