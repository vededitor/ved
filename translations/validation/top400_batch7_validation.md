# Seventh ten-file ownership batch within ranks 1–300

All ten selected primary Rust sources are translated and published to `main`.
They were previously untranslated at selection baseline
`89d70963b7c3e59aaffa9fc579fdfdfbe263ed94`. Every selected rank is at most 300.
The source maps cover **385 production functions or required declarations**,
**764 exact original comment tokens**, and **11,382 lines in production ranges**.
Inline Rust test modules and standalone test functions are excluded in place;
all production suffixes remain included.

Pinned Zed revision: `1ee5d079e0c70319134f3579db345be210b808bb`.
The [selection manifest](top400_batch7_selection.json) records exact source byte
counts, Git blobs and production ranges. Each module's translation map records
every source function and original comment.

## Translated sources

| Rank | V module | Primary Rust source | Production lines | Functions/declarations | Comments |
| ---: | --- | --- | ---: | ---: | ---: |
| 234 | [skillcreatorpage](../skillcreatorpage/) | [crates/settings_ui/src/pages/skill_creator.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/settings_ui/src/pages/skill_creator.rs) | 1,231 | 51 | 35 |
| 242 | [gpuitaffy](../gpuitaffy/) | [crates/gpui/src/taffy.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/taffy.rs) | 1,134 | 51 | 169 |
| 254 | [agentcontent](../agentcontent/) | [crates/settings_content/src/agent.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/settings_content/src/agent.rs) | 1,163 | 54 | 324 |
| 255 | [editfileeval](../editfileeval/) | [crates/agent/src/tools/evals/edit_file.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent/src/tools/evals/edit_file.rs) | 677 | 20 | 7 |
| 257 | [dockertransport](../dockertransport/) | [crates/remote/src/transport/docker.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/remote/src/transport/docker.rs) | 1,093 | 37 | 15 |
| 278 | [editormouse](../editormouse/) | [crates/editor/src/element/mouse.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/element/mouse.rs) | 1,231 | 14 | 25 |
| 288 | [wasmwit](../wasmwit/) | [crates/extension_host/src/wasm_host/wit.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/extension_host/src/wasm_host/wit.rs) | 1,308 | 30 | 8 |
| 290 | [languageregistry](../languageregistry/) | [crates/language/src/language_registry.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/language/src/language_registry.rs) | 1,189 | 62 | 65 |
| 291 | [taskinventory](../taskinventory/) | [crates/project/src/task_inventory.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/task_inventory.rs) | 1,157 | 41 | 59 |
| 295 | [projectsearchcore](../projectsearchcore/) | [crates/project/src/project_search.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/project_search.rs) | 1,199 | 25 | 57 |
| **Total** | **10** | | **11,382** | **385** | **764** |

## Final validation

Compiler: **V 0.5.3 7fc5ca6**, full revision
`7fc5ca674a0125a474fe0ad675900eb31a481c76`. The compiler was refreshed through
`scripts/update_v.sh`, remained unmodified, and used current apostrophe lifetimes.
Historical compiler snapshots were not used as pins for the final checks.

