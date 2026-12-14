module sqlezthreadsafe

import sync.arc

#include "@VMODROOT/modules/storage/sqlezthreadsafe/ownership_checks/counters.h"
fn C.sqlez_thread_reset()
fn C.sqlez_thread_release(u64)
fn C.sqlez_thread_count(int) int
fn release_capture(id u64) { C.sqlez_thread_release(id) }

struct StoredResult { id u64 mut: values []Value }
struct Database { mut: writable bool=true foreign_keys bool=true }
struct FixtureRuntime {
mut:
	serial u64
	queue_indexes map[string]int
	queues []WriteQueue
	tls_indexes map[string]int
	connections []Connection
	thread_id u64=1
	workers []Worker
	jobs []QueuedWrite
	results []StoredResult
	databases map[u64]Database
	events []string
	sleeps []u64
	query_errors []string
	executions int
	race_insert bool
	missing_result bool
	foreign_query_error string
	foreign_restore_error string
	reject_results bool
}
fn (mut r FixtureRuntime) fresh() Handle { r.serial++; return handle(Resource{id:r.serial}) }
fn (mut r FixtureRuntime) read_queues() Guard { r.events<<'read_lock'; return Guard{resource:Resource{}} }
fn (mut r FixtureRuntime) write_queues() Guard {
	r.events<<'write_lock'
	if r.race_insert { r.race_insert=false; queue:=WriteQueue{kind:.locking,native:r.fresh()}; r.queue_indexes['race']=r.queues.len; r.queues<<queue }
	return Guard{resource:Resource{}}
}
fn (mut r FixtureRuntime) has_queue(_ &Guard,uri &string) bool { return *uri in r.queue_indexes }
fn (mut r FixtureRuntime) get_queue(_ &Guard,uri &string) ?WriteQueue { if i:=r.queue_indexes[*uri] { return r.queues[i].clone() }; return none }
fn (mut r FixtureRuntime) insert_queue(_ &Guard,uri string,queue WriteQueue) { r.queue_indexes[uri]=r.queues.len; r.queues<<queue }
fn (mut r FixtureRuntime) new_thread_local() Handle { return r.fresh() }
fn (mut r FixtureRuntime) get_tls(owner &Handle) ?Connection {
	key:='${owner.id()}:${r.thread_id}'
	if i:=r.tls_indexes[key] { return Connection{native:r.connections[i].native.clone()} }
	return none
}
fn (mut r FixtureRuntime) set_tls(owner &Handle,connection Connection) { key:='${owner.id()}:${r.thread_id}'; r.tls_indexes[key]=r.connections.len; r.connections<<connection }
fn (mut r FixtureRuntime) open_file(_ &string) Connection { r.events<<'open_file'; native:=r.fresh(); r.databases[native.id()]=Database{}; return Connection{native:native} }
fn (mut r FixtureRuntime) open_shared_memory(_ &string) Connection { r.events<<'open_memory'; native:=r.fresh(); r.databases[native.id()]=Database{}; return Connection{native:native} }
fn (mut r FixtureRuntime) exec(connection &Handle,query &string) ! {
	r.events<<'exec:${*query}'; r.executions++
	if r.query_errors.len>0 { message:=r.query_errors.pop(); if message!='' { return error(message) } }
	if *query=='PRAGMA foreign_keys = ON;' && r.foreign_restore_error!='' { return error(r.foreign_restore_error.clone()) }
	mut db:=r.databases[connection.id()]
	if *query=='PRAGMA foreign_keys = OFF;' { db.foreign_keys=false }
	if *query=='PRAGMA foreign_keys = ON;' { db.foreign_keys=true }
	r.databases[connection.id()]=db
}
fn (mut r FixtureRuntime) foreign_keys_enabled(connection &Handle) !bool {
	r.events<<'foreign_keys_query'
	if r.foreign_query_error!='' { return error(r.foreign_query_error.clone()) }
	return r.databases[connection.id()].foreign_keys
}
fn (mut r FixtureRuntime) set_write(connection &Handle,allowed bool) { mut db:=r.databases[connection.id()]; db.writable=allowed; r.databases[connection.id()]=db; r.events<<'write:${allowed}' }
fn (mut r FixtureRuntime) sleep_ms(duration u64) { r.sleeps<<duration }
fn (mut r FixtureRuntime) migrate_savepoint(connection &Connection,name &string,mut migrator Migrator) ! {
	assert *name=='thread_safe_multi_migration'
	r.events<<'savepoint'
	migrator.migrate(connection,mut r) or { r.events<<'rollback'; return err }
	r.events<<'release'
}
fn (mut r FixtureRuntime) new_channel() Channel { id:=r.fresh(); return Channel{sender:id.clone(),receiver:id} }
fn (mut r FixtureRuntime) spawn_worker(name &string,worker Worker) ! { assert *name=='sqlezWorker'; r.workers<<worker }
fn (mut r FixtureRuntime) receive_write(_ &Handle) !ReceivedWrite { if r.jobs.len==0 { return error('closed') }; return ReceivedWrite{jobs:[r.jobs.pop_left()]} }
fn (mut r FixtureRuntime) send_write(_ &Handle,job QueuedWrite) ! { r.jobs<<job }
fn (mut r FixtureRuntime) new_mutex() Handle { r.events<<'new_mutex'; return r.fresh() }
fn (mut r FixtureRuntime) lock_mutex(_ &Handle) Guard { r.events<<'mutex_lock'; return Guard{resource:Resource{}} }
fn (mut r FixtureRuntime) custom_queue(_ Resource) !WriteQueue { r.events<<'custom_constructor'; return WriteQueue{kind:.locking,native:r.fresh()} }
fn (mut r FixtureRuntime) custom_dispatch(_ &Handle,job QueuedWrite) { execute_write(job,mut r) }
fn (mut r FixtureRuntime) new_oneshot() Channel { return r.new_channel() }
fn (mut r FixtureRuntime) send_result(sender &Handle,value Value) bool { if r.reject_results { assert C.sqlez_thread_count(7)==1; return false }; r.results<<StoredResult{id:sender.id(),values:[value]}; return true }
fn (mut r FixtureRuntime) receive_result(receiver &Handle) !Value {
	for r.jobs.len>0 { execute_write(r.jobs.pop_left(),mut r) }
	if r.missing_result { return error('receiver closed') }
	for i in 0..r.results.len { if r.results[i].id==receiver.id() { return r.results[i].values.pop() } }
	return error('no result')
}

