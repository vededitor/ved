module javascriptdap

import os
import sync.arc

pub fn (adapter &JsDebugAdapter) fetch_latest_adapter_version(delegate &arc.Arc[Delegate]) !AdapterVersion {
	host := delegate.get()
	repository := 'microsoft/${adapter_npm_name}'
	release := host.latest_release(&repository, true, false)!
	asset_name := 'js-debug-dap-${release.tag_name}.tar.gz'
	for asset in release.assets {
		if asset.name == asset_name {
			return AdapterVersion{ tag_name: release.tag_name.clone(), url: asset.browser_download_url.clone() }
		}
	}
	return error('no asset found matching "${asset_name}"')
}

pub fn (adapter &JsDebugAdapter) installed_version_directory(delegate &arc.Arc[Delegate]) !string {
	host := delegate.get()
	root := host.debug_adapters_dir()!
	directory := os.join_path(root, adapter.name())
	prefix := '${adapter.name()}_'
	entries := host.read_dir(&directory) or { return error("Couldn't find JavaScript dap directory: ${err}") }
	for entry in entries {
		if os.file_name(entry.clone()).starts_with(prefix) { return os.join_path(directory, entry) }
	}
	return error("Couldn't find JavaScript dap directory")
}

pub fn (adapter &JsDebugAdapter) install_dwarf_debugging(delegate &arc.Arc[Delegate]) ! {
	host := delegate.get()
	directory := os.join_path(adapter.installed_version_directory(delegate)!, 'js-debug')
	package := dwarf_package_name
	installed := host.npm_installed_version(&directory, &package)!
	if version := installed.version {
		if version == dwarf_package_version { return }
	}
	message := 'Installing ${dwarf_package_name} for WebAssembly debugging...'
	host.output_to_console(&message)
	packages := [Package{ name: dwarf_package_name, version: dwarf_package_version }]
	host.npm_install_packages(&directory, &packages)!
}

pub fn (adapter &JsDebugAdapter) get_installed_binary(delegate &arc.Arc[Delegate], task &DebugTaskDefinition, overrides Overrides) !DebugAdapterBinary {
	host := delegate.get()
	tcp_config := if existing := task.tcp_connection { existing.clone() } else { TcpConnection{} }
	tcp := host.configure_tcp(&tcp_config)!
	mut envs := if supplied := overrides.env { copy_strings(&supplied) } else { map[string]string{} }
	mut configuration := task.config.clone()
	if original_fields := object(&configuration) {
		mut fields := copy_strings(&original_fields)
		if task_type := string_field(&fields, 'type') {
			if task_type == 'node-terminal' {
				if command := string_field(&fields, 'command') {
					if args := split_posix(&command) {
						if args.len > 0 {
							fields['runtimeExecutable'] = quote(&args[0])
							rest := args[1..].clone()
							fields['runtimeArgs'] = array_json(&rest)
							fields['console'] = '"externalTerminal"'
						}
					}
				}
			}
		}
		if 'type' in fields {
			mut value := JsonValue{ encoded: fields['type'].clone() }
			normalize_task_type(mut value)
			fields['type'] = value.encoded.clone()
		}
		if program := string_field(&fields, 'program') {
			if program in ['npm', 'pnpm', 'yarn', 'bun'] && 'runtimeExecutable' !in fields && 'runtimeArgs' !in fields {
				fields.delete('program')
				fields['runtimeExecutable'] = quote(&program)
				if 'args' in fields {
					fields['runtimeArgs'] = fields['args'].clone()
					fields.delete('args')
				}
			}
		}
		if encoded := fields['env'] {
			if environment := decode_env(&encoded) {
				for key, value in environment { envs[key.clone()] = value.clone() }
			}
		}
		if 'cwd' !in fields { fields['cwd'] = quote(&host.worktree_root) }
		if 'console' !in fields { fields['console'] = '"externalTerminal"' }
		for key in ['sourceMaps', 'pauseForSourceMap', 'sourceMapRenames'] {
			if key !in fields { fields[key.clone()] = 'true' }
		}
		// Set up remote browser debugging
		if host.headless && 'browserLaunchLocation' !in fields { fields['browserLaunchLocation'] = '"ui"' }
		configuration = encode_object(&fields)
	}
	path := if user_path := overrides.path { user_path.clone() } else { os.join_path(adapter.installed_version_directory(delegate)!, adapter_path) }
	mut launch_arguments := []string{}
	if user_arguments := overrides.args {
		launch_arguments << path.clone()
		for argument in user_arguments { launch_arguments << argument.clone() }
	} else {
		launch_arguments << path.clone()
		launch_arguments << tcp.port.str()
		launch_arguments << tcp.host.clone()
	}
	return DebugAdapterBinary{
		command: host.node_binary()!
		arguments: launch_arguments
		cwd: host.worktree_root.clone()
		envs: envs
		connection: tcp
		request_args: StartDebuggingRequestArguments{ configuration: configuration, request: request_kind(&task.config)! }
	}
}

