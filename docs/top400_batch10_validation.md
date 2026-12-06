# Tenth ten-file ownership batch within ranks 1–300

**Status: passed and published.** All ten selected primary Rust sources were
translated into V, compiled with ownership checking, and linked into one
executable. **98 behavior groups** passed normally and
under **ASAN/UBSAN**, together with **17
intended ownership rejections** and **10
positive ownership controls**, also run under sanitizers.

## Scope and provenance

The selection stays within the requested **ranks 1–300** of `top400.txt`.
The ten sources were not previously translated at selection baseline
`70d13db013c9cc9bfe98240df075e31ace96e9c5`. Existing or separately reserved sources
at ranks 219, 223, 226, 236 and 250 were explicitly excluded. No already
implemented source was selected to fill this batch.

The pinned Rust revision is `1ee5d079e0c70319134f3579db345be210b808bb`. Exact source maps
cover **411 production functions**, **772
original comment tokens**, and **14,745
production-section lines**. The audit verifies pinned Git blobs and sizes,
ranking identity, complete production ranges, every mapped function target,
and every inventoried source comment. Inline Rust test modules are outside
the production inventory; the V behavior suites test the translated code.

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
| 214 | `crates/edit_prediction_ui/src/rate_prediction_modal.rs` | [ratepredictionmodal](../ratepredictionmodal) | 34 | 9 | 8 | 2 |
| 229 | `crates/gpui_web/src/events.rs` | [webevents](../webevents) | 60 | 240 | 11 | 1 |
| 232 | `crates/language_tools/src/lsp_log_view.rs` | [lsplogview](../lsplogview) | 44 | 5 | 10 | 2 |
| 239 | `crates/agent_ui/src/mention_set.rs` | [mentionset](../mentionset) | 42 | 34 | 13 | 2 |
| 245 | `crates/collab/src/db/queries/rooms.rs` | [dbrooms](../dbrooms) | 24 | 19 | 15 | 2 |
| 247 | `crates/git_ui/src/git_ui.rs` | [gituiinit](../gituiinit) | 49 | 2 | 5 | 1 |
| 252 | `crates/debugger_ui/src/session/running/breakpoint_list.rs` | [debuggerbreakpointlist](../debuggerbreakpointlist) | 41 | 8 | 6 | 1 |
| 253 | `crates/ui/src/components/data_table.rs` | [uidatatable](../uidatatable) | 59 | 114 | 9 | 2 |
| 262 | `crates/settings_content/src/theme.rs` | [themecontent](../themecontent) | 35 | 255 | 14 | 2 |
| 279 | `crates/gpui_macros/src/styles.rs` | [gpuistylemacros](../gpuistylemacros) | 23 | 86 | 7 | 2 |

Every module also has one imported positive ownership control. The
[selection manifest](top400_batch10_selection.json) and individual
`docs/<module>_translation.json` files record exact source identities and
function/comment mappings.

## Logic and ownership decisions

- **Prediction rating modal:** queue navigation, rating state, edit previews,
  cursor and related-file excerpts, and UTF-8 boundary handling are local V
  logic. Shared snapshots and weak UI callbacks own their captures. Boundary
  tests include exact EOF, offsets beyond EOF, and multibyte text.
- **Browser events:** listener registration/destruction, pointer and click
  state, keyboard mapping, selection, IME composition, clipboard paste and
  viewport handling are preserved. Listener handles unregister before their
  window owner is released; asynchronous image paste retains its blob owners.
- **LSP log view:** server selection, stream generation pruning, log filters,
  toolbar state, search delegation, cursor scrolling and long-line folding
  remain local. Retained streams and subscriptions release on destruction.
  Expired-workspace and weak-toolbar branches release temporary strong owners.
- **Mention set:** shared pending tasks, completion, label disambiguation,
  files, symbols, skills, threads, diagnostics, Git diffs, HTTP content,
  directories, selections and image/clipboard insertion are implemented as
  owned state machines. Final-owner destruction cancels pending operations.
  Native-count tests cover weak upgrades, tracked buffers, loading signals,
  image previews and failure cleanup. Loading/crease carriers transfer
  sibling owners explicitly so a moved field cannot destroy a returned owner.
- **Room database queries:** typed SQL requests preserve predicates, role and
  CLA checks, call cancellation, room creation/join/rejoin/leave, stale-member
  cleanup, project projections and connection filtering. Deferred work owns
  its database lease and request. Transaction guards retain room locks;
  rollback, commit, optional missing-room returns and abandoned work have
  exact native release assertions.
