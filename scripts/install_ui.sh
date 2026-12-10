#!/usr/bin/env bash
set -euo pipefail

# Follow upstream V UI's default branch on every invocation, like the managed V
# checkout. The private checkout is ignored build output; ~/.vmodules is not used.
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
repository="${ZED_UI_SOURCE:-${ZED_UI2_SOURCE:-https://github.com/vlang/ui.git}}"
modules="${1:-$root/build/ui-modules}"
destination="$modules/ui"

mkdir -p "$modules"
if [[ ! -d "$destination/.git" ]]; then
    rm -rf "$destination"
    git clone --quiet --depth 1 "$repository" "$destination"
else
    if ! git -C "$destination" diff --quiet || ! git -C "$destination" diff --cached --quiet; then
        printf 'The managed V UI checkout has local changes: %s\n' "$destination" >&2
        exit 1
    fi
    if git -C "$destination" remote get-url origin >/dev/null 2>&1; then
        git -C "$destination" remote set-url origin "$repository"
    else
        git -C "$destination" remote add origin "$repository"
    fi
    git -C "$destination" fetch --quiet --depth 1 origin HEAD
    git -C "$destination" -c core.autocrlf=false checkout --quiet --detach FETCH_HEAD
fi
# Earlier builds pinned a revision with this marker.
rm -f "$destination/.zed-ui2"
