module sqlezthreadsafe

import sync.arc

pub struct ThreadSafeConnection {
	uri arc.Arc[string]
	persistent bool
mut:
	connection_initialize_query ?string
	connections Handle
}
pub fn (connection &ThreadSafeConnection) clone() ThreadSafeConnection {
	return ThreadSafeConnection{uri:connection.uri.clone(),persistent:connection.persistent,
		connection_initialize_query:if query:=connection.connection_initialize_query{query.clone()}else{none},connections:connection.connections.clone()}
}
pub fn (connection &ThreadSafeConnection) uri() string { return connection.uri.get().clone() }
pub fn (connection &ThreadSafeConnection) thread_local_identity() u64 { return connection.connections.id() }

pub struct ThreadSafeConnectionBuilder implements Owned {
mut:
	db_initialize_query ?string
	constructors []QueueConstructor
	connection ThreadSafeConnection
	migrators []Migrator
}

pub fn builder(uri &string,persistent bool,migrator Migrator,mut runtime Runtime) ThreadSafeConnectionBuilder {
	return ThreadSafeConnectionBuilder{connection:ThreadSafeConnection{uri:arc.new(uri.clone()),persistent:persistent,connections:runtime.new_thread_local()},migrators:[migrator]}
}

pub fn (builder ThreadSafeConnectionBuilder) with_connection_initialize_query(query string) ThreadSafeConnectionBuilder {
	mut result:=builder
	result.connection.connection_initialize_query=query
	return result
}
pub fn (builder ThreadSafeConnectionBuilder) with_db_initialization_query(query string) ThreadSafeConnectionBuilder {
	mut result:=builder
	result.db_initialize_query=query
	return result
}
pub fn (builder ThreadSafeConnectionBuilder) with_write_queue_constructor(constructor QueueConstructor) ThreadSafeConnectionBuilder {
	mut result:=builder
	result.constructors=[constructor]
	return result
}

pub fn (connection &ThreadSafeConnection) initialize_queues(choice QueueChoice,mut runtime Runtime) bool {
	read:=runtime.read_queues()
	exists:=runtime.has_queue(&read,connection.uri.get())
	drop_owned(read)
	if exists { return false }
	write:=runtime.write_queues()
	defer { drop_owned(write) }
	if runtime.has_queue(&write,connection.uri.get()) { return false }
	mut constructors_owner:=choice
	constructor:=if constructors_owner.values.len>0{take_constructor(mut constructors_owner.values)}else{background_thread_queue()}
	queue:=construct_queue(constructor,mut runtime)
	runtime.insert_queue(&write,connection.uri.get().clone(),queue)
	return true
}


pub fn new(uri &string,persistent bool,initialize_query ?string,choice QueueChoice,mut runtime Runtime) ThreadSafeConnection {
	connection:=ThreadSafeConnection{uri:arc.new(uri.clone()),persistent:persistent,
		connection_initialize_query:initialize_query,connections:runtime.new_thread_local()}
	connection.initialize_queues(choice,mut runtime)
	return connection
}

pub fn open_file(uri &string,mut runtime Runtime) Connection { return runtime.open_file(uri) }
pub fn open_shared_memory(uri &string,mut runtime Runtime) Connection { return runtime.open_shared_memory(uri) }

pub fn create_connection(persistent bool,uri &string,initialize_query ?string,mut runtime Runtime) Connection {
	connection:=if persistent{open_file(uri,mut runtime)}else{open_shared_memory(uri,mut runtime)}
	if query:=initialize_query { initialize_connection_query(&connection,query,mut runtime) or { panic(err.msg()) } }
	// Disallow writes on the connection. The only writes allowed for thread safe connections
	// are from the background thread that can serialize them.
	runtime.set_write(&connection.native,false)
	return connection
}

pub fn is_schema_lock_error(message &string) bool {
	return message.contains('database schema is locked') || message.contains('database is locked')
}

pub fn (connection &ThreadSafeConnection) deref(mut runtime Runtime) Connection {
	if existing:=runtime.get_tls(&connection.connections) { return existing }
	created:=create_connection(connection.persistent,connection.uri.get(),if query:=connection.connection_initialize_query{query.clone()}else{none},mut runtime)
	runtime.set_tls(&connection.connections,Connection{native:created.native.clone()})
	return created
}

