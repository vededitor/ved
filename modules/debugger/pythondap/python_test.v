// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module pythondap

import sync.arc
import json2

struct TestRelease implements Drop {}

fn (mut _ TestRelease) release(_ u64) {}

fn (mut _ TestRelease) drop() {}

struct TestHost {
mut:
	windows         bool
	calls           []string
	warnings        []string
	env_files       map[string][]EnvEntry
	names           map[string]string
	outputs         []CommandOutput
	tools           map[string]string
	http_failure    bool
	status          int    = 200
	body            string = '{"info":{"version":"1"}}'
	current_version string = '1'
	cached          bool
	wheel           bool = true
	last_port       ?u16
	last_host       ?string
}

fn (mut h TestHost) is_windows() bool { return h.windows }

fn (mut h TestHost) adapters_directory() string { return '/adapters' }

fn (mut h TestHost) worktree_root() string { return '/work' }

fn (mut h TestHost) join_path(base &string, child &string) string {
	if child.starts_with('/') { return child.clone() }
	return base.trim_right('/') + '/' + *child
}

fn (mut h TestHost) is_absolute(path &string) bool { return path.starts_with('/') }

fn (mut h TestHost) strip_prefix(path &string, base &string) ?string {
	if *path == *base { return '' }
	if !path.starts_with(*base + '/') { return none }
	return (*path)[base.len + 1..].clone()
}

fn (mut h TestHost) normalize_relative(path &string) ?string {
	if path.starts_with('/') || path.starts_with('../') { return none }
	return path.clone()
}

fn (mut h TestHost) file_extension(path &string) ?string {
	if !path.contains('.') || path.starts_with('.') { return none }
	return path.all_after_last('.').clone()
}

fn (mut h TestHost) read_env_file(path &string) ![]EnvEntry {
	h.calls << 'env:${*path}'
	if *path !in h.env_files { return error('missing') }
	return h.env_files[*path].clone()
}

fn (mut h TestHost) request_kind(config &Value) !string {
	request := string_field(config, 'request') or { return error('missing request') }
	if request !in ['launch', 'attach'] { return error('invalid request') }
	return request
}

fn (mut h TestHost) create_dir_all(path &string) ! { h.calls << 'mkdir:${*path}' }

fn (mut h TestHost) run_command(command CommandSpec) !CommandOutput {
	h.calls << '${command.program} ${command.args.clone().join(' ')}'
	drop_owned(command)
	if h.outputs.len > 0 { return h.outputs.pop_left() }
	return CommandOutput{ success: true, stdout: '3\n'.bytes() }
}

fn (mut h TestHost) read_dir(path &string) ![]DirectoryEntry {
	h.calls << 'read_dir:${*path}'
	if path.ends_with('/wheels') {
		if h.wheel {
			return [DirectoryEntry{ name: 'ignored.txt', path: '/ignored', is_file: true },
				DirectoryEntry{ name: 'debugpy.whl', path: '/wheel/debugpy.whl', is_file: true }]
		}
		return []DirectoryEntry{}
	}
	return [DirectoryEntry{ name: 'debugpy-${h.current_version}.dist-info' }]
}

fn (mut h TestHost) local_read_dir(path &string) ![]DirectoryEntry { return h.read_dir(path)! }

fn (mut h TestHost) extract_zip(destination &string, wheel &string) ! {
	h.calls << 'extract:${*destination}:${*wheel}'
}

fn (mut h TestHost) http_get(url &string, follow_redirects bool) !HttpResponse {
	assert *url == 'https://pypi.org/pypi/debugpy/json'
	assert !follow_redirects
	h.calls << 'http'
	if h.http_failure { return error('offline') }
	return HttpResponse{ status: h.status, body: native_handle(1, TestRelease{}) }
}

fn (mut h TestHost) read_http_body(_ &arc.Arc[NativeHandle]) !string { return h.body.clone() }

fn (mut h TestHost) remove_dir(path &string, recursive bool, ignore_missing bool) ! {
	assert recursive && ignore_missing
	h.calls << 'remove:${*path}'
}

fn (mut h TestHost) metadata_exists(path &string) !bool {
	h.calls << 'metadata:${*path}'
	return h.cached
}

fn (mut h TestHost) which(name &string) ?string {
	h.calls << 'which:${*name}'
	return h.names[*name] or { return none }
}

fn (mut h TestHost) lossy_utf8(bytes &[]u8) string { return bytes.clone().bytestr() }

fn (mut h TestHost) parse_ip(host &string) !string {
	if *host !in ['127.0.0.1', '::1'] { return error('bad address') }
	return host.clone()
}

fn (mut h TestHost) configure_tcp(config TcpConfig) !TcpArguments {
	if config.host != none { h.last_host = config.host.clone() } else { h.last_host = none }
	h.last_port = config.port
	return TcpArguments{ host: config.host or { '127.0.0.1' }, port: config.port or { 321 }, timeout_millis: config.timeout_millis or { 10000 } }
}

