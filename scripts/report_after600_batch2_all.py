#!/usr/bin/env python3
"""Write the human report and README section only from a passed twenty-port gate."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def main():
    report = json.loads((ROOT / 'translations/validation/after600_batch2_all_validation.json').read_text())
    assert report['status'] == 'passed'
    assert report['request_completion']['completed'] == 20
    assert report['combined']['normal'] == report['combined']['asan_ubsan'] == 'passed'
    tick = chr(96)
    fence = tick * 3
    version = report['compiler']['version']
    compiler_revision = report['compiler']['revision']
    source_revision = report['source_revision']
    functions = report['production_functions']
    comments = report['production_comment_tokens']
    lines = report['production_lines']
    groups = report['behavior_groups']
    negatives = report['ownership_rejections']
    positives = report['ownership_positive_controls']
    concurrent_commit = '4aafd33702ff22283fa926bed3e01adb58e74db1'
    concurrent_url = f'https://github.com/vlang/zed.v/commit/{concurrent_commit}'
    text = f"""# Twenty ownership ports after rank 600

All **20 selected Rust sources** have completed production translations, source/comment audits and ownership validation. They map **{functions} production functions**, retain **{comments} original production comment tokens**, and cover **{lines:,} production-section Rust lines**.

## Selection and scope

The first 600 ranking entries were skipped. At the selection baseline, only three unclaimed sources remained within ranks 601–800: 617, 624 and 671. The user authorized extending the same pinned ranking beyond 800 for the remaining 17. All 20 sources were untranslated at their recorded selection baselines.

The extension selects 801–811, 813–814, 816–817 and 819–820. Entries 812, 815 and 818 are excluded because earlier modules already contain partial translations. Entry 812's existing dependency adapters cited only a basename; a direct code review found them and the selection was corrected before translating it.

The original top800.txt remains byte-for-byte unchanged and is an exact prefix of top1000.txt. Ranking reproduction checks all 1,921 eligible Rust blobs at source revision {tick}{source_revision}{tick}. Both selection proofs use immutable baseline Git snapshots. The final verifier also checks revision/path/blob bindings for all 20 sources and confirms that no pre-existing production V files changed.

The concurrent batch at [{concurrent_commit[:7]}]({concurrent_url}) independently added the same pinned rank 624 source as [sandboxsettingspage](../sandboxsettingspage/). Both [sandboxsettings](../sandboxsettings/) and [sandboxsettingspage](../sandboxsettingspage/) are retained as separate modules. This batch completes **20 source translations**, contributing **19 additional unique Rust sources** relative to that concurrent batch.

## Validation

The unmodified managed **{version}**, source revision {tick}{compiler_revision}{tick}, passed all 20 production builds with:

{fence}text
{' '.join(report['flags'])}
{fence}

Validation executed **{groups} behavior groups**, **{negatives} expected ownership rejections**, and **{positives} public positive ownership controls**. Behavior suites and positive controls ran normally and with AddressSanitizer/UndefinedBehaviorSanitizer.

The final combined executable runs all 20 public controls in separate V module namespaces. Their bodies are copied from the individually validated controls; only their module and entry-point declarations change. The finalizer reconstructs those exact transformations, verifies every source/map/dependency/receipt fingerprint, and checks the compiler's identity and unchanged source tree again after normal and sanitized integration runs.

ASAN leak detection is disabled. Targeted Arc/Weak and native release counters verify the lifetimes exercised by the tests; these results are not a blanket leak-freedom claim.

## Source-by-source results

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
"""
    for row in sorted(report['modules'], key=lambda item: item['rank']):
        source_url = f"https://github.com/zed-industries/zed/blob/{source_revision}/{row['source_path']}"
        text += (
            f"| {row['rank']} | [{row['source_path']}]({source_url}) | "
            f"[{row['module']}](../{row['module']}/) | {row['production_functions']} | "
            f"{row['production_comments']} | {row['behavior_groups']} | {row['ownership_rejections']} |\n"
        )
    text += f"""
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

{fence}sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
python3 scripts/fetch_after600_batch2_sources.py
python3 scripts/fetch_after800_batch1_sources.py
{fence}

For a fresh checkout, prepare the pinned upstream Git objects used to reproduce the ranking:

