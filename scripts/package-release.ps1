$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$version = (Get-Content (Join-Path $repoRoot "package.json") -Raw | ConvertFrom-Json).version
$stage = Join-Path $env:TEMP "screenvault-release-$version"
$zip = Join-Path $repoRoot "screenvault-v$version.zip"

if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stage | Out-Null

$excludeDirs = @("node_modules", ".next", ".venv", ".git", "__pycache__", ".pytest_cache", "downloads")
Get-ChildItem $repoRoot -Recurse -File | Where-Object {
    $relative = $_.FullName.Substring($repoRoot.Length + 1)
    -not ($excludeDirs | Where-Object { $relative -match "(^|\\)$([regex]::Escape($_))(\\|$)" }) -and
    $_.Name -notmatch '^\.env($|\.(?!example$))' -and
    $_.Extension -notin @(".zip", ".mp4", ".mkv", ".webm", ".mp3", ".m4a", ".part", ".tsbuildinfo")
} | ForEach-Object {
    $relative = $_.FullName.Substring($repoRoot.Length + 1)
    $target = Join-Path $stage $relative
    New-Item -ItemType Directory -Force -Path (Split-Path $target) | Out-Null
    Copy-Item $_.FullName $target
}

if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zip
Write-Host "Created $zip"
