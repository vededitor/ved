// SPDX-License-Identifier: Apache-2.0
module benchmetrics

// Original source comments; V ownership adaptations are beside the implementation.

// Rust source line 1
// Criterion measurements beyond wall time, and a way to report several of

// Rust source line 2
// them from one benchmark run.

// Rust source line 3
//

// Rust source line 4
// Criterion analyzes exactly one scalar per benchmark. [`BenchMeasurement`]

// Rust source line 5
// wraps that *primary* measurement together with any number of *secondary*

// Rust source line 6
// measurements taken over the same iterations, whose per-iteration values a

// Rust source line 7
// benchmark harness records into a [`MetricReport`]. The measurements here

// Rust source line 8
// are process- or thread-scoped counters: Linux hardware performance

// Rust source line 9
// counters ([`HardwareCounter`]), `getrusage` statistics

// Rust source line 10
// ([`ResourceCounter`]), and heap allocations counted by

// Rust source line 11
// [`CountingAllocator`] ([`AllocationCounter`]). Nothing in this crate depends on GPUI, so any

// Rust source line 12
// Criterion benchmark can use it:

// Rust source line 13
//

// Rust source line 14
// ```ignore

// Rust source line 15
// fn benches(c: &mut Criterion<bench_metrics::BenchMeasurement>) {

// Rust source line 16
// let report = bench_metrics::MetricReport::new();

// Rust source line 17
// c.bench_function("append", |b| report.iter(b, || work()));

// Rust source line 18
// report.print("  ");

// Rust source line 19
// }

// Rust source line 20
//

// Rust source line 21
// criterion_group! {

// Rust source line 22
// name = group;

// Rust source line 23
// config = Criterion::default()

// Rust source line 24
// .with_measurement(bench_metrics::BenchMeasurement::from_env_or_exit());

// Rust source line 25
// targets = benches

// Rust source line 26
// }

// Rust source line 27
// criterion_main!(group);

// Rust source line 28
// ```

// Rust source line 38
// The environment variable [`BenchMeasurement::from_env`] reads.

// Rust source line 41
// Which threads a counter covers.

// Rust source line 44
// Every thread in the benchmark process, including threads created

// Rust source line 45
// after the counter was opened.

// Rust source line 47
// Only the thread that constructed the counter. In a Criterion benchmark

// Rust source line 48
// that is the thread running the benchmark routine; in GPUI benchmarks it

// Rust source line 49
// is also the foreground thread where task polls, layout, and paint run.

// Rust source line 62
// Formats event counts with K/M/G prefixes and a unit noun.

// Rust source line 69
// Creates a formatter whose values are counts of `unit`, e.g. `"cycles"`.

// Rust source line 89
// `&'static str` is required, so the prefixed unit is interned once.

// Rust source line 120
// Returns a `'static` concatenation of two strings, leaking each distinct

// Rust source line 121
// combination once. Criterion's `ValueFormatter` requires `&'static str`

// Rust source line 122
// units, and the set of combinations is a handful of fixed labels.

// Rust source line 140
// ---------------------------------------------------------------------------

// Rust source line 141
// Hardware performance counters

// Rust source line 142
// ---------------------------------------------------------------------------

// Rust source line 144
// A CPU event counted by [`HardwareCounter`].

// Rust source line 147
// Retired userspace instructions: near-deterministic, so small

// Rust source line 148
// regressions are detectable, but blind to waits and memory stalls.

// Rust source line 150
// Userspace CPU cycles. `instructions / cycles` is IPC; a falling IPC with

// Rust source line 151
// flat instructions means worse cache or branch behavior.

// Rust source line 153
// Mispredicted branches. Linux only.

// Rust source line 155
// Last-level cache misses, i.e. accesses served from memory. Linux only.

// Rust source line 157
// Last-level cache accesses. Linux only.

// Rust source line 162
// The unit noun used in reports.

// Rust source line 173
// The event's `perf` name, also used in error messages on every platform.

// Rust source line 185
// Criterion measurement for a CPU hardware event.

// Rust source line 186
//

// Rust source line 187
// The counter is opened once, at construction; each `Measurement::start`/`end`

// Rust source line 188
// reads it and reports the difference, so a sample costs one read per counter

