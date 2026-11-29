# Ranks 23, 25 and 27: validation record

The Project Panel, Sidebar and MultiBuffer translations compile with ownership
checking and pass **80 native regression tests**. Each new module passes a
whole-module check and native shared-library build. The combined application
containing all **25 modules / 26 translated source files** builds and exits 0.

## Source scope

All three files come from Zed commit
[`1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/tree/1ee5d079e0c70319134f3579db345be210b808bb),
using the ordering in `top50.txt`.

| Rank | Rust source | V module | Production bodies | Interface declarations | Comments | Native tests |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| 23 | `crates/project_panel/src/project_panel.rs` | `projectpanel` | 198 | 0 | 249 | 16 |
| 25 | `crates/sidebar/src/sidebar.rs` | `sidebar` | 204 | 0 | 260 | 20 |
| 27 | `crates/multi_buffer/src/multi_buffer.rs` | `multibuffer` | 413 | 8 | 187 | 44 |
| Total | | | **815** | **8** | **696** | **80** |

Source SHA-256 digests:

- Project Panel: `8d6614c543bd6d2b44e48abd648bd5dc2c8dc12897baee251a4161d2f41d6ee3`
- Sidebar: `611e35ab053c2b3d431349a23d02c0ec6fc021c5af55ed60d788c3723a175f08`
- MultiBuffer: `3d16e03b46f1534ed0c308d7797935f203a3ccb00aae272779eadd949f0e7a3f`

Independent inventories match every function record, comment and production
section in the checked-in inventories. Source-local closures and macro behavior
are mapped alongside their enclosing functions. All comments are retained as V
comments with their original source-line markers and exact text in the ledgers.
Project Panel also audits 20 constructor structures, 41 generated actions and
62 macro invocations. Sidebar audits six constructors and 25 root render actions.
MultiBuffer records five macro groups, including all five production trace sites.

The scope includes production implementations after external test-module
declarations and test-support blocks. The unguarded Project Panel
`select_path_for_test` method remains included. Two Sidebar test-only helpers and
11 MultiBuffer test-support helpers are excluded; external Rust test suites are
outside these source files. These exclusions do not remove production suffixes.

## Compiler and commands

The compiler is V 0.5.2 at `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, with the two existing repository
[allocator](../scripts/toolchain/v-prealloc-map-rehash.patch) and
[serial instance-check](../scripts/toolchain/v-serial-instance-check.patch)
patches. Its executable SHA-256 is
`fb6c546ffc4e769375fb6a9f5d89e59268dcd27dbde2c9d22274f8b4ccf50cfe`.

Bootstrap in that patched V checkout:

```sh
./v -d ownership -gc none -prealloc -nocache -no-parallel \
  -o v_ownership_serial cmd/v
```

All new production and regression compilations use
`-ownership -enable-globals -nocache -no-parallel`. Ownership checks remain
enabled throughout. Select that compiler and reproduce the module checks,
native libraries and combined application with the existing build script:

```sh
export V_COMPILER=/absolute/path/to/v_ownership_serial
./scripts/build.sh
./build/zed_acp_thread
./scripts/test_projectpanel.sh
./scripts/test_sidebar.sh
./scripts/test_multibuffer.sh
python3 scripts/check_translation.py
```

The test runners compile each `_test.v` directly and run its executable. The
V test-driver program is not used. As in the repository build instructions,
`TMPDIR` and `VMODULES` may select prepared writable compiler directories.

## Final results

| Gate | Project Panel | Sidebar | MultiBuffer |
| --- | --- | --- | --- |
| Whole-module `-check -shared` | Passed | Passed | Passed |
| Native `-shared` library | Passed | Passed | Passed |
| Direct native regressions | 16 passed | 20 passed | 25 core + 19 metadata passed |
| Runtime output from tests | Empty | Empty | Empty |
| Source unchanged during gates | Yes | Yes | Yes |

There are zero compiler errors or warnings in these final module gates.
Sidebar emits three local-name shadowing notices per compilation; Project Panel
and MultiBuffer emit no diagnostics. The new regression executables produce no
assertion, panic, double-free or other runtime diagnostics.

The final combined build completed in **118.454 seconds**
with exit 0 and a measured peak child-process RSS of
**5,404,204 KiB** (5.15 GiB).
It emitted 16 compiler notices, zero errors and zero warnings.
All production-source hashes remained unchanged during compilation. The
application then exited 0 and produced the expected new module summaries:

```text
project_panel: 7 subscriptions; 1 native task pending before release; 0 pending after cleanup
Sidebar width 420 → 320; 1 native request pending before release; 0 pending after shutdown
multibuffer: one
two, row 1, offset 4
```

`python3 scripts/check_translation.py` passes for all 26 source inventories.
`v fmt -verify projectpanel sidebar multibuffer` also passes. A second formatter
pass reflowed two struct literals; the affected native suites and combined build
were rerun after those changes and translation-map locations were regenerated.

The [machine-readable record](ranks_23_25_27_validation.json) contains the source
and compiler digests, per-file final module hashes, commands, elapsed times,
diagnostic counts, log digests and combined source fingerprint. Module hashes
include their native regression sources. The combined fingerprint covers all
production `.v` files and `v.mod`, excluding build outputs and test sources.

## Behavior and integration limits

The Project Panel regressions cover canonical state and optional reads,
visibility generations, diagnostics, folded selections, native transfer order,
partial failure and trash results, rename/undo ordering, paths, captured handles,
render-frame retention, menus and deferred scrolling. Sidebar tests cover row
rebuilding, notifications, MRU preview/restoration, rename callbacks, archive
rollback/cancellation, database reload order, detached tasks, popup lifetimes,
two-turn worktree callbacks, missing adapters and allocation cleanup.

MultiBuffer tests cover excerpts and text coordinates, UTF-8/UTF-16 clipping,
anchors, forward/reversed bytes, diff and deleted-base coordinates, edit and
selection grouping, stable native anchors, observer lifetimes, cloned snapshots,
borrowed optional/map reads, diagnostics, brackets, outlines and indentation.
Owned enclosing-indent continuations preserve yield and row-limit behavior.

Native services remain typed integration boundaries: GPUI, project/worktree,
filesystem, persistence, Git, models, native text buffers/CRDT, language/parser
metadata and other missing siblings need real host implementations. Unavailable
adapters fail explicitly or leave native work pending. Tests supply fixtures
inside test sources. The MultiBuffer sum-tree dependency uses ordered arrays and
prefix summaries, so lookups have linear complexity.

These results verify source coverage, compilation, ownership checks and focused
behavior. They do not establish differential equivalence with every Rust path
or a complete running native Zed application. Integration contracts are documented
for [Project Panel](project_panel_adapters.md), [Sidebar](sidebar_adapters.md) and
[MultiBuffer](multi_buffer_adapters.md).

## Integration investigation

An early combined build exited 137 while other compiler processes were active;
the cause was not independently confirmed. An experimental compiler bootstrap
using `-gc boehm -no-prealloc` subsequently reported a scope lookup error in
unchanged devcontainer code. That compiler mode and its temporary source
workaround were discarded. The final builds ran sequentially with the established
preallocated compiler above. This batch adds no compiler patches, changes to
previously translated modules or disabled ownership checks.
