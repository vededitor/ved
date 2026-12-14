module crashreporting

import sync.arc

pub const crash_handler_ping_timeout_ms = u64(60000)
pub const crash_handler_connect_timeout_ms = u64(10000)
pub const sentry_user_id = 'sentry[user][id]'

pub enum Platform {
	linux
	macos
	windows
	freebsd
	other
}

pub enum LoopAction {
	continue_loop
	exit
}

pub enum MessageKind {
	init
	panic_info
	gpu_info
	set_tags
	abort_message_location
	shutdown
}

pub struct InitCrashHandler implements IClone {
pub:
	session_id      string
	zed_version     string
	binary          string
	release_channel string
	commit_sha      string
}

pub struct CrashPanic implements IClone {
pub:
	message string
	span    string
}

pub struct AbortMessageLocation {
pub:
	pid     u32
	address u64
}

pub struct GpuSpecs implements IClone {
pub:
	device_name          string
	driver_info          string
	driver_name          string
	is_software_emulated bool
}

pub struct GpuInfo implements IClone {
pub:
	device_name    ?string
	device_pci_id  u32
	vendor_name    ?string
	vendor_pci_id  u32
	driver_version ?string
	driver_name    ?string
}

pub struct CrashInfo implements IClone {
pub:
	init           InitCrashHandler
	panic          ?CrashPanic
	minidump_error ?string
	abort_message  ?string
	gpus           []GpuInfo
	active_gpu     ?GpuSpecs
	tags           map[string]string
}

pub struct UserInfo {
pub:
	metrics_id ?string
	is_staff   ?bool
}

pub struct TagUpdate implements IClone {
pub:
	key   string
	value ?string
}

pub struct CrashServerMessage implements Owned {
pub:
	kind       MessageKind
	init_data  InitCrashHandler
	panic_data CrashPanic
	gpu        GpuSpecs
	updates    []TagUpdate
	location   AbortMessageLocation
}

pub struct Client implements Drop {
pub:
	id      u64
	closed  arc.Atomic[bool] = arc.new_atomic(false)
	release fn (u64)         = external_release
}

pub fn (mut client Client) drop() {
	client.release(client.id)
	client.closed.store(true)
	client.closed.drop()
}

pub struct Location implements IClone {
pub:
	file   string
	line   u32
	column u32
}

pub struct CrashContext {
pub:
	signal int
}

pub struct Packet implements IClone {
pub:
	client u64
	kind   u32
	data   []u8
}

pub struct LogEntry implements IClone {
pub:
	level   string
	message string
}

// Native handles have one V owner. The callback is supplied by the missing
// native crash-handler/process/file service. The atomic close flag also makes
// deterministic teardown observable without requiring a running OS sidecar.
pub struct NativeHandle implements Drop {
pub:
	id      u64
	closed  arc.Atomic[bool]
	release fn (u64) = external_release
}

fn external_release(_id u64) {}

pub fn new_native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{ id: id, closed: arc.new_atomic(false), release: release }
}

pub fn (mut handle NativeHandle) drop() {
	if handle.id != 0 { handle.release(handle.id) }
	handle.closed.store(true)
	// Current V custom Drop bodies must explicitly release their owned fields.
	handle.closed.drop()
}

pub struct CreatedFile implements Owned {
pub:
	file NativeHandle
	path string
}

pub struct DumpResult implements Owned {
pub:
	file    ?NativeHandle
	path    string
	failure ?string
}

pub struct MemoryRead implements IClone {
pub:
	bytes   []u8
	count   i64
	failure string
}

pub struct SpawnRequest implements IClone {
pub:
	executable                       string
	arguments                        []string
	command_line_utf16               []u16
	force_off_feedback               bool
	close_process_and_thread_handles bool
}

// Each callback is a typed boundary for an untranslated native dependency.
// The default in-memory backend records requests and exposes explicit failure
// inputs. Production hosts replace these callbacks with native implementations.
pub struct NativeAdapters {
pub:
	current_exe       fn (&Environment) !string                         = native_current_exe
	spawn_process     fn (&SpawnRequest, mut Environment) !NativeHandle = native_spawn
	connect           fn (string, mut Environment) !Client              = native_connect
	ping              fn (&Client, mut Environment) !                   = native_ping
	request_dump      fn (&Client, CrashContext, mut Environment) !     = native_request_dump
	send_message      fn (&Client, u32, []u8, mut Environment) !        = native_send
	attach_handler    fn (mut Environment) !NativeHandle                = native_attach
	abort_process     fn (mut Environment)                                      = native_abort
	resolve_symbol    fn (string, string, mut Environment) ?u64                 = native_resolve_symbol
	read_memory       fn (u32, u64, int, mut Environment) MemoryRead            = native_read_memory
	create_file       fn (&string, mut Environment) !NativeHandle               = native_create_file
	open_file         fn (&string, mut Environment) !NativeHandle               = native_open_file
	flush_file        fn (&NativeHandle, mut Environment) !                     = native_flush
	compress_zstd     fn (&NativeHandle, &NativeHandle, int, mut Environment) ! = native_compress_unavailable
	rename_file       fn (&string, &string, mut Environment) !                  = native_rename
	write_file        fn (&string, []u8, mut Environment) !                     = native_write
	read_gpus         fn (mut Environment) ![]GpuInfo = native_gpus
	serialize_message fn (&CrashServerMessage) ![]u8  = encode_message
}