// Rust source line 189
// (tens to hundreds of nanoseconds). Which events and scopes are available

// Rust source line 190
// depends on the platform backend:

// Rust source line 191
//

// Rust source line 192
// * **Linux** (`perf_event_open`): every event, both scopes. Needs

// Rust source line 193
// `CAP_PERFMON` or `perf_event_paranoid <= 2`. See [`perf`] for how

// Rust source line 194
// process scope, hybrid CPUs, and multiplexing are handled.

// Rust source line 195
// * **macOS** (`proc_pid_rusage` and `thread_selfcounts`): instructions and

// Rust source line 196
// cycles, both scopes, on Apple Silicon without privileges. Intel Macs and

// Rust source line 197
// the cache/branch events are unsupported.

// Rust source line 198
//

// Rust source line 199
// Unsupported combinations fail at construction with an actionable error, so

// Rust source line 200
// callers can skip them (as [`BenchMeasurement::from_env`] does) rather than

// Rust source line 201
// measure zeros.

// Rust source line 210
// Opens a counter for `event` over `scope`.

// Rust source line 223
// The counted event.

// Rust source line 228
// The covered threads.

// Rust source line 233
// Confirms the counter advances for work on this thread. A virtual machine

// Rust source line 234
// can accept the open yet never schedule the event, and Intel Macs report

// Rust source line 235
// zero; failing here is clearer than measuring zeros.

// Rust source line 285
// The platform backend behind [`HardwareCounter`]. Each provides a `Counter`

// Rust source line 286
// with `open`, `snapshot`, `advanced`, and `delta`, and a `Snapshot` type.

// Rust source line 292
// Linux backend: `perf_event_open` through the `perf-event2` crate, whose

// Rust source line 293
// items are referenced through the `perf_event` path so this module's own

// Rust source line 294
// helpers are distinguishable from the crate's.

// Rust source line 295
//

// Rust source line 296
// With [`MetricScope::Process`], one inherited counter is opened for every

// Rust source line 297
// thread that exists at construction. Inheritance extends each counter to

// Rust source line 298
// the threads that thread later creates, and live descendants are summed on

// Rust source line 299
// read, so the whole process is covered for the counter's lifetime. With

// Rust source line 300
// [`MetricScope::CallingThread`], a single non-inherited counter observes the

// Rust source line 301
// constructing thread only.

// Rust source line 302
//

// Rust source line 303
// Hybrid CPUs (separate performance and efficiency core PMUs) need one event

// Rust source line 304
// per PMU, of which only the one matching the CPU a thread runs on can be

// Rust source line 305
// scheduled; each PMU's encoding is read from sysfs. If the kernel

// Rust source line 306
// multiplexes a conventional counter with other profiling, its count is

// Rust source line 307
// scaled by `time_enabled / time_running` and a warning is printed once.

// Rust source line 320
// Generic events on conventional CPUs are scaled when multiplexed.

// Rust source line 321
// Hybrid per-PMU events are not, since a thread on the other core type

// Rust source line 322
// shows as "not running" for that PMU by design.

// Rust source line 326
// Every counter's state at one instant.

// Rust source line 410
// The thread exited between enumeration and open.

// Rust source line 479
// Process-wide coverage includes threads that slept for the

// Rust source line 480
// whole interval, and hybrid PMUs whose core type this thread

// Rust source line 481
// never ran on.

// Rust source line 522
// `pid = 0` to `perf_event_open`: the calling thread, with no inheritance.

// Rust source line 524
// A specific thread plus every thread it creates afterwards.

// Rust source line 570
// Returns `(pmu_type, config)` for `event` on each hybrid CPU PMU, or an

// Rust source line 571
// empty list on conventional CPUs where the generic hardware event suffices.

// Rust source line 572
//

// Rust source line 573
// A PMU (performance monitoring unit) is the per-core block of counter

// Rust source line 574
// registers; Linux exposes each as a device under

// Rust source line 575
// `/sys/bus/event_source/devices/`. Conventional CPUs have one, `cpu`, and

// Rust source line 576
// the generic events target it. Hybrid CPUs have `cpu_core` (performance

// Rust source line 577
// cores) and `cpu_atom` (efficiency cores) with distinct event encodings,

// Rust source line 578
// and the kernel refuses the generic event for a task that may run on

