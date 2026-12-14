# Collaboration notification queries (rank 984)

Pinned source: `crates/collab/src/db/queries/notifications.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (GPL-3.0-or-later).

All eleven source functions are translated. Initialization inserts only missing notification kinds, caches every stored name, and exposes only known RPC variants in the reverse map. Retrieval passes recipient/before-id/descending/limit conditions to the backend, skips and logs unknown-kind conversion failures, then reverses successful results. Duplicate avoidance and removal match unread recipient/kind/entity notifications, including SQL IS NULL for absent entity ids. Marking read without a response leaves the stored response untouched; marking by id drops conversion failures from its result batch.

`Backend`, `KindRows` and `NotificationRows` represent external SeaORM/database operations and streaming errors. Query records preserve predicates and active-value distinctions. Transactions are committed only after successful local processing and roll back on errors; notification streams close before commit. The native backend must enforce the same database constraints and transaction isolation. `MissingBackend` fails required operations explicitly. It never reports a fabricated database mutation.

Source-owned RPC notification data is represented by owned kind/content/entity records; external RPC variant conversion provides those fields before entry. `Maybe[T].value` represents Result<Option<T>> without erasing failure/absence distinctions. Maps and output records own strings, read helpers borrow the database and input values, and mutable native operations use exclusive borrows.

Tests check kind initialization, reversed ordering, skipped invalid rows, exact query conditions, duplicate suppression, response preservation and missing-adapter failures. All twelve production comments are preserved. Validation is recorded in `docs/top1000_tail20_dbnotifications_validation.json`.
