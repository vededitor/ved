# Command-palette history persistence (rank 985)

Pinned source: `crates/command_palette/src/persistence.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (GPL-3.0-or-later).

All seven production methods and SQL macro bodies are translated. The SQLite schema remains STRICT, uses an autoincrement id and unixepoch timestamps, and stores both command and user query. Inserts retain the original pruning SQL: remove one minimum id if the total exceeds 1000. Usage groups by command and orders counts descending; recent queries exclude empty strings, group by query and order their maximum timestamp ascending. Deleting one command removes its complete history.

`CommandPaletteDB` uniquely owns a V `db.sqlite` connection and implements `Owned, Drop`. Mutating methods require exclusive borrows; queries borrow the handle. Opening initializes the source migration and closes the handle on migration failure. Column decoding checks u16 overflow and the Rust time crate's default timestamp range. `UsageResult.value` is V's explicit representation of Rust `Result<Option<SerializedCommandUsage>>`.

The external async ThreadSafeConnection is represented by synchronous, ownership-exclusive SQLite calls. Callers needing background scheduling should dispatch these calls through their executor. No in-memory success placeholder replaces persistence. The SQLite C amalgamation is the unmodified dependency pinned by the installed upstream V toolchain.

Test-only Rust query macros (`get_last_invoked`, `clear_all`, `set_last_invoked`) and the inline test module are excluded. Production has no comment tokens. New V tests exercise real in-memory SQLite, grouping, deletion, 1000-record retention and checked column decoding. Validation is recorded in `docs/top1000_tail20_commandpalettepersistence_validation.json`.