// Rust source line 579
// either, so one raw event per PMU is needed.

// Rust source line 580
//

// Rust source line 581
// Each PMU publishes its events as `term=value,...` strings and the bit

// Rust source line 582
// layout of each term under `format/`, e.g. `cache-misses` is

// Rust source line 583
// `event=0x2e,umask=0x41` with `event` at `config:0-7` and `umask` at

// Rust source line 584
// `config:8-15`.

// Rust source line 657
// macOS backend. Apple Silicon exposes retired instructions and cycles to

// Rust source line 658
// unprivileged processes through two XNU interfaces: `proc_pid_rusage` with

// Rust source line 659
// `RUSAGE_INFO_V4` for the whole process (every thread, including exited

// Rust source line 660
// ones), and `thread_selfcounts` for the calling thread. Both are plain

// Rust source line 661
// reads with no counter to open or close. Intel Macs report zero for both,

// Rust source line 662
// which [`HardwareCounter::new`] detects, and macOS virtual machines (CI

// Rust source line 663
// runners included) reject `thread_selfcounts` with `ENOTSUP` while still

// Rust source line 664
// serving `proc_pid_rusage`. Branch and cache events require the private

// Rust source line 665
// `kperf` framework and root, so they are unsupported here.

// Rust source line 675
// `[instructions, cycles]` at one instant.

// Rust source line 679
// The leading fields of `struct rusage_info_v4` from `<sys/resource.h>`,

// Rust source line 680
// up to and including the two counters this backend reads. Only a

// Rust source line 681
// prefix is declared: the kernel copies out `sizeof` the flavor's full

// Rust source line 682
// struct, so the buffer below is padded to that size.

// Rust source line 719
// `sizeof(struct rusage_info_v4)`: the prefix above plus the four trailing

// Rust source line 720
// `u64` fields (`ri_billed_energy`, `ri_serviced_energy`,

// Rust source line 721
// `ri_interval_max_phys_footprint`, `ri_runnable_time`).

// Rust source line 724
// `THSC_CPI` in `<sys/thread_selfcounts.h>` (not in `libc`).

// Rust source line 766
// SAFETY: the buffer is the flavor's full size and aligned

// Rust source line 767
// for its `u64` fields; the kernel fills it on success.

// Rust source line 781
// SAFETY: the buffer is at least as large and as aligned as

// Rust source line 782
// the prefix struct, and every field is a plain integer.

// Rust source line 788
// SAFETY: `counts` holds the two `u64`s the CPI flavor writes.

// Rust source line 828
// Fallback backend for platforms without a hardware-counter source.

// Rust source line 861
// ---------------------------------------------------------------------------

// Rust source line 862
// getrusage statistics

// Rust source line 863
// ---------------------------------------------------------------------------

// Rust source line 865
// A statistic reported by `getrusage`, counted by [`ResourceCounter`].

// Rust source line 868
// Times the thread blocked and gave up the CPU: lock waits, channel

// Rust source line 869
// receives, sleeps, and I/O. Preemptions are not included, since they

// Rust source line 870
// reflect the machine rather than the code.

// Rust source line 872
// Page faults served without disk I/O: first touches of freshly mapped

// Rust source line 873
// memory, a privilege-free proxy for allocation pressure.

// Rust source line 878
// The unit noun used in reports.

// Rust source line 896
// Criterion measurement for a `getrusage` statistic.

// Rust source line 897
//

// Rust source line 898
// Unlike hardware counters this needs no privileges and works on every Unix.

// Rust source line 899
// [`MetricScope::CallingThread`] uses `RUSAGE_THREAD`, which only Linux

// Rust source line 900
// provides; [`MetricScope::Process`] uses `RUSAGE_SELF`, which sums every

// Rust source line 901
// thread in the process.

// Rust source line 909
// Creates a counter for `metric` over `scope`.

// Rust source line 920
// The counted statistic.

// Rust source line 925
// The covered threads.

// Rust source line 944
// SAFETY: `rusage` is plain old data that `getrusage` fully initializes

// Rust source line 945
// on success, and `who` is one of the constants the call accepts.

// Rust source line 996
// ---------------------------------------------------------------------------

// Rust source line 997
// Heap allocations

// Rust source line 998
// ---------------------------------------------------------------------------

