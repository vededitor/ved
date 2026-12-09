#!/usr/bin/env bash
set -euo pipefail

# Install unmodified upstream UI2 for the desktop editor. The revision is the
# upstream master validated with this repository; update it deliberately.
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
revision=2be17ed7338870077feaea3c78ceac638f4f99d2
modules="${1:-$root/build/ui2-modules}"
destination="$modules/ui2"

if [[ -f "$destination/.zed-ui2" && $(cat "$destination/.zed-ui2") == "$revision" ]]; then
    exit 0
fi
if [[ -e "$destination" && ! -f "$destination/.zed-ui2" ]]; then
    printf 'UI2 module path already exists: %s\n' "$destination" >&2
    exit 1
fi

mkdir -p "$modules"
temporary=$(mktemp -d "$modules/ui2.XXXXXX")
trap 'rm -rf "$temporary"' EXIT
git init --quiet "$temporary"
git -C "$temporary" fetch --quiet --depth 1 "${ZED_UI2_SOURCE:-https://github.com/vlang/ui2.git}" "$revision"
git -C "$temporary" -c core.autocrlf=false checkout --quiet --detach FETCH_HEAD
printf '%s\n' "$revision" > "$temporary/.zed-ui2"
if [[ -f "$destination/.zed-ui2" ]]; then
    rm -rf "$destination"
fi
mv "$temporary" "$destination"
