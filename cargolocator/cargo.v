// SPDX-License-Identifier: GPL-3.0-or-later
// Zed rank 997: crates/project/src/debugger/locators/cargo.rs, 1ee5d079.
module cargolocator

import json2

pub struct CargoLocator {}

// Typed placeholders for task/DAP modules. Extra task fields are carried in
// metadata so cloning and changing arguments never discard host configuration.
pub struct TaskTemplate implements IClone {
pub:
	command string
	cwd ?string
	shell string
	env map[string]string
	metadata map[string]string
pub mut:
	args []string
}

pub struct DebugScenario implements IClone {
pub:
	adapter string
	label string
	build TaskTemplate
	locator_name string
	config string
	tcp_connection ?string
}

pub struct SpawnInTerminal implements IClone {
pub:
	args []string
	cwd ?string
	shell string
	env map[string]string
}

pub struct BuildProcess implements IClone {
pub:
	command string = 'cargo'
	args []string
	cwd string
	shell string
	env map[string]string
	non_interactive bool = true
	pipe_stdout bool = true
	windows bool
}

pub struct LaunchRequest implements IClone {
pub:
	program string
	cwd ?string
	args []string
	env map[string]string
}

// Native process/shell/executor methods are the external boundary. The host
// performs each await on its background executor. read_stdout must enforce the
// supplied timeout; none means the Rust source imposes no timeout.
pub interface ProcessHost {
mut:
	spawn_build(request BuildProcess) !u64
	spawn_test_listing(executable &string) !u64
	read_stdout(child u64, timeout_ms ?u64) !string
	wait_success(child u64) !bool
	kill(child u64) !
	warn(message string)
}

pub struct MissingProcessHost {}

pub fn (mut host MissingProcessHost) spawn_build(request BuildProcess) !u64 {
	return error('Cargo process adapter is not connected')
}

pub fn (mut host MissingProcessHost) spawn_test_listing(executable &string) !u64 {
	return error('Cargo test-list process adapter is not connected')
}

pub fn (mut host MissingProcessHost) read_stdout(child u64, timeout_ms ?u64) !string {
	return error('Cargo stdout adapter is not connected')
}

pub fn (mut host MissingProcessHost) wait_success(child u64) !bool {
	return error('Cargo exit-status adapter is not connected')
}

pub fn (mut host MissingProcessHost) kill(child u64) ! {
	return error('Cargo process adapter is not connected')
}

pub fn (mut host MissingProcessHost) warn(message string) { eprintln(message) }

pub fn (locator CargoLocator) name() string { return 'rust-cargo-locator' }

pub fn (locator CargoLocator) create_scenario(build_config &TaskTemplate,
	resolved_label &string, adapter &string) ?DebugScenario {
	if build_config.command != 'cargo' || build_config.args.len == 0 { return none }
	mut task := build_config.clone()
	action := task.args[0].clone()
	if action == 'check' || action == 'clean' { return none }
	match action {
		'run', 'r' { task.args[0] = 'build'.to_owned() }
		'test', 't', 'bench' {
			mut delimiter := task.args.len
			for i, arg in task.args {
				if arg == '--' { delimiter = i; break }
			}
			mut no_run := false
			for i in 0 .. delimiter { if task.args[i] == '--no-run' { no_run = true } }
			if !no_run { task.args.insert(delimiter, '--no-run'.to_owned()) }
		}
		else {}
	}
	return DebugScenario{
		adapter: adapter.clone()
		label: resolved_label.clone()
		build: task
		locator_name: locator.name()
		config: if *adapter == 'CodeLLDB' { '{"sourceLanguages":["rust"]}' } else { 'null' }
	}
}

pub fn find_best_executable(executables &[]string, test_name &string,
	mut host ProcessHost) ?string {
	if executables.len == 1 { return executables[0].clone() }
	for executable in executables {
		child := host.spawn_test_listing(executable) or { continue }
		if output := host.read_stdout(child, u64(3000)) {
			for line in output.split_into_lines() {
				if line.contains(*test_name) {
					// The source returns before kill when a matching test is found.
					return executable.clone()
				}
			}
		} else {
			host.warn('Failed to list tests for ${*executable}: ${err}')
		}
		host.kill(child) or {}
	}
	return none
}

// Match serde_json's type checks: strings that spell "true" are not booleans,
// and null/non-string executable fields are ignored rather than coerced.
pub fn parse_executables(output &string, is_test bool) []string {
	mut executables := []string{}
	for line in output.split_into_lines() {
		if line.trim_space().len == 0 { continue }
		value := json2.decode_standard[json2.Any](line) or { continue }
		if value is map[string]json2.Any {
			mut test_binary := false
			if profile := value['profile'] {
				if profile is map[string]json2.Any {
					if flag := profile['test'] {
						if flag is bool { test_binary = flag }
					}
				}
			}
			if is_test != test_binary { continue }
			if executable := value['executable'] {
				if executable is string { executables << executable.clone() }
			}
		}
	}
	return executables
}

pub fn (locator CargoLocator) run(build_config SpawnInTerminal,
	windows bool, mut host ProcessHost) !LaunchRequest {
	cwd := build_config.cwd or {
		return error("Couldn't get cwd from debug config which is needed for locators")
	}
	mut args := []string{}
	for arg in build_config.args {
		if arg == '--' { break }
		args << arg.clone()
	}
	args << '--message-format=json'.to_owned()
	child := host.spawn_build(BuildProcess{
		args: args
		cwd: cwd.clone()
		shell: build_config.shell.clone()
		env: build_config.env.clone()
		windows: windows
	})!
	output := host.read_stdout(child, none)!
	if !host.wait_success(child)! { return error('Cargo command failed') }
	is_test := build_config.args.len > 0 && build_config.args[0] in ['test', 't']
	is_ignored := '--include-ignored' in build_config.args
	executables := parse_executables(&output, is_test)
	if executables.len == 0 { return error("Couldn't get executable in cargo locator") }
	mut test_name := ?string(none)
	if is_test {
		for i := build_config.args.len - 1; i >= 0; i-- {
			arg := build_config.args[i].clone()
			if arg == '--' { break }
			if !arg.starts_with('-') { test_name = arg; break }
		}
	}
	mut executable := executables[0].clone()
	mut launch_args := build_test_binary_args(none, is_test, is_ignored)
	if name := test_name {
		launch_args = build_test_binary_args(&name, is_test, is_ignored)
		mut resolved := ?string(none)
		if name.starts_with('$') {
			key := name[1..]
			if value := build_config.env[key] { resolved = value.clone() }
		} else { resolved = name.clone() }
		if query := resolved {
			if best := find_best_executable(&executables, &query, mut host) { executable = best }
		}
	}
	return LaunchRequest{
		program: executable
		cwd: if path := build_config.cwd { ?string(path.clone()) } else { none }
		args: launch_args
		env: build_config.env.clone()
	}
}

pub fn build_test_binary_args(test_name ?&string, is_test bool, is_ignored bool) []string {
	mut args := []string{}
	if name := test_name { args << name.clone() }
	if is_test {
		args << '--nocapture'.to_owned()
		if is_ignored {
			args << '--include-ignored'.to_owned()
			// Append `--exact` only if we can be sure the name is fully
			// qualified. Runnables produced from tree-sitter are not qualified
			// (see #51810).
			if name := test_name { if name.contains('::') { args << '--exact'.to_owned() } }
		}
	}
	return args
}
