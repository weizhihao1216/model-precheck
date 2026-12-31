@echo off
title model-precheck Packaging Script
setlocal EnableDelayedExpansion

set "PROJECT_DIR=%~dp0"
set "PROJECT_ROOT=%PROJECT_DIR:~0,-1%"
set "DIST_ROOT=%PROJECT_DIR%dist"
set "APP_CODE=model-precheck"
set "APP_VERSION=v1.0.0"
set "APP_PLATFORM=windows"
set "PACKAGE_NAME=%APP_CODE%_%APP_VERSION%_%APP_PLATFORM%"

echo ============================================================
echo   %APP_CODE% Packaging Script (%PACKAGE_NAME%)
echo ============================================================
echo.

REM 1. Ensure CMake is in PATH (check system PATH first, then standard %ProgramFiles%\CMake)
where cmake.exe >nul 2>nul
if %ERRORLEVEL% neq 0 (
    if exist "%ProgramFiles%\CMake\bin\cmake.exe" set "PATH=%ProgramFiles%\CMake\bin;!PATH!"
    if exist "%ProgramFiles(x86)%\CMake\bin\cmake.exe" set "PATH=%ProgramFiles(x86)%\CMake\bin;!PATH!"
)

REM 2. Discover Qt 5.14.2 x64 (vc143) strictly via Environment Variables (NO hardcoded paths)
REM Priority:
REM   1. Optional explicit path argument
REM   2. %QTDIR% or %Qt5_DIR% matching 5.14
REM   3. %ThirdPart%\Qt5.14\vc143\x64 or %THIRDPARTY%\Qt5.14\vc143\x64
REM   4. Fallback: %QTDIR% or %Qt5_DIR% without version filter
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

if not defined QT_DIR (
    echo [ERROR] Qt 5.14.2 ^(vc143 x64^) installation not found. Please set %%QTDIR%% or %%ThirdPart%%.
    exit /b 1
)

REM 3. Locate Visual Studio 2022 (17.x) or VS 18 with MSVC v143 toolset
set "VSWHERE_DIR=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer"
set "VS_GENERATOR="
set "VS_PATH="
set "CMAKE_EXE=cmake.exe"
set "CTEST_EXE=ctest.exe"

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
        set "CTEST_EXE=%VS_PATH%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\ctest.exe"
    )
) else (
    set "VS_PATH="
)

:after_vswhere
if not defined VS_GENERATOR (
    echo [ERROR] Visual Studio 2022 ^(MSVC v143 x64^) toolset not found.
    exit /b 1
)

echo Qt Path       : %QT_DIR%
echo Package Name  : %PACKAGE_NAME%
echo Output Dir    : %DIST_ROOT%
echo Target Base   : Visual Studio 2022 (MSVC v143 x64) / Qt 5.14.2 (x64)
echo Generator     : %VS_GENERATOR% (-A x64 -T v143)
echo CMake         : %CMAKE_EXE%
echo.

REM 4. Prepare dist directory without wiping unrelated files (e.g. Excel specs)
if not exist "%DIST_ROOT%" mkdir "%DIST_ROOT%"

set "PKG_DIR=%DIST_ROOT%\%PACKAGE_NAME%"
set "PKG_ZIP=%DIST_ROOT%\%PACKAGE_NAME%.zip"
set "BUILD_DIR=%PROJECT_DIR%build_pkg"

if exist "%PKG_DIR%" (
    echo [0/6] Cleaning previous package directory...
    rmdir /S /Q "%PKG_DIR%"
)
if exist "%PKG_ZIP%" del /F /Q "%PKG_ZIP%"
mkdir "%PKG_DIR%"

REM Clear stale build cache if generator or toolset changed (e.g. old VS 2017 cache)
if exist "%BUILD_DIR%\CMakeCache.txt" (
    set "CACHE_OK=1"
    findstr /C:"CMAKE_GENERATOR:INTERNAL=%VS_GENERATOR%" "%BUILD_DIR%\CMakeCache.txt" >nul || set "CACHE_OK=0"
    findstr /C:"CMAKE_GENERATOR_TOOLSET:INTERNAL=v143" "%BUILD_DIR%\CMakeCache.txt" >nul || set "CACHE_OK=0"
    if "!CACHE_OK!"=="0" (
        echo [INFO] Removing stale build_pkg cache with mismatched generator/toolset...
        rmdir /S /Q "%BUILD_DIR%"
    )
)

echo [1/7] Configuring CMake (MSVC v143 x64 / Qt 5.14.2)...
set "QTDIR=%QT_DIR%"
set "PATH=%QT_DIR%\bin;%PATH%"

"%CMAKE_EXE%" -G "%VS_GENERATOR%" -A x64 -T v143 -S "%PROJECT_ROOT%" -B "%BUILD_DIR%" -DCMAKE_INSTALL_PREFIX="%PKG_DIR%" -DCMAKE_PREFIX_PATH="%QT_DIR%"
if %ERRORLEVEL% neq 0 (
    echo [ERROR] CMake configure failed
    exit /b 1
)

echo [2/7] Building Release target and installing...
"%CMAKE_EXE%" --build "%BUILD_DIR%" --config Release --target install
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Build failed
    exit /b 1
)

