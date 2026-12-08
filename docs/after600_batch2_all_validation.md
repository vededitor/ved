# Twenty ownership ports after rank 600

All **20 selected Rust sources** have completed production translations, source/comment audits and ownership validation. They map **357 production functions**, retain **409 original production comment tokens**, and cover **7,798 production-section Rust lines**.

## Selection and scope

The first 600 ranking entries were skipped. At the selection baseline, only three unclaimed sources remained within ranks 601–800: 617, 624 and 671. The user authorized extending the same pinned ranking beyond 800 for the remaining 17. All 20 sources were untranslated at their recorded selection baselines.

The extension selects 801–811, 813–814, 816–817 and 819–820. Entries 812, 815 and 818 are excluded because earlier modules already contain partial translations. Entry 812's existing dependency adapters cited only a basename; a direct code review found them and the selection was corrected before translating it.

The original top800.txt remains byte-for-byte unchanged and is an exact prefix of top1000.txt. Ranking reproduction checks all 1,921 eligible Rust blobs at source revision `1ee5d079e0c70319134f3579db345be210b808bb`. Both selection proofs use immutable baseline Git snapshots. The final verifier also checks revision/path/blob bindings for all 20 sources and confirms that no pre-existing production V files changed.

The concurrent batch at [4aafd33](https://github.com/vlang/zed.v/commit/4aafd33702ff22283fa926bed3e01adb58e74db1) independently added the same pinned rank 624 source as [sandboxsettingspage](../sandboxsettingspage/). Both [sandboxsettings](../sandboxsettings/) and [sandboxsettingspage](../sandboxsettingspage/) are retained as separate modules. This batch completes **20 source translations**, contributing **19 additional unique Rust sources** relative to that concurrent batch.

## Validation

The unmodified managed **V 0.5.3 de05a77**, source revision `de05a774137c75386d2bac3ea7ada2a53b23bea6`, passed all 20 production builds with:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

Validation executed **158 behavior groups**, **41 expected ownership rejections**, and **20 public positive ownership controls**. Behavior suites and positive controls ran normally and with AddressSanitizer/UndefinedBehaviorSanitizer.

The final combined executable runs all 20 public controls in separate V module namespaces. Their bodies are copied from the individually validated controls; only their module and entry-point declarations change. The finalizer reconstructs those exact transformations, verifies every source/map/dependency/receipt fingerprint, and checks the compiler's identity and unchanged source tree again after normal and sanitized integration runs.

ASAN leak detection is disabled. Targeted Arc/Weak and native release counters verify the lifetimes exercised by the tests; these results are not a blanket leak-freedom claim.

## Source-by-source results

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
| 617 | [crates/project/src/agent_registry_store.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/agent_registry_store.rs) | [agentregistrystore](../agentregistrystore/) | 32 | 21 | 17 | 4 |
| 624 | [crates/settings_ui/src/pages/sandbox_settings.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/settings_ui/src/pages/sandbox_settings.rs) | [sandboxsettings](../sandboxsettings/) | 21 | 26 | 14 | 2 |
| 671 | [crates/livekit_client/src/livekit_client.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/livekit_client/src/livekit_client.rs) | [livekitclient](../livekitclient/) | 43 | 4 | 11 | 3 |
| 801 | [crates/ui/src/components/callout.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/components/callout.rs) | [uicallout](../uicallout/) | 15 | 30 | 4 | 1 |
| 802 | [crates/codestral/src/codestral.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/codestral/src/codestral.rs) | [codestralclient](../codestralclient/) | 17 | 14 | 5 | 1 |
| 803 | [crates/ui/src/components/label/label.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/components/label/label.rs) | [uilabel](../uilabel/) | 30 | 116 | 5 | 2 |
| 804 | [crates/edit_prediction/benches/ts_error_count.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/edit_prediction/benches/ts_error_count.rs) | [tserrorcountbench](../tserrorcountbench/) | 20 | 0 | 6 | 1 |
| 805 | [crates/language/src/diagnostic_set.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/language/src/diagnostic_set.rs) | [diagnosticset](../diagnosticset/) | 21 | 48 | 12 | 5 |
| 806 | [tooling/xtask/src/workspace.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/tooling/xtask/src/workspace.rs) | [xtaskworkspace](../xtaskworkspace/) | 1 | 1 | 3 | 1 |
| 807 | [crates/debugger_ui/src/attach_modal.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/debugger_ui/src/attach_modal.rs) | [debugattachmodal](../debugattachmodal/) | 15 | 0 | 9 | 2 |
| 808 | [crates/agent/src/tools/ask_user_tool.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent/src/tools/ask_user_tool.rs) | [askusertool](../askusertool/) | 6 | 35 | 5 | 1 |
| 809 | [crates/sqlez/src/bindable.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/sqlez/src/bindable.rs) | [sqlezbindable](../sqlezbindable/) | 50 | 3 | 7 | 2 |
| 810 | [crates/agent/src/tools/spawn_agent_tool.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent/src/tools/spawn_agent_tool.rs) | [spawnagenttool](../spawnagenttool/) | 7 | 39 | 5 | 1 |
| 811 | [crates/editor/src/rust_analyzer_ext.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/rust_analyzer_ext.rs) | [rustanalyzerext](../rustanalyzerext/) | 8 | 1 | 11 | 2 |
| 813 | [crates/sandbox_linux/src/dns.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/sandbox_linux/src/dns.rs) | [sandboxdns](../sandboxdns/) | 13 | 36 | 11 | 3 |
| 814 | [crates/gpui/examples/text.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/examples/text.rs) | [gpuitextexample](../gpuitextexample/) | 21 | 0 | 7 | 2 |
| 816 | [tooling/xtask/src/tasks/workflows/extension_workflow_rollout.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/tooling/xtask/src/tasks/workflows/extension_workflow_rollout.rs) | [extensionworkflowrollout](../extensionworkflowrollout/) | 17 | 2 | 3 | 1 |
| 817 | [crates/copilot_chat/src/responses.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/copilot_chat/src/responses.rs) | [copilotresponses](../copilotresponses/) | 1 | 2 | 6 | 1 |
| 819 | [crates/sqlez/src/thread_safe_connection.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/sqlez/src/thread_safe_connection.rs) | [sqlezthreadsafe](../sqlezthreadsafe/) | 15 | 29 | 8 | 4 |
| 820 | [crates/agent/src/legacy_thread.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent/src/legacy_thread.rs) | [agentlegacythread](../agentlegacythread/) | 4 | 2 | 9 | 2 |

## Ownership decisions

Owned strings, arrays, maps and aggregate values transfer through consuming APIs. Read operations borrow through reference parameters and explicit lifetime annotations. Rust Arc/Weak behavior uses sync.arc and native release callbacks; weak UI targets retain generation checks without keeping windows/entities alive. Async move closures and FnOnce operations become owned jobs, tasks, futures and callbacks with single-use execution.

Sanitizer and release-counter checks exposed premature cleanup, omitted cleanup and incorrect interface destruction in the current compiler's generated C. The ports address these in their own code through explicit owner scopes, borrowed clone helpers, typed wrappers and destruction at the source operation's consumption point. The compiler was not patched, downgraded or run without ownership.

Diagnostic iteration uses retaining diagnostic and entry guards because a generic stored-reference escape was accepted by the compiler but failed ASAN. The replacement guards retain the immutable data and expose concretely checked borrow APIs. Registry and Cargo-workspace notes also document upstream V's heap promotion for non-Drop aggregate references.

## Native integration boundaries

The local algorithms, models, decisions, event ordering and original production comments are translated. Missing external functions are represented by typed adapters with explicit unavailable behavior. Native GPUI rendering/window execution, LiveKit/audio, HTTP/RPC, language/tree-sitter/Criterion, and several foreign serialization services still require their corresponding implementations.

The SQLite connection port specifies a process-wide queue registry, per-thread connections, locks/channels and native connection operations through its runtime adapter. Its deterministic tests exercise the translated queue, retry, migration and ownership logic; native concurrency integration is a remaining adapter task.

Inline Rust test-only sections are excluded from production coverage. The V behavior suites test the translated production behavior and ownership contracts.

## Reproduction

Use the latest unmodified upstream V compiler, following AGENTS.md. A fresh compiler build may have a different identity from this receipt; rerun and record the focused gates before finalizing.

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
python3 scripts/fetch_after600_batch2_sources.py
python3 scripts/fetch_after800_batch1_sources.py
```

For a fresh checkout, prepare the pinned upstream Git objects used to reproduce the ranking:

```sh
git init build/upstream-git
git -C build/upstream-git remote add origin https://github.com/zed-industries/zed.git
git -C build/upstream-git fetch --depth 1 origin 1ee5d079e0c70319134f3579db345be210b808bb
```

Run each module gate, recording its completed receipt:

```python
import json
import subprocess
import sys
from pathlib import Path

for batch in ["after600_batch2", "after800_batch1"]:
    selection = json.loads(Path(f"docs/{batch}_selection.json").read_text())
    for row in selection["modules"]:
        module = row["module"]
        result = f"build/{module}_revalidation.json"
        subprocess.run([
            sys.executable, f"scripts/validate_{batch}.py", "build/upstream",
            "--module", module, "--sanitizers", "--output", result,
        ], check=True)
        subprocess.run([
            sys.executable, f"scripts/record_{batch}.py", result, "--module", module,
        ], check=True)
```

Then compose and run the twenty-module integration:

```sh
python3 scripts/generate_after600_batch2_example.py
python3 scripts/finalize_after600_batch2_all.py build/upstream
python3 scripts/report_after600_batch2_all.py
```

## Evidence

- [Combined machine-readable receipt](after600_batch2_all_validation.json)
- [Original three-source selection](after600_batch2_selection.json) and [selection proof](after600_batch2_selection_proof.json)
- [Seventeen-source continuation](after800_batch1_selection.json) and [selection proof](after800_batch1_selection_proof.json)
- [Extended ranking provenance](top1000_ranking.json)
- [Combined public-control executable](../examples/after600_batch2_all/main.v)
- Every source row has its own translation map, module guide and recorded validation receipt in this directory.

Compilation and validation receipts describe the local source state. Publication status is reported separately; a passed validation receipt does not establish that a GitHub push succeeded.
