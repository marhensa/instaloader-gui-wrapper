#!/bin/bash
# ========================================
# Instaloader GUI Wrapper - Linux build
# ========================================
# Usage:
#   ./build.sh                  Build executable, then ask about the AppImage
#   ./build.sh --appimage       Build executable + AppImage (no prompt)
#   ./build.sh --no-appimage    Build executable only
#   ./build.sh --help           Show this help
#
# Notes:
#   - Uses uv when available, falls back to python -m pip.
#   - The app version is read from src/config/constants.py (APP_VERSION).
#   - appimagetool-*.AppImage is kept between builds (never deleted).
# ========================================

set -euo pipefail

APP_NAME="Instaloader-GUI-Wrapper"
APPIMAGETOOL="appimagetool-x86_64.AppImage"
APPDIR="$APP_NAME.AppDir"

cd "$(dirname "$0")"

usage() {
    sed -n '/^# Usage:/,/^# ===/p' "$0" | grep -v '^# ===' | sed 's/^#\{1,\} \{0,1\}//'
}

WITH_APPIMAGE="ask"
for arg in "$@"; do
    case "$arg" in
        --appimage)    WITH_APPIMAGE="yes" ;;
        --no-appimage) WITH_APPIMAGE="no" ;;
        -h|--help)     usage; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; usage >&2; exit 2 ;;
    esac
done

# --- app version (single source of truth: src/config/constants.py) ---
APP_VERSION="$(sed -n 's/^APP_VERSION *= *"\([^"]*\)".*/\1/p' src/config/constants.py 2>/dev/null | head -n1 || true)"
[ -n "$APP_VERSION" ] || APP_VERSION="unknown"
OUTPUT_APPIMAGE="${APP_NAME}_v.${APP_VERSION}.AppImage"

echo "========================================"
echo "Cleaning up previous builds..."
echo "========================================"
rm -rf build dist "$APPDIR"
rm -f "${APP_NAME}"*.AppImage
echo "Done."

echo "========================================"
echo "Building ${APP_NAME} v${APP_VERSION}"
echo "========================================"

# Activate virtual environment if present
if [ -d ".venv" ]; then
    # shellcheck disable=SC1091
    source .venv/bin/activate
elif [ -d "venv" ]; then
    # shellcheck disable=SC1091
    source venv/bin/activate
fi

# Prefer uv for package installs; fall back to pip
if command -v uv >/dev/null 2>&1; then
    PIP=(uv pip)
else
    PIP=(python -m pip)
fi

if ! python -c "import PyInstaller" >/dev/null 2>&1; then
    echo "Installing build dependencies..."
    "${PIP[@]}" install -r requirements.txt pyinstaller
fi

# Prepare data bundling arguments
DATA_ARGS=()
if [ -f "icon.ico" ]; then
    DATA_ARGS+=(--add-data "icon.ico:.")
fi
if [ -d "assets" ]; then
    DATA_ARGS+=(--add-data "assets:assets")
fi

pyinstaller --noconfirm --clean --onefile --windowed \
    --name "$APP_NAME" "${DATA_ARGS[@]}" run.py

echo ""
echo "========================================"
echo "PyInstaller build complete!"
echo "Executable: dist/$APP_NAME"
echo "========================================"

# Ask about the AppImage only when attached to a terminal
if [ "$WITH_APPIMAGE" = "ask" ]; then
    if [ -t 0 ]; then
        read -r -p "Create AppImage? (y/n): " answer
        case "$answer" in
            y|Y|yes|YES) WITH_APPIMAGE="yes" ;;
            *)           WITH_APPIMAGE="no" ;;
        esac
    else
        echo "Non-interactive shell: building the AppImage (use --no-appimage to skip)."
        WITH_APPIMAGE="yes"
    fi
fi

if [ "$WITH_APPIMAGE" = "no" ]; then
    echo "Skipping AppImage creation."
    exit 0
fi

echo ""
echo "Creating AppImage..."
rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/bin"
mkdir -p "$APPDIR/usr/share/applications"
mkdir -p "$APPDIR/usr/share/icons/hicolor/256x256/apps"

cp "dist/$APP_NAME" "$APPDIR/usr/bin/"

cat > "$APPDIR/usr/share/applications/instaloader-gui-wrapper.desktop" << 'DESKTOP_EOF'
[Desktop Entry]
Name=Instaloader GUI Wrapper
Exec=Instaloader-GUI-Wrapper
Icon=instaloader-gui-wrapper
Type=Application
Categories=Network;FileTransfer;
Comment=Download Instagram content with a GUI
StartupWMClass=instaloader-gui-wrapper
DESKTOP_EOF
cp "$APPDIR/usr/share/applications/instaloader-gui-wrapper.desktop" "$APPDIR/"

if [ -f "assets/icon.png" ]; then
    cp assets/icon.png "$APPDIR/usr/share/icons/hicolor/256x256/apps/instaloader-gui-wrapper.png"
    cp assets/icon.png "$APPDIR/instaloader-gui-wrapper.png"
else
    echo "Warning: assets/icon.png not found, using placeholder icon."
    echo "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==" \
        | base64 -d > "$APPDIR/instaloader-gui-wrapper.png"
fi

cat > "$APPDIR/AppRun" << 'APPRUN_EOF'
#!/bin/bash
SELF=$(readlink -f "$0")
HERE=${SELF%/*}
exec "${HERE}/usr/bin/Instaloader-GUI-Wrapper" "$@"
APPRUN_EOF
chmod +x "$APPDIR/AppRun"

# Fetch appimagetool only when missing; keep it between builds
if [ ! -x "$APPIMAGETOOL" ]; then
    echo "Downloading appimagetool..."
    URL="https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage"
    if command -v curl >/dev/null 2>&1; then
        curl -fL -o "$APPIMAGETOOL" "$URL"
    else
        wget -q -O "$APPIMAGETOOL" "$URL"
    fi
    chmod +x "$APPIMAGETOOL"
fi

export ARCH=x86_64
if ! "./$APPIMAGETOOL" "$APPDIR" "$OUTPUT_APPIMAGE"; then
    echo "appimagetool failed, retrying without FUSE..."
    APPIMAGE_EXTRACT_AND_RUN=1 "./$APPIMAGETOOL" "$APPDIR" "$OUTPUT_APPIMAGE"
fi

rm -rf "$APPDIR"

echo ""
echo "========================================"
echo "AppImage created!"
echo "File: $OUTPUT_APPIMAGE"
echo "========================================"
