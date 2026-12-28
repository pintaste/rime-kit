#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="RimeKit"
EXECUTABLE_NAME="RimeKitApp"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
ICON_PATH="$ROOT_DIR/Resources/AppIcon.icns"
INFO_PLIST="$ROOT_DIR/Resources/Info.plist"
FIXTURES_DIR="$ROOT_DIR/fixtures"
ICON_SCRIPT="$ROOT_DIR/scripts/generate-icon.swift"

UNIVERSAL=0
REGEN_ICON=0

usage() {
    cat <<EOF
Usage: $(basename "$0") [--universal] [--regen-icon]

Build and ad-hoc sign build/$APP_NAME.app.

Options:
  --universal   Build a universal binary (arm64 + x86_64) instead of host arch
  --regen-icon  Force regenerating Resources/AppIcon.icns before bundling
  -h, --help    Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --universal)
            UNIVERSAL=1
            shift
            ;;
        --regen-icon)
            REGEN_ICON=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ ! -f "$INFO_PLIST" ]]; then
    echo "Error: missing $INFO_PLIST" >&2
    exit 1
fi

if [[ ! -d "$FIXTURES_DIR" ]]; then
    echo "Error: missing $FIXTURES_DIR" >&2
    exit 1
fi

if [[ "$REGEN_ICON" -eq 1 || ! -f "$ICON_PATH" || "$ICON_SCRIPT" -nt "$ICON_PATH" ]]; then
    echo "==> Generating app icon..."
    swift "$ICON_SCRIPT" "$ICON_PATH"
fi

SWIFT_BUILD_ARGS=(-c release)
if [[ "$UNIVERSAL" -eq 1 ]]; then
    echo "==> Building $EXECUTABLE_NAME (release, universal: arm64 + x86_64)..."
    SWIFT_BUILD_ARGS+=(--arch arm64 --arch x86_64)
else
    echo "==> Building $EXECUTABLE_NAME (release, host arch)..."
fi

(
    cd "$ROOT_DIR"
    swift build "${SWIFT_BUILD_ARGS[@]}"
)

BIN_DIR="$(cd "$ROOT_DIR" && swift build "${SWIFT_BUILD_ARGS[@]}" --show-bin-path)"
BINARY_PATH="$BIN_DIR/$EXECUTABLE_NAME"

if [[ ! -x "$BINARY_PATH" ]]; then
    echo "Error: built executable not found at $BINARY_PATH" >&2
    exit 1
fi

echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources/fixtures"

cp "$BINARY_PATH" "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"
cp "$INFO_PLIST" "$APP_BUNDLE/Contents/Info.plist"
cp "$ICON_PATH" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp -R "$FIXTURES_DIR"/. "$APP_BUNDLE/Contents/Resources/fixtures/"

# Clear extended attributes before ad-hoc signing so codesign never chokes on FinderInfo
/usr/bin/xattr -cr "$APP_BUNDLE" 2>/dev/null || true

echo "==> Ad-hoc signing $APP_BUNDLE..."
/usr/bin/codesign --force --deep --sign - "$APP_BUNDLE"
/usr/bin/codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> Built: $APP_BUNDLE"
