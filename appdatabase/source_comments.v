// SPDX-License-Identifier: GPL-3.0-or-later
module appdatabase

// Preserved production comments from the pinned Rust source.
// Re-export
/// A migration registered via `static_connection!` and collected at link time.
/// The shared database connection backing all domain-specific DB wrappers.
/// Set as a GPUI global per-App. Falls back to a shared LazyLock if not set.
/// Migrator that runs all inventory-registered domain migrations.
/// Opens the production database and runs all inventory-registered
/// migrations in dependency order.
/// Creates a new in-memory database with a unique name and runs all
/// inventory-registered migrations in dependency order.
/// Returns the per-App connection if set, otherwise falls back to
/// the shared LazyLock.
/// Shared fallback `AppDatabase` used when no per-App global is set.
/// A type that can be used as a database scope for path construction.
/// A database scope shared across all release channels.
/// Returns the path to the `AppDatabase` SQLite file for the given scope
/// under `db_dir`.
/// Open or create a database at the given directory path.
/// This will retry a couple times if there are failures. If opening fails once, the db directory
/// is moved to a backup folder and a new one is created. If that fails, a shared in memory db is created.
/// In either case, static variables are set so that the user can be notified.
// Set another static ref so that we can escalate the notification
// If still failed, create an in memory db with a known name
// Serialize queued writes via a mutex and run them synchronously
/// Implements a basic DB wrapper for a given domain
///
/// Arguments:
/// - type of connection wrapper
/// - dependencies, whose migrations should be run prior to this domain's migrations
/// Returns an instance backed by the per-App database if set,
/// or the shared fallback connection otherwise.
