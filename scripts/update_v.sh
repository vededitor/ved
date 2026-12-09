#!/usr/bin/env bash
set -euo pipefail

# Follow upstream's default branch on every invocation. The private checkout is
# ignored build output; historical compiler pins and patches are not used here.
cd "$(dirname "$0")/.."
v_dir="$PWD/build/toolchain/v"
v_repository=https://github.com/vlang/v.git
mkdir -p build/toolchain build/tmp
lock_dir="$PWD/build/toolchain/update-v.lock"
wait_started=$SECONDS
until mkdir "$lock_dir" 2>/dev/null; do
    if (( SECONDS - wait_started >= 900 )); then
        printf 'Timed out acquiring the V toolchain lock at %s\n' "$lock_dir" >&2
        exit 1
    fi
    sleep 1
done
trap 'rmdir "$lock_dir"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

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

revision="$(git -C "$v_dir" rev-parse HEAD)"
build_flags='-prod -d ownership -prealloc -parallel-cc'
receipt="$v_dir/.git/zed-production-build"
build_identity() {
    printf '%s\n' "$revision" "$build_flags"
    git -C "$v_dir" hash-object -- v
}

if [[ "${1:-}" == --reuse && -x "$v_dir/v" && -r "$receipt" ]] &&
    [[ "$(cat "$receipt")" == "$(build_identity)" ]]; then
    printf 'Reusing the production V compiler for %s\n' "$revision"
else
    # The upstream two-stage bootstrap skips a redundant optimized self-build.
    make -C "$v_dir" -j2 BOOTSTRAP_STAGES=2 VEXE=./v VFLAGS="$build_flags"
    build_identity > "$receipt"
fi

# A compiler built with -d ownership applies move checks to all non-vlib code.
# UI2 keeps V's value semantics, so its window host library is built by a
# second production compiler from the same source revision, without the checker.
values_dir="$PWD/build/toolchain/v-values"
values_flags='-prod -prealloc'
values_receipt="$values_dir/.git/zed-values-build"
if [[ -d "$values_dir/.git" && "$(git -C "$values_dir" rev-parse HEAD)" == "$revision" && -x "$values_dir/v" &&
    -r "$values_receipt" && "$(cat "$values_receipt")" == "$revision $values_flags" ]]; then
    printf 'Reusing the value-semantics V compiler for %s\n' "$revision"
else
    rm -rf "$values_dir"
    git clone --quiet --depth 1 "file://$v_dir" "$values_dir"
    make -C "$values_dir" -j2 BOOTSTRAP_STAGES=2 VEXE=./v VFLAGS="$values_flags"
    printf '%s %s\n' "$revision" "$values_flags" > "$values_receipt"
fi
printf 'V source revision: %s\n' "$revision"
"$v_dir/v" -version
