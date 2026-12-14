# GPUI arena translation — rank 891

The port allocates real native chunks and places generic values directly in their
aligned storage. It preserves checked address arithmetic, chunk growth/reuse,
per-value destruction, nested scope deferral, epoch invalidation, consuming map,
and validated immutable/mutable dereference. It does not replace the arena with
independent heap boxes.

Rust `FnOnce` captures are explicit owning context parameters: `alloc[T, C]`
consumes C and calls `fn (C) T` once after storage has been allocated. Generic
alignment is the C layout offset of T following a byte in AlignmentProbe[T].
Addresses use current V's pointer-sized `uint`; bounds are checked before any
pointer is formed. Allocator callbacks default to native malloc/free and are
replaceable for accounting/integration. Optional logger callbacks receive the
original debug/trace messages; the default logger discards disabled log levels.

The only `manualfree` functions are the narrow equivalents of `ptr::write` and
`drop_in_place`. The former transfers owned bits into arena storage with memcpy;
its frame must not destroy the same value. The latter calls V's ownership
`drop_owned` intrinsic directly on the addressed T. Move/borrow checking remains
enabled at callers. A focused generated-C probe verified direct destruction of
the stored string and Arc without cloning. No compiler source was modified.

Arc-backed atomic epoch flags represent Rust's shared Rc<Cell<bool>> validity
token. ArenaBox owns only its epoch token, never the allocation. Clearing or
dropping the arena invalidates every prior token before destroying values. Box
mapping consumes the original box and transfers its token with a destructive
pop. Named immutable return lifetimes and mutable receiver borrowing tie returned
references to their boxes; runtime validation handles arena clear/drop exactly as
in the source.

Tests cover integer alignment, generic/custom destructor calls, Arc Weak expiry,
mutation and projection, growth, chunk reuse, exact native allocation/free counts,
nested draw deferral, outliving-box invalidation, integer overflow, and isolated
child-process checks of the source panic guards. Imported fixtures accept normal
borrowing and reject moved-box reuse and escaping dereference borrows.
