// SPDX-License-Identifier: GPL-3.0-or-later
module dbkvp

import modules.storage.appdatabase
import os
import modules.storage.sqlezstatement as sql
import sync.arc

// SQLite owns its own release through the NativeConnection's optional handle.
fn release_local(_ u64) {}

fn initialize(connection &sql.Connection, query &string) ! {
	mut stmt := sql.prepare(connection, query)!
	stmt.exec()!
}

fn open_connection(config &appdatabase.ConnectionConfig, migrations &[]appdatabase.DomainMigration, order &[]int) !appdatabase.NativeConnection {
	path := if config.file_backed { config.name.clone() } else { ':memory:' }
	connection := sql.open(&path)!
	initialize(&connection, &config.db_initialization_query)!
	initialize(&connection, &config.connection_initialization_query)!
	for index in *order {
		for migration in migrations[index].migrations {
			initialize(&connection, &migration)!
		}
	}
	return appdatabase.NativeConnection{release: release_local, sqlite: connection}
}

pub fn open(path string) !appdatabase.AppDatabase {
	config := appdatabase.ConnectionConfig{name: path, file_backed: true}
	migrations := [domain()]
	order := [0]
	return appdatabase.AppDatabase{connection: arc.new(open_connection(&config, &migrations, &order)!)}
}

struct GlobalHost {}

fn (mut _ GlobalHost) create_dir_all(path &string) ! {
	os.mkdir_all(*path)!
}

fn (mut _ GlobalHost) build(config &appdatabase.ConnectionConfig, migrations &[]appdatabase.DomainMigration, order &[]int) !appdatabase.NativeConnection {
	return open_connection(config, migrations, order)
}

fn (mut _ GlobalHost) log(level appdatabase.LogLevel, message &string) {
	if level != .trace { eprintln(*message) }
}

// Keep one lazy owner in the application host. Callers receive retained handles.
pub struct GlobalDatabase implements Owned {
pub:
	directory string
mut:
	store ?GlobalKeyValueStore
}

pub fn (mut owner GlobalDatabase) global() GlobalKeyValueStore {
	if owner.store != none {
		return GlobalKeyValueStore{connection: owner.store.connection.clone()}
	}
	mut host := GlobalHost{}
	scope := appdatabase.GlobalDbScope{}
	migrations := [global_domain()]
	state := appdatabase.new_database_state()
	connection := appdatabase.open_db(&owner.directory, &scope, false, &migrations, &state, mut host)
	owner.store = GlobalKeyValueStore{connection: connection.clone()}
	return GlobalKeyValueStore{connection: connection}
}
