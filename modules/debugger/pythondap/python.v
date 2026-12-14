// SPDX-License-Identifier: GPL-3.0-or-later
module pythondap

import sync.arc
import json2

fn joined(mut host Host, base string, child string) string { return host.join_path(&base, &child) }

fn adapter_directory(mut host Host) string {
	return joined(mut host, host.adapters_directory(), 'Debugpy')
}

fn installed_path(mut host Host) string {
	return joined(mut host, joined(mut host, adapter_directory(mut host), 'debugpy'), 'adapter')
}

// debugpy doesn't support envFile natively, so we intercept it and convert to an env object
pub fn handle_envs(mut config map[string]Value, cwd ?string, mut host Host) bool {
	value := config['envFile'] or { return false }
	mut files := []string{}
	match value {
		string { files << value.clone() }
		[]Value {
			for item in value { if item is string { files << item.clone() } }
		}
		else { return false }
	}
	mut env := map[string]Value{}
	for file in files {
		mut path := file.clone()
		if !host.is_absolute(&file) {
			base := cwd or { continue }
			path = host.join_path(&base, &file)
		}
		entries := host.read_env_file(&path) or {
			message := 'While starting Python debug session: failed to read env file ${path}'
			host.log_warning(&message)
			continue
		}
		for entry in entries {
			if entry.valid { env[entry.key.clone()] = Value(entry.value.clone()) }
		}
	}
	// Explicit `env` values take precedence over envFile values
	if existing := config['env'] {
		if existing is map[string]Value {
			for key, item in existing { env[key.clone()] = clone_value(&item) }
		}
	}
	if env.len > 0 { config['env'] = Value(env) }
	// remove envFile now that it's been handled
	config.delete('envFile')
	return true
}

pub fn generate_debugpy_arguments(address &string, port u16, launch_mode &LaunchMode, user_installed_path ?string, user_args ?[]string, mut host Host) []string {
	path := if local := user_installed_path {
		message := 'Using user-installed debugpy adapter from: ${local}'
		host.log_debug(&message)
		local.clone()
	} else {
		path := installed_path(mut host)
		message := 'Using pip debugpy adapter from: ${path}'
		host.log_debug(&message)
		path
	}
	mut argv := [path]
	if supplied := user_args {
		argv << supplied.clone()
		return argv
	}
	if launch_mode.kind == .normal {
		argv << '--host=${*address}'
		argv << '--port=${port}'
	} else {
		argv << 'connect'
		if launch_mode.host != none { argv << '${launch_mode.host}:' }
		argv << port.str()
	}
	return argv
}

pub fn (adapter &PythonDebugAdapter) request_args(task &DebugTaskDefinition, mut host Host) !StartDebuggingRequestArguments {
	request := host.request_kind(&task.config)!
	if !is_object(&task.config) {
		return StartDebuggingRequestArguments{ configuration: clone_value(&task.config), request: request }
	}
	mut config := object_value(&task.config)
	// Use built-in Zed terminal if user did not explicitly provide a setting for console.
	console := map_field(&config, 'console') or { Value(json2.null) }
	if console is json2.Null { config['console'] = Value('integratedTerminal') }
	if 'cwd' !in config { config['cwd'] = Value(host.worktree_root()) }
	mut cwd := ?string(none)
	if value := map_field(&config, 'cwd') {
		if value is string { cwd = value.clone() }
	}
	handle_envs(mut config, cwd, mut host)
	return StartDebuggingRequestArguments{ configuration: Value(config), request: request }
}

pub fn (adapter &PythonDebugAdapter) fetch_wheel(toolchain ?Toolchain, mut host Host) !arc.Arc[string] {
	directory := adapter_directory(mut host)
	download := joined(mut host, directory.clone(), 'wheels')
	host.create_dir_all(&download)!
	python := adapter.base_venv_path(toolchain, mut host)!
	output := host.run_command(CommandSpec{ program: python.get().clone(), args: ['-m', 'pip',
		'download', 'debugpy', '--only-binary=:all:', '-d', download.clone()] }) or { return error('spawn system python: ${err.msg()}') }
	if !output.success {
		return error("debugpy installation failed (could not fetch Debugpy's wheel)")
	}
	entries := host.local_read_dir(&download)!
	for entry in entries {
		if entry.entry_error || entry.file_type_error || !entry.is_file { continue }
		extension := host.file_extension(&entry.name) or { continue }
		if extension != 'whl' { continue }
		host.extract_zip(&directory, &entry.path)!
		return arc.new(entry.path.clone())
	}
	return error('Did not find a .whl in "${download}"')
}

