@echo off
title model-precheck Build Script
setlocal EnableDelayedExpansion

set "PROJECT_DIR=%~dp0"
set "PROJECT_ROOT=%PROJECT_DIR:~0,-1%"
set "BUILD_DIR=%PROJECT_DIR%build"
set "DIST_DIR=%PROJECT_DIR%dist"

REM If user requested packaging, forward to package.bat
if /I "%~1"=="package" (
    call "%~dp0package.bat" %2 %3
    exit /b !ERRORLEVEL!
)

REM ============================================================
REM Resolve Qt 5.14.2 x64 (vc143) strictly via Environment Variables
REM Priority:
REM   1. Optional explicit path argument
REM   2. %QTDIR% or %Qt5_DIR% matching 5.14
REM   3. %ThirdPart%\Qt5.14\vc143\x64 or %THIRDPARTY%\Qt5.14\vc143\x64
REM   4. Fallback: %QTDIR% or %Qt5_DIR% without version filter
REM ============================================================
set "QT_DIR="
if not "%~1"=="" if exist "%~1\bin\windeployqt.exe" set "QT_DIR=%~1"
if not defined QT_DIR if defined QTDIR if exist "%QTDIR%\bin\windeployqt.exe" (
    echo %QTDIR% | findstr /I "5.14" >nul && set "QT_DIR=%QTDIR%"
)
if not defined QT_DIR if defined Qt5_DIR if exist "%Qt5_DIR%\bin\windeployqt.exe" (
    echo %Qt5_DIR% | findstr /I "5.14" >nul && set "QT_DIR=%Qt5_DIR%"
)
if not defined QT_DIR if defined ThirdPart if exist "%ThirdPart%\Qt5.14\vc143\x64\bin\windeployqt.exe" set "QT_DIR=%ThirdPart%\Qt5.14\vc143\x64"
if not defined QT_DIR if defined THIRDPARTY if exist "%THIRDPARTY%\Qt5.14\vc143\x64\bin\windeployqt.exe" set "QT_DIR=%THIRDPARTY%\Qt5.14\vc143\x64"
if not defined QT_DIR if defined QTDIR if exist "%QTDIR%\bin\windeployqt.exe" set "QT_DIR=%QTDIR%"
if not defined QT_DIR if defined Qt5_DIR if exist "%Qt5_DIR%\bin\windeployqt.exe" set "QT_DIR=%Qt5_DIR%"

REM Ensure CMake is in PATH (check system PATH first, then standard %ProgramFiles%\CMake)
where cmake.exe >nul 2>nul
if %ERRORLEVEL% neq 0 (
    if exist "%ProgramFiles%\CMake\bin\cmake.exe" set "PATH=%ProgramFiles%\CMake\bin;!PATH!"
    if exist "%ProgramFiles(x86)%\CMake\bin\cmake.exe" set "PATH=%ProgramFiles(x86)%\CMake\bin;!PATH!"
)
if defined QT_DIR set "PATH=%QT_DIR%\bin;!PATH!"

echo ============================================================
echo   model-precheck One-Click Build Script (Qt 5.14 / v143 x64)
echo ============================================================
echo.

if not defined QT_DIR (
    echo [ERROR] Qt 5.14.2 ^(vc143 x64^) installation not found.
    echo Please set environment variable QTDIR or ThirdPart.
    echo Example: set QTDIR=D:\HR\DEV\ThirdParty\Qt5.14\vc143\x64
    exit /b 1
)

REM ============================================================
REM Locate Visual Studio 2022 (17.x) or VS 18 with MSVC v143 toolset
REM Never fall back to VS 2017 (v141) or other toolsets.
REM ============================================================
set "VSWHERE_DIR=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer"
set "VS_GENERATOR="
set "VS_PATH="
set "CMAKE_EXE=cmake.exe"

if not exist "%VSWHERE_DIR%\vswhere.exe" goto :after_vswhere

