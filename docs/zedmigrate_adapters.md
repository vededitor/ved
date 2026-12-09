# Zed migration banner (rank 871)

The twelve production functions of `crates/zed/src/zed/migrate.rs` are translated
in `zedmigrate/migrate.v`. This source has no production comments. The port keeps
keymap/settings selection, in-memory notifications, cancellation of replaced
checks, banner text/layout, and the backup/canonicalize/write ordering.

`MigrationHost` is the typed boundary for the sibling migration algorithms and
filesystem. Its operations are required methods rather than successful no-op
placeholders. Loading errors propagate. A migration-parser error or no change
causes no write. Existing files are backed up before resolving symlinks; only
the resolved target is replaced. The source's settings-backup error text is
preserved for both file types.

`set_active_pane_item` accepts the optional absolute target produced by the
missing ItemHandle/Editor adapter. It creates a generation-tagged pending check.
A native executor runs `run_check` and returns the result to `finish_check`.
Resetting or replacing the task invalidates prior completions. `BannerView`
contains the original render properties and a cloned Weak workspace handle;
the GPUI adapter materializes the hierarchy, runs `backup_and_update`, and
uses `notification_workspace` to show failures. The module does not claim to
attach the banner to the desktop application.

Inputs such as `Paths`, theme strings and Weak handles move into their owners.
Read-only access uses borrowed receivers. Render descriptors clone owned text
and Weak handles so they can outlive the banner. App globals use zero-or-one
Arc slots. Indexed cloning avoids the observed upstream invalid cleanup when an
optional Arc is unwrapped by value from a borrowed aggregate; shared identity
and the optional-global contract remain intact. The compiler is unmodified.
Banner construction checks the global slot's presence without creating a
temporary optional Arc; a regression verifies final notifier release.

Behavior checks exercise existing/new-file writes, parse/no-change cases,
backup and canonicalization failures, pending-task replacement, notifications,
render values and the retained button action. Imported ownership controls
accept a borrowed app and weak handle and reject reuse of moved path storage.
