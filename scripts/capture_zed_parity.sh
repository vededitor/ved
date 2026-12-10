#!/usr/bin/env bash
set -euo pipefail

# Capture official Zed and zed.v at the same size, fixture, settings and scale.
# Each process injects scripts/parity/metalgrab.m and writes its own Metal
# drawable, so no screen-recording permission is needed. The official app is
# copied and signed ad hoc without the hardened runtime, which otherwise
# rejects the injected library.
#
#   bash scripts/capture_zed_parity.sh [Zed.app] [zed-editor]
#
# ZED_PARITY_FIXTURE selects the project folder and ZED_PARITY_FILE the file
# to open in it, README.md by default. ZED_PARITY_APPEARANCE=dark captures
# both editors in the dark system appearance. ZED_PARITY_KEYS posts key
# presses before the capture, such as "shift+down*2 shift+end". ZED_PARITY_MOUSE
# moves the pointer to x,y in window points, as in "880,150", and
# ZED_PARITY_CLICK=1 clicks there, and ZED_PARITY_CLICK=right right-clicks.
# ZED_PARITY_MOUSE_THEN=x,y moves the pointer on after the click.
cd "$(dirname "$0")/.."
zed_app="${1:-build/macos-reference/Zed.app}"
editor="${2:-build/zed-editor}"
out="${ZED_PARITY_OUT:-build/zed-parity}"
size="${ZED_PARITY_SIZE:-1000x700}"
fixture_source="${ZED_PARITY_FIXTURE:-build/macos-reference/fixture}"
file="${ZED_PARITY_FILE:-README.md}"
[[ "$(uname -s)" == Darwin ]] || { printf 'Parity captures use the macOS Metal backends.\n' >&2; exit 1; }
[[ -d "$zed_app" && -x "$editor" && -d "$fixture_source" ]] || {
    printf 'Need %s, %s and %s.\n' "$zed_app" "$editor" "$fixture_source" >&2
    exit 1
}
mkdir -p "$out"
out="$(cd "$out" && pwd)"
xcrun clang -dynamiclib -fobjc-arc -framework AppKit -framework Metal -framework QuartzCore \
    -framework ImageIO scripts/parity/metalgrab.m -o "$out/libmetalgrab.dylib"

# A fixture outside any Git repository keeps branch names out of Zed's title bar.
fixture="$(mktemp -d "${TMPDIR:-/tmp}/zed-parity.XXXXXX")/fixture"
trap 'rm -rf "$(dirname "$fixture")"' EXIT
cp -R "$fixture_source" "$fixture"

if [[ ! -d "$out/Zed.app" ]]; then
    cp -R "$zed_app" "$out/Zed.app"
    codesign --remove-signature "$out/Zed.app/Contents/MacOS/zed"
    codesign --force --deep --sign - "$out/Zed.app"
fi
profile="$out/zed-profile"
# A fresh profile each time: Zed restores unsaved buffers from the last run.
rm -rf "$profile"
mkdir -p "$profile/config"
# Defaults except what makes captures unstable or adds modal UI. Language
# servers would download in the background and report progress.
cat > "$profile/config/settings.json" <<'JSON'
{
  "auto_update": false,
  "telemetry": {"diagnostics": false, "metrics": false},
  "restore_on_startup": "none",
  "cursor_blink": false,
  "session": {"trust_all_worktrees": true},
  "auto_install_extensions": {"html": false},
  "enable_language_server": false
}
JSON
if [[ "${ZED_PARITY_APPEARANCE:-}" == dark ]]; then
    # Zed reads the system appearance once, before the injected change.
    python3 - "$profile/config/settings.json" <<'PY'
import json, sys
path = sys.argv[1]
settings = json.load(open(path))
settings["theme"] = {"mode": "dark", "light": "One Light", "dark": "One Dark"}
json.dump(settings, open(path, "w"), indent=2)
PY
fi

capture() {
    local output="$1" delay="$2"
    shift 2
    DYLD_INSERT_LIBRARIES="$out/libmetalgrab.dylib" ZG_OUT="$output" ZG_DELAY="$delay" \
        ZG_SIZE="$size" ZG_QUIT=1 ZG_APPEARANCE="${ZED_PARITY_APPEARANCE:-}" ZG_KEYS="${ZED_PARITY_KEYS:-}" ZG_MOUSE="${ZED_PARITY_MOUSE:-}" ZG_CLICK="${ZED_PARITY_CLICK:-}" ZG_MOUSE_THEN="${ZED_PARITY_MOUSE_THEN:-}" "$@" 2>&1 | grep '^metalgrab:' || true
    [[ -f "$output" ]] || { printf 'No capture written to %s\n' "$output" >&2; return 1; }
}
rm -f "$out/zed.png" "$out/zed-v.png"
capture "$out/zed.png" 7 "$out/Zed.app/Contents/MacOS/zed" --user-data-dir "$profile" \
    "$fixture" "$fixture/$file"
capture "$out/zed-v.png" 4 "$editor" "$fixture" "$fixture/$file"
printf 'Wrote %s/zed.png and %s/zed-v.png\n' "$out" "$out"