{fence}sh
git init build/upstream-git
git -C build/upstream-git remote add origin https://github.com/zed-industries/zed.git
git -C build/upstream-git fetch --depth 1 origin {source_revision}
{fence}

Run each module gate, recording its completed receipt:

{fence}python
import json
import subprocess
import sys
from pathlib import Path

for batch in ["after600_batch2", "after800_batch1"]:
    selection = json.loads(Path(f"docs/{{batch}}_selection.json").read_text())
    for row in selection["modules"]:
        module = row["module"]
        result = f"build/{{module}}_revalidation.json"
        subprocess.run([
            sys.executable, f"scripts/validate_{{batch}}.py", "build/upstream",
            "--module", module, "--sanitizers", "--output", result,
        ], check=True)
        subprocess.run([
            sys.executable, f"scripts/record_{{batch}}.py", result, "--module", module,
        ], check=True)
{fence}

Then compose and run the twenty-module integration:

{fence}sh
python3 scripts/generate_after600_batch2_example.py
python3 scripts/finalize_after600_batch2_all.py build/upstream
python3 scripts/report_after600_batch2_all.py
{fence}

## Evidence

- [Combined machine-readable receipt](after600_batch2_all_validation.json)
- [Original three-source selection](after600_batch2_selection.json) and [selection proof](after600_batch2_selection_proof.json)
- [Seventeen-source continuation](after800_batch1_selection.json) and [selection proof](after800_batch1_selection_proof.json)
- [Extended ranking provenance](top1000_ranking.json)
- [Combined public-control executable](../examples/after600_batch2_all/main.v)
- Every source row has its own translation map, module guide and recorded validation receipt in this directory.

Compilation and validation receipts describe the local source state. Publication status is reported separately; a passed validation receipt does not establish that a GitHub push succeeded.
"""
    (ROOT / 'translations/validation/after600_batch2_all_validation.md').write_text(text)
    section = f"""## Twenty ownership ports after rank 600

This batch completes **20 production sources that were untranslated at their
recorded selection baselines**: ranks
**617, 624 and 671**, plus **17 sources beyond rank 800** under the authorized
ranking extension. The first 600 entries and all pre-existing production V files
are unchanged. Existing partial ports at ranks 812, 815 and 818 were excluded.
The original top800.txt is an exact byte prefix of [top1000.txt](top1000.txt).

The concurrent batch at [{concurrent_commit[:7]}]({concurrent_url}) independently
added the same pinned rank 624 source as [sandboxsettingspage](sandboxsettingspage/).
Both [sandboxsettings](sandboxsettings/) and [sandboxsettingspage](sandboxsettingspage/)
are retained as separate modules. This batch completes **20 source translations**,
contributing **19 additional unique Rust sources** relative to that concurrent batch.

The ports map **{functions} production functions**, retain **{comments} original
production comment tokens**, and cover **{lines:,} production-section Rust lines**.
Unmodified **{version}** passed all production builds with ownership enabled,
**{groups} behavior groups**, **{negatives} expected ownership rejections**, and
**{positives} public positive controls**. Behavior suites, positive controls, and
the combined twenty-module executable pass normal and ASAN/UBSAN runs.
Leak detection is disabled; targeted lifetime counters check native releases.

Owned jobs, Arc/Weak handles, explicit lifetimes and retaining diagnostic guards
preserve resource lifetimes. Missing native services have typed adapters.
See the [source-by-source report](docs/after600_batch2_all_validation.md),
[combined receipt](docs/after600_batch2_all_validation.json), and
[combined example](examples/after600_batch2_all/main.v).
These links report validation; publication status is recorded separately.

"""
    readme_path = ROOT / 'README.md'
    readme = readme_path.read_text()
    heading = '## Twenty ownership ports after rank 600\n'
    if heading in readme:
        start = readme.index(heading)
        end = readme.find('\n## ', start + len(heading))
        readme = readme[:start] + section + (readme[end + 1:] if end >= 0 else '')
    else:
        marker = '## Twenty ownership ports after rank 700\n'
        assert marker in readme
        readme = readme.replace(marker, section + marker, 1)
    readme_path.write_text(readme)
    print('Wrote docs/after600_batch2_all_validation.md and README.md from the passed receipt.')


if __name__ == '__main__':
    if not __debug__:
        raise RuntimeError('Report generation requires Python assertions.')
    main()
