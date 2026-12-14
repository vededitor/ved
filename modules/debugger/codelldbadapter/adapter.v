module codelldbadapter

import json2
import os

pub struct ReleaseAsset implements IClone {
pub:
	name string
	url  string
}

pub struct Release implements IClone {
pub:
	tag_name string
	assets   []ReleaseAsset
}

pub struct AdapterVersion implements IClone {
pub:
	tag_name string
	url      string
}

pub enum RequestKind {
	launch
	attach
}

pub struct LaunchConfig {
pub:
	program string
	args    []string
	env     map[string]string
	cwd     ?string
}

pub struct ZedDebugConfig {
pub:
	adapter       string
	label         string
	kind          RequestKind
	launch        LaunchConfig
	process_id    ?int
	stop_on_entry ?bool
}

pub struct DebugScenario {
pub:
	adapter        string
	label          string
	config         json2.Any
	build          ?string
	tcp_connection ?string
}

pub struct DebugTaskDefinition {
pub:
	label  string
	config json2.Any
}

pub struct RequestArguments {
pub:
	request       string
	configuration json2.Any
}

pub struct DebugAdapterBinary {
pub:
	command      ?string
	cwd          ?string
	arguments    []string
	request_args RequestArguments
	envs         map[string]string
	connection   ?string
}

// Sibling/native operations are explicit. The host may schedule these awaited
// operations on its executor; each call here retains a mutable delegate borrow.
pub interface Delegate {
mut:
	worktree_root_path() string
	debug_adapters_dir() string
	latest_github_release(repo &string, require_assets bool, prerelease bool) !Release
	download_adapter(name &string, version &AdapterVersion, file_type &string) !
	remove_matching(directory &string, keep &string)
	read_dir(directory &string) ![]string
	output_to_console(message &string)
	request_kind(configuration &json2.Any) !string
}

pub struct CodeLldbDebugAdapter {
pub:
	platform string = os.user_os()
	arch     string = host_arch()
pub mut:
	path_to_codelldb ?string
}

fn clone_json(value &json2.Any) json2.Any {
	encoded := json2.encode(*value)
	return json2.decode[json2.Any](encoded) or { panic(err) }
}

fn object_map(value &json2.Any) !map[string]json2.Any {
	if *value !is map[string]json2.Any { return error('CodeLLDB is not a valid json object') }
	owned := clone_json(value)
	return owned.as_map()
}

pub fn (adapter &CodeLldbDebugAdapter) request_args(mut delegate Delegate, configuration json2.Any, label &string) !RequestArguments {
	mut obj := object_map(&configuration)!
	// CodeLLDB uses `name` for a terminal label.
	if 'name' !in obj { obj['name'] = label.clone() }
	if 'cwd' !in obj { obj['cwd'] = delegate.worktree_root_path() }
	result := json2.Any(obj)
	request := delegate.request_kind(&result)!
	return RequestArguments{ request: request, configuration: result }
}

pub fn (adapter &CodeLldbDebugAdapter) fetch_latest_adapter_version(mut delegate Delegate) !AdapterVersion {
	repository := 'vadimcn/codelldb'
	release := delegate.latest_github_release(&repository, true, false)!
	arch := match adapter.arch {
		'aarch64' { 'arm64' }
		'x86_64' { 'x64' }
		else { return error('unsupported architecture ${adapter.arch}') }
	}
	platform := match adapter.platform {
		'macos' { 'darwin' }
		'linux' { 'linux' }
		'windows' { 'win32' }
		else { return error('unsupported operating system ${adapter.platform}') }
	}
	asset_name := 'codelldb-${platform}-${arch}.vsix'
	for asset in release.assets {
		if asset.name == asset_name {
			return AdapterVersion{ tag_name: release.tag_name.clone(), url: asset.url.clone() }
		}
	}
	return error('no asset found matching "${asset_name}"')
}

pub fn (adapter &CodeLldbDebugAdapter) name() string { return 'CodeLLDB' }

