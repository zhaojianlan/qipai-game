@echo off
REM ============================================================
REM  HarmonyOS HAP build - thin wrapper.
REM
REM  NOTE: keep this file pure ASCII. cmd.exe reads batch files with the
REM  OEM codepage (936/GBK on this machine); Chinese bytes get mangled and
REM  break command parsing.
REM
REM  The real build lives in tools/build_ohos_ascii.bat, because HarmonyOS
REM  builds require a pure-ASCII, non-SUBST project path and a patched SDK.
REM  See DESIGN.md pitfalls 10-14 for the details.
REM
REM  Usage:
REM    build_ohos.bat              -> debug HAP
REM    build_ohos.bat release      -> release HAP
REM ============================================================
setlocal
set "MODE=%~1"
if "%MODE%"=="" set "MODE=debug"
call "%~dp0..\..\tools\build_ohos_ascii.bat" %MODE%
exit /b %ERRORLEVEL%
