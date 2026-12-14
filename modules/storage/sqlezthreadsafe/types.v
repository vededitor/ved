module sqlezthreadsafe

import sync.arc

pub const migration_retries = 10
pub const connection_initialize_retries = 50
pub const connection_initialize_retry_delay_ms = 1

// Native resources are retained by their full counted owner, not merely an ID.
// Guards and FnOnce captures instead have one non-cloneable owned Resource.
pub struct Resource implements Owned, Drop {
pub:
	id u64
	release fn (u64) = no_release
}
fn no_release(_ u64) {}
pub fn (mut resource Resource) drop() { resource.release(resource.id) }
pub struct Handle { owner arc.Arc[Resource] }
pub fn handle(resource Resource) Handle { return Handle{owner:arc.new(resource)} }
pub fn (value &Handle) clone() Handle { return Handle{owner:value.owner.clone()} }
pub fn (value &Handle) id() u64 { return value.owner.get().id }
pub fn (value &Handle) owners() u64 { return value.owner.strong_count() }
pub struct Guard implements Owned { pub: resource Resource }

pub interface Value { type_id() string }
pub struct ValueBox[T] implements Owned { pub: item T }
pub fn (box &ValueBox[T]) type_id() string { return typeof(box.item).name }
pub fn box_value[T](item T) Value { return ValueBox[T]{item:item} }
pub struct Unit {}
pub struct BuildResult { pub: failed bool error string }
pub fn value_as['a,T](value &'a Value) &'a T { if value is ValueBox[T] { return &value.item }; panic('unexpected queued write result type') }

pub struct Connection { pub: native Handle }
pub fn (connection &Connection) exec(query &string,mut runtime Runtime) ! { runtime.exec(&connection.native,query)! }
pub fn (connection &Connection) select_foreign_keys(mut runtime Runtime) !bool {
	return runtime.foreign_keys_enabled(&connection.native)!
}

pub interface WriteCallback {
mut:
	call(connection &Connection,mut runtime Runtime) Value
}
pub interface Migrator {
mut:
	migrate(connection &Connection,mut runtime Runtime) !
}
pub struct EmptyMigrator {}
pub fn (mut _ EmptyMigrator) migrate(_ &Connection,mut _ Runtime) ! {}

pub enum QueueKind { background locking custom }
pub struct QueueConstructor implements Owned {
pub:
	kind QueueKind
pub mut:
	capture []Resource
}
pub struct QueueChoice implements Owned { mut: values []QueueConstructor }
pub fn queue_choice(constructor QueueConstructor) QueueChoice { return QueueChoice{values:[constructor]} }

pub struct WriteQueue { pub: kind QueueKind native Handle }
pub fn (queue &WriteQueue) clone() WriteQueue { return WriteQueue{kind:queue.kind,native:queue.native.clone()} }
pub struct Channel { pub: sender Handle receiver Handle }
pub struct Worker implements Owned { pub: receiver Handle }
pub struct WriteFuture implements Owned { receiver Handle }
struct CallbackOwner implements Owned { mut: value WriteCallback }
pub struct QueuedWrite implements Owned {
	connection ThreadSafeConnection
	sender Handle
mut:
	callbacks []CallbackOwner
}
pub struct ReceivedWrite { pub mut: jobs []QueuedWrite }

// Runtime attaches the missing process-global LazyLock/RwLock map, ThreadLocal,
// native Connection, channels and executor. All instances in one process MUST
// use the same URI queue registry. Locks cover the specified read/write scope;
// get_tls/set_tls address the calling thread and the supplied shared owner.
pub interface Runtime {
mut:
	read_queues() Guard
	write_queues() Guard
	has_queue(guard &Guard,uri &string) bool
	get_queue(guard &Guard,uri &string) ?WriteQueue
	insert_queue(guard &Guard,uri string,queue WriteQueue)
	new_thread_local() Handle
	get_tls(owner &Handle) ?Connection
	set_tls(owner &Handle,connection Connection)
	open_file(uri &string) Connection
	open_shared_memory(uri &string) Connection
	exec(connection &Handle,query &string) !
	foreign_keys_enabled(connection &Handle) !bool
	set_write(connection &Handle,allowed bool)
	sleep_ms(duration u64)
	migrate_savepoint(connection &Connection,name &string,mut migrator Migrator) !
	new_channel() Channel
	spawn_worker(name &string,worker Worker) !
	receive_write(receiver &Handle) !ReceivedWrite
	send_write(sender &Handle,job QueuedWrite) !
	new_mutex() Handle
	lock_mutex(mutex &Handle) Guard
	custom_queue(capture Resource) !WriteQueue
	custom_dispatch(queue &Handle,job QueuedWrite)
	new_oneshot() Channel
	send_result(sender &Handle,value Value) bool
	receive_result(receiver &Handle) !Value
}