pub fn (adapter &JsDebugAdapter) name() string { return adapter_name }

pub fn (adapter &JsDebugAdapter) config_from_zed_format(scenario ZedDebugConfig) !DebugScenario {
	mut fields := map[string]string{}
	fields['type'] = '"pwa-node"'
	match scenario.request {
		Attach {
			fields['request'] = '"attach"'
			fields['processId'] = if id := scenario.request.process_id { id.str() } else { 'null' }
		}
		Launch {
			launch := &scenario.request
			fields['request'] = '"launch"'
			if launch.program.starts_with('http://') { fields['url'] = quote(&launch.program) } else { fields['program'] = quote(&launch.program) }
			if launch.args.len > 0 { fields['args'] = array_json(&launch.args) }
			if launch.env.len > 0 { fields['env'] = string_map_json(&launch.env) }
			if stop := scenario.stop_on_entry { fields['stopOnEntry'] = stop.str() }
			if cwd := launch.cwd { fields['cwd'] = quote(&cwd) }
		}
	}
	return DebugScenario{ adapter: scenario.adapter.clone(), label: scenario.label.clone(), config: encode_object(&fields) }
}

pub fn request_kind(configuration &JsonValue) !RequestKind {
	fields := object(configuration) or { return error('debug configuration must be an object') }
	request := string_field(&fields, 'request') or { return error('debug configuration has no request') }
	return match request {
		'launch' { RequestKind.launch }
		'attach' { RequestKind.attach }
		else { return error('unsupported debug request: ${request}') }
	}
}

pub fn (adapter &JsDebugAdapter) get_binary(delegate &arc.Arc[Delegate], task &DebugTaskDefinition, overrides Overrides) !DebugAdapterBinary {
	host := delegate.get()
	if adapter.checked.compare_and_swap(false, true) {
		message := 'Checking latest version of ${adapter.name()}...'
		host.output_to_console(&message)
		if version := adapter.fetch_latest_adapter_version(delegate) {
			name := adapter.name()
			host.download_adapter(&name, &version)!
		} else {
			message_error := err.msg()
			host.log_error(&message_error)
			current := '${adapter.name()} debug adapter is up to date'
			host.output_to_console(&current)
		}
		// Don't install the DWARF debugging if the user has specified their own debugger path
		// we don't want to mess up their install.
		if overrides.path == none {
			adapter.install_dwarf_debugging(delegate) or {
				message_error := 'Failed to install ${dwarf_package_name}: ${err}'
				host.output_to_console(&message_error)
				logged := 'failed to install ${dwarf_package_name}: ${err}'
				host.log_error(&logged)
			}
		}
	}
	return adapter.get_installed_binary(delegate, task, overrides)
}

pub fn (adapter &JsDebugAdapter) label_for_child_session(args &StartDebuggingRequestArguments) ?string {
	fields := object(&args.configuration) or { return none }
	label := string_field(&fields, 'name') or { return none }
	if label.len == 0 { return none }
	return label
}
pub fn (adapter &JsDebugAdapter) compact_child_session() bool { return true }
pub fn (adapter &JsDebugAdapter) prefer_thread_name() bool { return true }

pub fn normalize_task_type(mut task_type JsonValue) {
	fields := map[string]string{'value': task_type.encoded.clone()}
	text := string_field(&fields, 'value') or { return }
	new_name := match text {
		'node', 'pwa-node', 'node-terminal' { 'pwa-node' }
		'chrome', 'pwa-chrome' { 'pwa-chrome' }
		'edge', 'msedge', 'pwa-edge', 'pwa-msedge' { 'pwa-msedge' }
		else { text.clone() }
	}
	task_type = JsonValue{ encoded: quote(&new_name) }
}