fn (mut h TestHost) active_toolchain(path &string, language &string) ?Toolchain {
	assert *language == 'Python'
	h.calls << 'tool:${*path}'
	if *path !in h.tools { return none }
	return Toolchain{ path: h.tools[*path].clone() }
}

fn (mut h TestHost) log_debug(message &string) { h.calls << 'debug:${*message}' }

fn (mut h TestHost) log_warning(message &string) { h.warnings << message.clone() }

fn (mut h TestHost) log_error(message &string) { h.calls << 'error:${*message}' }

fn json(text string) Value { return decode_value(&text) or { panic(err) } }

fn test_env_files_merge_in_order_and_explicit_values_win() {
	mut h := TestHost{ env_files: {
		'/work/first':  [EnvEntry{ key: 'A', value: 'one', valid: true },
			EnvEntry{ key: 'BAD', value: 'bad', valid: false }]
		'/work/second': [EnvEntry{ key: 'A', value: 'two', valid: true },
			EnvEntry{ key: 'B', value: 'file', valid: true }]
	} }
	value := json('{"envFile":["first",7,"second","missing"],"env":{"B":"explicit","COUNT":18446744073709551615}}')
	mut config := object_value(&value)
	assert handle_envs(mut config, '/work', mut h)
	assert 'envFile' !in config
	env := map_field(&config, 'env') or { panic('missing') }
	assert (string_field(&env, 'A') or { panic('missing') }) == 'two' && (string_field(&env, 'B') or { panic('missing') }) == 'explicit'
	assert (uint_field(&env, 'COUNT') or { panic('missing') }) == u64(18446744073709551615)
	assert h.warnings.len == 1
}

fn test_invalid_env_file_and_unbased_relative_file() {
	mut h := TestHost{}
	value := json('{"envFile":42}')
	mut config := object_value(&value)
	assert !handle_envs(mut config, none, mut h)
	assert 'envFile' in config
	config['envFile'] = Value('relative')
	assert handle_envs(mut config, none, mut h)
	assert 'envFile' !in config && 'env' !in config
	assert h.calls.len == 0
}

fn test_arguments_modes_and_explicit_empty_override() {
	mut h := TestHost{}
	address := '::1'
	normal := LaunchMode{}
	assert generate_debugpy_arguments(&address, 5678, &normal, none, none, mut h) == [
		'/adapters/Debugpy/debugpy/adapter',
		'--host=::1',
		'--port=5678',
	]
	attach := LaunchMode{ kind: .attach_with_connect, host: '127.0.0.1' }
	assert generate_debugpy_arguments(&address, 9, &attach, '/custom', none, mut h) == [
		'/custom',
		'connect',
		'127.0.0.1:',
		'9',
	]
	assert generate_debugpy_arguments(&address, 9, &attach, '/custom', []string{}, mut h) == ['/custom']
}

fn test_request_defaults_preserve_explicit_console_and_cwd() {
	mut h := TestHost{}
	adapter := new_adapter()
	result := adapter.request_args(&DebugTaskDefinition{ config: json('{"request":"launch","console":null}') }, mut h) or { panic(err) }
	assert (string_field(&result.configuration, 'console') or { panic('missing') }) == 'integratedTerminal'
	assert (string_field(&result.configuration, 'cwd') or { panic('missing') }) == '/work'
	explicit := adapter.request_args(&DebugTaskDefinition{ config: json('{"request":"attach","console":false,"cwd":null}') }, mut h) or { panic(err) }
	console := field(&explicit.configuration, 'console') or { panic('missing') }
	assert console is bool
	cwd := field(&explicit.configuration, 'cwd') or { panic('missing') }
	assert cwd is json2.Null
}

fn test_python_probe_rejects_store_shim_but_ignores_exit_status() {
	mut h := TestHost{ names: {
		'python3': '/shim'
		'python':  '/real'
	}, outputs: [CommandOutput{ success: true, stdout: 'store'.bytes() },
		CommandOutput{ success: false, stdout: ' 3\r\n'.bytes() }] }
	assert (system_python_name(mut h) or { panic('missing') }) == '/real'
	assert h.calls.contains('which:python')
	assert !h.calls.contains('which:py')
}

fn test_base_venv_success_and_failure_are_cached() {
	mut h := TestHost{ windows: true }
	mut adapter := new_adapter()
	mut path := adapter.base_venv_path(Toolchain{ path: '/python' }, mut h) or { panic(err) }
	assert *path.get() == '/adapters/Debugpy/zed_base_venv/Scripts/python.exe'
	second := adapter.base_venv_path(Toolchain{ path: '/ignored' }, mut h) or { panic(err) }
	assert arc.ptr_eq(&path, &second)
	assert h.calls.len == 1
	weak := path.downgrade()
	path.drop()
	drop_owned(adapter)
	assert *second.get() == '/adapters/Debugpy/zed_base_venv/Scripts/python.exe'
	mut retained := weak.upgrade() or { panic('missing owner') }
	retained.drop()
	mut failed_host := TestHost{ outputs: [CommandOutput{ stderr: 'failure'.bytes() }] }
	failed := new_adapter()
	failed.base_venv_path(Toolchain{ path: '/bad' }, mut failed_host) or { assert err.msg().contains('stderr:\nfailure') }
	failed.base_venv_path(Toolchain{ path: '/good' }, mut failed_host) or { assert err.msg().contains('/bad') }
	assert failed_host.calls.len == 1
}

