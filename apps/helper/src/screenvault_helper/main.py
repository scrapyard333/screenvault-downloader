"""Local-only ScreenVault helper API.

Step 3 provides health and capability discovery. Pairing, analysis and
download jobs arrive in later steps. The server binds to localhost only.
"""

from __future__ import annotations

import os

import uvicorn
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from screenvault_helper import __version__

app = FastAPI(
    title="ScreenVault Helper",
    version=__version__,
    description="Private helper running on Kian's other laptop.",
)

# The production Vercel origin will be added during pairing setup. Local web
# development origins are allowed so the interface can be tested safely.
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
    allow_methods=["GET", "POST"],
    allow_headers=["Authorization", "Content-Type"],
)


@app.get("/health")
def health() -> dict[str, object]:
    return {
        "status": "ok",
        "service": "screenvault-helper",
        "version": __version__,
        "localOnly": True,
    }


@app.get("/capabilities")
def capabilities() -> dict[str, object]:
    return {
        "resolutions": [2160, 1440, 1080, 720, 480, 360],
        "qualityModes": ["tv-mp4", "maximum", "audio-only"],
        "features": [
            "link-preview",
            "format-list",
            "download-queue",
            "pause-resume-cancel-retry",
            "batch-and-playlists",
            "subtitles-and-thumbnail",
            "history-and-settings",
            "update-notifications",
        ],
        "pairing": "planned-step-4",
    }


def run() -> None:
    """Run the helper on localhost only."""

    uvicorn.run(
        "screenvault_helper.main:app",
        host="127.0.0.1",
        port=int(os.getenv("SCREENVAULT_HELPER_PORT", "8765")),
        reload=False,
    )


if __name__ == "__main__":
    run()
