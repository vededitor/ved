# Ninth source validation

Validated on **2026-11-29**. The ninth entry in `top50.txt` is
`crates/project/src/git_store.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

## Source and coverage

The complete source contains **548,039 bytes and 14,193 lines**. Its Git blob is
`bdf44c37c91961064e53afe5c57060d634332d12`, and its SHA-256 is
`d7b3ef080dd1e6419da7e776ec52a71a6f9f5d3d72182095712934ef54dfc50d`.
Both identities were checked against the pinned source.

The production sections are lines **1–11,861** and **13,864–14,193**. Together
these sections contain **472,357 bytes and 12,191 lines**. The inline Rust test
module at lines 11,862–13,863 is excluded, as are six separately identified
test/test-support helpers. The suffix includes `compute_snapshot` and the four
final status conversion helpers; it is part of this translation.

The `gitstore` module contains 46 production V files and five regression files.
Its inventory accounts for **386 production function entries**, **six excluded
helpers**, all **58 RPC registrations**, and **304 comments outside the inline
test module**. Original comments are preserved exactly in the indexed V comment
ledger; implementation comments explain the corresponding V control flow and
ownership decisions.

`python3 scripts/check_translation.py` passed all ten source inventories and
their applicable comment checks. The GitStore checker also requires the five
production functions after the inline test module. All four partition maps
agree with the combined translation map. Regenerating the complete GitStore
inventory matched the recorded inventory, and the inventory script's default
mode produced unchanged Git-panel and editor-element inventories.

These checks establish declaration and comment coverage. They are not a proof
of behavioral equivalence. See the [source provenance](git_store_upstream.json),
[source inventory](git_store_source_inventory.json),
[function map](git_store_translation_map.json), and
[comment manifest](git_store_comment_preservation.json).

## Ownership compilation

The compiler base is **V 0.5.2**, revision
`7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`. The final compiler includes the
previously recorded map metadata allocator patch described below. It reports
`V 0.5.2 7fc0a72`; the local compiler binary's SHA-256 is
`fdd32a2e9ce09e36acc3b0a51393fe018256788a572c5e9614ea258a95b6eacd`.

The whole-module ownership check, native shared-library build, and combined
executable build completed with **exit status 0**:

```sh
v_ownership_gitstore -ownership -enable-globals -nocache \
  -check -shared gitstore

v_ownership_gitstore -ownership -enable-globals -nocache -no-parallel \
  -shared -o build/libgitstore.so gitstore

v_ownership_gitstore -ownership -enable-globals -nocache -no-parallel \
  -o build/zed_acp_thread .