struct NumberResult { value i64 }
struct CountWrite { count arc.Atomic[i64] value i64 capture Resource }
fn (mut callback CountWrite) call(connection &Connection,mut runtime Runtime) Value {
	callback.count.add(1)
	query:='WRITE CALLBACK'
	connection.exec(&query,mut runtime) or { panic(err) }
	return box_value(NumberResult{value:callback.value})
}
struct CountMigration { count arc.Atomic[i64] failures i64 message string='migration failed' }
fn (mut migration CountMigration) migrate(_ &Connection,mut _ Runtime) ! {
	call:=migration.count.add(1)
	if call<migration.failures { return error(migration.message.clone()) }
}

fn test_initialization_retries_only_schema_or_database_lock_and_final_attempt() {
	uri:='db'
	mut r:=FixtureRuntime{query_errors:['','wrapped: database schema is locked','database is locked']}
	connection:=create_connection(false,&uri,'PRAGMA test',mut r)
	assert r.executions==3 && r.sleeps==[u64(1),1]
	assert !r.databases[connection.native.id()].writable
	mut exhausted:=FixtureRuntime{query_errors:[]string{len:50,init:'database is locked'}}
	opened:=open_file(&uri,mut exhausted)
	initialize_connection_query(&opened,'PRAGMA test',mut exhausted) or { assert err.msg().contains('Initialize query failed to execute: PRAGMA test') }
	assert exhausted.executions==50 && exhausted.sleeps.len==49
	mut fatal:=FixtureRuntime{query_errors:['syntax error']}
	opened2:=open_shared_memory(&uri,mut fatal)
	initialize_connection_query(&opened2,'bad',mut fatal) or { assert err.msg().contains('syntax error') }
	assert fatal.executions==1 && fatal.sleeps.len==0
	lock_message:='database is locked'
	assert is_schema_lock_error(&lock_message)
	case_message:='Database is locked'
	assert !is_schema_lock_error(&case_message)
}

fn test_process_queue_reuse_and_double_checked_race() {
	mut r:=FixtureRuntime{}
	uri:='db'
	first:=new(&uri,false,none,queue_choice(locking_queue()),mut r)
	second:=new(&uri,true,none,queue_choice(QueueConstructor{kind:.custom,capture:[Resource{}]}),mut r)
	assert first.uri()==second.uri() && r.queues.len==1
	assert r.events.filter(it=='new_mutex').len==1 && 'custom_constructor' !in r.events
	mut race:=FixtureRuntime{race_insert:true}
	race_uri:='race'
	connection:=new(&race_uri,false,none,queue_choice(QueueConstructor{kind:.custom,capture:[Resource{}]}),mut race)
	assert connection.uri()=='race' && race.queues.len==1
	assert 'custom_constructor' !in race.events
}

fn test_thread_local_sharing_by_clone_and_lazy_read_only_creation() {
	mut r:=FixtureRuntime{}
	uri:='db'
	connection:=new(&uri,true,'PRAGMA init',queue_choice(locking_queue()),mut r)
	clone:=connection.clone()
	assert connection.thread_local_identity()==clone.thread_local_identity()
	assert r.connections.len==0
	first:=connection.deref(mut r)
	again:=clone.deref(mut r)
	assert first.native.id()==again.native.id() && r.connections.len==1
	r.thread_id=2
	other:=clone.deref(mut r)
	assert other.native.id()!=first.native.id() && r.connections.len==2
	assert r.events.filter(it=='exec:PRAGMA init').len==2
}

