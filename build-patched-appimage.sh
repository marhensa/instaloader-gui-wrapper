#!/bin/bash
# ========================================
# build-patched-appimage.sh (UNTRACKED personal script - not part of repo)
# ========================================
# Builds a WORKING AppImage using instaloader 4.16.1 + PR #2801 patch
# (stories/highlights migration to api/graphql), rebased onto 4.16.1.
#
# requirements.txt and build.sh stay on PyPI; this script only swaps the
# local venv install and renames the output to *-patched.AppImage.
# When upstream merges #2801 and releases it, delete this script and
# just use ./build.sh --appimage.
#
# Usage: ./build-patched-appimage.sh
# Env:   IL_PATCHED_SRC  patched instaloader clone dir
#        (default /tmp/opencode/il-pr-test/repo)
# ========================================

set -euo pipefail

APP_NAME="Instaloader-GUI-Wrapper"
BASE_COMMIT="1edcfb4"
PATCH_URL="https://github.com/instaloader/instaloader/pull/2801.diff"
SRC_DIR="${IL_PATCHED_SRC:-/tmp/opencode/il-pr-test/repo}"
PATCH_FILE="$(dirname "$SRC_DIR")/pr2801.diff"
OUT_DIR="patched-build"

cd "$(dirname "$0")"

APP_VERSION="$(sed -n 's/^APP_VERSION *= *"\([^"]*\)".*/\1/p' src/config/constants.py 2>/dev/null | head -n1 || true)"
[ -n "$APP_VERSION" ] || APP_VERSION="unknown"
OUT="${APP_NAME}_v.${APP_VERSION}.AppImage"
PATCHED_OUT="${OUT%.AppImage}-patched.AppImage"
PYPI_KEEP="${OUT%.AppImage}-pypi.AppImage"

mkdir -p "$OUT_DIR"

echo "========================================"
echo "Preparing patched instaloader (PR #2801 on ${BASE_COMMIT})"
echo "========================================"

if [ ! -d "$SRC_DIR/.git" ]; then
    echo "Cloning instaloader..."
    mkdir -p "$(dirname "$SRC_DIR")"
    rm -rf "$SRC_DIR"
    git clone https://github.com/instaloader/instaloader.git "$SRC_DIR"
    git -C "$SRC_DIR" checkout "$BASE_COMMIT"
fi

if ! grep -q "PolarisStoriesV3TrayContainerQuery" "$SRC_DIR/instaloader/instaloader.py" 2>/dev/null; then
    echo "Applying PR #2801 patch..."
    curl -fsSL -o "$PATCH_FILE" "$PATCH_URL"
    git -C "$SRC_DIR" apply "$PATCH_FILE"
fi

echo "Installing patched instaloader into local venv..."
if command -v uv >/dev/null 2>&1; then
    uv pip install --python .venv/bin/python --no-deps --reinstall-package instaloader "$SRC_DIR"
else
    .venv/bin/python -m pip install --force-reinstall --no-deps "$SRC_DIR"
fi

SITE_PACKAGES="$(.venv/bin/python -c 'import instaloader, os; print(os.path.dirname(instaloader.__file__))')"
if grep -q "PolarisStoriesV3TrayContainerQuery" "$SITE_PACKAGES/instaloader.py"; then
    echo "Verified: patched instaloader in venv"
else
    echo "ERROR: patched query not found in venv instaloader" >&2
    exit 1
fi

# Preserve the previous canonical (PyPI) AppImage before build.sh cleans it
if [ -f "$OUT" ]; then
    cp -f "$OUT" "$OUT_DIR/$PYPI_KEEP"
    echo "Preserved PyPI AppImage: $OUT_DIR/$PYPI_KEEP"
fi

echo "========================================"
echo "Building patched AppImage..."
echo "========================================"
./build.sh --appimage

mv -f "$OUT" "$OUT_DIR/$PATCHED_OUT"
echo ""
echo "========================================"
echo "Patched AppImage: $OUT_DIR/$PATCHED_OUT"
sha256sum "$OUT_DIR/$PATCHED_OUT" || true
echo "========================================"
