@echo off
setlocal enabledelayedexpansion

REM ========================================
REM build-patched.bat (UNTRACKED personal script - not part of repo)
REM ========================================
REM Builds a WORKING exe using instaloader 4.16.1 + PR #2801 patch
REM (stories/highlights migration to api/graphql), rebased onto 4.16.1.
REM
REM requirements.txt and build.bat stay on PyPI; this script only swaps
REM the local venv install and copies the output to *-patched.exe.
REM When upstream merges #2801 and releases it, delete this script and
REM just use build.bat.
REM
REM Requires: git, curl.exe (Win10+) or PowerShell fallback, uv (optional)
REM Env: IL_PATCHED_SRC  patched instaloader clone dir
REM      (default %TEMP%\instaloader-pr2801\repo)
REM ========================================

set "APP_NAME=Instaloader-GUI-Wrapper"
set "BASE_COMMIT=1edcfb4"
set "PATCH_URL=https://github.com/instaloader/instaloader/pull/2801.diff"
if defined IL_PATCHED_SRC (
    set "SRC_DIR=%IL_PATCHED_SRC%"
) else (
    set "SRC_DIR=%TEMP%\instaloader-pr2801\repo"
)
set "PATCH_FILE=%TEMP%\instaloader-pr2801\pr2801.diff"
set "OUT_DIR=patched-build"

cd /d "%~dp0"

REM Read version (same parsing as build.bat)
set "APP_VERSION=unknown"
for /f "tokens=2 delims== " %%v in ('findstr /b /c:"APP_VERSION" "src\config\constants.py" 2^>nul') do (
    if "!APP_VERSION!"=="unknown" set "APP_VERSION=%%v"
)
set APP_VERSION=%APP_VERSION:"=%
if "%APP_VERSION%"=="" set "APP_VERSION=unknown"

if "%APP_VERSION%"=="unknown" (
    set "BUILD_NAME=%APP_NAME%"
) else (
    set "BUILD_NAME=%APP_NAME%_v.%APP_VERSION%"
)

if not exist "%OUT_DIR%" mkdir "%OUT_DIR%"

echo ========================================
echo Preparing patched instaloader (PR #2801 on %BASE_COMMIT%)
echo ========================================

if not exist "%SRC_DIR%\.git" (
    echo Cloning instaloader...
    if exist "%SRC_DIR%" rd /s /q "%SRC_DIR%"
    git clone https://github.com/instaloader/instaloader.git "%SRC_DIR%"
    if errorlevel 1 goto fail
    git -C "%SRC_DIR%" checkout %BASE_COMMIT%
    if errorlevel 1 goto fail
)

findstr /c:"PolarisStoriesV3TrayContainerQuery" "%SRC_DIR%\instaloader\instaloader.py" >nul 2>&1
if errorlevel 1 (
    echo Applying PR #2801 patch...
    if not exist "%TEMP%\instaloader-pr2801" mkdir "%TEMP%\instaloader-pr2801"
    curl -fsSL -o "%PATCH_FILE%" "%PATCH_URL%"
    if errorlevel 1 powershell -NoProfile -Command "Invoke-WebRequest -Uri '%PATCH_URL%' -OutFile '%PATCH_FILE%'"
    if errorlevel 1 goto fail
    git -C "%SRC_DIR%" apply "%PATCH_FILE%"
    if errorlevel 1 goto fail
)

echo Installing patched instaloader into local venv...
if exist ".venv\Scripts\activate.bat" (
    call ".venv\Scripts\activate.bat"
) else if exist "venv\Scripts\activate.bat" (
    call "venv\Scripts\activate.bat"
)
where uv >nul 2>&1
if not errorlevel 1 (
    uv pip install --python .venv\Scripts\python.exe --no-deps --reinstall-package instaloader "%SRC_DIR%"
) else (
    python -m pip install --force-reinstall --no-deps "%SRC_DIR%"
)
if errorlevel 1 goto fail

findstr /c:"PolarisStoriesV3TrayContainerQuery" ".venv\Lib\site-packages\instaloader\instaloader.py" >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Patched query not found in venv instaloader.
    goto fail
)
echo Verified: patched instaloader in venv

REM Preserve previous canonical (PyPI) exe before build.bat cleans dist
if exist "dist\%BUILD_NAME%.exe" copy /y "dist\%BUILD_NAME%.exe" "%OUT_DIR%\%BUILD_NAME%-pypi.exe" >nul

echo ========================================
echo Building patched exe...
echo ========================================
call build.bat --no-pause
if errorlevel 1 goto fail

if not exist "dist\%BUILD_NAME%.exe" (
    echo [ERROR] Exe not found after build.
    goto fail
)

copy /y "dist\%BUILD_NAME%.exe" "%OUT_DIR%\%BUILD_NAME%-patched.exe" >nul

echo.
echo ========================================
echo Patched exe: %OUT_DIR%\%BUILD_NAME%-patched.exe
echo ========================================
exit /b 0

:fail
echo.
echo ========================================
echo [ERROR] Patched build failed.
echo ========================================
pause
exit /b 1
