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