echo [3/7] Running automated CTest quality gate...
"%CMAKE_EXE%" --build "%BUILD_DIR%" --config Release --target CoreUnitTests StaticPrecheckSmoke SampleModelsMatrix -- /m
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Test targets build failed! Aborting package creation.
    exit /b 1
)
"%CTEST_EXE%" --test-dir "%BUILD_DIR%" -C Release --output-on-failure
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Automated tests failed! Aborting package creation.
    exit /b 1
)

echo [4/7] Deploying runtime dependencies (optimized, excluding debug/translations/opengl-sw)...
"%QT_DIR%\bin\windeployqt.exe" --release --no-translations --no-opengl-sw --no-virtualkeyboard --qmldir "%PROJECT_DIR%src\qml" "%PKG_DIR%\model-precheck.exe"
if %ERRORLEVEL% neq 0 (
    echo [ERROR] windeployqt failed
    exit /b 1
)

REM Strip development/unused tooling and redundant styles
echo [4.1/7] Cleaning development tooling and unused styles...
if exist "%PKG_DIR%\qmltooling" rmdir /S /Q "%PKG_DIR%\qmltooling"
if exist "%PKG_DIR%\bearer" rmdir /S /Q "%PKG_DIR%\bearer"
if exist "%PKG_DIR%\QtQuick\Controls.2\Imagine" rmdir /S /Q "%PKG_DIR%\QtQuick\Controls.2\Imagine"
if exist "%PKG_DIR%\QtQuick\Controls.2\Material" rmdir /S /Q "%PKG_DIR%\QtQuick\Controls.2\Material"
if exist "%PKG_DIR%\QtQuick\Controls.2\Universal" rmdir /S /Q "%PKG_DIR%\QtQuick\Controls.2\Universal"
for %%F in (qicns.dll qtga.dll qwbmp.dll qtiff.dll qwebp.dll) do (
    if exist "%PKG_DIR%\imageformats\%%F" del /F /Q "%PKG_DIR%\imageformats\%%F"
)

echo [5/7] Copying prerequisites and sample models...
set "PREREQ_SRC=%PROJECT_DIR%deploy\prerequisites"
set "PREREQ_DST=%PKG_DIR%\prerequisites"
if not exist "%PREREQ_DST%" mkdir "%PREREQ_DST%"
copy /Y "%PREREQ_SRC%\README.md" "%PKG_DIR%\README.md" >nul
copy /Y "%PREREQ_SRC%\README.md" "%PREREQ_DST%\README.md" >nul
copy /Y "%PREREQ_SRC%\install_build_tools.bat" "%PREREQ_DST%\install_build_tools.bat" >nul
copy /Y "%PREREQ_SRC%\download_prerequisites.ps1" "%PREREQ_DST%\download_prerequisites.ps1" >nul
if exist "%PREREQ_SRC%\vc_redist.x64.exe" copy /Y "%PREREQ_SRC%\vc_redist.x64.exe" "%PREREQ_DST%\vc_redist.x64.exe" >nul
if exist "%PREREQ_SRC%\vs_BuildTools.exe" copy /Y "%PREREQ_SRC%\vs_BuildTools.exe" "%PREREQ_DST%\vs_BuildTools.exe" >nul

xcopy /E /I /Y /Q "%PROJECT_DIR%sample_models" "%PKG_DIR%\sample_models" >nul

echo [6/7] Verifying runtime startup smoke test...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$psi = New-Object System.Diagnostics.ProcessStartInfo; $psi.FileName = '%PKG_DIR%\model-precheck.exe'; $psi.WorkingDirectory = '%PKG_DIR%'; $psi.UseShellExecute = $false; $p = [System.Diagnostics.Process]::Start($psi); $exited = $p.WaitForExit(2000); if ($exited) { Write-Host '[ERROR] model-precheck.exe crashed or exited prematurely with code:' $p.ExitCode; exit 1 } else { $p.Kill(); Write-Host '[OK] runtime verification passed.'; exit 0 }"
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Smoke test failed for package! Aborting package creation.
    exit /b 1
)

REM Clean smoke test temporary directory/files before archiving
if exist "%PKG_DIR%\session" rmdir /S /Q "%PKG_DIR%\session"
for /R "%PKG_DIR%\sample_models" %%F in (*__run*.dll) do if exist "%%F" del /F /Q "%%F"

echo [7/7] Creating ZIP archive (%PACKAGE_NAME%.zip)...
if exist "%PKG_ZIP%" del /F /Q "%PKG_ZIP%"
powershell -NoProfile -Command "Compress-Archive -Path '%PKG_DIR%' -DestinationPath '%PKG_ZIP%' -Force"
if %ERRORLEVEL% neq 0 (
    echo [ERROR] ZIP archive creation failed!
    exit /b 1
)
echo [OK] Package Created: %PKG_ZIP%
echo.

echo ============================================================
echo   Packaging Finished Successfully
echo   Output package in: %DIST_ROOT%
echo   - %PKG_DIR%
echo   - %PKG_ZIP%
echo ============================================================
echo.
exit /b 0
