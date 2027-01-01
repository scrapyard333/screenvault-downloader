# Stage the clean Windows payload for AbbasBuddySetup.exe (Inno Setup).
# Copies only what the installed app needs into build\windows-payload.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$payload = Join-Path $root "build\windows-payload"
if (Test-Path -LiteralPath $payload) { Remove-Item -LiteralPath $payload -Recurse -Force }
New-Item -ItemType Directory -Force -Path $payload | Out-Null
# /XD excludes Android/website sources and build/dependency folders;
# /XF excludes zips, caches and secrets. User data is never in the repo.
& robocopy $root $payload /E /XD node_modules .venv .next .git options __pycache__ android website build /XF *.zip *.pyc *.tsbuildinfo .env /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Staging the Windows payload failed (robocopy $LASTEXITCODE)." }
$global:LASTEXITCODE = 0
# apps\android and apps\website were excluded by name above; make sure the
# Windows app pieces really are present before packaging.
foreach ($required in @("apps\web\package.json", "apps\helper\pyproject.toml", "scripts\Install-AbbasBuddy.ps1", "scripts\AbbasBuddy.ico", "package.json")) {
    if (-not (Test-Path -LiteralPath (Join-Path $payload $required))) { throw "Payload is missing $required" }
}
Write-Host "Windows payload staged at $payload"
