# Rank-42 ownership compiler observations

> Historical record: compiler versions, syntax, workarounds and results below
> describe the original validation. Current builds use the latest upstream V
> and apostrophe lifetimes; see the [compiler setup instructions](../README.md#compiler-bootstrap).

Validation uses the repository's pinned V `0.5.2 947109a` compiler, including
the patches recorded in `docs/toolchain.json`. Its binary SHA-256 is
`014894e54a73dad42d1d507beff88be2d8a2d2d06fb7ad1041d8b34e3ad817d7`.
No compiler modifications or check suppressions were made for this module.
This pin uses `^a` lifetime spelling; a later upstream syntax change does not
alter this batch's toolchain.

## Raw reference returned from an owning receiver

The first accessor returned `&^a NativeHandle` directly from the owning
`SplittableEditor`, which has a custom destructor. The compile-only sequence
in `editorsplit/ownership_repros/previous_raw_reference_api.v.txt` was accepted
with exit 0 and no diagnostics when that accessor was defined as:

```v
pub fn (editor &^a SplittableEditor) rhs_editor[^a]() &^a NativeHandle {
    return &editor.rhs
}
```

The sequence borrows the RHS handle, consumes the owning editor, then invokes
`strong_count()` through the surviving reference. It was never executed.
The `.v.txt` suffix keeps this historical fixture outside normal V builds; it
records the former API, not a valid usage example of the final module.
`editorsplit/ownership_repros/raw_field_reference.v.txt` is a self-contained
minimal reproduction using the final module's native handle type. It was
checked with the same compiler using `-check` only and was also accepted with
exit 0. It was never executed.

The final accessors return `EditorRef[^a]`, whose private field explicitly
borrows the owning editor. The same move-while-view-is-live test now fails on
its intended line with `cannot move editor because it is borrowed by rhs.owner`.
The main ownership gate requires that rejection. It also requires rejection
of an escaped view and acceptance of scoped inspection plus explicit clones.

## Optional borrowed views lose provenance

A direct RHS `EditorRef` correctly caused a mutable `unsplit` call to be
rejected while the view remained live. Wrapping the LHS view in a V Option and
unwrapping it with `or` lost that loan: both moving the editor and mutating it
were accepted. The former optional-view fixture is preserved in
`editorsplit/ownership_repros/previous_optional_view_api.v.txt` for inspection;
it was compiled only and never executed.

The final LHS and search-token accessors return `EditorRef[^a]` directly, with
a private explicit presence tag. `is_some()` tests presence before invoking
native operations. An absent view asserts if treated as a present handle,
matching an invalid Option unwrap. Its owner borrow remains visible to the
checker regardless of presence. Required negative fixtures cover both move
and mutable unsplit with the LHS view, as well as the existing RHS view cases.
No mutable transition API change or ownership-check suppression was needed.

## Owning Option extraction and destructor order

AddressSanitizer found duplicate destruction when an owning `SearchTask` was
read from an immutable public optional field and later consumed. Completing
the extracted task freed its native registration; cleanup of the containing
result attempted to drop the same registration again. A direct mutable Option
take was rejected by the checker as copying a borrowed owner.

The same class of aliasing appeared in native lookup results during repeated
selection projection. A borrowed helper that unwrapped the optional handle
and cloned it also exposed generated cleanup that freed the local wrapper
before dropping it. These failures were observed with `-ownership -gc none`
and GCC AddressSanitizer, not inferred from static inspection.

The final implementation uses explicit zero-or-one owned arrays for pending
tasks and lookups, and checked resource arrays in `HostReply`. Extraction pops
the owner from the array. The public task payload is private; callers use
`has_task()` and `take_task()`. Required native replies enforce one resource;
optional replies enforce at most one. No artificial success or aliasing
pointer is substituted for the missing compiler behavior.

The final sanitizer suite retains the regressions: task completion after
transfer, abandoned task cancellation, query release after weak-editor expiry,
repeated UTF-8 selection projection and duplicate-buffer replacement. Native
resource counters independently require exact release counts.