The final validation covers published source commit
[`b6cca7e7aed8`](https://github.com/vlang/zed.v/commit/b6cca7e7aed851d210cd0cf081f66a0ecaf9d880).
All ten focused module gates ran on this same compiler. Their frozen file hashes
were checked against both the working tree and committed blobs, and every exact
source/comment audit was rerun before the final combined compile, link and run.
The [complete receipt](top400_batch7_validation.json) records this execution
method, per-file fingerprints, module checks and publication history.

| Module receipt | Behavior groups | Intended ownership rejections | Imported positive controls | All production declarations |
| --- | ---: | ---: | ---: | --- |
| [skillcreatorpage](top400_batch7_skillcreatorpage_validation.json) | 37 | 4 | 2 | Passed |
| [gpuitaffy](top400_batch7_gpuitaffy_validation.json) | 15 | 2 | 1 | Passed |
| [agentcontent](top400_batch7_agentcontent_validation.json) | 15 | 3 | 1 | Passed |
| [editfileeval](top400_batch7_editfileeval_validation.json) | 18 | 3 | 1 | Passed |
| [dockertransport](top400_batch7_dockertransport_validation.json) | 12 | 2 | 1 | Passed |
| [editormouse](top400_batch7_editormouse_validation.json) | 18 | 2 | 1 | Passed |
| [wasmwit](top400_batch7_wasmwit_validation.json) | 15 | 3 | 1 | Passed |
| [languageregistry](top400_batch7_languageregistry_validation.json) | 10 | 2 | 1 | Passed |
| [taskinventory](top400_batch7_taskinventory_validation.json) | 10 | 3 | 1 | Passed |
| [projectsearchcore](top400_batch7_projectsearchcore_validation.json) | 41 | 4 | 1 | Passed |
| **Total** | **191** | **28** | **11** | **10 passed** |

Every production build and fixture used `-ownership -no-skip-unused -gc none`,
with `-enable-globals -no-parallel -cc gcc -nocache`. The
[combined executable](../examples/top400_batch7/main.v) also compiled and linked
every production declaration from all ten modules, then passed its pure-logic
smoke checks. It did not invoke native adapters.

### Focused AddressSanitizer checks

Focused ASAN checks passed **158 distinct behavior groups across eight modules**.
The receipt retains the tested compiler and source fingerprints for each run:

| Compiler revision | Focused ASAN groups |
| --- | ---: |
| `7fc5ca674a0125a474fe0ad675900eb31a481c76` | 104 |
| `c3eb07b214707c70793bfcede8198059c8bb599b` | 54 |

Final-source reruns cover all 41 project-search groups, 18 editor-mouse groups
and 15 Taffy groups after their ownership cleanup fixes. The other recorded
runs retain their historical source fingerprints; for example, the skill-page
render run used an earlier `page_types.v` version. All modules, including those
historical runs' modules, passed the final normal ownership gate on
`7fc5ca6`. This focused ASAN collection excludes
`editfileeval` and `wasmwit`.

Process-wide leak detection was disabled (`detect_leaks=0`). Native destructor
counts, channel closure, cancellation counts and weak-owner expiry assertions
remained active where implemented. This is focused cleanup evidence, not a
complete native editor integration or a claim of universal leak freedom.

## Ownership and native integration

The ports use V ownership checking, ordinary moves, explicit apostrophe lifetimes,
real Arc/Weak owners, consuming continuations and native Drop cleanup. Shared
clones retain allocation identity. Native resource identifiers are routing
metadata carried alongside their owner. They do not replace ownership.

Required typed interfaces provide missing imported services: GPUI/editor entities,
Taffy, Wasmtime and generated version bindings, filesystems/processes, HTTP/URL,
project models, language parsers, model providers and imported Serde/Schemars
macros. Source-local branch decisions, ordering, state changes and conversion
policy remain V code. The default Taffy solver reports a missing integration
rather than inventing a layout. Other native interfaces have required methods
and no default-success implementation.

The combined executable links every production declaration and exercises pure
logic. It does not start a GUI, Docker container, model request or Wasmtime guest.
A complete running editor still needs the documented native adapters.

### Source-specific behavior

- **Skill creator:** owned editor/subscription/theme handles, weak page callbacks,
  deferred updates, debounce cancellation, scope selection at save time, direct
  save-button invocation, boxed action cloning, all render children and focus
  order, anonymous GitHub fetch then one authenticated 404 retry, redirect
  prevention, bounded UTF-8 body handling and worktree existence/write sequencing.
  Fractional font weights and Rust Unicode whitespace rules are retained.
- **GPUI Taffy:** topology and node reuse, frame scopes, style/cache invalidation,
  reparenting, detached roots, callback replacement/eviction, logical/device
  coordinates, half-tie measurement rounding, grid repeats and absolute origins.
  The third-party solver itself remains an imported interface.
- **Agent settings:** complete field layout and comments, deprecated-field
  migration, first-match favorite updates, FnOnce callback retirement, exact
  integer-overflow handling, custom threshold/permission/provider schemas,
  pattern deduplication, server variants and minimal canonical write-path grants.
  Imported derive macros remain explicit contracts; this is not represented as
  a complete standalone JSON settings loader.
- **Edit-file evaluation:** setup/authentication order, cacheable final messages,
  system-template construction, streamed tool extraction, source retry limits,
  error distinctions, exact-diff/judge assertions, native-width scores and cleanup
  before the final executor drain. Model calls use required provider adapters.
- **Docker/Podman:** platform/shell discovery, server binary setup/fallback,
  argument/environment handling, redaction, bounded upload concurrency,
  copy/process-output race and timeout precedence, empty-file behavior and proxy
  lifetime. Native workers own real files, children, futures and channels.
- **Editor mouse:** event-phase routing, selection/drag/autoscroll, wheel
  coalescing and sensitivity, link/hover/blame decisions, context-menu placement,
  delayed gutter/diff indicators and remote-cursor expiry. Native menu and timer
  objects retain their actual owners.
- **Wasm dispatch:** all ten API dialects, feature/version gating, prerelease
  comparison, legacy configuration arguments, nested guest errors versus traps,
  DAP conversion/error order and actual Arc input retention. Native bindings must
  retain an exclusive Store lease through pending work and cancellation.
- **Language registry:** registration precedence, atomic extension notifications,
  lazy-load coalescing, stale-load forwarding, native grammar immunity, parser
  store restoration, failure caching, status subscribers and Unicode sort keys.
  Real read/write locks protect shared state and guards release at source scopes.
- **Task inventory:** settings sources, context resolution, history and LRU
  ordering, task/debug-scenario resolution, label/tag/hook lookup and native
  worktree/context lifetimes. Generic inventories preserve their separate types.
- **Project search:** local/open-buffer/remote setup, inclusion and ignored-path
  filtering, ordered stages and result limits, encoding fallback, worker priority,
  remote cancellation, adaptive batching and native path/anchor/encoding values.
  Pending channels register real wake callbacks. Required native executor
  contracts retain CPU/filesystem work on background workers and model access
  on the owning GPUI thread; deterministic fixtures validate the local pipeline.

### Compiler and lifetime details

The compiler is unmodified. Explicit local destruction handles observed cleanup
omissions for heap-promoted temporary owners, popped native futures, callback
captures and partial-field transfers. Tests check native destruction and Weak
expiry instead of relying on process exit or garbage collection. Owning optional
payloads use scoped zero-or-one containers where mutable option projection would
otherwise copy an owner. The full-declaration flag is also used on fixtures to
keep imported generic destructors reachable.

Concrete ordered-wait records retain complete owning receivers or futures where
the compiler omitted destruction for a directly nested generic channel payload.
Remote registration transfers explicitly clone the receiver, then retire the
original aggregate; queued jobs cancel their future and free its backing array.
The combined build also checks ownership across module boundaries: cached layout
style is converted before moving its node into the cache, and repeated mouse-hint
access preserves the value's ownership explicitly.

Ownership negatives require the intended diagnostic from a real compiler error;
an unrelated compilation failure does not count. Positive imported controls
exercise valid retention, cloning and repeated borrowing. Runtime validation also
fails on repeated-free diagnostics even if the process returns zero.

Observed compiler checks do not reject every possible escaped reference through
an aggregate or container header. The language-registry fixture proves the native
Arc borrow boundary that it actually rejects; it does not claim general proof
for every array-returning getter. The native Wasmtime bridge enforces the
suspended Store lease. Adapter contracts and these limits are part of the port,
not claims that the compiler proves all Rust lifetime properties.

## Reproduction

Refresh the managed compiler from upstream, as required by AGENTS.md, then run:

```sh
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch7.py --require-complete --jobs 3
```

Use `--module <name>` for a focused audit/build/test/ownership-fixture run.
The validator fetches exact pinned Rust blobs when absent, verifies their Git
identities, audits mappings and comments, compiles all production declarations,
runs every focused suite, checks positive/negative ownership fixtures, and
compiles/runs the combined example. Native adapter integration remains separate.

## Incremental publication

Completed translations were published incrementally, preserving concurrent work on `main`.

| Commit | Published change |
| --- | --- |
| [55251203fe95](https://github.com/vlang/zed.v/commit/55251203fe9574ee3de37461d4cc5582020e07a3) | Reserve ten previously untranslated sources within ranks1–300 and add audit gate |
| [4ee11dc6451a](https://github.com/vlang/zed.v/commit/4ee11dc6451aaf83616cf6dbdf7852a44988e1a3) | Publish Docker/Podman transport and GPUI Taffy layout |
| [8efb2049da34](https://github.com/vlang/zed.v/commit/8efb2049da34e0511eeea19a1a5fe4fb2be2ab62) | Publish versioned Wasm extension dispatch |
| [ccc37a91a3df](https://github.com/vlang/zed.v/commit/ccc37a91a3df87fc0c7d07c33f0c0bf855a69ff2) | Publish agent settings, task inventory, editor mouse and edit-file evaluation |
| [b530cc1112d5](https://github.com/vlang/zed.v/commit/b530cc1112d5dcfa8cb0adebe8600851204a3481) | Publish language registry |
| [2e2a3d2eb13c](https://github.com/vlang/zed.v/commit/2e2a3d2eb13c3f96807537309379d6c584b0c8bc) | Preserve Rust Unicode whitespace in edit-file evaluation |
| [ef0e0ba30179](https://github.com/vlang/zed.v/commit/ef0e0ba301797f49230b0df850cb4b1e7d19e2d6) | Publish skill creator page and native-width evaluation scores |
| [3e41d8e96303](https://github.com/vlang/zed.v/commit/3e41d8e963037c40c22d06f242d59f6ba9841a92) | Publish project search with owned asynchronous stages and complete all ten primary translations |
| [b6cca7e7aed8](https://github.com/vlang/zed.v/commit/b6cca7e7aed851d210cd0cf081f66a0ecaf9d880) | Preserve layout cache and mouse glyph values across ownership transfers; allow batch-specific source inventories |

## Published source inventory

At the validated source commit, the [coverage ledger](top400_batch7_coverage.json)
records **341 of 400** primary sources
(85.25%), including **196 of 200**
in the original ranking. These repository-wide counts include other published
batches. All ten sources from this batch are counted exactly once. Reservations
and auxiliary mappings are excluded. This inventory does not rerun older
translations' correctness or integration checks.

Regenerate this batch's inventory from an immutable commit with:

```sh
python3 scripts/audit_top400_coverage.py \
  --revision b6cca7e7aed851d210cd0cf081f66a0ecaf9d880 \
  --selection docs/top400_batch7_selection.json \
  --output docs/top400_batch7_coverage.json
```
