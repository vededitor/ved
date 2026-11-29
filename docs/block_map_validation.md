# Block-map validation

The final rank-36 module passes all recorded gates under V ownership mode.
The compiler is `v_ownership_serial`, built from V
`947109a59b33200ab5e6e1c9f9a9eebba63628be` with the patches recorded in
[toolchain.json](toolchain.json). Its SHA-256 is
`014894e54a73dad42d1d507beff88be2d8a2d2d06fb7ad1041d8b34e3ad817d7`.
No production source change was needed after the final compiler was installed.

## Results

| Gate | Result |
| --- | --- |
| Native regressions | 22 passed: 16 behavior and 6 ownership/lifecycle tests |
| AddressSanitizer, `-gc none`, GCC | The same 22 passed; no invalid-access, double-free or runtime diagnostics |
| Public ownership rejection probes | All 5 rejected at the expected line in the probe's own file |
| Valid scoped writer/cursor probe | Accepted |
| Standalone shared library | `build/libblockmap.so` built successfully with `-ownership` |
| Production function audit | All 97 source functions mapped; 1 test-only helper excluded |
| Comment and macro audit | All 83 exact production-prefix comments and the row-type macro recorded |

Every compilation uses `-ownership -enable-globals -nocache -no-parallel`.
The negative runner requires the expected message, fixture filename and source
line; an unrelated imported-module error cannot satisfy a rejection case.
The positive case ends the mutable writer's scope before creating and using a
snapshot cursor.

## Behavior and ownership exercised

The behavior suite covers placement ordering and ties, Above/Below blocks,
zero-height blocks, replacement overlap and suppression, UTF-8 line lengths and
clipping, forward/inverse point mapping, streaming cursors, old snapshots after
resize/removal, newline chunks longer than 128 rows, scalar masking and byte
offsets, row information, excerpt headers, folds, inclusive intersection
boundaries, deferred and EOF edits, row patch composition, companion spacer
calibration, balancing placement, and repeated paired-writer insert/resize/remove.

The ownership suite verifies final-owner release of native renderer resources,
custom-block release, shared renderer replacement visible through old block
handles, forwarding mutable native contexts and editor style, explicit errors
for missing renderer adapters, retained snapshots keeping removed blocks alive,
Weak expiration, and exactly-once release of both replaced and final callbacks.
The public probes reject use after moving snapshots or renderers, returning a
cursor or writer backed by local storage, and moving a snapshot while its cursor
remains live.

## Reproduction

Set `V_COMPILER` to the compiler built according to the repository toolchain
record, then run from the repository root:

```sh
./scripts/test_blockmap.sh
./scripts/test_blockmap_asan.sh
python3 scripts/check_blockmap_ownership.py
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libblockmap.so blockmap
```

The sanitizer runner uses GCC with
`-fsanitize=address -fno-omit-frame-pointer -g` and
`ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`. It checks invalid accesses and
frees; it is not a claim that leak detection passed. Native release counters
and Arc/Weak assertions cover callback lifetime in the exercised paths.

## Scope and limits

Source provenance is recorded in [block_map_upstream.json](block_map_upstream.json):
Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`,
`crates/editor/src/display_map/block_map.rs`, production prefix through line
2948. `BlockSnapshot::text` is a test-only helper even though another attribute
appears after its `cfg(test)` guard. That helper and the trailing Rust test
module are excluded from the production port.

The native-adapter contracts and ownership choices are documented in
[block_map_adapters.md](block_map_adapters.md). Ordered vectors implement the
source tree contracts with linear scans. Native wrap/fold/tab/inlay projection,
companion diff integration and GPUI callbacks still require their external
modules. An absent required adapter fails explicitly. These checks exercise
the translated production API; they do not run the upstream Rust test suite or
establish integration with a live GPUI editor.

Machine-readable results are in
[block_map_validation.json](block_map_validation.json) and
[block_map_ownership_validation.json](block_map_ownership_validation.json).
