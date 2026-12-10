# Rank 836: collaboration contact queries

Source: `crates/collab/src/db/queries/contacts.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`.

All seven production methods and 17 comment tokens are preserved. Each method begins a transaction, commits only after every operation succeeds, and rolls back through a defer on query, notification or commit failure. Returned arrays move to their caller; query filters and scalar rows remain copyable.

The external `Backend` supplies database I/O, busy-status joins and notification methods from other Rust files. `ContactFilter.matches` states the exact SQL selection semantics for adapters and test backends. `insert_contact_accepting_conflict` must perform a single atomic insert/upsert using `conflict_update_allowed`; an accepted conflict sets `accepted=true` and `should_notify=false`. It must return zero affected rows for a disallowed retry. Splitting this into an unlocked read followed by write would break crossed-request behavior.

Database adapters must preserve the transaction across contact and notification operations, apply `ContactUpdate` options as SQL NotSet for `none`, and join both participant records when `include_busy_statuses` is true. Query rows are materialized before translation consumes them; this replaces the external asynchronous row stream while preserving errors and transaction scope. The zero-or-one notification/id arrays model optional values without borrowed result storage.

`MissingBackend` returns explicit missing-adapter errors. A transactional in-memory test backend exercises accepted/incoming/outgoing orientation, ordering, duplicate requests, crossed invitations, rollback on notification failure, dismissal direction, accept/decline filters and notification removal.
