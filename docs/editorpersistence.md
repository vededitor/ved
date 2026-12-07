# Editor persistence

The port executes all ten original migrations and all persistence queries against native SQLite through the existing `sqlezstatement` module. It includes six-column editor binding/decoding, nullable paths/content/language/timestamps, scroll positions, selections, legacy folds and file-level folds. `WorkspaceDb` supplies the prerequisite workspaces table; the host runs migrations once in order.

Connection and path handles use real `sync.arc.Arc` ownership. Statements retain their connection owners and return independent column snapshots. A shared mutex serializes each awaited write body. Entry points complete writes synchronously; the missing application executor can schedule them off the UI thread with owned arguments. Raw path bytes are preserved, with Rust-compatible lossy UTF-8 display conversion. `MTime.persistable` models failure of the sibling filesystem time conversion.

Two source quirks are deliberately retained: empty selections do not delete existing rows, and each selection chunk deletes the previous rows before inserting. Only the final chunk remains above 8,000 selections. The original scroll query binds the vertical argument to its horizontal column and vice versa; this numbered binding order is preserved. These are source behaviors, not silent repairs.

Tests run real SQLite migrations/queries and cover non-UTF-8 paths, embedded NUL content, partial timestamps, file folds surviving editor deletion, workspace cascades, selection chunk boundaries, legacy folds, foreign-key errors and shared reference retention. Read results stay valid after subsequent writes. Ownership fixtures reject consumed editors and accept shared retained paths and database handles.
