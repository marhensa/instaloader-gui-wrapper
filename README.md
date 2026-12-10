# Instaloader GUI Wrapper

<div align="center">
  <img src="assets/icon.png" alt="Logo" width="128" />
  <br />
  <br />

[![Python 3.10+](https://img.shields.io/badge/python-3.10+-blue.svg)](https://www.python.org/downloads/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![PyQt6](https://img.shields.io/badge/GUI-PyQt6-green.svg)](https://pypi.org/project/PyQt6/)
</div>

A desktop application that provides a user-friendly graphical interface for downloading content from Instagram profiles using the [Instaloader](https://instaloader.github.io/) Python library.

![Screenshot](assets/screenshot-a.jpg)

![Screenshot](assets/screenshot-b.jpg)

## ☕ Support

If you find this tool useful, consider supporting development:

[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20Me-ff5f5f?logo=ko-fi)](https://ko-fi.com/marhensa)

## Features

- **Profile Downloads** - Posts, stories, highlights, and profile pictures
- **Saved Posts** - Download your own saved posts collection with flexible organization
- **Single Content** - Download individual posts, reels, stories, or highlights via URL
- **Anti-Detection** - Highly configurable "Balanced" timing system to mimic human behavior
- **2FA Support** - Full two-factor authentication support
- **Unified Progress** - Overall progress bar for all download modes
- **Enhanced Stop** - Immediate cancellation responsiveness during stays and retries
- **Date Filtering** - Download content within specific date ranges
- **Live Preview** - See downloaded content in real-time
- **Dark Theme** - Modern PyQt6 dark-themed interface

## Quick Start

### Option 1: Run from Source

```bash
# Clone the repository
git clone https://github.com/marhensa/instaloader-gui-wrapper.git
cd instaloader-gui-wrapper

# Create and activate an isolated environment (required on systems that
# protect the system Python, e.g. Ubuntu's externally-managed environment)
uv venv .venv && source .venv/bin/activate
# Windows instead: uv venv .venv && .venv\Scripts\activate

# Install dependencies
uv pip install -r requirements.txt   # or: pip install -r requirements.txt

# Run the application
python run.py
```

### Option 2: Windows & Linux Executables

Download the latest release from [Releases](https://github.com/marhensa/instaloader-gui-wrapper/releases) and run the executable for your platform.

## Usage

1. **Login** - Enter credentials or use a session file
2. **Choose Mode** - Select between **Target Profile**, **Saved Posts**, or **Single Content**
3. **Set Parameters** - Enter the target username or URL, and configure filters like date ranges, stories, or highlights
4. **Set Location** - Choose the download directory
5. **Start** - Click ▶ Start to begin the download process

### Supported URL Formats

| Type | Example URL |
|------|-------------|
| Profile | `instagram.com/username` |
| Post | `instagram.com/p/ABC123` |
| Reel | `instagram.com/reel/ABC123` |
| Story | `instagram.com/stories/username/123456` |
| Highlight | `instagram.com/stories/highlights/123456` |

### Download Structure

**Standard Downloads (Target Profile and Single Post):**
```
downloads/
└── username/
    ├── profile_pic/
    ├── posts/
    ├── stories/
    └── highlights/
```

**Saved Posts Downloads (Default):**
```
downloads/
└── saved_posts/
    ├── username1/
    │   ├── 2024-01-01_UTC.jpg
    │   └── ...
    └── username2/
        └── ...
```

**Saved Posts Downloads (Single Folder):**
```
downloads/
└── saved_posts/
    ├── username1_2024-01-01_UTC.jpg
    ├── username2_2024-01-02_UTC.jpg
    └── ...
```

## Advanced Settings

| Setting | Description | Default |
|---------|-------------|---------|
| Base Delay | Baseline time between requests | 3s |
| Random Jitter | Extra random time to appear human | 2s |
| Story Multiplier | Safety multiplier for stories/highlights | 1.5x |
| Long Pause | Range for random "session" breaks | 10-17s |
| Critical Wait | Recovery time after rate limits | 30min |

## Security

- Passwords are never stored on disk: only timing settings are written to `user-settings/settings.json`, and the password stays in memory for the login attempt.
- Session files are credential-equivalent cookies. Keep them private; on Linux/macOS the app restricts them to owner-only permissions (`0600`) after saving:
  - Windows: `%localappdata%\Instaloader\session-username`
  - Linux/Mac: `~/.config/instaloader/session-username`
- **Delete session files on shared computers!**
- The log file (`instagram_downloader.log`) is written next to the AppImage/executable (falling back to your OS state directory), rotates at 5 MB with 3 backups, and may contain usernames, profile names, and local paths. Redact it before sharing.

## Building from Source

### Windows

```bat
build.bat
# Output: dist/Instaloader-GUI-Wrapper_v.<version>.exe
```

| Command | Result |
|---------|--------|
| `build.bat` | Builds the executable |
| `build.bat --no-pause` | Builds without waiting for a key press (CI/scripts) |
| `build.bat --help` | Shows usage |

The script reads the version from `APP_VERSION` in `src/config/constants.py`, uses `uv pip` when `uv` is available, and falls back to `python -m pip`. Windows and Linux artifacts share the same `_v.<version>` naming.

### Linux

**Requirements**: `python3`, `pip` (or `uv`), `binutils`, `file`, and `fuse-libs` to run appimagetool

```bash
# Install dependencies (Ubuntu/Debian)
sudo apt update && sudo apt install -y python3 python3-pip binutils libfuse2 file

# Install dependencies (Fedora/RHEL)
sudo dnf install -y python3 binutils fuse-libs file

# Build (executable + AppImage)
chmod +x build.sh
./build.sh
```

Build options:

| Command | Result |
|---------|--------|
| `./build.sh` | Builds the executable, then asks whether to create the AppImage |
| `./build.sh --appimage` | Builds executable + AppImage without prompting |
| `./build.sh --no-appimage` | Builds the executable only |
| `./build.sh --help` | Shows usage |

Output:

- `dist/Instaloader-GUI-Wrapper` (Executable)
- `Instaloader-GUI-Wrapper_v.<version>.AppImage` (Portable AppImage; the version comes from `APP_VERSION` in `src/config/constants.py`)

The script uses `uv pip` when `uv` is available and falls back to `python -m pip`. `appimagetool-x86_64.AppImage` is cached in the project root and reused on later builds; if FUSE is unavailable it retries automatically with `APPIMAGE_EXTRACT_AND_RUN=1`.

### Manual Build
```bash
pip install -r requirements.txt pyinstaller
pyinstaller --onefile --windowed --name "Instaloader-GUI-Wrapper" \
    --add-data "icon.ico:." --add-data "assets:assets" run.py
```

## Tests

Unit tests for helper functions (no network required):

```bash
.venv/bin/python -m unittest discover -s tests -v
```

## Project Structure

```
instaloader-gui-wrapper/
├── run.py              # Entry point
├── requirements.txt    # Dependencies
├── build.bat           # Windows build script
├── build.sh            # Linux build script
├── assets/             # Icon and screenshots
├── icon.ico            # Windows icon
├── tests/              # Unit tests (unittest, no network)
├── downloads/          # Downloaded content (created at runtime)
├── user-settings/      # Saved timing settings (created at runtime)
└── src/
    ├── gui/            # UI components
    ├── core/           # Download logic and logging
    └── config/         # Settings and constants
```

## Known Issues

- **Stories/highlights with stock PyPI instaloader**: Instagram now refuses instaloader's legacy stories/highlights queries (`400 feedback_required`). Posts, profile pictures, saved posts, and single posts/reels are unaffected. Workaround for personal builds: the `experimental/patched-stories-build` branch provides opt-in patched-build scripts that build with upstream PR #2801 rebased onto instaloader 4.16.1. Remove that workaround once upstream merges and releases the fix.
- **Login right after sign-in**: Instagram occasionally serves a stub start page without session tokens for a few seconds after a fresh login (`fb_dtsg` token error). The app retries automatically after login; if you see a "session could not be verified" error, wait a minute and retry.

## ⚠️ Disclaimer

This tool is for **personal use only**. Respect Instagram's terms of service and copyright rules. Excessive downloads may trigger rate limiting. The developer is not responsible for misuse.

## License

MIT License © 2026 [@marhensa](https://github.com/marhensa)
