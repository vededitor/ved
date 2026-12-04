# Ten ownership translations: ranks 110–165

All ten selected sources are translated and published incrementally to `main`.
The source is Zed `1ee5d079e0c70319134f3579db345be210b808bb`. Selection excluded the 152
ranks already in [the baseline ledger](../top200_after150_batch2_coverage.json)
and the separately reserved concurrent batch. The [exact manifest](source_manifest.json)
records source blobs, production boundaries, excluded Rust tests, licenses,
function/comment counts and publication commits.

## Results

The [source audit](source_audit.json) accounts for **488 production functions and
868 production comment entries**. All ten production modules compile with every
declaration enabled. **96 focused behavior groups,
18 expected ownership rejections and 10 positive ownership controls pass.**
Every behavior group and positive control runs natively with both AddressSanitizer
and UndefinedBehaviorSanitizer. The combined executable imports all ten modules,
compiles all declarations, and passes under the same sanitizers.

| Rank | Module and adapter guide | Functions | Comments | Behavior groups | Negative / positive ownership |
| ---: | --- | ---: | ---: | ---: | ---: |
| 110 | [`callhierarchy`](../callhierarchy_adapters.md) | 49 | 1 | 6 | 2 / 1 |
| 112 | [`fswatcher`](../fswatcher_adapters.md) | 61 | 134 | 8 | 1 / 1 |
| 117 | [`openaisubscribed`](../openaisubscribed_adapters.md) | 47 | 63 | 12 | 2 / 1 |
| 118 | [`llamacpp`](../llamacpp_adapters.md) | 53 | 72 | 11 | 2 / 1 |
| 125 | [`vimnormal`](../vimnormal_adapters.md) | 23 | 50 | 8 | 1 / 1 |
| 126 | [`agentconfigoptions`](../agentconfigoptions_adapters.md) | 46 | 7 | 8 | 2 / 1 |
| 130 | [`splitcommit`](../splitcommit_adapters.md) | 33 | 141 | 12 | 2 / 1 |
| 131 | [`commitview`](../commitview_adapters.md) | 58 | 41 | 7 | 2 / 1 |
| 146 | [`gpuiprofiler`](../gpuiprofiler_adapters.md) | 79 | 233 | 14 | 2 / 1 |
| 165 | [`anthropicclient`](../anthropicclient_adapters.md) | 39 | 126 | 10 | 2 / 1 |

[Machine-readable validation](validation.json) preserves actual exit statuses,
expected diagnostic lines/reasons, compiler flags, full module fingerprints and
log digests. The combined record fingerprints all ten modules and its executable
source. Each recorded fingerprint must match the published files.

## Ownership behavior

Owned requests, streams, tasks, collections and results move. Shared clients,
settings, snapshots, repositories, native service allocations and source locations
retain real `sync.arc.Arc` owners. Weak view/thread references use actual weak
owners and checked upgrades. Escaping read-only references use current apostrophe
lifetimes; guarded payload borrows cannot outlive their lock guards. Native
mutexes initialize after their owning allocation is placed.

Tests include live shared repository replacement, retained snapshots, weak-view
expiration, concurrent read/write-lock updates, and native handle destruction.
Llama.cpp releases its three service resources, two discovery operations and
returned completion stream exactly once; shared payload and native API-key state
release tests also pass. OpenAI completed and pending tasks retain their captured
services only until the final waiter closes. Anthropic's returned stream remains
usable after client release and closes its body exactly once. Profiler tests
check thread unregistration, source-location owner counts, unique trace guards,
independent histogram clones, factory owner counts and native histogram closes.

The unmodified compiler required concrete ownership adaptations. Passing an Arc
field projection to `drop_owned` can clone it; custom owners instead close their
actual mutable Arc fields. Concrete native mutex owner fields ensure destruction
when generic Arc payload cleanup recursively releases fields. Coroutine frames
and lock guards close explicitly and idempotently at completion/cancellation or
lexical scope boundaries. Indexed reads avoid extra implicit Arc clones in
borrowed collection loops, and consumed collection inputs are explicitly released.
No compiler patch, downgrade, disabled ownership check or garbage collector was
used to make these gates pass.

