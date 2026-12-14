# Ten translations after rank 300

This batch selects ten previously untranslated primary sources from `top400.txt`,
strictly after rank 300. The selection baseline, pinned source blobs, and completion
status are recorded in [the selection manifest](top400_after300_selection.json).
The first 300 entries remain outside this batch's translation scope.

All sources use Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.
The source audit maps **192 production functions** to V implementations and checks
**578 production comment tokens** against indexed V comment ledgers. Inline and
standalone Rust test code is excluded from the production inventory; focused V
behavior suites exercise the translated implementations.

| Rank | Rust source basename | V module | Production functions | Comment tokens |
| --- | --- | --- | ---: | ---: |
| 302 | `reorder_patch.rs` | [reorderpatch](../reorderpatch/) | 22 | 148 |
| 306 | `streaming_fuzzy_matcher.rs` | [streamingfuzzymatcher](../streamingfuzzymatcher/) | 18 | 55 |
| 307 | `udiff.rs` | [unifieddiff](../unifieddiff/) | 23 | 29 |
| 312 | `task_template.rs` | [tasktemplate](../tasktemplate/) | 11 | 79 |
| 323 | `patch_metrics.rs` | [patchmetrics](../patchmetrics/) | 24 | 67 |
| 331 | `bounds_tree.rs` | [boundstree](../boundstree/) | 15 | 75 |
| 334 | `streaming_parser.rs` | [streamingeditparser](../streamingeditparser/) | 8 | 60 |
| 358 | `time_format.rs` | [timeformat](../timeformat/) | 29 | 43 |
| 383 | `streaming_diff.rs` | [streamingdiff](../streamingdiff/) | 21 | 7 |
| 400 | `path_key.rs` | [pathkey](../pathkey/) | 21 | 15 |

Each `docs/<module>_translation.json` contains source line mappings, source identity,
production ranges, and the complete comment inventory. Those records are checked
against the pinned Rust files, rather than only against their expected counts.

## Ownership translation

The modules compile with upstream V's `-ownership` mode enabled. Read operations
borrow their inputs and receivers; state changes use mutable borrows. Values that
outlive their inputs own independent data or explicitly cloned shared handles.

`DiffParser['a]`, `OffsetUnifiedDiffBuilder['a]`, and `CowText['a]` preserve borrowed
input lifetimes with current apostrophe lifetime syntax. Consuming `finish`
operations transfer their owners. Negative compile fixtures check that local
borrows cannot escape and that moved values cannot be reused.

`Counts`, `CountsDelta`, and `VariableMap` are explicit owning wrappers around maps.
They retain Rust's ownership of returned collections where the current V compiler
does not consistently infer ownership for standalone map returns. The fuzzy
matcher's query-lines accessor returns an owned snapshot, allowing it to remain
valid across subsequent matcher updates.

Path keys and buffer snapshots use actual upstream `sync.arc.Arc` allocations;
deferred excerpt tasks retain their captures and hold a `Weak` target. Lifecycle
regressions check surviving event owners, cancellation, and release of shared
resources. Explicit `drop_owned` calls consume temporary owners where the current
compiler omits their implicit cleanup. No compiler source patches or disabled
ownership checks are used.

## Integration contracts

Missing dependencies have typed local adapters so the selected modules compile
and their source-local logic executes. Their contracts are documented separately:

