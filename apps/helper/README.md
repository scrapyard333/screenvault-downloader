# ScreenVault Helper

Private Python helper for Kian's other laptop. It binds to `127.0.0.1` only
and must not be exposed through a router, tunnel or public firewall rule.

## Development

```powershell
cd apps\helper
python -m venv .venv
.venv\Scripts\Activate.ps1
python -m pip install -e ".[dev]"
python -m pytest
screenvault-helper
```

Health check: `http://127.0.0.1:8765/health`

Pairing, analysis and download jobs are added in later roadmap steps.
