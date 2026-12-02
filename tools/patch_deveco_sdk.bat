@echo off
REM ===================================================================
REM  Patch the autoFillManager.d.ts inside DevEco Studio's OWN SDK.
REM
REM  Why this is needed:
REM    The OpenHarmony-SIG Flutter fork (oh-3.50.0-preview) ships an
REM    engine HAR whose OhosAutoFillHelper.ets still references
REM    ViewData / FillRequest / requestAutoFill / AutoFillType ...
REM    Those members were REMOVED from the HarmonyOS 6.x (API 24)
REM    autoFillManager.d.ts, so the ArkTS compiler fails with ~15
REM    errors during assembleHap.
REM
REM    The CLI build avoids this because DEVECO_SDK_HOME points at our
REM    patched SDK copy (D:\newpro\game\harmony_sdk). But DevEco Studio
REM    always builds with its BUNDLED SDK (D:\Program Files\Huawei\DevEco
REM    Studio\sdk), which is read-only for a normal user.
REM    => Run this once as Administrator to patch the bundled SDK too.
REM
REM  Self-elevates: right-click > "Run as administrator" is NOT needed,
REM  it asks for UAC automatically.
REM
REM  NOTE: keep this file pure ASCII. cmd.exe reads .bat with the OEM
REM  codepage (936/GBK here), any Chinese bytes would break parsing.
REM ===================================================================

set "DEVECO_SDK=D:\Program Files\Huawei\DevEco Studio\sdk"
set "SCRIPT_DIR=%~dp0"

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [elevate] Requesting administrator rights...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b 0
)

echo [ok] Running with administrator rights.
echo [info] Target SDK: %DEVECO_SDK%

where python >nul 2>&1
if errorlevel 1 (
    echo [ERROR] python not found on PATH.
    pause
    exit /b 1
)

python "%SCRIPT_DIR%patch_ohos_sdk_autofill.py" "%DEVECO_SDK%"
set RC=%ERRORLEVEL%

if %RC% neq 0 (
    echo [ERROR] patch failed, rc=%RC%
) else (
    echo [done] DevEco bundled SDK patched. Restart DevEco Studio to pick it up.
)
pause
exit /b %RC%