| Area | Adapter contract and remaining integration |
| --- | --- |
| [Patch reordering](reorderpatch_adapters.md) | Owned patch/hunk/line values preserve parsing, normalization, edit extraction, ordering, locations, and rendering. |
| [Unified diffs](unifieddiff_adapters.md) | `LineDiffAdapter` accepts the missing Histogram diff engine. The supplied exact LCS adapter generates valid minimal diffs but can choose different matches on ambiguous repeated lines; its time and memory cost are quadratic in the input line counts. |
| [Patch metrics](patchmetrics_adapters.md) | Sibling patch/tokenization helpers have executable adapters. A local LCS script supplies the inserted/deleted token counts used by the source, with quadratic worst-case time and memory. |
| Streaming [parser](streamingeditparser_adapters.md), [matching](streamingfuzzymatcher_adapters.md), and [diff](streamingdiff_adapters.md) | Typed edit events, immutable buffer snapshots, UTF-8/line operations, and the local rope adapter expose the missing edit-session and text services. The state machines and matching/diff algorithms execute locally. |
| [Task templates](tasktemplate_adapters.md) | Context, shell, and terminal records carry resolved data. JSON preserves serde defaults, duplicate-field rejection, enum forms, positional structs, and null distinctions. Terminal execution remains external. Task IDs are stable within V; map iteration differences can make them differ from Rust IDs. |
| [Bounds tree](boundstree_adapters.md) | Generic numeric geometry and primitive kinds replace GPUI value types. Owned node arrays and child indices preserve the tree's branching and ordering logic without pointer traversal. |
| [Time formatting](timeformat_adapters.md) | Calendar and fallback formatting execute locally. `NativeDateFormatter` exposes Core Foundation and WinRT formatting; native bindings remain external. Windows error fallback and native date/time call order follow the source. |
| [Path keys and excerpts](pathkey_adapters.md) | Ordered vectors replace persistent tree operations. Buffer reads, anchor relocation, diff transformation, synchronization, subscriptions, and scheduling have explicit adapter contracts. Native CRDT ordering, diff-base anchors, live synchronization, and the GPUI executor remain external. |

These builds validate the ten selected modules and their combined example. They
do not constitute a build of the complete Zed editor or its native GUI services.

## Recorded validation

The complete run passed with unmodified **V 0.5.2**, revision
`10f53cd38904cc5eb2ff11ca76832c90cccb1443`: all ten production modules,
**97 behavior groups**, **16 expected ownership rejections**, and the combined
executable. Every behavior suite and the combined executable also passed GCC
AddressSanitizer and UndefinedBehaviorSanitizer. The report retains the compiler
and source fingerprints for this result; its revision is a historical record,
not a compiler pin for future work.

## Reproduce validation

First refresh the unmodified upstream compiler, following the repository policy:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
export TMPDIR="$PWD/build/tmp"
mkdir -p "$TMPDIR"
```

Provide a Zed checkout at the pinned revision as the source-root argument:

```sh
python3 scripts/audit_top400_after300.py /path/to/pinned/zed
python3 scripts/validate_top400_after300.py /path/to/pinned/zed --sanitizers
```

The validator compiles each production module with `-no-skip-unused`, compiles and
runs each behavior suite directly, verifies the exact diagnostic header of every
ownership-negative fixture, and builds/runs the ten-module example. It records
compiler revisions and executable hashes, normalized compiler flags, local
dependency fingerprints, test outcomes, and the actual validated file hashes.
It removes successful build outputs while retaining logs and the JSON report in
`build/top400_after300*` to limit temporary disk usage.

Sanitizer builds use GCC AddressSanitizer and UndefinedBehaviorSanitizer with
`-gc none`; leak detection is disabled. The result therefore records address and
undefined-behavior checks, not a whole-program memory-leak proof. Separate Arc/Weak
lifecycle assertions check the shared resources exercised by the path-key suite.

The complete recorded result is [top400_after300_validation.json](top400_after300_validation.json).
Earlier streaming-only receipts retain their historical file hashes; the batch
report supersedes them for files changed during final review.

The combined example can also be built on its own:

```sh
"$V_COMPILER" -ownership -cc gcc -gc none -no-parallel -W -no-skip-unused \
  -o build/top400_after300_example examples/top400_after300/main.v
build/top400_after300_example
```

The example generates and applies a patch, checks its metrics and parsed patch
representation, reconstructs streamed edits, finds a fuzzy-matcher result,
resolves a task template, inserts bounds, formats a timestamp, and creates a
multibuffer excerpt in one executable.

## Attribution

The GPUI bounds-tree translation retains Apache-2.0 headers and
[its crate license](../boundstree/LICENSE-APACHE). The other translated modules
follow the source crates' GPL-3.0-or-later licensing. The task-template Unicode
table retains its Rust/MIT provenance and the existing repository permission
notice. These are modified V translations of the pinned Zed sources.
