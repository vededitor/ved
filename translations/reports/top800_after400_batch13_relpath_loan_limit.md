# Current V checking limitation for returned relative-path views

The translation uses the named lifetime syntax documented by the unmodified V
compiler at revision `de05a774137c75386d2bac3ea7ada2a53b23bea6`:

```v
pub fn (path &'a RelPathBuf) as_rel_path['a]() RelPath['a] {
    return RelPath['a]{ data: &path.data, end: path.data.len }
}
```

That revision accepts this small imported reproducer under `-ownership`:

```v
module main
import relpath
fn main() {
    text := 'a/b'
    path := relpath.buffer_from_str(&text)!
    view := path.as_rel_path()
    moved := path
    println(view.text())
    println(moved.text())
}
```

Rust rejects the analogous owner move while the returned view is still used.
This V acceptance is a checking limitation, not evidence that moving the owner
is safe. It was verified by compilation only; the invalid lifetime scenario is
not executed as a positive control. The compiler source was not modified.

Callers must retain `RelPathBuf` and its backing storage through all uses of
`RelPath`, `Components`, and `Ancestors`. An explicit `borrowed := &path` handle
before `borrowed.as_rel_path()` keeps the owner loan visible to the current
compiler. `relpath/ownership_fixtures/borrow_move.v.txt` verifies rejection of
the move in that supported form, with the same view used afterwards. The
separate move fixture verifies that an owned buffer cannot be reused after
transfer, and positive controls exercise valid views while retaining the owner.

The library keeps its faithful borrowed API rather than replacing references
with copied or leaked strings. Recheck the accepted reproducer when updating V;
it should become an ownership rejection once method-return loan tracking covers
this case.
