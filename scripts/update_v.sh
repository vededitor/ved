#!/usr/bin/env bash
set -euo pipefail

# Follow upstream's default branch on every invocation. The private checkout is
# ignored build output; historical compiler pins and patches are not used here.
cd "$(dirname "$0")/.."
v_dir="$PWD/build/toolchain/v"
v_repository=https://github.com/vlang/v.git
mkdir -p build/toolchain build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
if [[ ! -d "$TMPDIR" || ! -w "$TMPDIR" || ! -x "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/tmp"
fi

if [[ -d "$v_dir/.git" ]]; then
    if [[ "$(git -C "$v_dir" remote get-url origin)" != "$v_repository" ]]; then
        printf 'Expected the managed V checkout to use %s\n' "$v_repository" >&2
        exit 1
    fi
    if ! git -C "$v_dir" diff --quiet || ! git -C "$v_dir" diff --cached --quiet; then
        printf 'The managed V checkout has local changes: %s\n' "$v_dir" >&2
        exit 1
    fi
    git -C "$v_dir" fetch --depth 1 origin HEAD
    git -C "$v_dir" checkout --detach FETCH_HEAD
else
    git clone --depth 1 "$v_repository" "$v_dir"
fi

# Upstream make refreshes vc and the platform's TCC bundle as well as V itself.
make -C "$v_dir" -j2
printf 'V source revision: %s\n' "$(git -C "$v_dir" rev-parse HEAD)"
"$v_dir/v" -version
