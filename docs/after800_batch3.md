# Approved twenty-source extension: ranks 842–861

This batch translates twenty previously unclaimed Rust sources from the existing
`top1000.txt` ranking. The user explicitly approved extending the original
`top800.txt` selection after its remaining eligible range was exhausted. All
ranks **842, 843, 844, 845, 846, 847, 848, 849, 850, 851, 852, 853, 854, 855, 856,
857, 858, 859, 860, and 861** were printed before translation. Ranks 1–400 were
excluded. Parallel implementations and reviewed corrections were published
incrementally to `main`.

## Source identity and coverage

The source revision is
[`1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/tree/1ee5d079e0c70319134f3579db345be210b808bb).
The completed production maps account for **251 Rust functions/declarations**,
**187 original production comment tokens**, and **5,796 production-section Rust
lines**. Rust test-only sections are excluded from those production counts.
Each translation map binds exact source ranges, source hashes, functions and
comments to the V implementation. The V behavior suites exercise the translated
branches and ownership boundaries.

The [selection proof](after800_batch3_selection_proof.json) examines immutable
baseline `5af09d06037fa71c2a5473ef45d2d3ebc3d164bb`, including primary and
supplemental maps, completion claims, reservations, and existing production
references. It also accounts for the partial ports at ranks 812 and 826. It
proves these are the next twenty unclaimed entries after rank 400, checks all
1,000 ranking path/blob bindings against the pinned Rust tree, and verifies the
selected raw source bytes and production inventories. It reuses the established
ranking and preserves the original top800 prefix; it does not claim a fresh
ranking of every Rust blob. These twenty files lie beyond the original 800 and
do not increase its completion numerator.

| Rank | Pinned Rust source | V module and adapter contract | Functions | Comments | Behavior groups |
| ---: | --- | --- | ---: | ---: | ---: |
| 842 | `tooling/xtask/src/tasks/workflows/deploy_docs.rs` | [deploydocsworkflow](deploydocsworkflow_adapters.md) | 19 | 7 | 6 |
| 843 | `crates/ztracing/src/web.rs` | [ztracingweb](ztracingweb_adapters.md) | 16 | 0 | 10 |
| 844 | `crates/acp_thread/src/subagents.rs` | [acpthreadsubagents](acpthreadsubagents_adapters.md) | 5 | 17 | 5 |
| 845 | `crates/sqlez/src/migrations.rs` | [sqlezmigrations](sqlezmigrations_adapters.md) | 3 | 17 | 7 |
| 846 | `crates/repl/src/kernels/ssh_kernel.rs` | [replsshkernel](replsshkernel_adapters.md) | 10 | 5 | 11 |
| 847 | `crates/go_to_line/src/cursor_position.rs` | [cursorposition](cursorposition_adapters.md) | 9 | 6 | 6 |
| 848 | `crates/debugger_ui/src/dropdown_menus.rs` | [debuggerdropdownmenus](debuggerdropdownmenus_adapters.md) | 5 | 0 | 8 |
| 849 | `crates/terminal/src/terminal_settings.rs` | [terminalsettingscore](terminalsettingscore_adapters.md) | 3 | 9 | 5 |
| 850 | `crates/editor/src/inline_input.rs` | [editorinlineinput](editorinlineinput_adapters.md) | 13 | 0 | 10 |
| 851 | `crates/ui/src/components/icon.rs` | [uiicon](uiicon_adapters.md) | 28 | 33 | 7 |
| 852 | `crates/collab/src/db/queries/extensions.rs` | [collabextensionsquery](collabextensionsquery_adapters.md) | 7 | 1 | 8 |
| 853 | `tooling/crates_io_client/src/real_crates_io_client.rs` | [cratesiorealclient](cratesiorealclient_adapters.md) | 19 | 8 | 9 |
| 854 | `crates/git_hosting_providers/src/providers/sourcehut.rs` | [sourcehutprovider](sourcehutprovider_adapters.md) | 11 | 8 | 4 |
| 855 | `crates/gpui/src/elements/deferred.rs` | [gpuideferred](gpuideferred_adapters.md) | 8 | 8 | 2 |
| 856 | `crates/agent/src/global_skills.rs` | [agentglobalskills](agentglobalskills_adapters.md) | 20 | 30 | 7 |
| 857 | `crates/ui/src/components/label/highlighted_label.rs` | [uihighlightedlabel](uihighlightedlabel_adapters.md) | 30 | 11 | 6 |
| 858 | `crates/editor/src/linked_editing_ranges.rs` | [editorlinkedranges](editorlinkedranges_adapters.md) | 9 | 20 | 9 |
| 859 | `crates/project/src/lsp_store/folding_ranges.rs` | [lspfoldingranges](lspfoldingranges_adapters.md) | 6 | 4 | 9 |
| 860 | `crates/agent_ui/src/agent_configuration/tool_picker.rs` | [agenttoolpicker](agenttoolpicker_adapters.md) | 17 | 0 | 10 |
| 861 | `crates/auto_update_ui/src/auto_update_ui.rs` | [autoupdateui](autoupdateui_adapters.md) | 13 | 3 | 14 |

The [completed selection manifest](after800_batch3_selection.json) links each
source to its full function/comment map and individual validation receipt.

## Ownership translation

The modules use the current unmodified V ownership checker and apostrophe
lifetime syntax, following [V's ownership documentation](https://github.com/vlang/v/blob/c14e93ee0cdade3ba3dde2d89482a8ae28f99278/doc/ownership.md).
Consuming builders, tasks, state replacements and native leases express Rust
moves. Explicit borrows describe temporary access. Shared resources and retained
callbacks use `sync.arc` strong owners, while weak entity targets allow pending
work to observe destruction without keeping the target alive.

Several source details needed direct ownership checks:

- Tool-picker constructors preserve the original shared tool-name and MCP
  server-ID allocations. Tests compare allocation identity, exact owner counts
  and Weak expiry through filtering and destruction.
- Inline-input subscriptions retain the change handler captured by that
  subscription. A retained old subscription still invokes its original handler
  after a replacement input opens. Player colors copy their complete value;
  retained syntax and status resources remain shared.
- Kernel startup, global-skill RPC tasks and update callbacks retain the clients,
  native handles and request values they need across pending execution. Error
  and cancellation paths release acquired owners. A shutdown request can outlive
  its kernel through its own retained client and identifier.
- Highlighted labels retain their text storage, and selected optional accessors
  return owned immutable projections. These representations prevent the
  unchecked borrowed-storage escapes observed with the current compiler.
- Explicit cleanup preserves whole owners during fallible handoffs and releases
  temporary upgraded Weak handles. Tests check native release counters and
  final-owner expiry where ordinary successful execution would miss retention.
- Source value semantics remain exact where they affect decisions: durations
  retain seconds and nanoseconds, JSON port parsing retains u64 integers,
  native paths keep their bytes until the required lossy RPC conversion, and
  UTF-8 positions and highlight ranges preserve their source units.

Each module README and adapter guide records its specific storage adaptations.
The ownership controls establish the tested move and lifetime guarantees; they
do not claim that the current V checker implements every Rust borrow-checker rule.

## Missing-module and native-service contracts

Missing functions are represented by typed host operations, owned native leases,
immutable snapshots or opaque protocol values. The translated production
branches construct real requests, order operations, inspect results and carry
errors through those contracts. Required unconnected operations fail explicitly.

The [adapter guides in the table](#source-identity-and-coverage) describe the
remaining attachments. They include GPUI drawing and event scheduling, project
and language-server RPC, persistent settings and files, HTTP clients, SSH
processes, Jupyter sockets, and the extension database backend. Full protocol or
model values remain opaque only where the selected Rust file itself passes or
stores them without interpreting their contents.

SQLite migration tests execute against the native SQLite C API. Browser tracing
uses an actual synchronized queue and wakeup mechanism; browser Performance API
calls remain a host boundary. Other network, UI, filesystem and database
services use deterministic adapters for the tests. The receipts cover these
twenty modules and their combined executable; connecting every service to the
interactive desktop application is separate integration work.

## Validation results

The compiler was refreshed and built with `scripts/update_v.sh` before this
batch, then held unchanged while the modules were validated:

- **V 0.5.3 c14e93e**, revision
  `c14e93ee0cdade3ba3dde2d89482a8ae28f99278`.
- Executable SHA-256
  `9b75f1da6f7f8f27393d65553b765cacca53379f84bed2be37f85c312cb73bac`.
- Ownership checking is integrated in the managed `v` executable. No patches,
  historical compiler downgrade or cached ownership delegate was used.

Every production module builds with:

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none -no-parallel -W -no-skip-unused
```

**153 behavior groups** and **20 imported positive ownership controls** pass
normally and under AddressSanitizer/UndefinedBehaviorSanitizer. **22 negative
ownership controls** fail compilation at their annotated line with the expected
ownership diagnostic. These include moved values, consumed task/name arrays,
and an escaping highlighted-label borrow.

The [combined example](../examples/after800_batch3/main.v) imports and executes
all twenty positive controls, including their assertions. It compiles and runs
normally and under ASAN/UBSAN. Its C compilation adds `-parallel-cc` with
`VJOBS=1` to split the generated C into upstream-managed translation units while
limiting native compiler memory use. Ownership checking and all other gate flags
remain enabled.

Sanitizer leak detection is disabled (`ASAN_OPTIONS=detect_leaks=0`);
`UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1` makes undefined behavior fail
the run. Targeted release, cancellation, allocation-identity, strong-count and
Weak-expiry assertions cover the relevant lifetime behavior explicitly.

The [aggregate receipt](after800_batch3_validation.json) has execution model
`verified_module_gates_and_fresh_combined_execution`: it collects successful
module gates whose complete source/dependency file sets and validation inputs
still match, then freshly builds and runs the combined example. It does not
label collected module evidence as a new execution of every individual test.
All local combined-example imports and their transitive dependencies must be
inside the recorded scopes. The aggregate also checks before and after combined
execution that the compiler tree is unchanged and `cmd/v` and `vlib` contain no
untracked files, including ignored files. This additional compiler-input check
is explicitly scoped to aggregate execution.

The [publication proof](after800_batch3_publication.json) reads only the named
immutable commit's blobs for project and receipt data. It checks exact module
and dependency file sets, source and input hashes, all twenty module receipts,
the combined dependency closure, and selection identity. Supporting prose and
adapter contracts are separately identified without claiming that they were
execution inputs. The proof names the published source/report commit; its own
later addition cannot be part of its self-hash. See also the
[toolchain record](after800_batch3_toolchain.md).

## Reproduce the checks

Run from the repository root with GCC, the native SQLite development library,
Python 3 and the build dependencies required by the upstream V update script.
The repository policy requires refreshing the unmodified compiler for a new
validation run. A later upstream compiler may produce different results; retain
that run's actual compiler identity and diagnostics.

```bash
set -euo pipefail
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
python3 scripts/fetch_after800_batch3_sources.py build/upstream_after800_batch3
python3 scripts/assemble_after800_batch3_example.py
mkdir -p build/after800_batch3_recheck
batch3_gate_args=()
while IFS= read -r batch3_module; do
  batch3_report="build/after800_batch3_recheck/${batch3_module}.json"
  flock build/.ownership-compile.lock python3 scripts/validate_after800_batch3.py \
    build/upstream_after800_batch3 --module "$batch3_module" --sanitizers \
    --output "$batch3_report"
  batch3_gate_args+=(--report "$batch3_report")
done < <(python3 -c 'import json; d=json.load(open("docs/after800_batch3_selection.json")); print("\n".join(r["module"] for r in d["modules"]))')
flock build/.ownership-compile.lock python3 scripts/collect_after800_batch3.py \
  build/upstream_after800_batch3 "${batch3_gate_args[@]}" \
  --output build/after800_batch3_recheck/aggregate.json
```

Keep the chosen compiler and source files unchanged during that run. The fetcher
checks each pinned source blob and its byte/line counts. The validator audits all
mapped production declarations/comments and runs the module gates. The collector
rejects stale gates or omitted modules before executing the combined program.

To regenerate historical eligibility, provide a Rust Git checkout containing
the pinned source tree to `scripts/verify_after800_batch3_selection.py` with
`--source-git`, and retain the recorded selection baseline in this repository.
The existing proof is tied to that historical baseline, not to today's completed
module directories.

To verify a published snapshot, supply its full, independently confirmed commit
SHA to `scripts/verify_after800_batch3_publication.py --revision` and choose a new
`--output` path. This final command reads committed evidence; it does not compile
or contact GitHub. The running verifier and its Git-blob reader must match the
chosen committed versions.
