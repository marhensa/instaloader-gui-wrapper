@echo off
setlocal enabledelayedexpansion

REM ========================================
REM Instaloader GUI Wrapper - Windows build
REM ========================================
REM Usage:
REM   build.bat                Build the executable
REM   build.bat --no-pause     Build and exit without waiting for a key press
REM   build.bat --help         Show this help
REM
REM Notes:
REM   - Uses uv when available, falls back to python -m pip.
REM   - The app version is read from src\config\constants.py (APP_VERSION).
REM   - Output name matches the Linux build: <app>_v.<version>.exe
REM ========================================

set "APP_NAME=Instaloader-GUI-Wrapper"
set "NO_PAUSE="

:parse_args
if "%~1"=="" goto args_done
if /i "%~1"=="--help" goto usage
if /i "%~1"=="-h" goto usage
if /i "%~1"=="/?" goto usage
if /i "%~1"=="--no-pause" (
    set "NO_PAUSE=1"
    shift
    goto parse_args
)
echo [ERROR] Unknown option: %~1
echo.
goto usage_error

:args_done

cd /d "%~dp0"

REM Read version from the source tree (single source of truth)
set "APP_VERSION=unknown"
for /f "tokens=2 delims== " %%v in ('findstr /b /c:"APP_VERSION" "src\config\constants.py" 2^>nul') do (
    if "!APP_VERSION!"=="unknown" set "APP_VERSION=%%v"
)
set APP_VERSION=%APP_VERSION:"=%
if "%APP_VERSION%"=="" set "APP_VERSION=unknown"

REM Output/executable name follows the same convention as the AppImage
if "%APP_VERSION%"=="unknown" (
    set "BUILD_NAME=%APP_NAME%"
) else (
    set "BUILD_NAME=%APP_NAME%_v.%APP_VERSION%"
)

echo ========================================
echo Cleaning up previous builds...
echo ========================================
if exist build rd /s /q build
if exist dist rd /s /q dist
if exist *.spec del /q *.spec
echo Done.

echo ========================================
echo Building %BUILD_NAME%
echo ========================================

REM Activate virtual environment if exists
if exist ".venv\Scripts\activate.bat" (
    call ".venv\Scripts\activate.bat"
) else if exist "venv\Scripts\activate.bat" (
    call "venv\Scripts\activate.bat"
) else (
    echo [WARNING] No virtual environment found, using system Python.
)

REM Prefer uv for package installs; fall back to pip
set "PIP=python -m pip"
where uv >nul 2>&1
if not errorlevel 1 set "PIP=uv pip"

python -c "import PyInstaller" >nul 2>&1
if errorlevel 1 (
    echo Installing build dependencies...
    %PIP% install -r requirements.txt pyinstaller
    if errorlevel 1 (
        echo [ERROR] Failed to install build dependencies.
        goto fail
    )
)

REM Prepare data bundling arguments
set "DATA_ARGS="
if exist "icon.ico" set DATA_ARGS=%DATA_ARGS% --add-data "icon.ico;."
if exist "assets" set DATA_ARGS=%DATA_ARGS% --add-data "assets;assets"

REM Build the executable
echo Building executable...
if exist "icon.ico" (
    pyinstaller --noconfirm --clean --onefile --windowed --name "%BUILD_NAME%" --icon=icon.ico %DATA_ARGS% run.py
) else (
    echo Note: icon.ico not found, building without custom icon
    pyinstaller --noconfirm --clean --onefile --windowed --name "%BUILD_NAME%" %DATA_ARGS% run.py
)

if errorlevel 1 goto fail

if not exist "dist\%BUILD_NAME%.exe" (
    echo [ERROR] Executable not found after build.
    goto fail
)

echo.
echo ========================================
echo Build complete!
echo Executable: dist\%BUILD_NAME%.exe
echo ========================================
if not defined NO_PAUSE pause
exit /b 0

:fail
echo.
echo ========================================
echo [ERROR] Build failed!
echo ========================================
if not defined NO_PAUSE pause
exit /b 1

:usage
echo Usage:
echo   build.bat                Build %APP_NAME%_v.^<version^>.exe
echo   build.bat --no-pause     Build and exit without waiting for a key press
echo   build.bat --help         Show this help
echo.
echo The output name and version come from src\config\constants.py (APP_VERSION).
if not defined NO_PAUSE pause
exit /b 0

:usage_error
if not defined NO_PAUSE pause
exit /b 2
