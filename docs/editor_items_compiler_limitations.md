# Editor items: observed ownership compiler limitations

Compiler: unmodified V `4309b14acf57bfd2acbff8e1329acf11a3ee33f0`.

## Returned method borrow did not prevent a later move

During development SharedQuery exposed `get() &SearchQuery`, implemented by
returning its internal `sync.arc.Arc[SearchQuery].get()`. The following invalid
program was accepted by `v_ownership -ownership -check` with exit status 0:

```v
fn consume(value editoritems.SharedQuery) {}
fn main() {
    query := editoritems.new_query(editoritems.SearchQuery{text: 'owned'.to_owned()})
    view := query.get()
    consume(query)
    println(view.text)
}
```

The program was checked only and never executed. Acceptance is a compiler gap,
not successful negative ownership validation. The separate escape probe that
returned the old getter's borrowed query from a local scope was rejected; that
rejection did not establish protection against moving an owner after borrowing
from it. A later probe returning `&query` directly was accepted (V can promote
address-taken locals), so it is not represented as a rejected escape test. The
current query negative fixture instead verifies a rejected use after moving the
Arc wrapper, and the ordinary live-borrow fixture verifies a rejected move
while an ordinary `&` reference remains in use.

The public `SharedQuery.get` and analogous `SharedText.get` APIs have therefore
been removed. `copy_query()` and `copy_string()` return independent owned
snapshots. SharedQuery and SharedText continue to use real Arc clones for
captured query/replacement sharing. Native callbacks borrow the wrapper supplied
by the caller and obtain a copy for any data that must escape. The positive
control verifies that a query snapshot survives its local source owner.

## Composite continuation cleanup

Behavioral tests found that a by-value continuation receiver could retain its
Arc/entity captures after `run()` returned. SearchTask left one query Arc alive;
SaveTask left a buffer lease alive until the caller scope ended. The port now
moves consumed continuations into explicit owning locals with deferred Drop
methods. Destructors release their nested captures on return/error and on
abandonment. Tests assert native lease and Arc counts at those exact boundaries.
This changes V source ownership structure; it does not disable checking.

## Test infrastructure

Building V's `vtest` command directly with the ownership-enabled compiler tried
to ownership-check the test runner itself and reported upstream moved-value
errors. The verification script compiles the test file directly and executes
its resulting binary instead. Whole owning-struct replacement through a mutable
fixture pointer also emitted incorrect C field access; the test fixture resets
its fields individually. No compiler source, generated C, runtime ownership
metadata or production checks were altered.
