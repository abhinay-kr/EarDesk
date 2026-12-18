#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="EarDesk"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICONSET_DIR="$DIST_DIR/AppIcon.iconset"

echo "1/4 Compiling ${APP_NAME} (release)..."
cd "$ROOT_DIR"

# If using Command Line Tools without full Xcode, macOS 27 SDK requires SwiftUIMacros plugin from Xcode.
# Automatically fall back to MacOSX26.5.sdk when present for seamless standalone SwiftUI builds.
BUILD_SDK=""
if [[ -z "${SDKROOT:-}" ]] && [[ ! -d "/Applications/Xcode.app" ]]; then
    if [[ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]]; then
        BUILD_SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
        echo "   Using SDK: $BUILD_SDK"
    fi
fi

if [[ -n "$BUILD_SDK" ]]; then
    SDKROOT="$BUILD_SDK" swift build -c release
    BIN_PATH="$(SDKROOT="$BUILD_SDK" swift build -c release --show-bin-path)/${APP_NAME}"
else
    swift build -c release
    BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"
fi
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "2/4 Generating Apple-style macOS AppIcon.icns..."
mkdir -p "$DIST_DIR"
swift "$ROOT_DIR/Scripts/generate_icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$DIST_DIR/AppIcon.icns"
rm -rf "$ICONSET_DIR"

echo "3/4 Assembling standalone ${APP_NAME}.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/${APP_NAME}"
chmod +x "$MACOS_DIR/${APP_NAME}"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$DIST_DIR/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
rm -f "$DIST_DIR/AppIcon.icns"

echo "4/4 Signing ${APP_NAME}.app (ad-hoc local signature)..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo ""
echo "Built standalone macOS app successfully:"
echo "  $APP_BUNDLE"
echo ""
echo "Launch with: open \"$APP_BUNDLE\""
echo "Or install to Applications: cp -R \"$APP_BUNDLE\" /Applications/"
