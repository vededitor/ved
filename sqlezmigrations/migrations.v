// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/sqlez/src/migrations.rs.
module sqlezmigrations

// Migrations are constructed by domain, and stored in a table in the connection db with domain name,
// effected tables, actual query text, and order.
// If a migration is run and any of the query texts don't match, the app panics on startup (maybe fallback
// to creating a new db?)
// Otherwise any missing migrations are run on the connection

pub fn (connection &Connection) eager_exec(query_text &string) ! {
	eager_exec_impl(connection, query_text)!
}

fn eager_exec_impl(connection &Connection, query_text &string) ! {
	if query_text.contains('\x00') { return error('Error creating cstr: nul byte found in provided data') }
	unsafe { C.sqlite3_exec(connection.raw, query_text.str, nil, nil, nil) }
	connection.last_error() or { return error('Prepare call failed for query:\n${*query_text}: ${err.msg()}') }
}

pub interface MigrationChangePolicy {
mut:
	allow_change(index int, completed &string, proposed &string) bool
}

pub struct RejectChanges {}
pub fn (mut _ RejectChanges) allow_change(_ int, _ &string, _ &string) bool { return false }

/// Migrate the database, for the given domain.
/// Note: Unlike everything else in SQLez, migrations are run eagerly, without first
/// preparing the SQL statements. This makes it possible to do multi-statement schema
/// updates in a single string without running into prepare errors.
pub fn (connection &Connection) migrate(domain &string, migrations &[]string, mut policy MigrationChangePolicy) ! {
	migrate_impl(connection, domain, migrations, mut policy)!
}

fn migrate_impl(connection &Connection, domain &string, migrations &[]string, mut policy MigrationChangePolicy) ! {
	begin := 'SAVEPOINT migrating'
	connection.eager_exec(&begin)!
	mut completed := false
	defer {
		if !completed {
			rollback := 'ROLLBACK TO migrating'
			connection.eager_exec(&rollback) or {}
			rollback_release := 'RELEASE migrating'
			connection.eager_exec(&rollback_release) or {}
		}
	}
	run_migrations(connection, domain, migrations, mut policy)!
	release := 'RELEASE migrating'
	connection.eager_exec(&release)!
	completed = true
}

fn run_migrations(connection &Connection, domain &string, migrations &[]string, mut policy MigrationChangePolicy) ! {
	// Setup the migrations table unconditionally
	setup := 'CREATE TABLE IF NOT EXISTS migrations (\n    domain TEXT,\n    step INTEGER,\n    migration TEXT\n)'
	connection.eager_exec(&setup)!
	read_query := 'SELECT domain, step, migration FROM migrations WHERE domain = ? ORDER BY step'
	domain_binding := [domain.clone()]
	completed := connection.query_rows(&read_query, &domain_binding)!
	insert := 'INSERT INTO migrations (domain, step, migration) VALUES (?, ?, ?)'
	store_completed := prepare_statement(connection, &insert)!
	mut did_migrate := false
	for index, raw in *migrations {
		if index < completed.len && completed[index].values[2] == raw { continue }
		migration := connection.formatter(&raw)!
		if index < completed.len {
			// Reformat completed migrations with the current `sqlformat` version, so that past migrations stored
			// conform to the new formatting rules.
			stored := connection.formatter(&completed[index].values[2])!
			if stored == migration {
				// Migration already run. Continue
				continue
			}
			if policy.allow_change(index, &stored, &migration) { continue }
			return error('Migration changed for ${*domain} at step ${index}\n\nStored migration:\n${stored}\n\nProposed migration:\n${migration}')
		}
		connection.eager_exec(&migration)!
		did_migrate = true
		bindings := [domain.clone(), index.str(), migration.clone()]
		execute_prepared(&store_completed, connection, &bindings)!
	}
	if did_migrate {
		connection.delete_rows_with_orphaned_foreign_key_references()!
		check := 'PRAGMA foreign_key_check;'
		connection.eager_exec(&check)!
	}
}

/// Delete any rows that were orphaned by a migration. This is needed
/// because we disable foreign key constraints during migrations, so
/// that it's possible to re-create a table with the same name, without
/// deleting all associated data.
pub fn (connection &Connection) delete_rows_with_orphaned_foreign_key_references() ! {
	delete_orphans(connection)!
}

fn delete_orphans(connection &Connection) ! {
	query := 'SELECT DISTINCT\n    schema.name as child_table,\n    foreign_keys.[from] as child_key,\n    foreign_keys.[table] as parent_table,\n    foreign_keys.[to] as parent_key\nFROM sqlite_schema schema\nJOIN pragma_foreign_key_list(schema.name) foreign_keys\nWHERE schema.type = \'table\' AND schema.name NOT LIKE "sqlite_%"'
	bindings := []string{}
	foreign_keys := connection.query_rows(&query, &bindings)!
	if foreign_keys.len > 0 { eprintln('Found ${foreign_keys.len} foreign key relationships to check') }
	for row in foreign_keys {
		query_text := 'DELETE FROM ${row.values[0]}\nWHERE ${row.values[1]} IS NOT NULL and ${row.values[1]} NOT IN\n(SELECT ${row.values[3]} FROM ${row.values[2]})'
		connection.eager_exec(&query_text)!
	}
}