pub struct Environment {
pub:
	platform      Platform = .linux
	gnu           bool     = true
	pid           u32      = 100
	pointer_bytes int      = 8
	little_endian bool     = true
	adapters      NativeAdapters
pub mut:
	executable                string = 'zed'
	current_exe_error         string
	spawn_error               string
	attach_error              string
	connect_failures          int
	connect_attempts          int
	ping_calls                int
	fail_ping_after           int = -1
	dump_error                string
	send_error                string
	file_error                string
	gpu_error                 string
	server_bind_error         string
	server_run_error          string
	client_status             string = 'running'
	abort_symbol              ?u64
	next_id                   u64 = 1
	spawned                   []SpawnRequest
	packets                   []Packet
	logs                      []LogEntry
	events                    []string
	waits                     []u64
	variables                 map[string]string
	memory                    map[u64][]u8
	files                     map[string][]u8
	open_paths                map[u64]string
	gpu_info                  []GpuInfo
	current_thread            u32 = 1
	threads                   []u32
	panic_thread_id           arc.Atomic[u32] = arc.new_atomic(u32(0))
	thread_name               ?string
	panic_client              ?arc.Arc[Client]
	signal_client             ?arc.Arc[Client]
	requested_dump            arc.Atomic[bool] = arc.new_atomic(false)
	keepalives                []KeepaliveTask
	old_panic_hook            fn (&string, mut Environment) = native_old_hook
	force_backtrace_installed bool
}

fn log(mut env Environment, level string, message string) {
	env.logs << LogEntry{ level: level, message: message }
}

fn native_current_exe(env &Environment) !string {
	if env.current_exe_error != '' { return error(env.current_exe_error) }
	return env.executable.clone()
}

fn next_handle(mut env Environment) NativeHandle {
	id := env.next_id
	env.next_id++
	return new_native_handle(id, external_release)
}

fn native_spawn(request &SpawnRequest, mut env Environment) !NativeHandle {
	if env.spawn_error != '' { return error(env.spawn_error) }
	env.spawned << request.clone()
	return next_handle(mut env)
}

fn native_connect(_path string, mut env Environment) !Client {
	env.connect_attempts++
	if env.connect_attempts <= env.connect_failures { return error('sidecar not ready') }
	id := env.next_id
	env.next_id++
	return Client{ id: id }
}

fn native_ping(client &Client, mut env Environment) ! {
	env.events << 'ping:${client.id}'
	env.ping_calls++
	if env.fail_ping_after >= 0 && env.ping_calls > env.fail_ping_after {
		return error('IPC disconnected')
	}
}

fn native_request_dump(client &Client, context CrashContext, mut env Environment) ! {
	env.events << 'dump:${client.id}:${context.signal}'
	if env.dump_error != '' { return error(env.dump_error) }
}

fn native_send(client &Client, kind u32, data []u8, mut env Environment) ! {
	if env.send_error != '' { return error(env.send_error) }
	env.packets << Packet{ client: client.id, kind: kind, data: data }
}

fn native_attach(mut env Environment) !NativeHandle {
	if env.attach_error != '' { return error(env.attach_error) }
	env.events << 'attach_signal_handler'
	return next_handle(mut env)
}

fn native_abort(mut env Environment) { env.events << 'abort' }

fn native_old_hook(message &string, mut env Environment) {
	env.events << 'old_panic_hook:${*message}'
}

fn native_resolve_symbol(symbol string, version string, mut env Environment) ?u64 {
	env.events << 'dlvsym:${symbol}:${version}'
	return env.abort_symbol
}

fn native_read_memory(pid u32, address u64, len int, mut env Environment) MemoryRead {
	env.events << 'read_memory:${pid}:${address}:${len}'
	if address !in env.memory {
		return MemoryRead{ count: -1, failure: 'unavailable process memory' }
	}
	bytes := env.memory[address].clone()
	count := bytes.len
	return MemoryRead{ bytes: bytes, count: count }
}

fn native_create_file(path &string, mut env Environment) !NativeHandle {
	if env.file_error != '' { return error(env.file_error) }
	env.files[path.clone()] = []u8{}
	handle := next_handle(mut env)
	env.open_paths[handle.id] = path.clone()
	env.events << 'create:${*path}'
	return handle
}

fn native_open_file(path &string, mut env Environment) !NativeHandle {
	if *path !in env.files { return error('file not found') }
	handle := next_handle(mut env)
	env.open_paths[handle.id] = path.clone()
	env.events << 'open:${*path}'
	return handle
}

fn native_flush(file &NativeHandle, mut env Environment) ! { env.events << 'flush:${file.id}' }

fn native_compress_unavailable(input &NativeHandle, output &NativeHandle, level int, mut env Environment) ! {
	env.events << 'zstd:${input.id}:${output.id}:${level}'
	return error('native zstd adapter is not installed')
}

fn native_rename(from &string, to &string, mut env Environment) ! {
	if *from !in env.files { return error('source file not found') }
	env.files[to.clone()] = env.files[*from].clone()
	env.files.delete(*from)
	env.events << 'rename:${*from}:${*to}'
}

fn native_write(path &string, data []u8, mut env Environment) ! {
	if env.file_error != '' { return error(env.file_error) }
	env.files[path.clone()] = data
	env.events << 'write:${*path}'
}

fn native_gpus(mut env Environment) ![]GpuInfo {
	if env.gpu_error != '' { return error(env.gpu_error) }
	return env.gpu_info.clone()
}

fn close_file(file NativeHandle, mut env Environment) { env.events << 'close:${file.id}' }

pub fn (created CreatedFile) into_dump() DumpResult {
	return DumpResult{ file: created.file, path: created.path }
}
