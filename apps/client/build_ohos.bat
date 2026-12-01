@echo off
REM ============================================================
REM 鸿蒙 (HarmonyOS NEXT) HAP 构建脚本
REM
REM 前置条件：
REM   1. 已安装 DevEco Studio 6.x（含 OpenHarmony SDK）
REM   2. 已克隆 flutter_flutter 鸿蒙分支到 FLUTTER_OHOS_HOME
REM   3. JDK 17+（DevEco 自带 jbr 可用）
REM
REM 用法：
REM   build_ohos.bat            构建 debug HAP
REM   build_ohos.bat release    构建 release HAP
REM ============================================================
setlocal

set "MODE=%~1"
if "%MODE%"=="" set "MODE=debug"

REM ---- 配置区（按实际安装路径修改）----
set "DEVECO_HOME=D:\Program Files\Huawei\DevEco Studio"
set "FLUTTER_OHOS_HOME=..\..\flutter_flutter_ohos"
REM -----------------------------

if not exist "%DEVECO_HOME%\jbr\bin\java.exe" (
  echo [ERROR] 未找到 DevEco Studio: %DEVECO_HOME%
  exit /b 1
)
if not exist "%FLUTTER_OHOS_HOME%\bin\flutter.bat" (
  echo [ERROR] 未找到鸿蒙版 Flutter: %FLUTTER_OHOS_HOME%
  exit /b 1
)

set "FLUTTER_HOME=%FLUTTER_OHOS_HOME%"
set "TOOL_HOME=%DEVECO_HOME%"
set "DEVECO_SDK_HOME=%DEVECO_HOME%\sdk\default\openharmony"
set "JAVA_HOME=%DEVECO_HOME%\jbr"

REM 国内镜像加速
set "PUB_HOSTED_URL=https://pub.flutter-io.cn"
set "FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn"
set "FLUTTER_GIT_URL=https://gitcode.com/openharmony-sig/flutter_flutter.git"

set "PATH=%FLUTTER_HOME%\bin;%DEVECO_HOME%\tools\ohpm\bin;%DEVECO_HOME%\tools\hvigor\bin;%DEVECO_HOME%\tools\node;%DEVECO_HOME%\sdk\default\openharmony\toolchains;%JAVA_HOME%\bin;%PATH%"

echo === 环境检查 ===
call "%FLUTTER_HOME%\bin\flutter.bat" config --ohos-sdk "%DEVECO_SDK_HOME%"
call "%FLUTTER_HOME%\bin\flutter.bat" doctor -v

echo.
echo === 构建 HAP (%MODE%) ===
pushd "%~dp0.."
call "%FLUTTER_HOME%\bin\flutter.bat" pub get
if "%MODE%"=="release" (
  call "%FLUTTER_HOME%\bin\flutter.bat" build hap --release
) else (
  call "%FLUTTER_HOME%\bin\flutter.bat" build hap --debug
)
popd

echo.
echo === 产物 ===
if exist "ohos\entry\build\default\outputs\default\entry-default-signed.hap" (
  echo HAP: ohos\entry\build\default\outputs\default\entry-default-signed.hap
) else (
  echo [WARN] 未找到 signed HAP，检查上方构建日志
)
endlocal
