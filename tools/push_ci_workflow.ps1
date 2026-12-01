# Push the GitHub Actions workflow using your own git credentials.
#
# Why this script exists:
#   The GitHub App used by the connector has no "workflows" permission, so the
#   API refuses to write anything under .github/workflows/ (403 Resource not
#   accessible by integration). This script uses plain git instead, so Git
#   Credential Manager opens a normal GitHub login popup for you.
#
# How it avoids destroying the already-synced tree:
#   The staging repo is seeded from the CURRENT remote main (git fetch +
#   checkout origin/main), the workflow is committed ON TOP of it, and only
#   that single new commit is pushed. Never force-push.
#
# Usage (from PowerShell):
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\push_ci_workflow.ps1
#
# Note: this file must stay ASCII-only. PowerShell 5.1 reads .ps1 as ANSI and
# would mangle non-ASCII characters. The project path is resolved at runtime
# via $PSScriptRoot, so no Chinese characters need to appear in this file.

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$src  = Join-Path $root '.github\workflows\ci.yml'
$repo = 'https://github.com/zhaojianlan/qipai-game.git'
$stage = Join-Path $env:TEMP 'qipai_ci_push'

if (-not (Test-Path $src)) {
    throw "workflow not found: $src"
}

$destDir  = Join-Path $stage '.github\workflows'
$destFile = Join-Path $destDir 'ci.yml'

New-Item -ItemType Directory -Force -Path $destDir | Out-Null

# Normalize line endings to LF so the committed blob matches the rest of the repo.
$text = [System.IO.File]::ReadAllText($src)
$text = $text -replace "`r`n", "`n"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($destFile, $text, $utf8NoBom)
Write-Host "staged: $destFile ($((Get-Item $destFile).Length) bytes, LF)"

Set-Location $stage

git init -q
git config core.autocrlf false
git config user.email 'zhaojianlan@users.noreply.github.com'
git config user.name  'zhaojianlan'
$existing = git remote
if ($existing -contains 'origin') {
    git remote set-url origin $repo
} else {
    git remote add origin $repo
}

Write-Host 'fetching current remote main ...'
git fetch --depth=1 origin main
if ($LASTEXITCODE -ne 0) {
    Write-Host ''
    Write-Host 'FETCH FAILED - this machine cannot reach github.com:443 directly.'
    Write-Host 'If you use a local proxy, set it first, e.g.:'
    Write-Host '  git config --global http.proxy http://127.0.0.1:7890'
    Write-Host '  git config --global https.proxy http://127.0.0.1:7890'
    Write-Host 'then re-run this script.'
    exit 1
}
git checkout -B main origin/main
if ($LASTEXITCODE -ne 0) { Write-Host 'CHECKOUT FAILED'; exit 1 }

git add .github/workflows/ci.yml
git commit -q -m 'ci: add GitHub Actions workflow (Dart analyze/test + server e2e + Flutter)'
if ($LASTEXITCODE -ne 0) { Write-Host 'COMMIT FAILED'; exit 1 }

Write-Host ''
Write-Host 'pushing (a GitHub login popup may appear -- authorize it) ...'
git push origin HEAD:main
if ($LASTEXITCODE -ne 0) {
    Write-Host ''
    Write-Host 'PUSH FAILED (see error above).'
    exit 1
}

Write-Host ''
Write-Host 'done: https://github.com/zhaojianlan/qipai-game/actions'
