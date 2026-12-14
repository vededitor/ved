// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/dap_adapters/src/python.rs.
module pythondap

import sync
import sync.arc
import json2
import strconv
import math

pub struct Number {
mut:
	raw string
}

pub fn (number &Number) to_json() string { return number.raw.clone() }

fn (mut number Number) from_json_number(raw string) ! {
	value := strconv.atof64(raw, allow_extra_chars: false)!
	if math.is_inf(value, 0) || math.is_nan(value) { return error('JSON number out of range') }
	number.raw = raw.clone()
}

pub type Value = []Value | bool | Number | map[string]Value | string | json2.Null

pub fn integer(value u64) Value { return Value(Number{ raw: value.str() }) }

pub fn decode_value(text &string) !Value { return json2.decode[Value](*text, strict: true)! }

pub fn clone_value(value &Value) Value {
	return json2.decode[Value](json2.encode(value), strict: true) or { panic(err) }
}

fn is_object(value &Value) bool { return value is map[string]Value }

fn map_field(values &map[string]Value, key string) ?Value {
	snapshot := json2.decode[map[string]Value](json2.encode(values), strict: true) or { panic(err) }
	return snapshot[key] or { return none }
}

fn object_value(value &Value) map[string]Value {
	if value is map[string]Value {
		return json2.decode[map[string]Value](json2.encode(value), strict: true) or { panic(err) }
	}
	return map[string]Value{}
}

fn field(value &Value, key string) ?Value {
	object := object_value(value)
	return object[key] or { return none }
}

fn string_field(value &Value, key string) ?string {
	item := field(value, key) or { return none }
	if item is string { return item.clone() }
	return none
}

fn uint_field(value &Value, key string) ?u64 {
	item := field(value, key) or { return none }
	if item is Number {
		if item.raw.contains_any('.eE-') { return none }
		return strconv.parse_uint(item.raw, 10, 64) or { return none }
	}
	return none
}

pub interface Release {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releases []Release @[required]
	dropped  bool
}

pub fn native_handle(id u64, release Release) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, releases: [release] })
}

fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.releases.len > 0 {
		mut release := handle.releases.pop()
		release.release(handle.id)
		drop_owned(release)
	}
	unsafe { handle.releases.free() }
}

struct MutexOwner implements Drop {
mut:
	mutex &sync.Mutex = sync.new_mutex()
}

fn (mut guard MutexOwner) drop() {
	guard.mutex.destroy()
	unsafe { free(guard.mutex) }
}

struct OncePath {
mut:
	guard   MutexOwner
	ready   bool
	path    []arc.Arc[string]
	failure ?string
}

pub struct PythonDebugAdapter {
	base_venv_cache arc.Arc[OncePath]
	wheel_cache     arc.Arc[OncePath]
}

pub fn new_adapter() PythonDebugAdapter {
	return PythonDebugAdapter{ base_venv_cache: arc.new(OncePath{}), wheel_cache: arc.new(OncePath{}) }
}

pub struct Toolchain {
pub:
	path string
}

pub enum LaunchKind {
	normal
	attach_with_connect
}

pub struct LaunchMode {
pub:
	kind LaunchKind
	host ?string
}

pub struct TcpConfig {
pub mut:
	host           ?string
	port           ?u16
	timeout_millis ?u64
}

pub struct TcpArguments {
pub:
	host           string
	port           u16
	timeout_millis u64
	stdio_proxy    ?string
}

pub struct DebugTaskDefinition {
pub:
	config         Value
	tcp_connection ?TcpConfig
}

pub struct StartDebuggingRequestArguments {
pub:
	configuration Value
	request       string
}

pub struct DebugAdapterBinary {
pub:
	command      ?string
	arguments    []string
	connection   ?TcpArguments
	cwd          ?string
	envs         map[string]string
	request_args StartDebuggingRequestArguments
}

pub struct LaunchRequest {
pub:
	program string
	args    []string
	env     map[string]string
	cwd     ?string
}

pub struct AttachRequest {
pub:
	process_id u64
}

pub type DebugRequest = LaunchRequest | AttachRequest

pub struct ZedDebugConfig {
pub:
	request       DebugRequest
	stop_on_entry ?bool
	adapter       string
	label         string
}

pub struct DebugScenario {
pub:
	adapter        string
	label          string
	config         Value
	build          ?string
	tcp_connection ?TcpConfig
}

pub struct CommandSpec {
pub:
	program string
	args    []string
	cwd     ?string
}

pub struct CommandOutput {
pub:
	success bool
	stdout  []u8
	stderr  []u8
}

pub struct DirectoryEntry {
pub:
	path            string
	name            string
	is_file         bool
	entry_error     bool
	file_type_error bool
}

pub struct EnvEntry {
pub:
	key   string
	value string
	valid bool
}

pub struct HttpResponse {
pub:
	status int
	body   arc.Arc[NativeHandle]
}

// Required native operations; no successful placeholder implementation exists.
pub interface Host {
mut:
	is_windows() bool
	adapters_directory() string
	worktree_root() string
	join_path(base &string, child &string) string
	is_absolute(path &string) bool
	strip_prefix(path &string, base &string) ?string
	normalize_relative(path &string) ?string
	file_extension(path &string) ?string
	read_env_file(path &string) ![]EnvEntry
	request_kind(config &Value) !string
	create_dir_all(path &string) !
	run_command(command CommandSpec) !CommandOutput
	read_dir(path &string) ![]DirectoryEntry
	local_read_dir(path &string) ![]DirectoryEntry
	extract_zip(destination &string, wheel &string) !
	http_get(url &string, follow_redirects bool) !HttpResponse
	read_http_body(body &arc.Arc[NativeHandle]) !string
	remove_dir(path &string, recursive bool, ignore_missing bool) !
	metadata_exists(path &string) !bool
	which(name &string) ?string
	lossy_utf8(bytes &[]u8) string
	parse_ip(host &string) !string
	configure_tcp(config TcpConfig) !TcpArguments
	active_toolchain(base_path &string, language &string) ?Toolchain
	log_debug(message &string)
	log_warning(message &string)
	log_error(message &string)
}
