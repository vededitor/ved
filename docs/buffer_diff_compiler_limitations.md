# Buffer diff ownership lowering on the pinned V compiler

Compiler source pin: `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`.
Ownership binary SHA256: `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`.
The binary and compiler sources were not modified for this port. The ownership model follows the pinned compiler's `doc/ownership.md`; the batch toolchain record includes the document's exact Git blob and SHA256.

The translation uses ordinary functions with explicit receiver borrows/moves. Only necessary `IClone` and `Drop` trait hooks are methods. It uses owned aggregate results for arrays, private zero-or-one optional ownership, checked pops when extracting task payloads, and no owning map guard or optional-field projection. Public accessors return owned retained snapshots or native leases. A direct borrow of the whole owner is used in the positive/negative borrow controls; no raw nested Arc view is advertised.

## Observed partial-field return cleanup defect

The first sanitizer run found a concrete use-after-free in the source-shaped consuming sink return:

```v
fn hunk_sink_finish(sink HunkSink) InternalHunks {
    return InternalHunks{values: sink.hunks}
}
```

Generated C copied `sink.hunks` into the return value and then destroyed the same field as part of parameter cleanup. The analogous partial field transfer in `run_update_task` also left the moved base/main snapshots in the task's cleanup plan. This was confirmed by reading generated C, not inferred from a passing GC-enabled run.

The supported lowering explicitly clones each outgoing field into independent owned storage before destroying the consuming aggregate. `hunk_sink_finish` clones the hunk array; `run_update_task` clones its output hunk/base/main fields; constructor configuration clones its language/registry groups. Native and text Arc fields retain the original allocation and release the consumed reference afterward. Plain hunk arrays receive an independent array copy. The source's observable values, cancellation behavior and final resource counts are preserved, with additional copy/retain work at these boundaries.

## Conservative Copy borrow provenance

The checker propagated a borrowed hunk owner's lifetime into scalar Anchor assignment/return despite Anchor containing only Copy scalar fields. `copy_anchor` explicitly reconstructs timestamp, offset, bias and identity scalars; `copy_anchor_range` reconstructs both endpoints. This does not retain, expose or bypass an owner. Primitive point/range/anchor types explicitly implement Copy.

These lowerings use neither unsafe code, ownership-disable attributes, generated-C changes nor compiler patches. The complete library is built with `-no-skip-unused`; otherwise this compiler can prune production bodies even from a shared build. Behavior/ASan checks and exact native-release assertions validate the resulting code, while exact-location negative fixtures ensure unrelated module compile failures cannot count as successful ownership rejection.