fn test_wheel_update_download_and_cached_fallback() {
	mut h := TestHost{ current_version: 'old' }
	adapter := new_adapter()
	result := adapter.fetch_debugpy_whl(Toolchain{ path: '/python' }, mut h) or { panic(err) }
	assert *result.get() == '/adapters/Debugpy/debugpy/adapter'
	assert h.calls.contains('remove:/adapters/Debugpy')
	assert h.calls.contains('extract:/adapters/Debugpy:/wheel/debugpy.whl')
	before := h.calls.len
	adapter.fetch_debugpy_whl(none, mut h) or { panic(err) }
	assert h.calls.len == before
	mut offline := TestHost{ http_failure: true, cached: true }
	fallback := new_adapter()
	fallback.fetch_debugpy_whl(none, mut offline) or { panic(err) }
	assert offline.warnings.len == 1 && offline.warnings[0].contains('using cached version')
}

fn test_wheel_failure_is_cached_when_no_adapter_exists() {
	mut h := TestHost{ http_failure: true }
	adapter := new_adapter()
	adapter.fetch_debugpy_whl(none, mut h) or { assert err.msg() == 'getting latest release' }
	count := h.calls.len
	h.http_failure = false
	adapter.fetch_debugpy_whl(none, mut h) or { assert err.msg() == 'getting latest release' }
	assert h.calls.len == count
}

fn test_attach_conflicts_and_port_truncation() {
	mut h := TestHost{}
	adapter := new_adapter()
	config := DebugTaskDefinition{ config: json('{"request":"attach","connect":{"host":"127.0.0.1","port":65537}}') }
	binary := adapter.get_installed_binary(&config, '/custom', none, none, '/python', mut h) or { panic(err) }
	assert (h.last_port or { panic('missing') }) == u16(1)
	assert binary.arguments == ['/custom', 'connect', '127.0.0.1:', '1']
	conflict := DebugTaskDefinition{ config: json('{"request":"attach","port":12}'), tcp_connection: TcpConfig{ port: 22 } }
	adapter.get_installed_binary(&conflict, none, none, none, '/python', mut h) or {
		assert err.msg() == 'Cannot have two different ports in debug configuration'
		return
	}
	assert false
}

fn test_toolchain_search_order_and_user_install_bypass() {
	mut h := TestHost{ tools: {
		'pkg': '/selected'
	}, names: {
		'python3': '/system'
	} }
	adapter := new_adapter()
	task := DebugTaskDefinition{ config: json('{"request":"launch","cwd":"/work/src","program":"/work/main.py","module":"pkg"}') }
	binary := adapter.get_binary(&task, none, none, none, mut h) or { panic(err) }
	assert (binary.command or { panic('missing') }) == '/selected'
	assert h.calls[0] == 'tool:src' && h.calls[1] == 'tool:main.py' && h.calls[2] == 'tool:pkg'
	h.calls.clear()
	adapter.get_binary(&task, '/custom', none, none, mut h) or { panic(err) }
	assert !h.calls.contains('http') && !h.calls.contains('tool:src')
}

fn test_zed_conversion_schema_and_child_labels() {
	adapter := new_adapter()
	scenario := adapter.config_from_zed_format(ZedDebugConfig{ adapter: 'Debugpy', label: 'test', request: LaunchRequest{ program: 'app.py', args: ['x'], env: {
		'A': 'b'
	}, cwd: '/work' }, stop_on_entry: false })
	assert (string_field(&scenario.config, 'program') or { panic('missing') }) == 'app.py'
	assert (string_field(&scenario.config, 'request') or { panic('missing') }) == 'launch'
	stop := field(&scenario.config, 'stopOnEntry') or { panic('missing') }
	assert stop == Value(false)
	attach := adapter.config_from_zed_format(ZedDebugConfig{ request: AttachRequest{ process_id: 99 }, stop_on_entry: true })
	assert (uint_field(&attach.config, 'processId') or { panic('missing') }) == u64(99)
	assert field(&attach.config, 'stopOnEntry') == none
	schema := adapter.dap_schema()
	encoded := json2.encode(&schema)
	assert encoded.contains('"pathMappings"') && encoded.contains('"guiEventLoop"')
	assert adapter.name() == 'Debugpy' && (adapter.adapter_language_name() or { panic('missing') }) == 'Python'
	assert (adapter.label_for_child_session(&StartDebuggingRequestArguments{ configuration: json('{"name":"child"}') }) or { panic('missing') }) == 'child'
	assert adapter.label_for_child_session(&StartDebuggingRequestArguments{ configuration: json('{"name":""}') }) == none
}
