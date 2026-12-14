#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/defaultcolors build/tmp
export TMPDIR="$PWD/build/tmp"
flags=(-ownership -W -gc none -no-parallel -cc gcc -path "$PWD|@vlib|@vmodules")
"$V_COMPILER" "${flags[@]}" -no-skip-unused -shared -o build/defaultcolors/module.so modules/theme/defaultcolors
"$V_COMPILER" "${flags[@]}" -o build/defaultcolors/behavior modules/theme/defaultcolors/behavior_test.v
build/defaultcolors/behavior
"$V_COMPILER" "${flags[@]}" -o build/defaultcolors/scale modules/theme/defaultcolors/scale_test.v
build/defaultcolors/scale
cp modules/theme/defaultcolors/ownership_fixtures/positive_borrow.v.txt build/defaultcolors/scale_borrow.v
"$V_COMPILER" "${flags[@]}" -o build/defaultcolors/scale_borrow build/defaultcolors/scale_borrow.v
build/defaultcolors/scale_borrow
V_COMPILER="$V_COMPILER" python3 scripts/check_default_colors.py "${1:?Pass a pinned Zed source checkout}"
cat > build/defaultcolors/move_rejected.v <<'V'
import modules.theme.defaultcolors
fn consume(value defaultcolors.ColorScaleSet) {
    println(value.name())
}
fn main() {
    owner := defaultcolors.blue()
    consume(owner)
    println(owner.name())
}
V
cat > build/defaultcolors/escape_rejected.v <<'V'
import modules.theme.defaultcolors
fn escape() &defaultcolors.ColorScale {
    owner := defaultcolors.blue()
    return owner.light()
}
fn main() {
    println(escape().step_1())
}
V
cp modules/theme/defaultcolors/ownership_fixtures/reject_move.v.txt build/defaultcolors/iteration_rejected.v
for kind in move escape iteration; do
    if "$V_COMPILER" "${flags[@]}" -o "build/defaultcolors/${kind}_rejected" "build/defaultcolors/${kind}_rejected.v" > "build/defaultcolors/${kind}_rejected.log" 2>&1; then
        printf 'Expected ownership rejection for %s\n' "$kind" >&2
        exit 1
    fi
    if ! rg -q 'use of moved|cannot move|local storage|cannot return a reference|cannot return reference' "build/defaultcolors/${kind}_rejected.log"; then
        cat "build/defaultcolors/${kind}_rejected.log" >&2
        exit 1
    fi
done
printf 'DEFAULT_COLORS_PASS: all declarations, behavior, source comparison, move and borrow rejection\n'
