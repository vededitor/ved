# Language buffer: pinned compiler limits

> Historical record: compiler versions, syntax, workarounds and results below
> describe the original validation. Current builds use the latest upstream V
> and apostrophe lifetimes; see the [compiler setup instructions](../README.md#compiler-bootstrap).

This port uses compiler SHA-256
`014894e54a73dad42d1d507beff88be2d8a2d2d06fb7ad1041d8b34e3ad817d7`,
based on V `947109a` with the repository's recorded patches. No compiler changes
were made while translating this module. Final gates use `-ownership`,
`-enable-globals`, `-nocache` and `-no-parallel`.

## Returned raw references and optional borrowed views

Compile-only public probes found that a method returning a raw reference could
lose its owner's loan. An aggregate with an explicit owner field retained it.
`TextSnapshot` therefore keeps raw byte helpers private and exposes
`TextView[^a]`, which directly holds `&^a TextSnapshot`. Assignment, move and
escape negatives use the public view and subsequently read the borrowed bytes.

An Option containing a borrowed aggregate could lose provenance after
unwrapping, particularly when a helper returned the first iterator result and
the cursor was no longer live. Keeping the cursor live accidentally hid this
problem by providing its own owner loan. A presence-tagged result returned from
mutable `next()` instead propagated a mutable owner loan and prevented ordinary
subsequent iteration.

The final API keeps direct owner loans on cursors. Yielded values own payload
copies or retain actual Arc owners. `language_buffer_adapters.md` identifies
which values borrow, retain shared storage or copy data. Native/ASAN tests read
results after both cursor and original snapshot leave scope, with explicit
final-owner count assertions.

## Optional owners and nested generic destruction

Immutable extraction of an owned optional field could generate two owners
without retaining the Arc, then destroy both. ASAN found a write through a freed
reference count in the new resource-retention regression. Task-taking slots
and yielded syntax resource holders use private zero-or-one arrays. Taking a
task uses `pop()`; resource inspection accesses the retained array element.
Optional accessors that retain a resource explicitly clone it.

Generated destruction of a map containing `SelectionSet` omitted its nested
`Arc[[]Selection]`. A retention test observed strong count 2 after snapshot
destruction, although the yielded result should have been the sole owner.
`SelectionSet` and `SelectionView` explicitly implement `Drop` and `Owned`,
with one Arc release. Final native and ASAN regressions require strong count 1.
Task-owner wrappers likewise explicitly release nested Arc/Weak resources.

## Moved receiver inside a call-result field expression

The checker accepts some invalid chained reads such as:

```v ignore
moved := consume_diagnostic(entry)
println(moved.copy_value().diagnostic.message)
println(entry.copy_value().diagnostic.message) // May escape the pinned checker.
```

The equivalent explicit call is rejected:

```v ignore
moved := consume_diagnostic(entry)
println(moved.copy_value().diagnostic.message)
again := entry.copy_value() // Rejected: use of moved value `entry`.
println(again.diagnostic.message)
```

Direct field reads, a second move and a borrowed free-function call were also
rejected in the independent review. The compiler additionally gives special
receiver treatment to `clone`, `to_owned` and `str`. New owning result wrappers
use the ordinary name `copy_value`; borrowed `TextView.to_owned()` keeps its
direct owner loan.

Invalid programs were compiled only and never executed. Strict negative
fixtures bind the copied result and demand an ownership error at that exact
operation. Every error must match the expected filename, line and category.
This establishes the recorded public uses; it does not claim the experimental
checker rejects every equivalent expression spelling. The chained-use gap is
recorded here explicitly.

## Formatting and version scope

The pinned compiler could not bootstrap upstream `vfmt` because of six ownership
errors in the formatter's own moved-value paths. No formatter/compiler code was
changed to bypass that check. Successful formatting is not a validation gate.
Final native, sanitizer, ownership and shared builds use recorded source hashes.

This pin uses `^a` lifetime spelling. Later V master revisions changed the
spelling; the reproducible build remains on the documented compiler.