// Rust source line 1000
// A global allocator that forwards to `A` and counts what passes through it,

// Rust source line 1001
// for [`AllocationCounter`] and [`allocation_stats`].

// Rust source line 1002
//

// Rust source line 1003
// Counting records no backtraces, so it adds a few relaxed atomic increments

// Rust source line 1004
// per allocation and is cheap enough to install in every benchmark binary.

// Rust source line 1005
// `A` can be any allocator, so a binary that wants to measure the allocator it

// Rust source line 1006
// ships with wraps that one:

// Rust source line 1007
//

// Rust source line 1008
// ```ignore

// Rust source line 1009
// #[global_allocator]

// Rust source line 1010
// static ALLOCATOR: bench_metrics::CountingAllocator<mimalloc::MiMalloc> =

// Rust source line 1011
// bench_metrics::CountingAllocator::new(mimalloc::MiMalloc);

// Rust source line 1012
// ```

// Rust source line 1013
//

// Rust source line 1014
// A binary has exactly one global allocator, so this can't be installed where a

// Rust source line 1015
// dependency already sets one (such as `ztracing` built with

// Rust source line 1016
// `ztracing_with_memory`); allocation metrics are then skipped.

// Rust source line 1022
// Wraps `inner`, which serves every allocation.

// Rust source line 1028
// SAFETY: every method forwards to `inner` with the caller's arguments and

// Rust source line 1029
// returns its result unchanged; counting never touches the memory.

// Rust source line 1032
// SAFETY: the caller upholds `GlobalAlloc::alloc`'s contract.

// Rust source line 1041
// SAFETY: the caller upholds `GlobalAlloc::alloc_zeroed`'s contract.

// Rust source line 1050
// SAFETY: the caller upholds `GlobalAlloc::dealloc`'s contract.

// Rust source line 1061
// SAFETY: the caller upholds `GlobalAlloc::realloc`'s contract.

// Rust source line 1063
// A reallocation is counted as a new allocation replacing the old one,

// Rust source line 1064
// as dhat and heaptrack count it, so growing a `Vec` shows up as churn.

// Rust source line 1073
// Totals counted by [`CountingAllocator`] since the process started.

// Rust source line 1076
// Allocations served, including reallocations.

// Rust source line 1078
// Bytes requested by those allocations.

// Rust source line 1080
// Bytes returned by frees and by the old side of reallocations.

// Rust source line 1085
// Bytes allocated and not yet freed.

// Rust source line 1091
// Returns the process's allocation totals, or `None` when this binary's

// Rust source line 1092
// global allocator is not a [`CountingAllocator`]. Differences between two

// Rust source line 1093
// calls give the allocations, bytes, and live-heap change of the code between

// Rust source line 1094
// them, across every thread.

// Rust source line 1099
// Counters shared by every thread, plus each thread's own. Each thread

// Rust source line 1100
// increments one of several cache-line-aligned shards, so threads allocating

// Rust source line 1101
// concurrently rarely contend on a line; readers sum the shards. The

// Rust source line 1102
// per-thread counts are plain cells only their own thread reads.

// Rust source line 1130
// `const` and without `Drop`, so accessing these never allocates and

// Rust source line 1131
// still works while the thread's other thread-locals are being destroyed.

// Rust source line 1152
// Loaded first so the flag's cache line stays shared across threads

// Rust source line 1153
// instead of being written on every allocation.

// Rust source line 1162
// Fails only while the thread is exiting, when nothing reads its counts.

// Rust source line 1181
// The calling thread's allocations and allocated bytes; frees are not

// Rust source line 1182
// tracked per thread, since a block is often freed by another thread.

// Rust source line 1203
// What [`AllocationCounter`] counts.

// Rust source line 1206
// Allocations served, including reallocations: the churn put through the

// Rust source line 1207
// allocator, and nearly deterministic for the same work.

// Rust source line 1209
// Bytes requested by those allocations.

// Rust source line 1214
// The unit noun used in reports.

// Rust source line 1230
// Criterion measurement for heap allocations. Needs [`CountingAllocator`]

// Rust source line 1231
// installed as the binary's global allocator.

// Rust source line 1232
//

// Rust source line 1233
// [`MetricScope::Process`] counts every thread. [`MetricScope::CallingThread`]

