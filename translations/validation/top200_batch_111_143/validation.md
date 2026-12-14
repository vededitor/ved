# Ten ownership translations from ranks 111–143

All ten previously untranslated sources selected from `top 200.txt` are
completed and published to `main`. Every selected rank is **at most 150**.
The batch covers **1,046 production functions and 1,014 production comment
entries** from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.
The [coverage ledger](coverage.json) advances the first 200 ranked sources from
186 to **196 completed translations (98.0%)**. Remaining ranks are **101, 119,
128 and 134**. This ledger counts completed source translations; it does not
claim a fully integrated or runnable Zed editor.

## Source inventory

| Rank | Rust source | V module and guide | Functions | Comments | Behavior groups | Negative / positive ownership |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 111 | `crates/editor/src/display_map/fold_map.rs` | [`foldmap`](../foldmap_adapters.md) | 86 | 53 | 16 | 2 / 1 |
| 113 | `crates/editor/src/navigation.rs` | [`editornavigation`](../editornavigation_adapters.md) | 90 | 68 | 14 | 2 / 1 |
| 121 | `crates/workspace/src/multi_workspace.rs` | [`multiworkspace`](../multiworkspace_adapters.md) | 124 | 155 | 15 | 2 / 1 |
| 124 | `crates/remote/src/remote_client.rs` | [`remoteclient`](../remoteclient_adapters.md) | 107 | 83 | 11 | 2 / 1 |
| 129 | `crates/client/src/client.rs` | [`collabclient`](../collabclient_adapters.md) | 83 | 63 | 17 | 3 / 1 |
| 132 | `crates/rope/src/rope.rs` | [`textrope`](../textrope_adapters.md) | 137 | 65 | 13 | 2 / 1 |
| 138 | `crates/gpui_linux/src/linux/platform.rs` | [`linuxplatform`](../linuxplatform_adapters.md) | 108 | 82 | 30 | 2 / 1 |
| 141 | `crates/language/src/syntax_map.rs` | [`syntaxmap`](../syntaxmap_adapters.md) | 91 | 64 | 20 | 3 / 1 |
| 142 | `crates/workspace/src/notifications.rs` | [`workspacenotifications`](../workspacenotifications_adapters.md) | 104 | 46 | 12 | 2 / 1 |
| 143 | `crates/bench_metrics/src/bench_metrics.rs` | [`benchmetrics`](../benchmetrics_adapters.md) | 116 | 335 | 11 | 2 / 1 |

The [manifest](source_manifest.json) records each pinned Rust blob, source size,
line count, production sections, source license and publication commit. Each
module's translation map identifies its V implementation for every production
function. Indexed comment ledgers preserve all production comment tokens,
including documentation and source TODOs. Source test-only functions are
identified separately; inline Rust test modules are excluded from production
counts. Focused V tests exercise the translated behavior.

The [source audit](source_audit.json) verifies all ten exact source blobs,
rank entries, function mappings and normalized comment tokens. Linux platform
and benchmark metrics are **Apache-2.0**; the other eight source crates are
**GPL-3.0-or-later**. Derived Unicode tables retain their attribution and license
notices, including the existing Rust MIT license notice.

## Compiler and native validation

The executed toolchain was **V 0.5.2 e35f54e**, unmodified upstream source
revision `e35f54e0b45fc5cfdd5300b29e91a4e329649269`. The compiler was refreshed using the repository
update script before this batch. This records the compiler used for these
results; it does not pin future work to an old compiler. No compiler source
patch or downgrade was applied, and ownership checking remained enabled. The [toolchain record](toolchain.json)
also pins the ownership-document blob used to implement these APIs.

All ten production modules compile natively with every declaration enabled:

```text
-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared
```

**159 behavior groups, 22 exact-line ownership
rejection fixtures and 10 native positive ownership controls
pass.** Every behavior suite and native positive control runs under both
AddressSanitizer and UndefinedBehaviorSanitizer. Negative fixtures check the
specific expected diagnostic at the marked line and reject unexpected extra
errors; an unrelated compiler failure cannot satisfy the gate.

The [combined executable](../../examples/top200_batch_111_143/main.v) imports all
ten modules, includes every production declaration with `-no-skip-unused`, and
passes natively under ASan and UBSan. Eight actual native allocations are retained
through their consumers and released exactly once; weak-owner expiry, source-local
policies and explicit unavailable-service behavior pass in the same executable. The
[validation record](validation.json) stores the exact commands, return codes,
diagnostics, module fingerprints, combined source hash and validation-log hashes.
The final fingerprints match the published module trees.

