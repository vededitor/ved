# Rank 69 validation

Compiler: unmodified V `1d0a3348e75283bc7075de89fc8ea617294266e8`
(`V 0.5.2`), using the `v_ownership` engine.

All production declarations compile with `-ownership -gc none -cc gcc
-enable-globals -nocache -no-parallel -no-skip-unused -shared`. Unused-code
elimination does not hide unsupported declarations.

```sh
python3 scripts/record_journal_translation.py /path/to/zed/crates/gpui/src/profiler/journal.rs
V_COMPILER=/path/to/v_ownership bash scripts/test_gpuijournal.sh
V_COMPILER=/path/to/v_ownership python3 scripts/check_journal_ownership.py
```

Coverage records contain 90 bodies, three native declarations, five excluded
test helpers, 281 comments, five macro sites, 42 closure sites, 17 derives and
zero separate async blocks. The async App callback is a closure. The test-only
thread-local macro and helper closures are excluded explicitly. Coverage and
provenance checks do not by themselves prove behavioral equivalence.

The 16 behavior cases cover all event timestamps, nested occupancy and folded
apportioning, boundaries/losses, both interval caps, overwrites and independent
cursors, pinned-slot FIFO/discontinuity ordering, late collectors, early-return
reader cleanup, concurrent publisher/two collectors, folded-only idle behavior,
marker isolation, frame deadlines and skips, power/visibility/presentation,
counter sharing, installation and wrong-thread calls, platform clock arithmetic,
final native release and a turn guard retaining a moved outer context.

Five negative ownership fixtures check journal/publisher/collector/snapshot
use-after-move and an active context borrow. Each must fail at its marked line
with the expected diagnostic. The positive fixture compiles and executes a
shared journal and transferred event batch. Per-fixture results are recorded in
`journal_ownership_validation.json`.

A focused AddressSanitizer behavior build passed with
`ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`. LeakSanitizer could not inspect
threads/processes in this sandbox and failed with its ptrace diagnostic before
reporting leaks; no LeakSanitizer-clean result is claimed. Generated-C inspection
and native-release counters verify the targeted teardown paths. Native clock
FFI compiled on Linux; platform arithmetic was checked through typed adapters,
not on those operating systems. App power/window integration still requires
`journal_adapters.md`'s external contracts.
