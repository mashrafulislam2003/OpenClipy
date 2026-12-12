#!/usr/bin/env bash
#
# package.sh — build an unsigned, ad-hoc-signed OpenClipy.app and DMG for local
# verification.
#
# This is NOT the production release path. It uses the command-line Swift
# toolchain instead of Xcode, embeds the Swift runtime from the active toolchain,
# and produces a non-notarized artifact. Signed, notarized distribution is
# documented in docs/Release.md and requires a Developer ID certificate.
#
# Exit codes:
#   0  package built and verified
#   1  build or packaging failure
#   2  required tool missing
#   4  invalid usage

set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT_DIR"

OUTPUT_DIR="$ROOT_DIR/build/dist"
STAGING_DIR="$ROOT_DIR/build/package"
APP_NAME="OpenClipy"

usage() {
  cat <<'USAGE'
Usage: scripts/package.sh [options]

Build an unsigned, ad-hoc-signed DMG for local verification.

Options:
  --unsigned         Accepted for clarity; this script only makes unsigned builds.
  --clean            Remove previous package staging before building.
  -h, --help         Show this help.

Output:
  build/dist/OpenClipy-<version>-unsigned.dmg

This artifact is not signed with a Developer ID and is not notarized. Gatekeeper
will block it on other Macs. See docs/Release.md for the signed release process.
USAGE
}

die() {
  local code="$1"
  shift
  printf 'error: %s\n' "$*" >&2
  exit "$code"
}

CLEAN=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --unsigned) shift ;;
    --clean) CLEAN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die 4 "unknown argument: $1 (see --help)" ;;
  esac
done

for tool in xcrun codesign hdiutil plutil ditto shasum; do
  command -v "$tool" >/dev/null 2>&1 || die 2 "required tool missing: $tool"
done

if ! xcrun --sdk macosx --show-sdk-path >/dev/null 2>&1; then
  die 2 "Command Line Tools are unavailable; install Xcode or the CLT."
fi

INFO_PLIST="$ROOT_DIR/OpenClipy/Resources/Info.plist"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$INFO_PLIST")"
BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$INFO_PLIST")"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$INFO_PLIST")"
APP_BUNDLE="$STAGING_DIR/$APP_NAME.app"
DMG_PATH="$OUTPUT_DIR/$APP_NAME-$VERSION-unsigned.dmg"

if [ "$CLEAN" -eq 1 ]; then
  rm -rf "$STAGING_DIR"
fi
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources" "$APP_BUNDLE/Contents/Frameworks" "$OUTPUT_DIR"

printf 'Building %s %s (%s) for x86_64-apple-macos10.13\n' "$APP_NAME" "$VERSION" "$BUILD"

SOURCES=$(find OpenClipy -name '*.swift' | sort)
if [ -z "$SOURCES" ]; then
  die 1 "no Swift sources found under OpenClipy/"
fi

# Build with the Swift 5 language mode, optimized, targeting the 10.13 baseline.
# The app is linked with an rpath into its own Frameworks directory so the
# embedded Swift runtime is preferred over any system copy.
# shellcheck disable=SC2086
xcrun --sdk macosx swiftc \
  -target x86_64-apple-macos10.13 \
  -swift-version 5 \
  -O \
  -module-name OpenClipy \
  -Xlinker -rpath \
  -Xlinker @executable_path/../Frameworks \
  -o "$APP_BUNDLE/Contents/MacOS/$APP_NAME" \
  $SOURCES

cp "$INFO_PLIST" "$APP_BUNDLE/Contents/Info.plist"
printf 'APPL????' > "$APP_BUNDLE/Contents/PkgInfo"

# Embed the Swift runtime dylibs this binary links against.
TOOLCHAIN_SWIFTC="$(xcrun --find swiftc)"
RUNTIME_DIR="$(cd -- "$(dirname "$TOOLCHAIN_SWIFTC")/../lib/swift-5.0/macosx" 2>/dev/null && pwd -P || true)"
if [ -z "$RUNTIME_DIR" ] || [ ! -d "$RUNTIME_DIR" ]; then
  RUNTIME_DIR="$(cd -- "$(dirname "$TOOLCHAIN_SWIFTC")/../lib/swift/macosx" 2>/dev/null && pwd -P || true)"
