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
compiler=v
case "$(uname -s)" in
    MINGW*|MSYS*) compiler=v.exe; build_flags='-prod -d ownership -cc gcc' ;;
esac
receipt="$v_dir/.git/zed-production-build"
build_identity() {
    printf '%s\n' "$revision" "$build_flags"
    git -C "$v_dir" hash-object -- "$compiler"
}

if [[ "${1:-}" == --reuse && -x "$v_dir/$compiler" && -r "$receipt" ]] &&
    [[ "$(cat "$receipt")" == "$(build_identity)" ]]; then
    printf 'Reusing the production V compiler for %s\n' "$revision"
elif [[ "$compiler" == v.exe ]]; then
    (
        cd "$v_dir"
        MSYS2_ARG_CONV_EXCL='*' cmd.exe /c makev.bat -tcc
        # Build cmd/v directly, as on Unix. The vself helper inherits the
        # ownership define and can fail before invoking the compiler build.
        ./v.exe -prod -d ownership -cc gcc -o v_prod.exe cmd/v
        mv v_prod.exe v.exe
    )
    build_identity > "$receipt"
else
    # The upstream two-stage bootstrap skips a redundant optimized self-build.
    make -C "$v_dir" -j2 BOOTSTRAP_STAGES=2 VEXE=./v VFLAGS="$build_flags"
    build_identity > "$receipt"
fi

printf 'V source revision: %s\n' "$revision"
"$v_dir/$compiler" -version
