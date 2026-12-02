@echo off
REM ===================================================================
REM  HarmonyOS HAP build for the LOCAL EMULATOR (x86_64).
REM
REM  Why a separate script:
REM    The DevEco emulator images are x86_64 only
REM    (hw.cpu.arch=x86_64). The default flutter build target is
REM    ohos-arm64, so installing that HAP fails with bm error 9568347:
REM      "install parse native so failed ... the Abi type supported by
REM       the device does not match the Abi type configured in the C++
REM       project."
REM    => build with --target-platform ohos-x64 for the emulator, keep
REM       the arm64 build for real phones.
REM
REM  Paths must be real ASCII (no SUBST) because hvigor expands SUBST
REM  drives and then rejects the path as non-ASCII.
REM
REM  Usage: build_ohos_x64.bat [debug|profile|release]
REM ===================================================================
setlocal enabledelayedexpansion

set "MODE=%~1"
if "%MODE%"=="" set "MODE=debug"

set "FLUTTER_SDK=D:\newpro\game\flutter_ohos"
set "DEVECO=D:\Program Files\Huawei\DevEco Studio"
set "PROJ=D:\newpro\game\qipai-build\apps\client"
set "OHOS_SDK=D:\newpro\game\harmony_sdk"

set "FLUTTER_HOME=%FLUTTER_SDK%"
set "TOOL_HOME=%DEVECO%"
REM  DEVECO_SDK_HOME must be the SDK ROOT (the dir containing "default\").
REM  It points at our patched SDK copy because the Flutter ohos fork's
REM  engine HAR references autoFillManager members that were removed
REM  from the HarmonyOS 6.x (API 24) d.ts shipped inside DevEco.
set "DEVECO_SDK_HOME=%OHOS_SDK%"
set "JAVA_HOME=%DEVECO%\jbr"
set "PUB_HOSTED_URL=https://pub.flutter-io.cn"
set "FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn"
set "PATH=%FLUTTER_SDK%\bin;%DEVECO%\tools\ohpm\bin;%DEVECO%\tools\hvigor\bin;%DEVECO%\tools\node;%OHOS_SDK%\default\openharmony\toolchains;%JAVA_HOME%\bin;%PATH%"

cd /d "%PROJ%"
if errorlevel 1 exit /b 1
call "%FLUTTER_SDK%\bin\flutter.bat" build hap --%MODE% --target-platform ohos-x64 --no-codesign
exit /b %ERRORLEVEL%