// Rust source line 1234
// counts only the thread that runs the measurement, which in GPUI benchmarks

// Rust source line 1235
// is the foreground thread. Background workers allocate on their own

// Rust source line 1236
// schedule, so the calling thread's count is the steadier regression gate.

// Rust source line 1244
// Creates a counter for `metric` over `scope`, failing when the binary's

// Rust source line 1245
// global allocator is not a [`CountingAllocator`].

// Rust source line 1261
// The counted statistic.

// Rust source line 1266
// The covered threads.

// Rust source line 1309
// ---------------------------------------------------------------------------

// Rust source line 1310
// Composite measurement

// Rust source line 1311
// ---------------------------------------------------------------------------

// Rust source line 1313
// A Criterion measurement that records several metrics per sample.

// Rust source line 1314
//

// Rust source line 1315
// Criterion analyzes one scalar per benchmark, fixed in the `Criterion<M>`

// Rust source line 1316
// type. This type erases the concrete [`Measurement`] Criterion analyzes (the

// Rust source line 1317
// *primary*) so benchmark code needs no type parameter, and takes any number

// Rust source line 1318
// of *secondary* measurements over the same iterations. A harness records

// Rust source line 1319
// their per-iteration values into a [`MetricReport`]; see

// Rust source line 1320
// [`MetricReport::iter`] for plain Criterion benchmarks.

// Rust source line 1321
//

// Rust source line 1322
// Every measurement already reduces to `f64` for Criterion's statistics, so

// Rust source line 1323
// the erased value is that `f64` and each measurement's own formatter still

// Rust source line 1324
// labels it.

// Rust source line 1330
// The name under which the primary's per-sample total is available to

// Rust source line 1331
// [`BenchMeasurement::with_ratio`] until [`BenchMeasurement::named`] renames it.

// Rust source line 1335
// Wraps the Criterion measurement whose values Criterion analyzes.

// Rust source line 1350
// Names the primary so ratios can refer to it, e.g. `named("cycles")`

// Rust source line 1351
// then `with_ratio("IPC", "instructions", "cycles")`. The primary is not

// Rust source line 1352
// itself reported as a secondary; Criterion already reports it.

// Rust source line 1358
// Adds a measurement taken alongside the primary on every sample.

// Rust source line 1359
//

// Rust source line 1360
// `name` labels the metric in reports, e.g. `"instructions"`.

// Rust source line 1361
// Secondaries start before and end after the primary, so their own

// Rust source line 1362
// readout stays outside the primary's measured interval.

// Rust source line 1378
// Adds `name` to reports as the ratio of two secondaries' totals over

// Rust source line 1379
// each sample, e.g. `with_ratio("IPC", "instructions", "cycles")`.

// Rust source line 1380
// Unknown names are reported as unavailable rather than failing, so a

// Rust source line 1381
// ratio can be declared even when one input was skipped on this machine.

// Rust source line 1401
// Returns the measurement configured by [`BENCH_MEASUREMENT_ENV_VAR`].

// Rust source line 1402
//

// Rust source line 1403
// * unset: Criterion analyzes wall time; every counter this machine

// Rust source line 1404
// supports is a secondary: process and calling-thread instructions,

// Rust source line 1405
// cycles, and their ratios where [`HardwareCounter`] has a backend

// Rust source line 1406
// (Linux, Apple Silicon); branch and cache misses on Linux; voluntary

// Rust source line 1407
// context switches and minor page faults from `getrusage`; heap

// Rust source line 1408
// allocations (process-wide and calling-thread) and allocated bytes

// Rust source line 1409
// where the binary installs [`CountingAllocator`]. Counters that fail to open are skipped with a

// Rust source line 1410
// note printed once.

// Rust source line 1411
// * `wall-time`: wall time only, no counters.

// Rust source line 1412
// * `instructions`: Criterion analyzes process-wide retired instructions.

// Rust source line 1413
// * `foreground-instructions`: Criterion analyzes the benchmark thread's

// Rust source line 1414
// retired instructions, which excludes background and driver threads

// Rust source line 1415
// and is the tighter regression gate for frame cost.

// Rust source line 1416
// * `allocations`: Criterion analyzes process-wide heap allocations.