fi

if [ -n "$RUNTIME_DIR" ] && [ -d "$RUNTIME_DIR" ]; then
  embedded=0
  while IFS= read -r linked; do
    dylib="$(basename "$linked")"
    if [ -f "$RUNTIME_DIR/$dylib" ]; then
      cp "$RUNTIME_DIR/$dylib" "$APP_BUNDLE/Contents/Frameworks/"
      embedded=$((embedded + 1))
    fi
  done < <(otool -L "$APP_BUNDLE/Contents/MacOS/$APP_NAME" | awk '/@rpath\/libswift/ {print $1}')

  printf 'Embedded Swift runtime libraries: %d\n' "$embedded"
  if [ "$embedded" -eq 0 ]; then
    printf 'warning: no Swift runtime libraries were embedded; the artifact relies on the host OS.\n' >&2
  fi
else
  printf 'warning: Swift runtime directory not found; the artifact relies on the host OS.\n' >&2
fi

# Ad-hoc signature. This satisfies codesign integrity checks but not Gatekeeper
# distribution requirements.
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"
printf 'Ad-hoc signature verified.\n'

if spctl --assess --type execute "$APP_BUNDLE" >/dev/null 2>&1; then
  printf 'note: spctl accepted the app; expected only on permissive local setups.\n'
else
  printf 'note: spctl rejects the unsigned build, as expected.\n'
fi

# Build a simple drag-to-Applications disk image.
DMG_ROOT="$STAGING_DIR/dmg"
rm -rf "$DMG_ROOT"
mkdir -p "$DMG_ROOT"
ditto "$APP_BUNDLE" "$DMG_ROOT/$APP_NAME.app"
ln -s /Applications "$DMG_ROOT/Applications"

rm -f "$DMG_PATH"
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DMG_ROOT" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

# Verify by mounting, copying out, and launching the copied app.
MOUNT_POINT="$(mktemp -d "${TMPDIR:-/tmp}/openclipy-dmg.XXXXXX")"
INSTALL_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openclipy-install.XXXXXX")"
cleanup() {
  hdiutil detach "$MOUNT_POINT" -quiet >/dev/null 2>&1 || true
  rm -rf "$MOUNT_POINT" "$INSTALL_DIR"
}
trap cleanup EXIT

hdiutil attach "$DMG_PATH" -nobrowse -readonly -mountpoint "$MOUNT_POINT" >/dev/null
[ -d "$MOUNT_POINT/$APP_NAME.app" ] || die 1 "mounted DMG does not contain $APP_NAME.app"
ditto "$MOUNT_POINT/$APP_NAME.app" "$INSTALL_DIR/$APP_NAME.app"
codesign --verify --deep --strict "$INSTALL_DIR/$APP_NAME.app" || die 1 "copied app failed signature verification"

"$INSTALL_DIR/$APP_NAME.app/Contents/MacOS/$APP_NAME" >/dev/null 2>&1 &
APP_PID=$!
sleep 2
if ! kill -0 "$APP_PID" 2>/dev/null; then
  wait "$APP_PID" 2>/dev/null || true
  die 1 "packaged app exited during launch verification"
fi
kill "$APP_PID" 2>/dev/null || true
wait "$APP_PID" 2>/dev/null || true

hdiutil detach "$MOUNT_POINT" -quiet >/dev/null 2>&1 || true

SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"
SIZE="$(du -h "$DMG_PATH" | awk '{print $1}')"

printf '\nPackage: %s\n' "$DMG_PATH"
printf 'Size:    %s\n' "$SIZE"
printf 'SHA-256: %s\n' "$SHA256"
printf 'Bundle:  %s (%s)\n' "$BUNDLE_ID" "$VERSION"
printf '\nThis artifact is unsigned/not notarized and is for local verification only.\n'
