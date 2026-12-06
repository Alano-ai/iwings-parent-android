#!/usr/bin/env bash
# One-time (or repair) provisioner for JDK 17 + Android SDK on Windows/Git Bash.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-$ROOT/.toolchain}"
JDK_DIR="${JDK_DIR:-$TOOLCHAIN_DIR/jdk-17}"
SDK_DIR="${SDK_DIR:-$TOOLCHAIN_DIR/sdk}"
DL_DIR="$TOOLCHAIN_DIR/downloads"
BUILD_TOOLS_VERSION="34.0.0"
PLATFORM="android-34"

mkdir -p "$DL_DIR"

download() {
    local url="$1"
    local out="$2"
    if [ -s "$out" ]; then
        echo "==> Using cached $(basename "$out")"
        return
    fi
    echo "==> Downloading $url"
    curl -L --fail --retry 3 --progress-bar -o "$out.part" "$url"
    mv "$out.part" "$out"
}

extract_zip() {
    local zip="$1"
    local dest="$2"
    mkdir -p "$dest"
    unzip -q -o "$zip" -d "$dest"
}

if [ ! -x "$JDK_DIR/bin/java.exe" ]; then
    JDK_ZIP="$DL_DIR/openjdk17.zip"
    download "https://api.adoptium.net/v3/binary/latest/17/ga/windows/x64/jdk/hotspot/normal/eclipse" "$JDK_ZIP"
    TMP="$TOOLCHAIN_DIR/tmp-jdk"
    rm -rf "$TMP"
    mkdir -p "$TMP"
    extract_zip "$JDK_ZIP" "$TMP"
    EXTRACTED="$(find "$TMP" -maxdepth 1 -mindepth 1 -type d | head -n 1)"
    if [ -z "$EXTRACTED" ]; then
        echo "ERROR: JDK archive extraction failed" >&2
        exit 1
    fi
    rm -rf "$JDK_DIR"
    mv "$EXTRACTED" "$JDK_DIR"
    rm -rf "$TMP"
fi
echo "==> JDK 17: $JDK_DIR"

export JAVA_HOME
JAVA_HOME="$(cygpath -w "$JDK_DIR")"
export PATH="$JDK_DIR/bin:$PATH"

SDKMANAGER="$SDK_DIR/cmdline-tools/latest/bin/sdkmanager.bat"
if [ ! -f "$SDKMANAGER" ]; then
    CMD_ZIP="$DL_DIR/cmdline-tools.zip"
    download "https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip" "$CMD_ZIP"
    TMP="$TOOLCHAIN_DIR/tmp-cmdline"
    rm -rf "$TMP"
    mkdir -p "$TMP"
    extract_zip "$CMD_ZIP" "$TMP"
    if [ ! -d "$TMP/cmdline-tools" ]; then
        echo "ERROR: commandline-tools archive extraction failed" >&2
        exit 1
    fi
    mkdir -p "$SDK_DIR/cmdline-tools"
    rm -rf "$SDK_DIR/cmdline-tools/latest"
    mv "$TMP/cmdline-tools" "$SDK_DIR/cmdline-tools/latest"
    rm -rf "$TMP"
fi

if [ ! -f "$SDK_DIR/platforms/$PLATFORM/android.jar" ] \
        || [ ! -x "$SDK_DIR/build-tools/$BUILD_TOOLS_VERSION/aapt2.exe" ] \
        || [ ! -x "$SDK_DIR/platform-tools/adb.exe" ]; then
    echo "==> Accepting Android SDK licenses"
    set +o pipefail
    yes | "$SDKMANAGER" --sdk_root="$(cygpath -w "$SDK_DIR")" --licenses >/dev/null
    LICENSE_STATUS=${PIPESTATUS[1]}
    set -o pipefail
    if [ "$LICENSE_STATUS" -ne 0 ]; then
        echo "ERROR: failed to accept Android SDK licenses" >&2
        exit 1
    fi
    echo "==> Installing SDK packages (platforms;android-34, build-tools;34.0.0, platform-tools)"
    set +o pipefail
    yes | "$SDKMANAGER" --sdk_root="$(cygpath -w "$SDK_DIR")" \
        "platforms;$PLATFORM" "build-tools;$BUILD_TOOLS_VERSION" "platform-tools"
    INSTALL_STATUS=${PIPESTATUS[1]}
    set -o pipefail
    if [ "$INSTALL_STATUS" -ne 0 ]; then
        echo "ERROR: failed to install Android SDK packages" >&2
        exit 1
    fi
fi

if [ ! -f "$SDK_DIR/platforms/$PLATFORM/android.jar" ]; then
    echo "ERROR: Android platform $PLATFORM was not installed" >&2
    exit 1
fi
if [ ! -x "$SDK_DIR/build-tools/$BUILD_TOOLS_VERSION/aapt2.exe" ]; then
    echo "ERROR: build-tools $BUILD_TOOLS_VERSION was not installed" >&2
    exit 1
fi

echo "==> Toolchain ready under $TOOLCHAIN_DIR"
