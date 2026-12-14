# Eighth ten-file ownership batch after rank 300

**Status: passed.** All ten complete production modules compiled; all
**182 behavior groups** passed normally and under
**ASAN/UBSAN**, alongside **34 intended ownership
rejections**, **10 imported positive controls**,
and the combined ten-module executable normally and sanitized. The collective
run took 464.941 seconds.

## Scope and provenance

The batch selects ten previously untranslated primary sources from `top400.txt`,
strictly within ranks 301–400. Ranks 1–300 were excluded. Exact paths were checked
against committed primary maps, selection records and target modules at baseline
`fe5516033422535c1bac22f6ef7864b0cd203ebb`. The Rust revision is
`1ee5d079e0c70319134f3579db345be210b808bb`.

The complete maps inventory **487 production functions**
and **706 original comment tokens**, spanning
**10,995 lines in the inventoried production sections**. The audit verifies
each pinned Rust blob, every production range, source-function mapping, declared
V target symbol and original comment token. Rust inline test modules are excluded
from the production inventory; standalone test support can remain inside a
section's physical line range. V behavior suites exercise the translated logic
separately.

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
| 315 | `crates/gpui/src/app/entity_map.rs` | [gpuientitymap](../gpuientitymap) | 91 | 213 | 15 | 4 |
| 325 | `crates/agent/src/tools/edit_session.rs` | [editsession](../editsession) | 28 | 50 | 24 | 4 |
| 330 | `crates/diagnostics/src/diagnostics.rs` | [diagnosticsview](../diagnosticsview) | 47 | 21 | 15 | 3 |
| 335 | `crates/acp_thread/src/terminal.rs` | [acpterminal](../acpterminal) | 41 | 191 | 16 | 3 |
| 340 | `crates/editor/src/fold.rs` | [editorfold](../editorfold) | 47 | 21 | 16 | 3 |
| 359 | `crates/gpui_apple/src/text_system.rs` | [appletext](../appletext) | 36 | 69 | 13 | 4 |
| 363 | `crates/git_ui/src/diff_multibuffer.rs` | [diffmultibuffer](../diffmultibuffer) | 38 | 43 | 19 | 3 |
| 365 | `crates/terminal/src/alacritty.rs` | [terminalalacritty](../terminalalacritty) | 98 | 34 | 22 | 3 |
| 369 | `crates/extension_host/src/wasm_host.rs` | [wasmhost](../wasmhost) | 41 | 42 | 21 | 4 |
| 386 | `crates/repl/src/session.rs` | [replsession](../replsession) | 20 | 22 | 21 | 3 |

## Translation and ownership decisions

