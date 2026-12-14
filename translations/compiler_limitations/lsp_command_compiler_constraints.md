# Rank 40: constraints of the pinned ownership compiler

> Historical record: compiler versions, syntax, workarounds and results below
> describe the original validation. Current builds use the latest upstream V
> and apostrophe lifetimes; see the [compiler setup instructions](../README.md#compiler-bootstrap).

The final validation record identifies the exact compiler binary, source bytes,
commands, and results. These notes explain representation choices made while
testing with that binary. They do not claim compatibility with an arbitrary V
revision. Ownership checks remain enabled throughout.

## Optional native language owners

Unwrapping `?LanguageHandle` through a borrowed snapshot produced a shallow copy
of the Arc wrapper. In the inspected generated C for the original
`clone_buffer_language` helper, the copied handle was destroyed, its allocation
freed, and both operations emitted a second time before returning the clone.
Taking `&snapshot.language` is rejected because the compiler does not permit the
address of an Option field.

`OptionalLanguage` therefore owns a private array of zero or one handles.
Cloning explicitly calls the contained handle's Arc clone; inspection borrows
the array element; aggregate destruction owns the array and its element. Snapshot
and Hover retain ordinary generated aggregate cleanup. Native release counters
and AddressSanitizer cover capture before an anchor wait, surviving buffer
release, and final language release. This is an ownership representation change,
not a shallow lifetime extension.

An indexed `Option<Location>` extraction likewise created an unretained owning
alias in the response suite, producing a BufferHandle use-after-free under ASAN.
`LocationLink.origin` now uses the same private zero-or-one array pattern through
`OptionalLocation`. The public owned-copy accessor clones the real buffer owner;
wire conversion borrows the contained location without unwrapping an owning
Option. Protocol-only optional locations contain scalar IDs and coordinates and
retain their ordinary Option shape.

The previous `Command.item` optional native call item failed a final-release
regression after successful repeated incoming/outgoing serialization: its
buffer registration was still retained after the command's scope ended.
`OptionalCallHierarchyItem` now uses the same private zero-or-one owner storage.
Serializers borrow its stored item, and cloning explicitly retains the buffer.
The regression checks both request kinds, command clones, decoded commands,
owned name/detail/JSON contents after the originating scope, and final native
buffer/server/host/language release counts. This records the observed failure
and tested representation; it does not attribute the failure to an unverified
compiler implementation detail.

## Aggregate cleanup and continuation consumption

A custom destructor replaces generated aggregate field cleanup. Native lease
callbacks consequently live in a scalar `NativeRegistration` field, while
buffer, server, and language payloads use generated aggregate destruction for
their names, capabilities, snapshots, and nested handles. Calling `drop_owned`
on a borrowed mutable field projection caused a clone to be destroyed in an
inspected generated-C experiment; the translation avoids that pattern.

Each `finish` method first transfers its continuation to a whole owned local and
defers `drop_owned` on that local. This explicitly consumes the command/message,
buffer, server where applicable, and host on both success and error paths.
Wait-only adapters also bind and consume their completed BufferHandle; an
ignored owning wait result had retained a native buffer lease. Resource-counter
tests cover these paths, including rejected resource constructors.

## Owned text and typed absence

In `completion_text_edit` and `hover_blocks_from_marked_string`, cloning an
already owned local text into the returned aggregate caused duplicate cleanup
of the local in generated C. Moving that owned string directly into the response
preserves the intended single owner. The final native and sanitizer gates check
these paths.

The signature callback explicitly receives `?u64(none)`. Passing an untyped
`none` through that function pointer caused the C backend to emit the enclosing
result type instead of the callback's optional integer type.

## Borrow scopes and test harness naming

The pinned checker retains a borrowed view's loan for its lexical scope. A
positive continuation fixture finishes a borrowed observer helper before
consuming the execution. Negative fixtures keep a view live while attempting
to move its owner, and check the exact diagnostic file and line.

Public probes also accepted moves while raw payload references remained live.
Raw buffer snapshots, shared completion defaults, and server payload getters are
therefore module-private. Public views explicitly retain the borrowed owner;
language/server metadata getters return owned copies. A capability view uses a
presence tag instead of an outer Option, whose unwrap had lost the owner loan.
The final negative runner rejects unrelated errors as well as requiring the
expected diagnostic at its exact file and line.

The canonical compiler's `fmt` command could not bootstrap its own formatter:
ownership diagnostics in `cmd/tools/vfmt.v` reject moved `dir` and
`formatted_content` values. Formatting stopped before modifying this module;
the final gates therefore validate the existing source formatting. Neither the
compiler nor its formatter was patched or rebuilt with weaker checking.

During development, reusing the local name `wire` across test functions produced
a diagnostic that described a `ProtoDiagnostic` local as `ProtoResponse` from a
different function. The affected diagnostic-conversion test now uses distinct
names such as `diagnostic_wire` and `diagnostic_encoded`. This is a test-harness
workaround for the observed diagnostic; no claim about its compiler root cause
is made, and no ownership check is suppressed.