pushd "%VSWHERE_DIR%"
for /f "usebackq delims=" %%I in (`vswhere.exe -version "[17.0,18.0)" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do (
    set "VS_PATH=%%I"
)
if defined VS_PATH (
    popd
    set "VS_GENERATOR=Visual Studio 17 2022"
    goto :after_vswhere
)

for /f "usebackq delims=" %%I in (`vswhere.exe -version "[18.0,19.0)" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do (
    set "VS_PATH=%%I"
)
popd
if not defined VS_PATH goto :after_vswhere
if exist "%VS_PATH%\MSBuild\Microsoft\VC\v170\Platforms\x64\PlatformToolsets\v143" (
    set "VS_GENERATOR=Visual Studio 18 2026"
    if exist "%VS_PATH%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe" (
        set "CMAKE_EXE=%VS_PATH%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
    )
) else (
    set "VS_PATH="
)

:after_vswhere
if not defined VS_GENERATOR (
    echo [ERROR] Visual Studio 2022 ^(MSVC v143 x64^) toolset not found.
    exit /b 1
)

echo Using Qt        : %QT_DIR%
echo Using Generator : %VS_GENERATOR% (-A x64 -T v143)
echo Using CMake     : %CMAKE_EXE%
echo.

REM Clear stale build cache if generator or toolset changed (e.g. old VS 2017 cache)
if exist "%BUILD_DIR%\CMakeCache.txt" (
    set "CACHE_OK=1"
    findstr /C:"CMAKE_GENERATOR:INTERNAL=%VS_GENERATOR%" "%BUILD_DIR%\CMakeCache.txt" >nul || set "CACHE_OK=0"
    findstr /C:"CMAKE_GENERATOR_TOOLSET:INTERNAL=v143" "%BUILD_DIR%\CMakeCache.txt" >nul || set "CACHE_OK=0"
    if "!CACHE_OK!"=="0" (
        echo [INFO] Removing stale build cache with mismatched generator/toolset...
        rmdir /S /Q "%BUILD_DIR%"
    )
)

echo [1/4] Configuring CMake Project...
"%CMAKE_EXE%" -G "%VS_GENERATOR%" -A x64 -T v143 -S "%PROJECT_ROOT%" -B "%BUILD_DIR%" -DCMAKE_INSTALL_PREFIX="%DIST_DIR%" -DCMAKE_PREFIX_PATH="%QT_DIR%"
if %ERRORLEVEL% neq 0 (
    echo [ERROR] CMake configuration failed!
    exit /b %ERRORLEVEL%
)

echo.
echo [2/4] Building and Installing Release Target...
"%CMAKE_EXE%" --build "%BUILD_DIR%" --config Release --target install
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Build or install failed!
    exit /b %ERRORLEVEL%
)

echo.
echo [3/4] Deploying Qt Runtime Dependencies...
"%QT_DIR%\bin\windeployqt.exe" --qmldir "%PROJECT_DIR%src\qml" "%DIST_DIR%\model-precheck.exe"
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Qt runtime deployment failed!
    exit /b %ERRORLEVEL%
)

echo.
echo [4/4] Copying environment prerequisites (VC++ / Build Tools)...
set "PREREQ_SRC=%PROJECT_DIR%deploy\prerequisites"
set "PREREQ_DST=%DIST_DIR%\prerequisites"
if not exist "%PREREQ_DST%" mkdir "%PREREQ_DST%"
copy /Y "%PREREQ_SRC%\README.md" "%DIST_DIR%\README.md" >nul
copy /Y "%PREREQ_SRC%\README.md" "%PREREQ_DST%\README.md" >nul
copy /Y "%PREREQ_SRC%\install_build_tools.bat" "%PREREQ_DST%\install_build_tools.bat" >nul
if exist "%PREREQ_SRC%\vc_redist.x64.exe" (
    copy /Y "%PREREQ_SRC%\vc_redist.x64.exe" "%PREREQ_DST%\vc_redist.x64.exe" >nul
) else (
    echo [WARN] Missing %PREREQ_SRC%\vc_redist.x64.exe
    echo        Run: powershell -ExecutionPolicy Bypass -File "%PREREQ_SRC%\download_prerequisites.ps1"
)
if exist "%PREREQ_SRC%\vs_BuildTools.exe" (
    copy /Y "%PREREQ_SRC%\vs_BuildTools.exe" "%PREREQ_DST%\vs_BuildTools.exe" >nul
) else (
    echo [WARN] Missing %PREREQ_SRC%\vs_BuildTools.exe
    echo        Run: powershell -ExecutionPolicy Bypass -File "%PREREQ_SRC%\download_prerequisites.ps1"
)

echo.
echo ============================================================
echo   Build Completed Successfully!
echo   Output Executable: %DIST_DIR%\model-precheck.exe
echo   Env README:        %DIST_DIR%\README.md
echo ============================================================
echo.
exit /b 0
