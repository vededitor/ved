# Debugger memory ownership port

Rank 889 implements the selected memory page, builder, address-range, and lazy
iterator logic. Pages and chunks share immutable byte buffers through `sync.arc`.
Unmapped pages/chunks store only a count; mapped iterator snapshots retain owners
independently of the memory cache. The ordered page table uses a sorted V array
with replacement by address instead of Rust's BTreeMap; lookup/insertion costs
are linear, while ordering, replacement, and inclusive range selection agree.

The only external service is `BackgroundExecutor.detach(ClearTask)`. It must
schedule/retain the owning task and invoke its consuming `run()` method once.
`Memory.clear` empties the cache immediately and transfers its page owners into
that task. Tests verify the final shared byte owner remains alive through a
snapshot, then expires after both the task and snapshot are released.

Private owning arrays and destructive pop operations represent consumed vectors
and optional iterator payloads. A consuming helper ensures completed cleanup
tasks and builders release their remaining owners with the current V compiler.
Borrowed scans use indexed references instead of implicit IClone loop copies;
consumed page entries are explicitly destroyed after transferring a shared owner
to the active iterator. A Weak-expiry regression detected the otherwise omitted
cleanup in the current compiler, and verifies these releases.
The implementation uses `-ownership -gc none`; its ownership fixtures exercise
the public consuming builder and borrowed iteration APIs.

Two details follow the pinned Rust literally. The builder's all-unknown fast
path compares the total byte length with one, so a 4096-byte unknown builder
still produces a mapped container holding an unmapped chunk. In a sparse range,
fetching another future page can replace the currently queued future page before
the cursor reaches it. Both source behaviors have explicit regression coverage;
this translation does not silently alter those algorithms.

Behavior suites also cover alternating mapped/unmapped chunks, zero-length
responses, request offsets, inclusive page rounding, reversed empty iterators,
mid-page skipping, cache replacement/order, and detached cache clearing.