Each compiler invocation receives a fresh workspace temporary directory. This
avoids reusing an incompatible generated generic-Arc module cache across
different compilation modes. GCC's `-pipe` keeps the large combined sanitizer
build from materializing an unnecessary intermediate assembly file.

General leak detection is disabled (`ASAN_OPTIONS=detect_leaks=0:abort_on_error=1`)
because ordinary standard-library allocations retain V's GC semantics with
`-gc none`. Concrete native allocation/release counters, actual Arc strong
counts, Weak expiration and cancellation/early-error cases check the documented
native ownership contracts separately. These results do not assert that every
standard-library allocation is reclaimed without a GC.

## Ownership translation

Shared values retain actual `sync.arc.Arc` allocations; weak captures use real
`Weak` owners and stop upgrading after the final strong owner is released.
Concrete native-resource destructors release the resource stored by their owner.
Consumed requests, task captures and continuation states hold their actual
reachable resources. Borrowed accessors use current apostrophe lifetimes.

Program-owned wrappers and concrete `Drop` methods make cleanup explicit for
generic Arc-bearing arrays and temporary replies. Named reply leases and lexical
cleanup cover fallible calls, partial construction and cancellation. Destructors
release stored fields directly; they do not merely release a newly cloned field.
Native regression tests verify delayed release while a surviving snapshot,
callback, stream result, timer or task still needs the resource.

Syntax-layer views retain their immutable entry and host owners, with a
lifetime-bound `entry()` accessor. Current V did not preserve a loan through an
array of borrowed records returned by a fallible call. Retained views avoid a
dangling reference while deliberately extending immutable owner lifetimes.
Query streams and yielded nodes likewise retain their actual source/tree owners.
The tests destroy the originating snapshot before using a retained layer and
reject attempts to return a reference from a local retained view.

## Preserved behavior and integration boundaries

The per-module guides describe source-local algorithms and every native or
sibling-module boundary. Missing services use typed requests, replies, callbacks
and task owners. A missing connection returns an explicit unavailable error or
the source's documented fallback; it does not fabricate successful native work.
The isolated modules compile without the rest of the editor, as requested.
Connecting GPUI, native display backends, real parsers, transports, keychain,
workspace persistence and executor services remains integration work.

Several internal representations change while preserving the translated local
decisions. Rope snapshots share an immutable chunk vector and contiguous cache;
the 766 pinned Unicode 17 grapheme vectors pass. SumTree-backed fold and syntax
traversal uses ordered arrays, and syntax work priority uses an explicitly
ordered work array. These substitutions change complexity and allocation counts;
the guides document them. Native tree copying, incremental reuse/invalidation,
range conversion and source priority rules remain explicit V logic.

Linux jobs contain the translated async bodies and their real captures. Its
installed native host completes external awaits and supplies executor scheduling.
Remote, collaboration, navigation and workspace continuations retain state across
their documented polling/scheduling boundaries. The default syntax background
drop safely releases the consumed owner synchronously and reports the unavailable
executor; a connected worker is required for background destruction behavior.

Independent reviews checked fold/edit consolidation, navigation cleanup and
deferred history, remote reconnect/acknowledgment flow, metrics aggregation,
Linux native jobs, syntax reparse/injection policy, and workspace
finding/opening/rendering and group-removal decisions. The combined-build review
also found and fixed a C header-name collision: remote-client production and
fixture headers now have unique names, with the complete module gate rerun.

## Publication and coverage

Completed modules were published incrementally, preserving concurrently added
top-400 work. The [manifest](source_manifest.json) and [coverage ledger](coverage.json)
record the commits containing the final module trees. Coverage was reconciled
against remote revision `cabe1a5a92971d80fe132cbc31ece2b4572f5393` before the report commit. The
186-source baseline ledger remains unchanged, the ten new ranks are disjoint
from it, and unfinished reservations are excluded. Concurrent ranks above 200
are preserved in the repository but lie outside this first-200 ledger.

## Reproduce

Use a checkout of the pinned Zed source and refresh the latest unmodified V
compiler before a new validation run:

```sh
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
python3 scripts/audit_top200_batch_111_143.py /path/to/pinned/zed
python3 scripts/validate_top200_batch_111_143.py --sanitizers
```

For one module, pass `--module syntaxmap` (or another selected module) to both
scripts. After freezing all ten module trees, `--combined-only --sanitizers`
reruns the combined native gate without repeating the per-module suites.
