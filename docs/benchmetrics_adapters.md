# Benchmark metrics translation

`benchmetrics` translates rank 143, `crates/bench_metrics/src/bench_metrics.rs`,
from Zed `1ee5d079e0c70319134f3579db345be210b808bb`, Git blob
`1ec628b0e943e34ca6c0f87e5def8f86a63e967f`. This crate is **Apache-2.0**.
The map covers all 116 production function and trait/ABI declarations, including
the macOS and unsupported-platform branches. All 335 inventoried comments are
preserved in `source_comments.v`; ownership adaptations are documented beside
the V implementations. Inline Rust tests and `FakeCounter` test-support methods
are excluded from the production function count.

## Translated behavior

The module implements count formatting, all throughput variants, process-wide
unit interning, and warning deduplication. Linux counters enumerate existing
threads, inherit descendants for process scope, ignore threads that disappear
before open, parse both hybrid PMU sysfs encodings, open every PMU before
examining errors, and enable the successfully opened counters. Snapshot deltas
use saturating subtraction, ignore counters that did not run, scale conventional
PMUs by enabled/running time, and warn once when multiplexed. Hybrid PMUs are
not scaled. A sample with no running counter fails explicitly.

The macOS backend selects process or calling-thread instruction/cycle reads,
rejects unsupported events, and verifies that the selected counter advances.
Unsupported-platform and getrusage scope errors retain the source policy.
Negative getrusage values clamp to zero. The allocator wrapper records successful
allocations, zeroed allocations and reallocations; a successful reallocation
counts a free of the old layout and a new allocation. Failed allocations leave
the counters unchanged. Thirty-two cache-line-aligned atomic shards provide
process totals, while plain thread-local cells provide exact calling-thread
allocation and byte totals. Frees are recorded only in process totals.

Composite measurements preserve the order of operations: start secondaries in
forward order, start the primary, end the primary, then end secondaries in
reverse order. The erased cell owns its pending intermediate and rejects a
second start or unmatched end. Reports drain primary and secondary totals even
for a zero-iteration sample, normalize secondaries by iteration count, resolve
the primary name before secondary names, omit unknown or nonpositive-denominator
ratios, and retain the first formatter associated with a repeated sample name.
Printed summaries use Rust's complete floating-point ordering, upper median,
three decimal places, and the source's unit/ratio line formats.

Environment selection implements every source mode and mandatory-primary
failure. The default hardware probe suppresses all hardware secondaries after a
failure, while individual secondary failures are skipped with one process-wide
note. The source's default set is preserved, including its deliberate omission
of the available cache-reference counter from that set.

## Native and sibling boundaries

`Host` supplies typed filesystem, native counter, getrusage, environment,
monotonic-clock and output operations. Its defaults use the real local operating
system. `native.h` contains ABI calls and storage primitives only; V implements
counter selection, PMU parsing, state transitions, accounting, ratios and report
policy. The Linux ABI uses `perf_event_open`, `ioctl`, `read` and `close`.
The Apple ABI uses the SDK's complete `rusage_info_v4` structure and
`thread_selfcounts`, avoiding a shortened output buffer. Other platforms return
the explicit unavailable errors described by the source.

The native glue provides relaxed atomic loads/additions, per-thread scalar
storage, a mutex-protected process-lifetime text pool, and an owning TLS slot.
Intern selection and warning deduplication run in V. Each text combination is
stored once for process lifetime, as in the Rust source; V consumers receive
owned copies instead of Rust static string references. Native TLS invokes the
V destructor on replacement and thread exit.

`Allocator` is the typed boundary to the wrapped allocator. Its default supports
ordinary and over-aligned system allocations; custom allocators can supply the
three native callbacks. `CountingAllocator` does not automatically replace the
V executable's allocator. A benchmark harness must route the allocations it
wants counted through it, corresponding to the Rust executable's separate
`#[global_allocator]` installation. `MemoryBlock` is a real unique owner of such
an allocation and returns it through the same allocator when dropped.

Criterion is a separate crate. `ExternalMeasurement` exposes its typed start,
end and formatter boundary, and a `Snapshot` can retain an arbitrary real native
intermediate owner. The built-in hardware, resource and allocation counters do
their work locally. The wall-time adapter reads monotonic nanoseconds and
provides ordinary duration scaling. Criterion-specific wall-time throughput
formatting requires the external formatter adapter and fails explicitly when
unconnected; this is not an implementation of a source-local algorithm.

`Bencher.run` is the missing Criterion iteration engine. It receives the
measurement and an owning `Iteration` callback, whose `run` method increments
the actual local invocation count before invoking the routine. The adapter must
consume each `RoutineOutput` and respect Criterion's start/end convention.
`MetricReport.iter` discards old totals, invokes this engine, then records the
actual callback count. Its default returns an unavailable error. Test fixtures
supply this external harness; production does not fabricate iterations.

## Ownership

Native descriptors, external measurement resources and allocator resources use
real `sync.arc` allocations whose final destructor closes or frees the resource.
Hardware snapshots, measurement intermediates, reports, callback captures and
allocated blocks are owned values. Custom destructors release their actual
fields and directly drop Arc fields. Borrowed accessors use apostrophe lifetimes
tied to the real owner. Configuration methods take `mut BenchMeasurement`
instead of Rust's consuming builder syntax and enforce the same requirement
that secondaries have not yet been shared.

The original `Rc` cells become Arc-backed cells with the same thread-confined
benchmark/harness contract; mutation is restricted to live owner-backed cells.
The TLS slot retains secondaries after the `BenchMeasurement` is dropped, and a
report retains secondary measurements used as formatters. This matches the
source retention graph. `clear_active_secondaries` is an explicit integration
cleanup hook; ordinary native thread exit also releases the TLS owner.

Indexed borrows are used when iterating counter and secondary owners. The
current compiler otherwise clones some owning iterator elements without
emitting their cleanup; exact native release assertions exposed that behavior.
No compiler change or synthetic ownership token is used. Named consuming owner
containers also prevent anonymous borrowed arrays from retaining native owners.

## Validation

The source audit and shared validation driver are:

```sh
python3 scripts/audit_top200_batch_111_143.py ../zed-upstream --module benchmetrics
python3 scripts/validate_top200_batch_111_143.py --module benchmetrics --sanitizers
```

The current compiler is unmodified V 0.5.2 at
`e35f54e0b45fc5cfdd5300b29e91a4e329649269`, invoked through
`build/toolchain/v/v -ownership`. Every invocation uses a fresh isolated
`TMPDIR`. Production validation compiles every declaration with
`-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`.
The 11 focused native behavior groups and positive ownership control use AddressSanitizer
and UndefinedBehaviorSanitizer. Exact native-resource and allocator counters
check release independently of sanitizer leak reporting. Negative controls
require rejection at the marked moved-block and escaping-formatter-borrow lines.
Machine-readable records are written under `build/top200_batch_111_143`.
