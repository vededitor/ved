# Final ownership translation batch after rank 150

The four remaining untranslated sources at ranks 151–200 are translated and
published on `main`. This completes that entire 50-source range. The request was
for ten more files, but only four eligible entries remained in `top 200.txt`.
The other six require a selection decision: extend the ranking beyond 200, or
explicitly change the instruction to leave the first 150 entries to the other
session. This batch did not translate or modify any source in the first 150.

## Sources and publication

All mappings use Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

| Rank | Rust source | V package | Function entries | Comment tokens | Behavior groups |
|---:|---|---|---:|---:|---:|
| 170 | `crates/gpui_windows/src/platform.rs` | `windowsplatform` | 113 | 92 | 17 |
| 175 | `crates/gpui_linux/src/linux/x11/window.rs` | `x11window` | 105 | 68 | 13 |
| 196 | `crates/gpui_macos/src/platform.rs` | `macosplatform` | 106 | 84 | 12 |
| 199 | `crates/gpui_windows/src/directx_renderer.rs` | `directxrenderer` | 70 | 48 | 14 |
| **Total** | | | **394** | **292** | **56** |

The macOS inventory includes 101 function bodies and five Carbon external
declarations. DirectX additionally implements the feature-gated
`render_to_image` function, outside the 70 production-function count. Windows
production coverage ends at line 1933, before the original inline test module;
its translated behavior is checked by the 17 focused V groups.

Incremental publication commits:

- X11 window: `4e93891e66677994f7a47761f897b90a5e2d411f`.
- macOS platform: `908b582f6cd07a317f1f0e2ce63f3ee8b29bca2e`.
- DirectX renderer: `5a4a7720d0e4fd0530fa45f384d68859f67e9f68`.
- Native-handle and shader borrow APIs: `ff6d79e56a0457ec26ad47945f97a67241ee648b`.
- Windows platform: `c396b47ef560991a13d78f0c52f26d181d866c2f`.

Each update used the observed current `main` as its parent and an expected-head
check. Concurrent work from the other session remains in the branch history.

## Ownership and behavior

The modules use move-only native resources with real destructors, actual
`sync.arc.Arc`/`Weak` ownership, owned callback/task payloads, and explicit
apostrophe lifetimes for borrowed views. Optional owners use move slots so
callbacks and resources transfer whole values. Missing sibling and native
functions have typed adapters that report unavailable operations explicitly.

Windows preserves message routing, foreground scheduling, the wake-up race
closure, vsync and GPU recovery, UTF-16 argument quoting, credentials, dialogs,
notifications and retained power-request reason storage. Registry read guards
remain live over the same native operations as the Rust source. Tests check
writer exclusion, simultaneous readers, and releasing the guard during the
recovery delay.

X11 preserves visual selection, setup and failure cleanup, window-manager
protocols and properties, focus/IME callback restoration, geometry/sync ordering,
render recovery, accessibility and deferred close. Its borrowed native
connection references are private and exposed through explicit-lifetime APIs.

macOS preserves native application lifecycle, callback take/restore behavior,
menu/action registration, keybinding contexts, dialogs, URL events, credentials,
paths and queued weak jobs. Peer review corrected the operating-system
predicate to the source's `macos` value. Native menu ordering uses in-place
reversal, avoiding an unnecessary retained clone.

DirectX preserves swap-chain/resource construction, descriptor values, packed
buffer sizes, pipeline state, opaque and ordered scene passes, path cursors,
annotations, resize/error ordering, recovery and headless readback. Native
optional bindings explicitly clear one slot when Rust passes one `None` value.
Recovery failure injection covers 22 stages. `RawShaderBytes` has a concrete
destructor for its byte storage and retained blob; the compiler rejects returning
its byte borrow after the shader owner ends. Both original HLSL assets are
included byte for byte with their license.

## Final validation

The final compiler was built from current upstream and remained unmodified:

- **V 0.5.2 cde07bd**.
- Full revision: `cde07bd9550fcda976bfb6519b31d46bb051a4da`.
- Compiler source identity and binary SHA-256 remained unchanged during gates.
- Ownership checks stayed enabled throughout.

All four production modules compiled as native shared libraries with
`-ownership -nocache -W -gc none -enable-globals -cc gcc -no-parallel
-no-skip-unused -shared`. The no-skip gate compiles unused production bodies as
well as the paths exercised by tests.

The final results are:

- **56 normal behavior groups passed**.
- **56 AddressSanitizer groups passed**.
- **56 UndefinedBehaviorSanitizer groups passed**.
- Combined imports of all four packages built and ran normally and with both
  sanitizers, including all production bodies.
- **Eight invalid ownership examples were rejected** for the expected reason;
  four paired valid controls compiled, ran and verified native ownership.
- The pinned-source audit verified all **394 function entries and 292 comment
  tokens**.
- **55 source/asset/adapter-document hashes** were unchanged during validation.

Sanitizer execution used `ASAN_OPTIONS=detect_leaks=0:halt_on_error=1` and
`UBSAN_OPTIONS=halt_on_error=1`. Leak scanning was disabled process-wide; native
ownership remained checked separately through actual Arc counts and exactly-once
release callbacks, including error, cancellation, replacement and reentry paths.

The first combined smoke attempt contained a harness-only field-access typo:
the Windows return value is a `NativeString` with `units.len`. After fixing that
smoke, completed module gates were reused only after exact source/compiler hash
verification. Combined builds/runs, the source audit and every ownership control
then ran successfully. The machine report retains the initial failed-step
record and the explicit reuse policy.

These are compilable translations with tested local behavior and typed native
dependency boundaries. They do not claim a complete editor build or live
Windows, macOS, X11 or graphics-driver integration.

## Reproduction and evidence

Run `bash scripts/build_top200_after150_batch4.sh` to refresh unmodified upstream
V, build its ownership-enabled compiler and run the whole batch. A prepared
current compiler can be supplied through `V_COMPILER` with its matching
`V_SOURCE_ROOT`; `ZED_SOURCE_DIR` points to the pinned Rust checkout. The script
also supports a module subset and a read-only `--plan`. `--resume` refuses reuse
if a module source or the compiler source/binary identity has changed.

- `docs/top200_after150_batch4_validation.json`: commands, compiler identity,
  outcomes, ownership diagnostics and frozen hashes.
- `docs/top200_after150_batch4_source_audit.json`: exact-source coverage totals.
- `docs/top200_after150_batch4_selection.json`: selected files and pending scope.
- `docs/top200_after150_batch4_coverage.json`: repository-wide reconciliation.
- Each package's `docs/<module>_translation.json` and adapter guide: individual
  mappings, ownership decisions, dependency boundaries and validation evidence.

## Coverage snapshot

At main commit `c396b47ef560991a13d78f0c52f26d181d866c2f`, completed published
translations cover **182 of 200 ranked sources (91%)**, including **all 50 after
rank 150**. The ledger preserves the 172-source baseline and counts six completed
concurrent additions plus this batch's four sources. Reservations are excluded.
All 18 remaining uncovered sources are within the excluded first 150.