## Source fidelity

The port retains source-specific behavior, including task-statistics thresholds,
profiler reset/eviction arithmetic, 128-bit time calculations, frame lateness and
refresh ceilings, bounded router discovery and reconnects, stale-stash checks,
watcher batching/rescans, Vim selection policy, and split-commit sampling/filtering.
Typed tests supply external results while local state transitions and algorithms
execute in V. Function maps link every production Rust function to implemented V
entry points; indexed comment ledgers preserve the complete production comments.
Inline Rust tests are excluded from that count and focused V regressions are separate.

Unicode behavior follows the actual pinned dependencies. Configuration labels
use `unicode-segmentation` 1.13.3's Unicode 17 data, verified against all **766
official extended-grapheme vectors** and cutoff regressions for newer combining
marks. Call-hierarchy word boundaries and split-commit classification use the
pinned Rust toolchain's Unicode 18 tables. Profiler debug escaping follows Rust
1.100.0's Unicode 18 properties with an exhaustive generated-table equivalence
check. Provenance hashes, generators and permission notices accompany those data.
No host PCRE2 classifier is needed by these ten modules.

## Typed external boundaries

Missing sibling/native functions have typed adapters and explicit unavailable
results. Native integrations still needed include HTTP/OAuth/credential transport,
protocol serializers, GPUI rendering and scheduling, editor/project/LSP services,
repository and diff services, OS watcher backends, HDR histograms and profiling
journals, tokenizer/patch/RNG services, and host filesystem/process operations.
These are documented per module. The ports implement their source-local policies;
the tests do not claim a running editor, live network service or production HDR
backend. Where the Rust source itself contains `unimplemented!()`, the V port
returns an explicit unsupported error.

## Toolchain and reproduction

Validation used unmodified upstream **V 0.5.2 369a192**, commit
`369a19248be1d70ae9f36d0c5473496f9df6024f`, through `build/toolchain/v/v -ownership` (the current upstream V3
ownership implementation), on Linux x86_64 with GCC 14.2.0. This is an executed
validation record, not a compiler pin for future work. The ownership documentation
and toolchain provenance are recorded in [toolchain.json](toolchain.json).

Production flags are `-ownership -W -gc none -no-parallel -cc gcc
-no-skip-unused -shared`. Behavior and positive controls add
`-fsanitize=address,undefined -fno-omit-frame-pointer`; the combined executable
also uses `-no-skip-unused`. Ownership negatives must fail at their marked lines
for the expected move/borrow reason without unrelated diagnostics. Positive
controls must pass checking, native compilation and execution.

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
python3 scripts/audit_top200_batch_110_165.py /path/to/pinned/zed
python3 scripts/validate_top200_batch_110_165.py --sanitizers
```

Repeat `--module NAME` for a selected subset, or use `--combined-only` for the
combined gate. Each compiler invocation has a fresh temporary directory to avoid
malformed reused generic headers. The checked-in [combined example](../../examples/top200_batch_110_165/main.v)
exercises retained ownership, Unicode, source-local policy and missing-service errors.

Leak detection is disabled (`ASAN_OPTIONS=detect_leaks=0:abort_on_error=1`);
invalid memory accesses and undefined behavior remain fatal. Exact owner counts,
weak expiration and native destructor callbacks cover the resource lifetimes
listed above. This validation does not establish global leak freedom in V's
standard library, test harness or all possible host integrations.

## Coverage and attribution

The [coverage snapshot](coverage.json) preserves all 152 baseline ranks, adds these
ten distinct sources and includes 8 already-published sources from
the concurrent batch, for **170 of 200 ranked sources (85.0%)**
at reviewed remote commit `7c7a75ac0e62bf58dc729336e5c526c47c47d027`. Reserved unfinished sources are excluded;
historical ledgers remain unchanged.

The GPUI profiler translation follows its source crate's **Apache-2.0** license.
The other nine source translations follow **GPL-3.0-or-later**. Exact upstream
Unicode/grapheme data retain their MIT/Rust/Unicode attribution and license notices.
These are modified V derivatives of Zed, not upstream Zed releases.
