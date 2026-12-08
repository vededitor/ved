# Database translation boundaries

This translates `crates/collab/src/db.rs` at the revision and blob recorded in
`collabdb_translation.json`. All production functions and original comments have
explicit source mappings. The source's test-only database construction is not a
production entry point.

`Host` is the typed boundary for the missing SQL driver, native pool, executor,
transaction, and mutex implementations. Its fallible calls represent awaited
operations. A host must implement read-committed isolation, cancellation-safe
rollback when an unfinished transaction is released, and a mutex lease that
stays locked until its release callback runs. It must report native errors;
there is no successful empty database implementation. Runtime callbacks in the
tests exercise both success and error paths without claiming a live PostgreSQL
integration.

Pool, transaction, and mutex handles use `sync.arc.Arc` with final-release
callbacks. Clones share native identity. Transaction callbacks borrow the handle
and must explicitly clone it to retain ownership. The sole-owner check rejects
an escaped transaction before commit, matching Rust's `Arc::try_unwrap` check.
Room locking happens before the transaction body; optional-room locking happens
after the body identifies its room and before commit. A returned guard owns the
lease independently of the database and `into_inner(guard)` consumes the guard and releases that lease. The generic
guard implements an explicit destructor and stores its data and lease in owned
slots, making borrowed data escape rejection visible to the compiler and allowing
the consuming operation to transfer data without duplicating a field owner.

V cannot spell Rust's `Result<Option<T>>` directly. Optional result wrappers make
both states explicit. `OptionalTransactionGuard` stores zero or one guard in an
owned array and exposes `take`, avoiding a duplicate owner when destructuring an
optional owning field with the current compiler. Transaction-owning helpers are
ordinary functions, and explicit cleanup handles all exit paths. The compiler
itself is unmodified.

Sibling database IDs use their native integer representation. Missing protobuf,
ORM, and project values have named owned record boundaries; the production
conversions in this module are implemented. The protobuf status discriminants
are supplied through `StatusCodes`, so the adapter cannot silently invent wire
numbers. Native async scheduling and sibling wire serialization remain the
responsibility of their adapters.

Behavior tests cover lease lifetime and final native release, failed body/commit/
rollback ordering, escaped transaction rejection, optional room locking,
project-to-room lock selection, status validation, and channel/project/settings
conversion. Imported ownership controls verify clone-to-share and reject reuse
after a move. All gates use the recorded upstream compiler with `-ownership`.
