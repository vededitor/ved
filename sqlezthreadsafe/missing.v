module sqlezthreadsafe

pub struct MissingRuntime {}
pub fn (mut _ MissingRuntime) read_queues() Guard { panic('missing sqlez runtime: read_queues') }
pub fn (mut _ MissingRuntime) write_queues() Guard { panic('missing sqlez runtime: write_queues') }
pub fn (mut _ MissingRuntime) has_queue(_ &Guard,_ &string) bool { panic('missing sqlez runtime: has_queue') }
pub fn (mut _ MissingRuntime) get_queue(_ &Guard,_ &string) ?WriteQueue { panic('missing sqlez runtime: get_queue') }
pub fn (mut _ MissingRuntime) insert_queue(_ &Guard,_ string,_ WriteQueue)  { panic('missing sqlez runtime: insert_queue') }
pub fn (mut _ MissingRuntime) new_thread_local() Handle { panic('missing sqlez runtime: new_thread_local') }
pub fn (mut _ MissingRuntime) get_tls(_ &Handle) ?Connection { panic('missing sqlez runtime: get_tls') }
pub fn (mut _ MissingRuntime) set_tls(_ &Handle,_ Connection)  { panic('missing sqlez runtime: set_tls') }
pub fn (mut _ MissingRuntime) open_file(_ &string) Connection { panic('missing sqlez runtime: open_file') }
pub fn (mut _ MissingRuntime) open_shared_memory(_ &string) Connection { panic('missing sqlez runtime: open_shared_memory') }
pub fn (mut _ MissingRuntime) exec(_ &Handle,_ &string) ! { return error('missing sqlez runtime: exec') }
pub fn (mut _ MissingRuntime) foreign_keys_enabled(_ &Handle) !bool { return error('missing sqlez runtime: foreign_keys_enabled') }
pub fn (mut _ MissingRuntime) set_write(_ &Handle,_ bool)  { panic('missing sqlez runtime: set_write') }
pub fn (mut _ MissingRuntime) sleep_ms(_ u64)  { panic('missing sqlez runtime: sleep_ms') }
pub fn (mut _ MissingRuntime) migrate_savepoint(_ &Connection,_ &string,mut _ Migrator) ! { return error('missing sqlez runtime: migrate_savepoint') }
pub fn (mut _ MissingRuntime) new_channel() Channel { panic('missing sqlez runtime: new_channel') }
pub fn (mut _ MissingRuntime) spawn_worker(_ &string,_ Worker) ! { return error('missing sqlez runtime: spawn_worker') }
pub fn (mut _ MissingRuntime) receive_write(_ &Handle) !ReceivedWrite { return error('missing sqlez runtime: receive_write') }
pub fn (mut _ MissingRuntime) send_write(_ &Handle,_ QueuedWrite) ! { return error('missing sqlez runtime: send_write') }
pub fn (mut _ MissingRuntime) new_mutex() Handle { panic('missing sqlez runtime: new_mutex') }
pub fn (mut _ MissingRuntime) lock_mutex(_ &Handle) Guard { panic('missing sqlez runtime: lock_mutex') }
pub fn (mut _ MissingRuntime) custom_queue(_ Resource) !WriteQueue { return error('missing sqlez runtime: custom_queue') }
pub fn (mut _ MissingRuntime) custom_dispatch(_ &Handle,_ QueuedWrite)  { panic('missing sqlez runtime: custom_dispatch') }
pub fn (mut _ MissingRuntime) new_oneshot() Channel { panic('missing sqlez runtime: new_oneshot') }
pub fn (mut _ MissingRuntime) send_result(_ &Handle,_ Value) bool { panic('missing sqlez runtime: send_result') }
pub fn (mut _ MissingRuntime) receive_result(_ &Handle) !Value { return error('missing sqlez runtime: receive_result') }
