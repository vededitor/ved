# Returned-field borrow probe

The unmodified compiler **V 0.5.2, revision
`1c628f974fe710dfee5afe7712f96834e50b2dfe`** accepted this invalid sequence with
`-ownership -check -no-skip-unused` while the initial port exposed a borrowed
snapshot field:

```v
fn (buffer &Buffer) snapshot() &BufferSnapshot {
    return &buffer.snapshot_value
}

value := Buffer.new(...)
borrowed := value.snapshot()
consume(value)
println(borrowed.text())
```

Adding explicit named lifetimes to the receiver and return type did not make the
compiler reject it. An `Edits['a]` record with snapshot/version reference fields also failed to retain its source loan across a move. The accepted compile probes are recorded as a compiler gap,
not a successful ownership rejection. The unsafe sequence was not executed.

The shipped API removes this risk: `Buffer.snapshot()` and `Buffer.deref()` return
independently owned immutable snapshot values. `Buffer.base_text()`,
`BufferSnapshot.as_rope()`, `BufferSnapshot.version()`, and `SharedText.text()` also
return owned copies. `SharedText` still uses actual Arc ownership internally and
its explicit clone retains the same allocation; callers receive copies when
requesting text. There is no public returned pointer into those owned fields. `Edits` now owns its immutable edit-record sequence and remains valid after its source snapshot drops.

The direct-borrow fixture keeps `&value` live across an attempted move and checks
for a real compiler rejection. Escaping-reference fixtures attempt to return
references to the newly owned local snapshot/text values; this compiler also accepts those probes, which the checker records as gaps rather than passing rejections. Runtime controls also
check that owned snapshots and text remain usable after the original owner has
been consumed. These API adaptations preserve safe ownership independently of
the compiler's returned-field loan inference.

## Explicit destructor cleanup

The pinned compiler calls a custom `drop()` method instead of automatically
destroying its fields afterward (`vlib/v/gen/c/stmt.v`,
`gen_ownership_drop_value_inner`). `Buffer.drop` therefore explicitly destroys
its snapshot, history, deferred operations, resolver collections, and subscription
weak handles after canceling pending waiters. A guard permits repeated explicit
destruction followed by automatic scope cleanup. `WaitSender.drop` already owns
the corresponding idempotent cancellation and Atomic release.

Some owning operation temporaries do not receive automatic scope cleanup in the
current code generator. The operation batch, applied operation, and deferred-copy
paths use explicit `defer { drop_owned(...) }` cleanup. Weak-reference checks
distinguish the expected history/deferred owners from leaked temporary clones.
Array loops over operations borrow indexed elements instead of creating implicit
per-iteration owning clones. Cleanup of mutable receiver fields uses reassignment
to empty values: passing such a field to generic `drop_owned` can request a clone
of borrowed storage instead of destroying the original field.
The Weak observation helper also scopes its upgrade explicitly, since an owning
Option comparison temporary can otherwise retain the allocation being measured.

Generated recursive cleanup skips `shared` fields. The subscription core has an
explicit destructor for its queued patch batches. The compiler-created shared
wrapper itself has no safe public destruction API; its allocation remains a
runtime limitation under `-gc none`, separate from destruction of its queued
payloads. No compiler patch or raw-pointer reclamation is used to hide this limit.

Resetting the snapshot to an empty value destroys its previous version map, but
the backend constructs a fresh empty `VMapData` header for that replacement. This
header remains after the custom Buffer destructor returns. Generated C therefore
confirms destruction of retained text, operation, history and batch payloads; it
does not establish complete allocator-level reclamation under `-gc none`. The
remaining empty map header and shared wrapper contain no retained text owners.