pub fn (adapter &PythonDebugAdapter) maybe_fetch_new_wheel(toolchain ?Toolchain, mut host Host) ! {
	url := 'https://pypi.org/pypi/debugpy/json'
	response := host.http_get(&url, false) or {
		message := err.msg()
		host.log_error(&message)
		return error('getting latest release')
	}
	if response.status < 200 || response.status >= 300 { return error('getting latest release') }
	directory := adapter_directory(mut host)
	host.create_dir_all(&directory)!
	output := host.read_http_body(&response.body)!
	parsed := decode_value(&output)!
	info := field(&parsed, 'info') or { return error('parsing latest release information') }
	version := string_field(&info, 'version') or { return error('parsing latest release information') }
	expected := 'debugpy-${version}.dist-info'
	entries := host.read_dir(&directory)!
	for entry in entries { if !entry.entry_error && entry.name == expected { return } }
	host.remove_dir(&directory, true, true)!
	adapter.fetch_wheel(toolchain, mut host)!
}

pub fn (adapter &PythonDebugAdapter) fetch_debugpy_whl(toolchain ?Toolchain, mut host Host) !arc.Arc[string] {
	mut cache := unsafe { adapter.wheel_cache.get() }
	cache.guard.mutex.lock()
	defer { cache.guard.mutex.unlock() }
	if !cache.ready {
		path := installed_path(mut host)
		adapter.maybe_fetch_new_wheel(toolchain, mut host) or {
			message := err.msg()
			if host.metadata_exists(&path) or { false } {
				warning := 'Failed to fetch latest debugpy, using cached version: ${message}'
				host.log_warning(&warning)
			} else {
				cache.failure = message
			}
		}
		if cache.failure == none { cache.path << arc.new(path) }
		cache.ready = true
	}
	if cache.failure != none { return error(cache.failure.clone()) }
	return cache.path[0].clone()
}

pub fn (adapter &PythonDebugAdapter) base_venv_path(toolchain ?Toolchain, mut host Host) !arc.Arc[string] {
	mut cache := unsafe { adapter.base_venv_cache.get() }
	cache.guard.mutex.lock()
	defer { cache.guard.mutex.unlock() }
	if !cache.ready {
		path := create_base_venv(toolchain, mut host) or {
			cache.failure = err.msg()
			''
		}
		if cache.failure == none { cache.path << arc.new(path) }
		cache.ready = true
	}
	if cache.failure != none { return error(cache.failure.clone()) }
	return cache.path[0].clone()
}

fn create_base_venv(toolchain ?Toolchain, mut host Host) !string {
	base := if selected := toolchain {
		selected.path.clone()
	} else {
		system_python_name(mut host) or {
			mut message := 'Could not find a Python installation'
			if host.is_windows() {
				message += '. Install Python from the Microsoft Store, or manually from https://www.python.org/downloads/windows.'
			}
			return error(message)
		}
	}
	directory := adapter_directory(mut host)
	output := host.run_command(CommandSpec{ program: base.clone(), args: ['-m', 'venv', 'zed_base_venv'], cwd: directory.clone() })!
	if !output.success {
		stderr := host.lossy_utf8(&output.stderr)
		stdout := host.lossy_utf8(&output.stdout)
		return error('Failed to create base virtual environment with ${base} in:\n${directory}\nstderr:\n${stderr}\nstdout:\n${stdout}\n')
	}
	python := if host.is_windows() { 'Scripts/python.exe' } else { 'bin/python3' }
	return joined(mut host, joined(mut host, directory.clone(), 'zed_base_venv'), python)
}

pub fn system_python_name(mut host Host) ?string {
	names := ['python3', 'python', 'py']
	for index in 0 .. names.len {
		path := host.which(&names[index]) or { continue }
		// Try to detect situations where `python3` exists but is not a real Python interpreter.
		// Notably, on fresh Windows installs, `python3` is a shim that opens the Microsoft Store app
		// when run with no arguments, and just fails otherwise.
		output := host.run_command(CommandSpec{ program: path.clone(), args: ['-c', 'print(1 + 2)'] }) or { continue }
		if output.stdout.clone().bytestr().trim(' \t\n\r\v\f') != '3' { continue }
		return path
	}
	return none
}

