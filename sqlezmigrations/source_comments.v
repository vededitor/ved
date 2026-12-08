module sqlezmigrations

// Verbatim production comment inventory, anchored to the pinned Rust source.
// Rust source line 1:
// Migrations are constructed by domain, and stored in a table in the connection db with domain name,
// Rust source line 2:
// effected tables, actual query text, and order.
// Rust source line 3:
// If a migration is run and any of the query texts don't match, the app panics on startup (maybe fallback
// Rust source line 4:
// to creating a new db?)
// Rust source line 5:
// Otherwise any missing migrations are run on the connection
// Rust source line 33:
/// Migrate the database, for the given domain.
// Rust source line 34:
/// Note: Unlike everything else in SQLez, migrations are run eagerly, without first
// Rust source line 35:
/// preparing the SQL statements. This makes it possible to do multi-statement schema
// Rust source line 36:
/// updates in a single string without running into prepare errors.
// Rust source line 44:
// Setup the migrations table unconditionally
// Rust source line 73:
// Reformat completed migrations with the current `sqlformat` version, so that past migrations stored
// Rust source line 74:
// conform to the new formatting rules.
// Rust source line 81:
// Migration already run. Continue
// Rust source line 112:
/// Delete any rows that were orphaned by a migration. This is needed
// Rust source line 113:
/// because we disable foreign key constraints during migrations, so
// Rust source line 114:
/// that it's possible to re-create a table with the same name, without
// Rust source line 115:
/// deleting all associated data.
