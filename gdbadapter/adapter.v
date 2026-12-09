module gdbadapter

import json2

pub enum RequestKind {
	launch
	attach
}

pub struct LaunchConfig {
pub:
	program string
	args []string
	env map[string]string
	cwd ?string
}

pub struct ZedDebugConfig {
pub:
	adapter string
	label string
	kind RequestKind
	launch LaunchConfig
	process_id ?int
	stop_on_entry ?bool
}

pub struct DebugScenario {
pub:
	adapter string
	label string
	config json2.Any
	build ?string
	tcp_connection ?string
}

pub struct DebugTaskDefinition {
pub:
	config json2.Any
}

pub struct RequestArguments {
pub:
	request string
	configuration json2.Any
}

pub struct DebugAdapterBinary {
pub:
	command ?string
	arguments []string
	envs map[string]string
	cwd ?string
	connection ?string
	request_args RequestArguments
}

pub struct GdbDebugAdapter {}

// External filesystem, shell, DAP and task-executor operations are explicit.
pub interface Delegate {
mut:
	path_exists(path &string) bool
	which(program &string) ?string
	worktree_root_path() string
	shell_env() map[string]string
	request_kind(configuration &json2.Any) !string
}

pub fn (adapter &GdbDebugAdapter) name() string {
	return 'GDB'
}

pub fn ensure_dap_interface(args []string) []string {
	mut result := args
	for argument in &result {
		if argument.trim_space() == '-i=dap' {
			return result
		}
	}
	result.insert(0, '-i=dap')
	return result
}

pub fn (adapter &GdbDebugAdapter) config_from_zed_format(scenario ZedDebugConfig) !DebugScenario {
	mut obj := map[string]json2.Any{}
	if scenario.kind == .attach {
		obj['request'] = 'attach'
		obj['pid'] = if process := scenario.process_id { json2.Any(process) } else { json2.Any(json2.null) }
	} else {
		obj['request'] = 'launch'
		obj['program'] = scenario.launch.program.clone()
		if scenario.launch.args.len > 0 {
			obj['args'] = json2.decode[json2.Any](json2.encode(scenario.launch.args))!
		}
		if scenario.launch.env.len > 0 {
			obj['env'] = json2.decode[json2.Any](json2.encode(scenario.launch.env))!
		}
		if stop := scenario.stop_on_entry {
			obj['stopAtBeginningOfMainSubprogram'] = stop
		}
		if cwd := scenario.launch.cwd {
			obj['cwd'] = cwd.clone()
		}
	}
	return DebugScenario{adapter: scenario.adapter.clone(), label: scenario.label.clone(), config: json2.Any(obj)}
}

pub fn (adapter &GdbDebugAdapter) dap_schema() json2.Any {
	return json2.decode[json2.Any](schema_json) or { panic(err) }
}

fn clone_json(value &json2.Any) json2.Any {
	return json2.decode[json2.Any](json2.encode(*value)) or { panic(err) }
}

fn member(value &json2.Any, key string) ?json2.Any {
	object := clone_json(value)
	if object is map[string]json2.Any {
		entry := object[key] or { return none }
		return clone_json(&entry)
	}
	return none
}

fn string_member(value &json2.Any, key string) ?string {
	entry := member(value, key) or { return none }
	if entry is string {
		return entry.clone()
	}
	return none
}

pub fn (adapter &GdbDebugAdapter) get_binary(mut delegate Delegate, config &DebugTaskDefinition,
	user_installed_path ?string, user_args ?[]string, user_env ?map[string]string) !DebugAdapterBinary {
	mut gdb_path := ''.to_owned()
	if configured := string_member(&config.config, 'gdb_path') {
		gdb_path = configured
	} else {
		mut installed := ?string(none)
		if path := user_installed_path {
			if delegate.path_exists(&path) {
				installed = path.clone()
			}
		}
		program := 'gdb'
		found := delegate.which(&program)
		if chosen := installed {
			gdb_path = chosen.clone()
		} else if chosen := found {
			gdb_path = chosen.clone()
		} else {
			return error("Could not find gdb path or it's not installed")
		}
	}
	mut args := []string{}
	mut config_arguments := false
	if values := member(&config.config, 'gdb_args') {
		if values is []json2.Any {
			config_arguments = true
			for value in values {
				if value is string {
					args << value.clone()
				}
			}
		}
	}
	if !config_arguments {
		if supplied := user_args {
			args = supplied.clone()
		} else {
			args = ['-i=dap']
		}
	}
	arguments := ensure_dap_interface(args)
	mut configuration := clone_json(&config.config)
	if configuration is map[string]json2.Any {
		if 'cwd' !in configuration {
			configuration['cwd'] = delegate.worktree_root_path()
		}
	}
	mut env := delegate.shell_env()
	if supplied := user_env {
		for key, value in supplied {
			env[key.clone()] = value.clone()
		}
	}
	if configured := member(&config.config, 'env') {
		if configured is map[string]json2.Any {
			for key, value in configured {
				if value is string {
					env[key.clone()] = value.clone()
				}
			}
		}
	}
	request := delegate.request_kind(&config.config)!
	return DebugAdapterBinary{command: gdb_path, arguments: arguments, envs: env,
		cwd: delegate.worktree_root_path(), request_args: RequestArguments{request: request, configuration: configuration}}
}
