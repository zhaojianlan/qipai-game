@echo off
REM ===================================================================
REM  HarmonyOS HAP build script (pure-ASCII path edition)
REM
REM  NOTE: this .bat file MUST stay pure ASCII. cmd.exe reads batch
REM  files using the OEM codepage (936/GBK on this machine), so any
REM  Chinese byte sequence gets mangled and breaks command parsing.
REM
REM  Why this script is required instead of a plain "flutter build hap":
REM    1) hvigor exitIfNotExists() requires fs.realpathSync.native(p) === p.
REM       On Windows realpathSync.native expands SUBST drives, so any
REM       P:/Q:/R: mapped path fails the equality check.
REM    2) hvigor error 00306003 requires the project path to match
REM       [A-Za-z0-9-_./() @], so a non-ASCII path is rejected outright.
REM  => Both the Flutter SDK and the project must live under
REM     D:\newpro\game\ as real (non-SUBST) ASCII paths.
REM
REM  Usage: build_ohos_ascii.bat [debug|profile|release]
REM
REM  Signing: the HAP is produced with --no-codesign, because HarmonyOS device
REM  signing needs a Huawei developer account (a .p7b profile bound to the
REM  device) which only the owner can issue. To get an installable HAP, open
REM  the project in DevEco Studio and enable
REM    File -> Project Structure -> Signing Configs -> Automatically generate signature
REM  then build there (or copy the generated .sign/ material into this project).
REM ===================================================================
setlocal enabledelayedexpansion

set "MODE=%~1"
if "%MODE%"=="" set "MODE=release"

set "FLUTTER_SDK=D:\newpro\game\flutter_ohos"
set "DEVECO=D:\Program Files\Huawei\DevEco Studio"
set "PROJ=D:\newpro\game\qipai-build\apps\client"
set "OHOS_SDK=D:\newpro\game\harmony_sdk"

set "FLUTTER_HOME=%FLUTTER_SDK%"
set "TOOL_HOME=%DEVECO%"
REM  DEVECO_SDK_HOME must point at the SDK ROOT (the dir containing "default\"),
REM  not at default\openharmony. hvigor's Property.getHosSdkDir() reads the
REM  env var (NOT local.properties hwsdk.dir) and then scans for BOTH:
REM    default\openharmony\*\oh-uni-package.json  (OpenHarmony components)
REM    default\hms\*\uni-package.json              (HarmonyOS components)
REM  Pointing it at default\openharmony hides the HMS components and the
REM  build dies with "00303168 SDK component missing".
REM
REM  It is a COPY of DevEco's bundled SDK, because the install dir under
REM  Program Files is not writable and the API-24 autoFill d.ts needs a
REM  local patch (see tools/patch_ohos_sdk_autofill.py).
set "DEVECO_SDK_HOME=%OHOS_SDK%"
set "JAVA_HOME=%DEVECO%\jbr"
set "PUB_HOSTED_URL=https://pub.flutter-io.cn"
set "FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn"
set "FLUTTER_GIT_URL=https://gitcode.com/openharmony-sig/flutter_flutter.git"
set "PATH=%FLUTTER_SDK%\bin;%DEVECO%\tools\ohpm\bin;%DEVECO%\tools\hvigor\bin;%DEVECO%\tools\node;%OHOS_SDK%\default\openharmony\toolchains;%JAVA_HOME%\bin;%PATH%"

cd /d "%PROJ%"
if errorlevel 1 exit /b 1
call "%FLUTTER_SDK%\bin\flutter.bat" build hap --%MODE% --no-codesign
exit /b %ERRORLEVEL%
