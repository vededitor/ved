# SQLite bindable values

Port of `crates/sqlez/src/bindable.rs` (rank 809) at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map inventories all 50 production functions, including trait declarations and the tuple macro bodies, and all three source comments.

## Implemented behavior

The module implements scalar Boolean, floating-point, signed and unsigned integer bindings and reads; borrowed bytes, owned byte vectors, fixed byte extents, strings and shared strings; optional values, arrays, encoded paths and shared paths; UUIDs; the zero-width unit; and heterogeneous tuple rows of arities two through ten. Every operation preserves the source column-index advancement, SQLite type conversion, and diagnostic context, including the source's `usize` context for the smaller unsigned integers and `f64` context while binding `f32`.

`Codec` supplies a type's column width and binding/reading functions in place of Rust traits. Optional absence binds every occupied column to NULL. Optional reads test the first column and skip the entire width on NULL. Array and tuple bindings advance according to each child codec, rather than assuming every element occupies one column. Tuple reads retain that sequential ordering and stop on the first failure.

`FixedBytes` validates the requested extent and hides the owned byte vector behind a borrowed accessor. V does not expose Rust's const generics here, so an invalid byte count is a constructor/read error. V currently accepts at most nine generic type parameters. `Tuple10` therefore holds two independently typed `Tuple5` halves; all ten fields remain statically typed and the first half is processed before the second half. The native test covers every arity.

## Ownership and dependencies

Bind operations borrow their values and the statement. Read operations mutably borrow the statement and return `ReadResult[T]` owning a detached snapshot. `into_value` consumes that result. The result, optional values, fixed bytes, encoded paths, and tuple rows move under V's ownership checker. Shared strings and paths use `sync.arc`, and binding borrows the shared allocation.

The port uses the existing `sqlezstatement` module and system SQLite, including the statement's ownership of its connection. Strings and blobs returned by SQLite are copied before the statement can reset, step, or drop. The behavior tests read owned values after dropping the statement and keep the original binding inputs alive, exercising both sides of that contract.

Unix paths preserve the complete encoded byte sequence, including non-UTF-8 bytes. `column_pathbuf` and `column_arc_path` take a typed decoder for the external `path::try_from_bytes` operation. `path_from_bytes` implements Unix decoding and reports an explicit missing-adapter error on Windows. It does not fabricate successful Windows path conversion.

## Validation

Seven behavior groups run against real SQLite and cover numeric casts, detached strings and blobs, NULL widths, arrays, UUID length errors, raw paths, binding error context, and every tuple arity. One public import fixture exercises borrowed access and ownership transfer; two negative fixtures require the compiler to reject reuse of a moved fixed-byte owner or moved column result. The focused batch gate compiles with `-ownership -gc none -no-skip-unused`, repeats behavior and positive-fixture runs with address and undefined-behavior sanitizers, verifies exact negative diagnostic locations, and binds the report to the source and compiler fingerprints.