pub fn (connection &ThreadSafeConnection) write(callback WriteCallback,mut runtime Runtime) WriteFuture {
	// Check and invalidate queue and maybe recreate queue
	guard:=runtime.read_queues()
	queue:=runtime.get_queue(&guard,connection.uri.get()) or { panic('Queues are inserted when build is called. This should always succeed') }
	// Create a one shot channel for the result of the queued write
	// so we can await on the result
	channel:=runtime.new_oneshot()
	job:=QueuedWrite{connection:connection.clone(),sender:channel.sender.clone(),callbacks:[CallbackOwner{value:callback}]}
	dispatch(&queue,job,mut runtime)
	drop_owned(guard)
	future:=WriteFuture{receiver:channel.receiver.clone()}
	drop_owned(channel)
	drop_owned(queue)
	return future
}

pub fn (future WriteFuture) wait(mut runtime Runtime) Value {
	value:=runtime.receive_result(&future.receiver) or { panic('Write queue unexpectedly closed') }
	drop_owned(future)
	return value
}

pub fn execute_write(job QueuedWrite,mut runtime Runtime) {
	mut owned:=job
	connection:=owned.connection.deref(mut runtime)
	mut capture:=take_callback(mut owned.callbacks)
	runtime.set_write(&connection.native,true)
	result:=capture.value.call(&connection,mut runtime)
	// Keep the erased callback inside a concrete owning box and destroy it
	// explicitly; current V otherwise mis-types cross-module interface pops.
	drop_owned(capture)
	runtime.set_write(&connection.native,false)
	runtime.send_result(&owned.sender,result)
}

pub fn (builder ThreadSafeConnectionBuilder) build(mut runtime Runtime) !ThreadSafeConnection {
	mut owned:=builder
	defer { drop_owned(owned) }
	choice:=if owned.constructors.len>0{queue_choice(take_constructor(mut owned.constructors))}else{QueueChoice{}}
	owned.connection.initialize_queues(choice,mut runtime)
	migrator:=take_migrator(mut owned.migrators)
	callback:=InitializeCallback{query:if query:=owned.db_initialize_query{query.clone()}else{none},migrators:[migrator]}
	future:=owned.connection.write(callback,mut runtime)
	value:=future.wait(mut runtime)
	result:=value_as[BuildResult](&value)
	if result.failed { return error(result.error.clone()) }
	return owned.connection.clone()
}

struct InitializeCallback {
	query ?string
mut:
	migrators []Migrator
}
fn (mut callback InitializeCallback) call(connection &Connection,mut runtime Runtime) Value {
	initialize_database(connection,if query:=callback.query{query.clone()}else{none},mut callback.migrators[0],mut runtime) or { return box_value(BuildResult{failed:true,error:err.msg()}) }
	return box_value(BuildResult{})
}

fn initialize_database(connection &Connection,query ?string,mut migrator Migrator,mut runtime Runtime) ! {
	if sql:=query {
		runtime.exec(&connection.native,&sql) or { return error('Db initialize query failed to execute: ${sql}: ${err.msg()}') }
	}
	// Retry failed migrations in case they were run in parallel from different
	// processes. This gives a best attempt at migrating before bailing
	mut migration_error:='Migration never run'
	mut migration_failed:=true
	foreign_keys:=runtime.foreign_keys_enabled(&connection.native)!
	off:='PRAGMA foreign_keys = OFF;'
	runtime.exec(&connection.native,&off)!
	name:='thread_safe_multi_migration'
	for _ in 0..migration_retries {
		runtime.migrate_savepoint(connection,&name,mut migrator) or { migration_error=err.msg(); continue }
		migration_failed=false
		break
	}
	if foreign_keys { on:='PRAGMA foreign_keys = ON;'; runtime.exec(&connection.native,&on)! }
	if migration_failed { return error(migration_error) }
}

fn initialize_connection_query(connection &Connection,query string,mut runtime Runtime) ! {
		mut initialized:=false
		mut last_error:=''
		for attempt in 0..connection_initialize_retries {
			runtime.exec(&connection.native,&query) or {
				message:=err.msg()
				if is_schema_lock_error(&message) && attempt+1<connection_initialize_retries {
					last_error=message.clone()
					runtime.sleep_ms(connection_initialize_retry_delay_ms)
					continue
				}
				return error('Initialize query failed to execute: ${query}\n\nCaused by:\n${message}')
			}
			initialized=true
			break
		}
		if !initialized {
			if last_error=='' { return error('connection initialization retries should record the last error') }
			return error('Initialize query failed to execute after retries: ${query}\n\nCaused by:\n${last_error}')
		}
}

fn take_callback(mut callbacks []CallbackOwner) CallbackOwner { return callbacks.pop() }

fn take_constructor(mut values []QueueConstructor) QueueConstructor { return values.pop() }
fn take_migrator(mut values []Migrator) Migrator { return values.pop() }
