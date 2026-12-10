#!/usr/bin/env bash
# Builds the Linux release packages (deb, rpm, AppImage, tarball) from an
# already-built editor binary. Run `make` first.
#
# Required environment:
#   VERSION        package version, without the leading v
#   PACKAGE_ARCH   amd64 or arm64
# Optional environment:
#   APPIMAGE_ARCH  x86_64 or aarch64; enables the AppImage when set
#   APPIMAGETOOL   path to appimagetool (required for the AppImage)
#   NFPM           nfpm executable (default: nfpm on PATH)
#   BIN            editor binary (default: build/zed-editor)
#   OUT            output directory (default: dist)
set -euo pipefail
cd "$(dirname "$0")/.."

: "${VERSION:?VERSION is required, for example 0.119.0}"
: "${PACKAGE_ARCH:?PACKAGE_ARCH is required (amd64 or arm64)}"

BIN="${BIN:-build/zed-editor}"
OUT="${OUT:-dist}"
NFPM="${NFPM:-nfpm}"
PKGROOT=build/pkgroot

if [[ ! -x "$BIN" ]]; then
	printf 'Missing %s; run make first.\n' "$BIN" >&2
	exit 1
fi
if ! command -v "$NFPM" >/dev/null 2>&1; then
	printf 'Missing nfpm executable: %s\n' "$NFPM" >&2
	exit 1
fi

mkdir -p "$OUT"
rm -rf "$PKGROOT"
mkdir -p "$PKGROOT"

install -Dm755 "$BIN" "$PKGROOT/usr/bin/zed-editor"
install -Dm644 packaging/linux/zed-v.desktop "$PKGROOT/usr/share/applications/zed-v.desktop"
install -Dm644 packaging/linux/zed-v.png "$PKGROOT/usr/share/icons/hicolor/1024x1024/apps/zed-v.png"
install -Dm644 LICENSE "$PKGROOT/usr/share/licenses/zed-v/LICENSE"

deb="$OUT/zed-v_${VERSION}_linux_${PACKAGE_ARCH}.deb"
rpm="$OUT/zed-v_${VERSION}_linux_${PACKAGE_ARCH}.rpm"
tarball="$OUT/zed-v_${VERSION}_linux_${PACKAGE_ARCH}.tar.gz"

"$NFPM" package --config packaging/linux/nfpm.yaml --packager deb --target "$deb"
"$NFPM" package --config packaging/linux/nfpm.yaml --packager rpm --target "$rpm"
tar -C "$PKGROOT" -czf "$tarball" .

if [[ -n "${APPIMAGE_ARCH:-}" ]]; then
	: "${APPIMAGETOOL:?APPIMAGETOOL is required when APPIMAGE_ARCH is set}"
	appdir=build/AppDir
	rm -rf "$appdir"
	install -Dm755 "$BIN" "$appdir/usr/bin/zed-editor"
	install -Dm644 packaging/linux/zed-v.desktop "$appdir/usr/share/applications/zed-v.desktop"
	install -Dm644 packaging/linux/zed-v.png "$appdir/usr/share/icons/hicolor/1024x1024/apps/zed-v.png"
	cp packaging/linux/zed-v.desktop "$appdir/zed-v.desktop"
	cp packaging/linux/zed-v.png "$appdir/zed-v.png"
	cp packaging/linux/zed-v.png "$appdir/.DirIcon"
	cat > "$appdir/AppRun" <<'EOF'
#!/bin/sh
HERE=$(dirname "$(readlink -f "$0")")
exec "$HERE/usr/bin/zed-editor" "$@"
EOF
	chmod +x "$appdir/AppRun"
	ARCH="$APPIMAGE_ARCH" "$APPIMAGETOOL" --appimage-extract-and-run \
		"$appdir" "$OUT/zed-v_${VERSION}_linux_${PACKAGE_ARCH}.AppImage"
fi

# Inspect the produced packages when the native tools are available.
if command -v dpkg-deb >/dev/null 2>&1; then
	dpkg-deb --info "$deb"
	dpkg-deb --contents "$deb"
fi
if command -v rpm >/dev/null 2>&1; then
	rpm -qip "$rpm"
	rpm -qpl "$rpm"
fi

# Run the packaged binary, not just the copy in the build tree.
if command -v xvfb-run >/dev/null 2>&1 && command -v dpkg-deb >/dev/null 2>&1; then
	rm -rf build/verify-deb
	dpkg-deb -x "$deb" build/verify-deb
	xvfb-run -a build/verify-deb/usr/bin/zed-editor --render build/verify-deb.png
	if [[ -n "${APPIMAGE_ARCH:-}" ]]; then
		APPIMAGE_EXTRACT_AND_RUN=1 xvfb-run -a \
			"$OUT/zed-v_${VERSION}_linux_${PACKAGE_ARCH}.AppImage" --render build/verify-appimage.png
	fi
fi

printf 'Linux packages written to %s:\n' "$OUT"
ls -l "$deb" "$rpm" "$tarball"