- **Git UI initialization:** registrations, workspace actions, repository and
  worktree flows, diff/commit navigation and modal behavior are translated.
  Deferred operations retain repository owners and weak workspace captures;
  subscription handles transfer without leaving an aliased array allocation.
- **Debugger breakpoint list:** line, data and exception breakpoint selection,
  editing, toggling, property navigation, rendering and persistence behavior
  are preserved. Shared path/resource owners remain alive across callbacks
  and delayed persistence work.
- **Data table:** resizing, minimum widths, pinned and scrollable columns,
  rows, headers, empty states and virtual rendering are implemented locally.
  Rust shared callback ownership is represented by callable interfaces held
  in real Arc owners. Tests destroy the original table and contexts, invoke
  retained callbacks, clone rendered rows, and verify one final release.
- **Theme settings:** all typed fields, defaults, merge behavior, schemas and
  JSON codecs are included. Regression tests verify consumed shared-name
  release, f32 rounding overflow, macro-derived omission of absent options,
  strict validation of ignored JSON values, and ordered font-feature merging.
  The generator and checked-in generated code agree on those contracts.
- **GPUI style macros:** parsing, style presets and generated setters preserve
  visibility, units, negative values, cursor styles, border widths and owned
  style values. The V emitter produces consuming receiver methods. Moved
  method owners and escaped field borrows have compile-time rejection tests.

Rust moves and borrows use consuming parameters, explicit references and
apostrophe lifetimes. Shared and weak captures use actual `sync.arc.Arc` and
`Weak` owners. `Drop` and explicit idempotent cleanup preserve deterministic
native destruction, including early-return and cancellation paths. All
corrections are in translated source; the compiler was not patched.

## External services

Missing GPUI/editor, browser DOM, database/SeaORM, project, filesystem, HTTP,
image and other sibling services have typed adapter contracts. The modules
implement source-local branching and state changes around those contracts.
Native service results are supplied by the host, and focused tests use
deterministic adapters with native release counters. The combined executable
exercises local algorithms and does not invoke live native adapters.

This validates the ten translation modules and their declared integration
boundaries. It does not establish that the complete native Zed editor runs.

## Validation and reproduction

Validation used unmodified **V 0.5.3 9631b42**, source revision
`9631b42b5dff41be739e6666d33bdee515bc45b1`, refreshed with `scripts/update_v.sh`.
Every production declaration was compiled with:

```text
-ownership -no-skip-unused -enable-globals -no-parallel -cc gcc -gc none -nocache
```

Each module was validated independently on frozen source and source-map
inputs. The final report rechecks every recorded SHA-256 and source audit,
then incorporates the combined executable's normal and sanitized builds.
The only repository-local dependencies, `acpmention` and `lsplogstore`, were
unchanged from selection and are included in the publication proof.
Negative fixtures must produce their intended ownership diagnostic; positive
controls must compile and run. Runtime repeated-destruction diagnostics fail
the gate even when the process returns zero.

ASAN and UBSAN use halt-on-error. LeakSanitizer is disabled; deterministic
native ownership is checked separately with strong-count, weak-expiration,
operation-cancellation and exact-release assertions. The
[combined example](../examples/top400_batch10/main.v) imports all ten modules
and links all production declarations, with no unused-code skipping.

To run the complete gate again from the repository root:

```bash
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch10.py \
  --require-complete --sanitizers --jobs 4
```

See the [aggregate validation receipt](top400_batch10_validation.json), the
per-module receipts linked from the selection manifest, and the
[publication proof](top400_batch10_publication.json).

## Publication and coverage

Completed modules were pushed incrementally to `main`, preserving concurrent
commits. The complete validated source snapshot is
[`77877b65ae771990788daab4896ed8bdc192ee12`](https://github.com/vlang/zed.v/commit/77877b65ae771990788daab4896ed8bdc192ee12).
The publication proof compares every recorded translation, source-map,
dependency, example and validation-input hash with that immutable Git tree.

The [committed coverage audit](top400_batch10_coverage.json) records
**375 of 400 sources (93.75%)**, up from
**365 of 400** at selection. These are accepted primary source
mappings with committed V code and completion evidence; this inventory is
separate from full editor integration readiness.
