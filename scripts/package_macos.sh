#!/usr/bin/env bash
# Builds the macOS release artifacts (DMG with Zed V.app, and a zip) from an
# already-built editor binary. Run `make` first.
#
# Required environment:
#   VERSION   package version, without the leading v
# Optional environment:
#   ARCH      arm64 or x86_64 (default: uname -m)
#   BIN       editor binary (default: build/zed-editor)
#   OUT       output directory (default: dist)
#   MACOS_CERTIFICATE, MACOS_CERTIFICATE_PASSWORD, MACOS_KEYCHAIN_PASSWORD,
#   MACOS_SIGNING_IDENTITY   Developer ID signing, enabled when set
#   APPLE_ID, APPLE_TEAM_ID, APPLE_APP_PASSWORD   notarization, enabled when set
set -euo pipefail
cd "$(dirname "$0")/.."

: "${VERSION:?VERSION is required, for example 0.119.0}"

ARCH="${ARCH:-$(uname -m)}"
BIN="${BIN:-build/zed-editor}"
OUT="${OUT:-dist}"
APP="build/package/Zed V.app"
DMG_ROOT=build/dmg

if [[ ! -x "$BIN" ]]; then
	printf 'Missing %s; run make first.\n' "$BIN" >&2
	exit 1
fi

mkdir -p "$OUT"
rm -rf "$APP" "$DMG_ROOT"
mkdir -p "$APP/Contents/MacOS"
install -m755 "$BIN" "$APP/Contents/MacOS/zed-editor"
sed "s/@VERSION@/$VERSION/g" packaging/macos/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"

if [[ -n "${MACOS_CERTIFICATE:-}" ]]; then
	: "${MACOS_CERTIFICATE_PASSWORD:?MACOS_CERTIFICATE_PASSWORD is required}"
	: "${MACOS_KEYCHAIN_PASSWORD:?MACOS_KEYCHAIN_PASSWORD is required}"
	: "${MACOS_SIGNING_IDENTITY:?MACOS_SIGNING_IDENTITY is required}"
	keychain=build/package/signing.keychain-db
	certificate=build/package/certificate.p12
	security delete-keychain "$keychain" 2>/dev/null || true
	security create-keychain -p "$MACOS_KEYCHAIN_PASSWORD" "$keychain"
	security set-keychain-settings -lut 21600 "$keychain"
	security unlock-keychain -p "$MACOS_KEYCHAIN_PASSWORD" "$keychain"
	printf '%s' "$MACOS_CERTIFICATE" | openssl base64 -d -A > "$certificate"
	security import "$certificate" -P "$MACOS_CERTIFICATE_PASSWORD" -A -t cert -f pkcs12 -k "$keychain"
	security set-key-partition-list -S apple-tool:,apple: -k "$MACOS_KEYCHAIN_PASSWORD" "$keychain"
	# Keep the login keychain searchable in addition to the temporary one.
	# shellcheck disable=SC2046 # the current keychain list must be split into arguments
	security list-keychains -d user -s "$keychain" $(security list-keychains -d user | tr -d '"')
	codesign --force --options runtime --timestamp --sign "$MACOS_SIGNING_IDENTITY" "$APP"
	codesign --verify --deep --strict --verbose=2 "$APP"
fi

mkdir -p "$DMG_ROOT"
ditto "$APP" "$DMG_ROOT/Zed V.app"
ln -s /Applications "$DMG_ROOT/Applications"

dmg="$OUT/zed-v_${VERSION}_macos_${ARCH}.dmg"
hdiutil create -volname "Zed V" -srcfolder "$DMG_ROOT" -ov -format UDZO "$dmg"

if [[ -n "${MACOS_CERTIFICATE:-}" ]]; then
	codesign --force --timestamp --sign "$MACOS_SIGNING_IDENTITY" "$dmg"
fi

if [[ -n "${APPLE_ID:-}" && -n "${APPLE_TEAM_ID:-}" && -n "${APPLE_APP_PASSWORD:-}" ]]; then
	xcrun notarytool submit "$dmg" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
		--password "$APPLE_APP_PASSWORD" --wait
	xcrun stapler staple "$dmg"
	xcrun stapler validate "$dmg"
fi

zip="$OUT/zed-v_${VERSION}_macos_${ARCH}.zip"
ditto -c -k --keepParent "$APP" "$zip"

# Smoke test the packaged app and the copy inside the mounted DMG.
"$APP/Contents/MacOS/zed-editor" --render build/verify-app.png
mount_point=$(mktemp -d)
hdiutil attach -nobrowse -readonly -mountpoint "$mount_point" "$dmg" >/dev/null
"$mount_point/Zed V.app/Contents/MacOS/zed-editor" --render build/verify-dmg.png
hdiutil detach "$mount_point" >/dev/null
rmdir "$mount_point"

printf 'macOS packages written to %s:\n' "$OUT"
ls -l "$dmg" "$zip"