pub fn (adapter &CodeLldbDebugAdapter) config_from_zed_format(scenario ZedDebugConfig) !DebugScenario {
	mut configuration := map[string]json2.Any{}
	configuration['request'] = if scenario.kind == .launch { 'launch' } else { 'attach' }
	// CodeLLDB uses `name` for a terminal label.
	configuration['name'] = scenario.label.clone()
	if scenario.kind == .attach {
		configuration['pid'] = if id := scenario.process_id {
			json2.Any(id)
		} else {
			json2.Any(json2.null)
		}
	} else {
		configuration['program'] = scenario.launch.program.clone()
		if scenario.launch.args.len > 0 {
			configuration['args'] = json2.decode[json2.Any](json2.encode(scenario.launch.args))!
		}
		if scenario.launch.env.len > 0 {
			configuration['env'] = json2.decode[json2.Any](json2.encode(scenario.launch.env))!
		}
		if stop := scenario.stop_on_entry { configuration['stopOnEntry'] = stop }
		if cwd := scenario.launch.cwd { configuration['cwd'] = cwd.clone() }
	}
	return DebugScenario{ adapter: scenario.adapter.clone(), label: scenario.label.clone(), config: json2.Any(configuration) }
}

pub fn (adapter &CodeLldbDebugAdapter) dap_schema() json2.Any {
	return json2.decode[json2.Any](schema_json) or { panic(err) }
}

pub fn (mut adapter CodeLldbDebugAdapter) get_binary(mut delegate Delegate, config &DebugTaskDefinition, user_installed_path ?string, user_args ?[]string, user_env ?map[string]string) !DebugAdapterBinary {
	mut command := ?string(none)
	if path := user_installed_path {
		command = path.clone()
	} else if path := adapter.path_to_codelldb {
		command = path.clone()
	}
	if command == none {
		checking := 'Checking latest version of ${adapter.name()}...'
		delegate.output_to_console(&checking)
		adapter_path := os.join_path(delegate.debug_adapters_dir(), adapter.name())
		mut version_path := ''.to_owned()
		if version := adapter.fetch_latest_adapter_version(mut delegate) {
			name := adapter.name()
			kind := 'vsix'
			delegate.download_adapter(&name, &version, &kind)!
			version_path = os.join_path(adapter_path, '${name}_${version.tag_name}')
			delegate.remove_matching(&adapter_path, &version_path)
		} else {
			message := 'Unable to fetch latest version'
			delegate.output_to_console(&message)
			eprintln('Error fetching latest version of ${adapter.name()}: ${err}')
			searching := 'Searching for adapters in: ${adapter_path}'
			delegate.output_to_console(&searching)
			paths := delegate.read_dir(&adapter_path) or { return error('No cached adapter directory: ${err}') }
			if paths.len == 0 { return error('No cached adapter found') }
			version_path = paths[0].clone()
		}
		suffix := if adapter.platform == 'windows' { '.exe' } else { '' }
		path := os.join_path(version_path, 'extension', 'adapter', 'codelldb${suffix}')
		if adapter.path_to_codelldb == none { adapter.path_to_codelldb = path.clone() }
		command = path
	}
	mut json_config := clone_json(&config.config)
	// Auto-detect Rust projects and add sourceLanguages if not present.
	// This enables panic breakpoints to work correctly with CodeLLDB.
	if json_config is map[string]json2.Any {
		// Check if this looks like a Rust binary (Cargo build output)
		if 'sourceLanguages' !in json_config {
			if program := json_config['program'] {
				if program is string {
					path := program.replace('\\', '/')
					if path.contains('/target/debug/') || path.contains('/target/release/') {
						json_config['sourceLanguages'] = [json2.Any('rust')]
					}
				}
			}
		}
	}
	mut arguments := []string{}
	if supplied := user_args {
		arguments = supplied.clone()
	} else if json_config is map[string]json2.Any {
		if languages := cloned_member(&json_config, 'sourceLanguages') {
			if languages is []json2.Any {
				mut all_strings := true
				for value in languages { if value !is string { all_strings = false } }
				if all_strings {
					language_value := json2.Any(languages.clone())
					settings := {
						'sourceLanguages': language_value
					}
					arguments = ['--settings', json2.encode(settings)]
					json_config.delete('sourceLanguages')
				}
			}
		}
	}
	cwd := delegate.worktree_root_path()
	request := adapter.request_args(mut delegate, json_config, &config.label)!
	envs := if env := user_env { env.clone() } else { map[string]string{} }
	return DebugAdapterBinary{ command: command, cwd: cwd, arguments: arguments, request_args: request, envs: envs }
}

fn host_arch() string {
	$if amd64 {
		return 'x86_64'
	}
	$if arm64 {
		return 'aarch64'
	}
	$if i386 {
		return 'x86'
	}
	return 'unsupported'
}

fn cloned_member(object &map[string]json2.Any, key string) ?json2.Any {
	value := object[key] or { return none }
	return clone_json(&value)
}
