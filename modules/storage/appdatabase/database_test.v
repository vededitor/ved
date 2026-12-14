module appdatabase

import sync.arc

__global connection_releases int
fn fixture_noop_release(_ u64) {}
fn counted_release(_ u64) { connection_releases++ }

struct FixtureHost {
mut:
	paths []string
	builds []string
	logs []string
	fail_directory bool
	fail_file bool
}
fn (mut host FixtureHost) create_dir_all(path &string) ! {
	host.paths << path.clone()
	if host.fail_directory { return error('no directory') }
}
fn (mut host FixtureHost) build(config &ConnectionConfig, _ &[]DomainMigration, _ &[]int) !NativeConnection {
	assert config.db_initialization_query == db_initialize_query
	assert config.connection_initialization_query == connection_initialize_query
	host.builds << config.name.clone()
	if host.fail_file && config.file_backed { return error('file failure') }
	return NativeConnection{id: u64(host.builds.len), release: fixture_noop_release}
}
fn (mut host FixtureHost) log(_ LogLevel, message &string) { host.logs << message.clone() }
struct MigrationFixture {
mut:
	names []string
}
fn (mut host MigrationFixture) migrate(name &string, _ &[]string, _ fn (uint, &string, &string) bool) ! { host.names << name.clone() }
fn test_dependency_sort_ignores_absent_and_orders_duplicates_once() {
	registrations := [DomainMigration{name: 'editor', dependencies: ['workspace', 'missing']}, DomainMigration{name: 'workspace', dependencies: ['base']}, DomainMigration{name: 'base'}, DomainMigration{name: 'editor'}]
	assert topological_sort(&registrations) == [2, 1, 0]
	mut host := MigrationFixture{}
	migrate(&registrations, mut host) or { panic(err) }
	assert host.names == ['base', 'workspace', 'editor']
}
fn test_file_success_and_borrowed_app_context_and_shared_domains() {
	state := new_database_state()
	mut host := FixtureHost{}
	directory := '/db'
	scope := GlobalDbScope{}
	registrations := []DomainMigration{}
	db := new_database(&directory, &scope, false, &registrations, &state, mut host)
	assert host.builds == ['/db/0-global/db.sqlite']
	assert !state.all_file_db_failed.load()
	context := Ui2Context{database: db.clone()}
	connection := global(&context)
	assert connection.get().id == 1
	domain := domain_global(&context)
	other := domain.clone()
	assert domain.deref().id == other.deref().id
	assert db.connection.strong_count() == 5
}
fn test_failed_file_and_directory_fall_back_and_stateless_does_not_mark_failure() {
	directory := '/db'
	scope := ChannelScope{dev_name: 'nightly'}
	registrations := []DomainMigration{}
	for fail_directory in [false, true] {
		state := new_database_state()
		mut host := FixtureHost{fail_file: true, fail_directory: fail_directory}
		connection := open_db(&directory, &scope, false, &registrations, &state, mut host)
		assert connection.get().id > 0
		assert host.builds.last() == fallback_db_name
		assert state.all_file_db_failed.load()
	}
	state := new_database_state()
	mut host := FixtureHost{fail_directory: true, fail_file: true}
	connection := open_db(&directory, &scope, true, &registrations, &state, mut host)
	assert connection.get().id == 1
	assert host.paths.len == 0 && host.builds == [fallback_db_name]
	assert !state.all_file_db_failed.load()
}

fn test_last_arc_owner_releases_native_connection_once() {
 connection_releases = 0
 if true {
  db := AppDatabase{connection: arc.new(NativeConnection{id: 9, release: counted_release})}
  if true {
   clone := db.clone()
   assert clone.connection.get().id == 9
  }
  assert connection_releases == 0
 }
 assert connection_releases == 1
}
