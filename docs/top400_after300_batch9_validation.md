# Final nine ownership ports after rank 300

**Status: passed.** All nine complete production modules compiled with ownership
checking. **149 behavior groups** passed normally and under **ASAN/UBSAN**,
with **28 intended ownership rejections**, **9 imported positive
controls**, and the combined nine-module executable normally and sanitized.
The collective run took 277.920 seconds.

## Scope and provenance

These are the final nine unaccepted primary sources in ranks 301–400 at baseline
`d1ec82257e94976df643368205e65feaf02e218d`. Five already had code and maps without
accepted completion evidence; they received source/ownership audits and substantive
corrections. Four received new modules. Ranks 1–300 remained assigned to the
other session, whose concurrent commits were preserved during publication.

The pinned Rust revision is `1ee5d079e0c70319134f3579db345be210b808bb`.
Exact maps cover **301 production functions**, **675 original
comment tokens**, and **6,299 production-section lines**. The audit checks pinned
Git blobs, ranking identity, complete production ranges, every function target
and every source comment. Inline Rust test modules are outside this production
inventory; the V suites exercise the translated behavior separately.

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
| 305 | `crates/gpui_linux/src/linux/x11/clipboard.rs` | [x11clipboard](../x11clipboard) | 31 | 180 | 14 | 3 |
| 320 | `crates/outline/src/outline.rs` | [outlinepicker](../outlinepicker) | 23 | 1 | 17 | 3 |
| 327 | `crates/gpui/src/keymap.rs` | [gpuikeymap](../gpuikeymap) | 13 | 49 | 16 | 3 |
| 343 | `crates/agent/src/tools/list_directory_tool.rs` | [listdirectorytool](../listdirectorytool) | 6 | 37 | 11 | 3 |
| 346 | `crates/vim/src/normal/repeat.rs` | [vimrepeat](../vimrepeat) | 10 | 18 | 19 | 3 |
| 362 | `crates/sandbox/src/windows_psec.rs` | [windowspsec](../windowspsec) | 25 | 69 | 19 | 3 |
| 370 | `crates/gpui_ios/src/ios/window.rs` | [ioswindow](../ioswindow) | 92 | 93 | 16 | 4 |
| 371 | `crates/gpui_web/src/window.rs` | [webwindow](../webwindow) | 82 | 68 | 21 | 3 |
| 375 | `crates/prompt_store/src/rules_to_skills_migration.rs` | [rulesskillsmigration](../rulesskillsmigration) | 19 | 160 | 16 | 3 |

## Translation and ownership decisions

- **X11 clipboard:** selection ownership, format preference and fallback, text
  conversion, INCR transfer deadlines, selection serving and manager handover
  remain local V logic. Process registries, workers and handover tasks retain
  real native owners. Native error/event/atom diagnostics preserve their payloads.
- **Outline picker:** editor snapshots, outline ordering, search completion,
  preview conversion and modal lifecycle remain local. Explicit task guards
  release captured native owners after completion, cancellation or a closed
  window; successful temporary Weak upgrades are released.
- **GPUI keymap:** preserves context/source precedence, disabled bindings,
  pending chords, typed input matching and insertion order. Returned
  `OwnedBindings` collections provide an explicit lifetime and destruction
  boundary for shared native predicate and input owners.
- **Directory listing:** captures directory-scoped settings once per validation
  and listing phase, matching Rust. Owned tasks retain the project, input, event
  stream and pending request. Listing acquires fresh settings and a filesystem
  snapshot after authorization.
- **Vim repeat:** preserves recording, dot-repeat registers/counts, insert replay,
  macro insertion and deferred dispatch. Private synchronized state replaces
  unchecked mutable aliases. Native action clone/release counters and borrowed
  insertion-text checks verify the ownership transitions.
- **Windows PSEC:** emits real PSEC FlatBuffers, preserves grant/deny policy,
  pins write grants through environment creation, configures standard-handle
  inheritance, passes the current environment, waits and returns the exit code.
  Exclusive native owners cover success and each failure phase. Exact diagnostic
  tests check path/command text and cleanup-error precedence.
- **iOS window:** preserves UIKit construction, callbacks, keyboard/touch/back
  gestures, layout thresholds, visibility, insets and rendering operations.
  Native weak references and synchronous callback pins retain the correct
  objects; callback generations prevent replaced handlers from reappearing.
  Typed payloads preserve optional touch force and frame defaults.
- **Web window:** preserves DOM construction, event handling, resizing,
  rendering and platform-window behavior with explicit native ownership and
  the documented browser/WGPU adapter boundaries.
- **Rules-to-skills migration:** preserves source rule ordering, built-in
  customization checks, skill/body deduplication, suffix selection, AGENTS.md
  append behavior and result-before-done persistence. Its task retains owned
  state across pending operations and releases that state on cancellation.

Required typed adapters represent missing native and sibling services. Detailed
contracts are in `docs/<module>_adapters.md`; the [selection manifest](top400_after300_batch9_selection.json)
links each exact translation map. Source-local no-op platform methods remain
explicit where the pinned Rust implementation is itself a no-op.

## Validation and reproducibility

The compiler is unmodified **V 0.5.3 4399ee9**, revision
`4399ee9ac51b7d200bcb90e54b2765259e325021`. It was refreshed with `scripts/update_v.sh`, and the
ownership executable was built directly from that checkout. No compiler patch,
historical pin or ownership-disable flag was used.

Every complete production module uses:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

The Vim and web native test registries additionally use `-enable-globals` in
their test/fixture compilations only; each module's `test_flags` records the
exact command flags. Production and combined builds retain the standard flags.
Ambient compiler/test-selection variables are cleared. The validator checks
that source files, maps, recursive local dependencies, helper inputs and the ownership
compiler executable remain unchanged throughout its run. Each negative fixture must fail
at its annotated source line with the intended diagnostic; each imported
positive control must compile and run.

AddressSanitizer and UndefinedBehaviorSanitizer run with process-wide leak
scanning disabled. Actual native release counters and Weak-expiry checks cover
the exercised native lifetimes independently. Live X11/UIKit/browser/PSEC/editor
integration remains dependent on the required host adapters; these gates validate
the selected modules and combined executable, not a complete native editor.

```sh
bash scripts/update_v.sh
(cd build/toolchain/v && TMPDIR="$PWD/../../tmp" ./v -d ownership -o v_ownership cmd/v)
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top400_after300_batch9.py ../zed-source \
  --sanitizers --output docs/top400_after300_batch9_validation.json
```

The [collective receipt](top400_after300_batch9_validation.json) contains the
results, compiler flags and fingerprints. The [publication proof](top400_after300_batch9_publication.json)
matches **114 validated files** to published Git blobs in
`bbf9658f7c78ddc14c59f63f06078fc0b5e773c4`. Incremental receipts retain the actual inputs and flags used
for their earlier runs; the collective receipt validates the final sources.

## Project progress

The measured snapshot completes **100/100 sources in ranks 301–400**. The
[project-wide LOC report](top400_after300_batch9_progress_after.md) includes
concurrent progress within ranks 1–300 and separates V production/adapters,
tests, comment archives and examples. Source coverage requires accepted
primary mappings and completion evidence. Whole-file Rust line weighting can
include inline tests absent from production ports; the separate recognized
inline-test-excluded metric avoids that particular inflation. Neither V/Rust
line-count ratios nor primary-map counts establish native editor readiness.