// Rust source line 1417
// * `foreground-allocations`: Criterion analyzes the benchmark thread's

// Rust source line 1418
// heap allocations, which excludes background workers' timing noise.

// Rust source line 1419
//

// Rust source line 1420
// In the instruction and allocation modes wall time becomes a secondary,

// Rust source line 1421
// and construction fails when the primary is unavailable so CI does not

// Rust source line 1422
// silently measure something else.

// Rust source line 1449
// [`Self::from_env`], exiting the process with an actionable message when

// Rust source line 1450
// the requested measurement can't be used on this machine. For use in

// Rust source line 1451
// `criterion_group!` `config` expressions, where there is nothing to

// Rust source line 1452
// propagate an error to.

// Rust source line 1480
// Adds every counter this machine supports, leaving out the one that is

// Rust source line 1481
// already the primary.

// Rust source line 1487
// Every hardware counter needs the same access, so a denial of the

// Rust source line 1488
// first one is reported once for all of them rather than once per

// Rust source line 1489
// event. Events a platform lacks are still noted individually.

// Rust source line 1509
// Whichever instruction scope is not the primary is reported

// Rust source line 1510
// as a secondary, so both are always present for the ratio.

// Rust source line 1582
// The metric Criterion analyzes in a [`BenchMeasurement::from_env`] mode.

// Rust source line 1597
// Prints why a default secondary is unavailable, once per metric per process,

// Rust source line 1598
// so a machine without perf access reports it without spamming every group.

// Rust source line 1614
// Object-safe view of a Criterion measurement.

// Rust source line 1615
//

// Rust source line 1616
// Criterion always pairs `start` with `end` on the same thread and never

// Rust source line 1617
// nests them, so the intermediate value can be parked in the measurement

// Rust source line 1618
// between the two calls instead of flowing through the generic

// Rust source line 1619
// `Intermediate` type.

// Rust source line 1666
// A secondary metric and its total since the report last drained it.

// Rust source line 1684
// The primary's total since the report last drained it, so ratios can

// Rust source line 1685
// combine it with secondaries.

// Rust source line 1690
// Returns each metric's total since the previous call and resets it.

// Rust source line 1704
// The secondaries of the `BenchMeasurement` most recently started on this

// Rust source line 1705
// thread. Criterion owns the measurement and hands benchmark code only a

// Rust source line 1706
// `Bencher`, so this is how a harness reaches the secondary totals after

// Rust source line 1707
// Criterion's iteration loop returns.

// Rust source line 1758
// ---------------------------------------------------------------------------

// Rust source line 1759
// Report

// Rust source line 1760
// ---------------------------------------------------------------------------

// Rust source line 1762
// Per-iteration values of every secondary metric and ratio, one entry per

// Rust source line 1763
// Criterion sample.

// Rust source line 1771
// `None` for ratios, which are unitless.

// Rust source line 1777
// Creates an empty report.

// Rust source line 1782
// Returns whether any sample has been recorded.

// Rust source line 1787
// Returns every recorded per-iteration value (or ratio) for `name`, in

// Rust source line 1788
// sample order, for programmatic checks on top of the printed summary.

// Rust source line 1797
// Records the per-iteration value of every active secondary metric for

// Rust source line 1798
// the Criterion sample that just finished, using the totals accumulated

// Rust source line 1799
// since the previous call, and each ratio of those totals.

// Rust source line 1800
//

// Rust source line 1801
// `iterations` is counted by the caller because Criterion's `Bencher`

// Rust source line 1802
// does not expose it, and `iter_batched` with `BatchSize::PerIteration`

// Rust source line 1803
// ends the measurement once per iteration rather than once per sample.

// Rust source line 1857
// Discards secondary totals accumulated outside a measured interval,

// Rust source line 1858
// e.g. by Criterion iterating a different benchmark on this thread.

// Rust source line 1866
// `Bencher::iter` for plain Criterion benchmarks: runs `routine` under

// Rust source line 1867
// Criterion's loop and records this sample's secondary metrics.

// Rust source line 1882
// Prints one line per metric, each prefixed with `indent`, to stderr.

// Rust source line 1916
// A deterministic measurement for tests: counts increments of a shared

// Rust source line 1917
// counter between `start` and `end`.

// Rust source line 1926
// Creates a measurement reading `counter`.