Owned V values and consuming calls represent Rust moves. Explicit apostrophe
lifetimes bind returned borrows to their owners. `sync.arc` strong and weak
handles retain shared native entities; native lease destructors release the
underlying imported resource. Pending continuations own their inputs, callbacks,
requests and timers through completion or cancellation. The language reference
is the upstream [ownership guide](https://github.com/vlang/v/blob/master/doc/ownership.md).

- **GPUI entity map:** heterogeneous payloads, generational IDs, synchronized
  logical counts, weak upgrades, deferred release, exclusive leases, access
  scopes, context forwarding and leak diagnostics remain local V logic. The
  returned `DroppedEntities` collection owns erased deferred payloads; `at`
  returns a lifetime-bound borrow and `pop` transfers an entry. Regressions check
  both count-table allocation expiry and actual native payload destruction,
  including a payload moved out of the collection.
- **Edit sessions:** preserve authorization and path-resolution order, local
  versus remote path conventions, streaming edit matching, indentation,
  snapshots, dirty-buffer decisions, formatting/saving and output serialization.
  `CleanSender` implements the source-local saved/reloaded/dirty-changed filter,
  one-shot send and sender-drop completion. The manual branch retains its
  biased priority over the permission prompt. Owned asynchronous results move
  through consuming helpers and emptied source containers.
- **Diagnostics and folding:** preserve update scheduling, weak view lifetimes,
  selection and toolbar behavior, fold actions, Unicode-safe fingerprints,
  restoration and rendering. Successful temporary upgrades release at the end
  of the operation; pending workers cannot keep a closed view alive.
- **ACP and terminal wrappers:** preserve process output and exit status,
  environment adjustments, observation/wait continuations, sandbox leases,
  terminal configuration, grid/cursor/color conversions and native delegation.
  Cross-module compilation also checks the signal-name fallback path.
- **Apple text:** preserve font selection/cache rules, filtering and per-family
  deduplication, feature/fallback propagation, UTF-8/UTF-16 conversion, shaping,
  ligature boundaries, rasterization and smoothing. Explicit owning guards
  release rejected fonts, unused native-font arguments, loading handles,
  descriptor collections, attributed strings, native lines and run fonts. Exact
  native counters cover normal, empty-result and early-error paths; only fonts
  inserted into the cache remain retained after shaping.
- **Diff multibuffers:** preserve intrinsic path keys, component ordering,
  conflict precedence, dirty refresh suppression, focus and pending navigation.
  Refresh uses at most 16 ordered lazy loads and yields before applying each
  result. Borrowed pending targets survive unrelated registrations; buffer,
  repository, snapshot and subscription owners release on skipped updates,
  stale removal, missing views/repositories and window errors.
- **Wasm host:** preserves CPU compilation versus Tokio loading stages, WASI
  setup, writable-path checks, version parsing, serialized calls, one-shot reply
  semantics, main-thread dispatch, status-source cleanup, conversions, epoch
  ticking and bounded compilation-cache configuration. Existing `wasmwit` and
  `wasmhostv080` translations supply version dispatch and API values. Tests
  exercise captured native store/delegate lifetimes, pending calls, rejected
  calls and cancellation using owned mock native jobs.
- **REPL sessions:** preserve kernel selection/startup, queued execution,
  shutdown/restart timer order, message routing, output blocks/inlays and UI
  callbacks. Owned kernels move through emptied source containers. Real Weak
  expiry and native counters verify editor upgrades, removed outputs, launch
  requests, forced shutdown and timers.

Per-module integration contracts and details are in the corresponding
`docs/*_adapters.md` files. The complete source maps are linked by the
[completed selection](top400_after300_batch8_selection.json).

## Validation

The collective gate uses unmodified **V 0.5.3 d6a14ea**, revision
`d6a14ea71908a8e4c5910d8d3d9db99b004287ff`. Both the ordinary launcher and explicitly
built ownership compiler identify that same revision. The managed checkout was
refreshed through `scripts/update_v.sh`; no compiler patch or historical pin was
applied. Earlier incremental receipts retain the revisions actually used for
their runs; this collective receipt validates the final sources together.

Every complete production module is compiled with:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

The validator builds each production module as a shared library, compiles and
runs every behavior suite normally and under AddressSanitizer and
UndefinedBehaviorSanitizer, verifies each negative fixture at its marked source
line, and runs an imported positive ownership control for each module. The
combined executable imports all ten modules, exercising 10 smoke
groups and 40 assertions, normally and sanitized.

The [collective receipt](top400_after300_batch8_validation.json) records source
identity, compiler revision and executable hashes, flags, normalized environment,
test results and complete module/dependency input fingerprints. Those inputs,
dependency sets, source maps and compiler identity must remain unchanged during
the run. Ambient flags and test-selection variables are cleared.

Process-wide leak scanning is disabled. Native release counters and Weak expiry
assertions check the exercised lifetime paths independently; sanitizer success
does not prove the absence of every leak or correctness of unexercised native
integration.

## External boundaries and compiler behavior

Required typed adapters represent missing GPUI/UI, executor, filesystem,
terminal, CoreText/CoreGraphics, Wasmtime/WASI and Jupyter operations. Unlinked
operations either require an implementation or report their missing adapter
explicitly. Source-local algorithms and control flow remain in V. These builds
validate the translated modules and their controlled adapter contracts; they do
not launch the complete native Zed editor.

Ownership testing exposed omitted cleanup for some owned parameters, erased
containers, generic payload destructors and nested scopes, plus a temporary
array-transfer use-after-free. The ports use function-root cleanup guards,
concrete owning collections, named consuming helpers and zero-or-one owner
arrays that are emptied during transfer. Borrowed helpers avoid consuming an
optional field when Rust only inspects it. These paths are covered by release
and sanitizer regressions without modifying the compiler. The mock Wasm native
job adapter explicitly destroys its captured payload on disposal because the
generic Arc payload destructor was absent in the generated code.

## Published source verification

All **177** recorded module, recursive local dependency and
validation-input file hashes match their Git blobs at published source commit
`14676c260ff11825a9aaa6b078016b1ae6f8e9fa`. The
[publication verification](top400_after300_batch8_publication.json) records the
source tree and collective receipt hash.

## Reproduction

Run from the repository root. The fetcher verifies all ten pinned source blobs.

```sh
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
(
  cd build/toolchain/v
  TMPDIR="$PWD/../../tmp" ./v -d ownership -o v_ownership cmd/v
)
python3 scripts/fetch_top400_after300_batch8_sources.py build/upstream-zed
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top400_after300_batch8.py build/upstream-zed \
  --sanitizers --output build/top400_after300_batch8_validation.json
```

Refreshing the compiler may select a newer upstream revision; the regenerated
receipt records that actual revision and outcome. Completed ports and reviewed
corrections were pushed incrementally to `main` while preserving concurrent
work in ranks 1–300.

Project-wide physical LOC, lexical code/comment/blank estimates and accepted
primary-source coverage are reported separately in the
[final progress snapshot](top400_after300_batch8_progress_after.md). LOC ratios
are not feature-completion percentages.