pub fn (adapter &PythonDebugAdapter) get_installed_binary(task &DebugTaskDefinition, user_installed_path ?string, user_args ?[]string, user_env ?map[string]string, python_from_toolchain ?string, mut host Host) !DebugAdapterBinary {
	mut tcp := task.tcp_connection or { TcpConfig{} }
	connect := field(&task.config, 'connect') or { clone_value(&task.config) }
	config_port := uint_field(&connect, 'port')
	config_host := string_field(&connect, 'host')
	mut mode := LaunchMode{}
	request := string_field(&task.config, 'request') or { '' }
	if request == 'attach' {
		if tcp.host != none && config_host != none {
			return error('Cannot have two different hosts in debug configuration')
		}
		if tcp.port != none && config_port != none {
			return error('Cannot have two different ports in debug configuration')
		}
		if config_host != none {
			name := config_host.clone()
			tcp.host = host.parse_ip(&name) or { return error('invalid IP address: ${err.msg()}') }
		}
		tcp.port = none
		if port := config_port { tcp.port = u16(port) }
		mode = LaunchMode{ kind: .attach_with_connect, host: config_host }
	}
	connection := host.configure_tcp(tcp)!
	python := if selected := python_from_toolchain {
		selected.clone()
	} else {
		system_python_name(mut host) or { return error('failed to find binary path for Python') }
	}
	message := 'Using Python executable: ${python}'
	host.log_debug(&message)
	argv := generate_debugpy_arguments(&connection.host, connection.port, &mode, user_installed_path, user_args, mut host)
	starting := 'Starting debugpy adapter with command: ${python} ${argv.clone().join(' ')}'
	host.log_debug(&starting)
	environment := (user_env or { map[string]string{} }).clone()
	return DebugAdapterBinary{ command: python, arguments: argv, connection: connection, cwd: host.worktree_root(), envs: environment, request_args: adapter.request_args(task, mut host)! }
}

pub fn (adapter &PythonDebugAdapter) name() string { return 'Debugpy' }

pub fn (adapter &PythonDebugAdapter) adapter_language_name() ?string { return 'Python' }

pub fn (adapter &PythonDebugAdapter) config_from_zed_format(scenario ZedDebugConfig) DebugScenario {
	defer { drop_owned(scenario) }
	mut config := {
		'subProcess':     Value(true)
		'redirectOutput': Value(true)
	}
	match scenario.request {
		AttachRequest {
			config['request'] = Value('attach')
			config['processId'] = integer(scenario.request.process_id)
		}
		LaunchRequest {
			config['request'] = Value('launch')
			config['program'] = Value(scenario.request.program.clone())
			mut argv := []Value{}
			for item in scenario.request.args { argv << Value(item.clone()) }
			config['args'] = Value(argv)
			if scenario.request.env.len > 0 {
				mut environment := map[string]Value{}
				for key, value in scenario.request.env {
					environment[key.clone()] = Value(value.clone())
				}
				config['env'] = Value(environment)
			}
			if scenario.stop_on_entry != none {
				config['stopOnEntry'] = Value(scenario.stop_on_entry)
			}
			if scenario.request.cwd != none { config['cwd'] = Value(scenario.request.cwd.clone()) }
		}
	}
	return DebugScenario{ adapter: scenario.adapter.clone(), label: scenario.label.clone(), config: Value(config) }
}

pub fn (adapter &PythonDebugAdapter) dap_schema() Value {
	return json2.decode[Value]($embed_file('schema.json').to_string(), strict: true) or { panic(err) }
}

pub fn (adapter &PythonDebugAdapter) get_binary(task &DebugTaskDefinition, user_installed_path ?string, user_args ?[]string, user_env ?map[string]string, mut host Host) !DebugAdapterBinary {
	if local := user_installed_path {
		message := 'Using user-installed debugpy adapter from: ${local}'
		host.log_debug(&message)
		return adapter.get_installed_binary(task, local.clone(), user_args, user_env, none, mut host)!
	}
	mut paths := []string{}
	root := host.worktree_root()
	for key in ['cwd', 'program', 'module'] {
		value := string_field(&task.config, key) or { continue }
		stripped := host.strip_prefix(&value, &root) or { continue }
		path := host.normalize_relative(&stripped) or { continue }
		paths << path
	}
	// While Debugpy's wiki saids absolute paths are required, but it actually supports relative paths when cwd is passed in.
	// (Which should always be the case because Zed defaults to the cwd worktree root)
	// So we want to check that these relative paths find toolchains as well. Otherwise, they won't be checked
	// because the strip prefix in the iteration above will return an error
	if field(&task.config, 'cwd') != none {
		for key in ['program', 'module'] {
			value := string_field(&task.config, key) or { continue }
			path := host.normalize_relative(&value) or { continue }
			paths << path
		}
	}
	paths << ''
	mut selected := ?Toolchain(none)
	language := 'Python'
	for index in 0 .. paths.len {
		path := paths[index].clone()
		if found := host.active_toolchain(&path, &language) {
			selected = found
			break
		}
	}
	mut python := ?string(none)
	if selected != none { python = selected.path.clone() }
	adapter.fetch_debugpy_whl(selected, mut host)!
	return adapter.get_installed_binary(task, none, user_args, user_env, python, mut host)!
}

pub fn (adapter &PythonDebugAdapter) label_for_child_session(argv &StartDebuggingRequestArguments) ?string {
	label := string_field(&argv.configuration, 'name') or { return none }
	if label.len == 0 { return none }
	return label
}