fn test_locking_write_runs_once_and_returns_typed_result() {
	mut r:=FixtureRuntime{}
	uri:='db'
	connection:=new(&uri,false,none,queue_choice(locking_queue()),mut r)
	count:=arc.new_atomic(i64(0))
	future:=connection.write(CountWrite{count:count.clone(),value:42},mut r)
	assert count.load()==1 && r.jobs.len==0
	owned_value:=future.wait(mut r)
	value:=value_as[NumberResult](&owned_value)
	assert value.value==42
	assert r.events.index('mutex_lock')<r.events.index('exec:WRITE CALLBACK')
	assert r.events.last()=='write:false'
}

fn test_background_worker_owns_job_until_run_and_stops_when_closed() {
	mut r:=FixtureRuntime{}
	uri:='background'
	connection:=new(&uri,false,none,QueueChoice{},mut r)
	assert r.workers.len==1
	count:=arc.new_atomic(i64(0))
	future:=connection.write(CountWrite{count:count.clone(),value:7},mut r)
	assert count.load()==0 && r.jobs.len==1
	drop_owned(connection)
	worker:=r.workers.pop()
	background_worker(worker,mut r)
	assert count.load()==1 && r.jobs.len==0
	owned_value:=future.wait(mut r)
	result:=value_as[NumberResult](&owned_value)
	assert result.value==7
}

fn test_builder_migration_retry_and_foreign_key_restore_on_final_failure() {
	mut r:=FixtureRuntime{}
	uri:='migrated'
	count:=arc.new_atomic(i64(0))
	build:=builder(&uri,false,CountMigration{count:count.clone(),failures:2},mut r)
		.with_connection_initialize_query('PRAGMA per_connection')
		.with_db_initialization_query('PRAGMA journal_mode')
		.with_write_queue_constructor(locking_queue())
	connection:=build.build(mut r) or { panic(err) }
	assert connection.uri()=='migrated' && count.load()==3
	assert r.events.filter(it=='savepoint').len==3 && r.events.filter(it=='rollback').len==2
	assert r.events.index('exec:PRAGMA journal_mode')<r.events.index('foreign_keys_query')
	assert r.events.index('exec:PRAGMA foreign_keys = OFF;')<r.events.index('savepoint')
	assert 'exec:PRAGMA foreign_keys = ON;' in r.events
	mut fail:=FixtureRuntime{}
	fail_count:=arc.new_atomic(i64(0))
	failed_builder:=builder(&uri,false,CountMigration{count:fail_count.clone(),failures:20},mut fail).with_write_queue_constructor(locking_queue())
	if _:=failed_builder.build(mut fail) { assert false } else { assert err.msg()=='migration failed' }
	assert fail_count.load()==10 && fail.events.filter(it=='savepoint').len==10
	assert 'exec:PRAGMA foreign_keys = ON;' in fail.events
}

fn test_initialization_failure_and_restore_failure_preserve_error_precedence() {
	uri:='errors'
	mut r:=FixtureRuntime{query_errors:['bad init']}
	count:=arc.new_atomic(i64(0))
	build:=builder(&uri,false,CountMigration{count:count.clone()},mut r).with_db_initialization_query('INIT').with_write_queue_constructor(locking_queue())
	if _:=build.build(mut r) { assert false } else { assert err.msg()=='Db initialize query failed to execute: INIT: bad init' }
	assert count.load()==0 && 'foreign_keys_query' !in r.events
	mut restore:=FixtureRuntime{foreign_restore_error:'restore failed'}
	build2:=builder(&uri,false,CountMigration{count:count.clone(),failures:20},mut restore).with_write_queue_constructor(locking_queue())
	if _:=build2.build(mut restore) { assert false } else { assert err.msg()=='restore failed' }
}

fn test_dropped_receiver_does_not_cancel_queued_callback_and_capture_drops_once() {
	C.sqlez_thread_reset()
	mut r:=FixtureRuntime{reject_results:true}
	uri:='dropped receiver'
	connection:=new(&uri,false,none,QueueChoice{},mut r)
	count:=arc.new_atomic(i64(0))
	future:=connection.write(CountWrite{count:count.clone(),capture:Resource{id:7,release:release_capture}},mut r)
	assert C.sqlez_thread_count(7)==0 && count.load()==0
	drop_owned(future)
	drop_owned(connection)
	worker:=r.workers.pop()
	background_worker(worker,mut r)
	assert count.load()==1 && C.sqlez_thread_count(7)==1
}