./build/zed_acp_thread
```

The GitStore ownership check and library build emitted **no diagnostics**.
The combined build emitted existing notices in `conversation`, `agentpanel`
and `workspace`, with no warnings or errors. The executable ran with exit
status 0. Its GitStore integration output was:

```text
Git store: repositories: 1; RPC handlers: 58; active repository: 1
Pending Git store host requests: 0
```

The example applies an explicitly supplied remote repository snapshot and
executes the translated store logic. Its settings, transcript, conversation,
ThreadView, workspace, LSP, Git panel, AgentPanel and editor examples also
completed. It does not open a live Git repository or execute native host work.

The new module contains no `unsafe` blocks. Its constructors reject builds
without `-ownership`. Owned snapshots and continuations implement `IClone`;
readonly accessors borrow retained records and explicitly clone independently
owned values. Runtime regressions repeat cache reads: a first successful read
must not consume a repository, diff, commit, initialization or askpass record.

## Focused regression results

**All 82 tests passed across five suites.** Each suite was compiled directly
with `-ownership -enable-globals -nocache -no-parallel`, then its executable was
run. Every suite's final build and execution returned exit status 0 with no
compiler diagnostics or runtime output.

| Suite | Tests | Behaviors exercised |
| --- | ---: | --- |
| `models_test.v` | 16 | Status/protocol compatibility, snapshot deltas, OIDs, branch/worktree conversions, path styles, filesystem continuations, registry permalinks and bounded discovery probes |
| `store_paths_test.v` | 6 | Remote path separators, nested repository routing, parking, path coalescing and shared repository membership after worktree removal |
| `repository_focused_test.v` | 24 | Serial and keyed jobs, ordered saves, held store callbacks, object-read limits, captured state generations, two-phase scans, native mutation order, askpass encryption/lifetime, fetch timers, graph/search/commit streams and actual wire conversions |
| `diff_focused_test.v` | 21 | Revision batching/retries, binary decoding, allocation identity, UTF-8 index patches, native preflight, recalculation ordering, conflict waiters, whole-file writes, hunk callbacks, failure settlement and captured backend routing |
| `store_rpc_test.v` | 15 | Registrations and validation, clone failures, remotes/URLs, cached diffs, shared commit receivers, stream chunks/cancellation, Unicode limits, blame versions, permalink jobs, trust acknowledgments and sharing generations |

The permalink regression covers both RPC and direct store entry points. It
reproduced a stalled direct call when a provider reply was replaced by a bridge
reply without changing the reply count. The runtime now compares reply IDs to
detect that progress. The final test verifies that completing the native request
releases the serial job and completes the direct continuation without an extra
poll. The sharing regression also checks that a failed downstream worker clears
the state captured by later jobs.

The committed runner reproduces the direct compile-and-run sequence:

```sh
V_COMPILER=/absolute/path/to/v_ownership_gitstore ./scripts/test_gitstore.sh
```

The pinned compiler's bundled test driver fails its own ownership checks, so
the runner directly compiles each `_test.v` file. Ownership checking remains
enabled for every regression executable and the translated module.

These are V translation regressions using explicit native fixture completions.
The upstream Rust test module was not translated or run. Regression suites in
the previously completed Zed modules were not rerun during this ninth-source
work; their earlier records retain their original scope.

## Compiler runtime allocator patch

The unpatched cached ownership compiler crashed in
`ownership_collect_synthetic_drop_types` while growing the visited-node map.
Its `-prealloc` runtime's `v_realloc` copies the requested new allocation size
from the old, smaller allocation. The existing rank-10 toolchain patch avoids
that copy in `VMapData.reserve_metas` by allocating fresh zeroed metadata,
releasing the old metadata, and rebuilding from unchanged dense entries.

The patch is [v-prealloc-map-rehash.patch](../scripts/toolchain/v-prealloc-map-rehash.patch),
SHA-256 `fe331569a25bb7a316fe4feea0ed5b33d8f2a2eaa6f4f5e223dcc498f79c2ba5`.
It changes compiler runtime allocation, not ownership analysis or translated
application logic. From the pinned V checkout, the compiler used here was
bootstrapped with:

```sh
git apply --unidiff-zero /absolute/path/to/zed.v/scripts/toolchain/v-prealloc-map-rehash.patch
./v -d ownership -gc none -prealloc -nocache -no-parallel \
  -o v_ownership_gitstore cmd/v
```

The bootstrap completed with exit status 0 and no diagnostics. The five nearby
V `map_hash_integer_test.v` regression cases also compiled with preallocation
and ran successfully. These compiler-runtime cases are separate from the 82
GitStore tests. The allocator flags above apply to the compiler process;
all translated target builds retain `-ownership`. The original compiler binaries
were preserved. See [toolchain metadata](toolchain.json) and the README build
instructions for reproduction.

## Integration and native boundaries

Before publication, the checkout was fast-forwarded to the independently
completed rank-10 commit
[`945733b0ecd901b02df5ae480b3504eb07afe0a3`](https://github.com/vlang/zed.v/commit/945733b0ecd901b02df5ae480b3504eb07afe0a3).
That settings translation, its compiler patch and its validation history were
retained. The repository now covers ranks **1–10 in nine V modules**; ThreadView
shares `conversation` with the second source. `top50.txt` is unchanged.

Missing external-module functions are represented by explicit typed native
requests and effects. Native Git, filesystem/process execution, GPUI entities,
text decoding, diff calculation, hosting providers, crypto and transport need
host implementations. A request awaiting a result stays pending until a real
completion is supplied; issuing a request does not manufacture success.
Source-local scheduling, mutation, conversion, validation and continuation
decisions execute in V.

The [main adapter guide](git_store_adapters.md),
[repository contracts](git_store_repository_adapters.md), and
[buffer/diff contracts](git_store_diff_adapter.md) describe these boundaries
and the supplied reply shapes. The current validation establishes compilation
and the documented fixture behaviors, not a working native Zed application.
