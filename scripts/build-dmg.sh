#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="RimeKit"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
DMG_PATH="$BUILD_DIR/$APP_NAME.dmg"

UNIVERSAL=0
SKIP_BUILD=0

usage() {
    cat <<EOF
Usage: $(basename "$0") [--universal] [--skip-build]

Package build/$APP_NAME.app into a drag-to-Applications DMG at build/$APP_NAME.dmg.

Options:
  --universal   Pass --universal to build-app.sh (arm64 + x86_64)
  --skip-build  Reuse existing build/$APP_NAME.app without rebuilding
  -h, --help    Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --universal)
            UNIVERSAL=1
            shift
            ;;
        --skip-build)
            SKIP_BUILD=1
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

if [[ "$SKIP_BUILD" -eq 0 || ! -d "$APP_BUNDLE" ]]; then
    BUILD_ARGS=()
    if [[ "$UNIVERSAL" -eq 1 ]]; then
        BUILD_ARGS+=(--universal)
    fi
    "$ROOT_DIR/scripts/build-app.sh" "${BUILD_ARGS[@]}"
fi

STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/rime-kit-dmg.XXXXXX")"
cleanup() {
    rm -rf "$STAGING_DIR"
}
trap cleanup EXIT

echo "==> Staging DMG contents..."
/usr/bin/ditto "$APP_BUNDLE" "$STAGING_DIR/$APP_NAME.app"
ln -s /Applications "$STAGING_DIR/Applications"

mkdir -p "$BUILD_DIR"
rm -f "$DMG_PATH"

echo "==> Creating $DMG_PATH..."
/usr/bin/hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH" >/dev/null

echo "==> Built: $DMG_PATH ($(du -h "$DMG_PATH" | awk '{print $1}'))"
