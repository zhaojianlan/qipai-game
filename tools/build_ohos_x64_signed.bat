@echo off
REM ===================================================================
REM  HarmonyOS HAP build for the LOCAL EMULATOR (x86_64), WITH signing.
REM
REM  Difference from build_ohos_x64.bat:
REM    that one passes --no-codesign  -> entry-default-unsigned.hap
REM    (fine for CI artifacts, cannot be installed on a device)
REM    this one keeps codesign ON     -> entry-default-signed.hap
REM
REM  Signing requirements (see DESIGN.md pitfall 35/36):
REM    build-profile.json5 must contain a REAL signingConfigs entry and
REM    the product must reference it via "signingConfig". DevEco's
REM    "Automatically generate signature" writes the credentials as
REM    encrypted strings (0000001A...) - hvigor decrypts them itself,
REM    so no manual decryption is needed.
REM
REM  The .p7b profile binds BOTH the bundleName and the device UDIDs:
REM    - bundleName must match AppScope/app.json5 exactly
REM    - the target device UDID must be in the profile's device-ids
REM
REM  Usage: build_ohos_x64_signed.bat [debug|profile|release]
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
call "%FLUTTER_SDK%\bin\flutter.bat" build hap --%MODE% --target-platform ohos-x64
exit /b %ERRORLEVEL%
