// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/project/src/environment.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module projectenvironment

import json2
import sync.arc

pub const zed_environment_origin_marker = 'ZED_ENVIRONMENT'
pub const remote_server_project_id = u64(0)
pub enum OriginKind { cli worktree_shell }
pub struct EnvironmentOrigin implements Owned { pub: kind OriginKind }
pub fn origin_to_string(origin EnvironmentOrigin) string { return if origin.kind == .cli { 'cli' } else { 'worktree-shell' } }
pub fn set_origin_marker(mut environment map[string]string, origin EnvironmentOrigin) { environment[zed_environment_origin_marker] = origin_to_string(origin) }
pub enum EventKind { errors_updated }
pub struct ProjectEnvironmentEvent implements Owned { pub: kind EventKind = .errors_updated }
pub enum DirenvSettings { disabled shell_hook direct }
pub enum ShellKind { system program }
pub struct Shell implements Owned, IClone { pub: kind ShellKind program string arguments []string }
pub struct BuildOptions implements Copy { pub: test_support bool windows bool }
pub struct Worktree implements IClone { pub: id u64 absolute_path string single_file bool visible bool = true }
pub struct Buffer implements Owned { pub: worktree_id ?u64 }
struct WorktreeStoreData { mut: worktrees []Worktree }
pub struct WorktreeStoreState { mut: data shared WorktreeStoreData }
pub fn (state &WorktreeStoreState) worktrees() []Worktree { rlock state.data { return state.data.worktrees.clone() } }
pub fn (store &WorktreeStore) replace_worktrees(worktrees []Worktree) { state := store.owner.get(); lock state.data { state.data.worktrees = worktrees } }
pub struct WorktreeStore implements IClone, Drop { pub mut: owner arc.Arc[WorktreeStoreState] }
pub struct WeakWorktreeStore implements IClone, Drop { pub mut: owner arc.Weak[WorktreeStoreState] }
pub fn new_worktree_store(worktrees []Worktree) WorktreeStore { return WorktreeStore{owner: arc.new(WorktreeStoreState{data: WorktreeStoreData{worktrees: worktrees}})} }
pub fn (store &WorktreeStore) downgrade() WeakWorktreeStore { return WeakWorktreeStore{owner: store.owner.downgrade()} }
pub fn (mut store WorktreeStore) drop() { store.owner.drop() }
pub fn (mut store WeakWorktreeStore) drop() { store.owner.drop() }
pub struct RemoteClientState implements Drop { pub: shell ?string pub mut: runtime arc.Arc[RuntimeState] }
pub struct RemoteClient implements IClone, Drop { pub mut: owner arc.Arc[RemoteClientState] }
pub struct WeakRemoteClient implements IClone, Drop { pub mut: owner arc.Weak[RemoteClientState] }
pub fn new_remote_client(runtime arc.Arc[RuntimeState], shell ?string) RemoteClient { return RemoteClient{owner: arc.new(RemoteClientState{runtime: runtime, shell: shell})} }
pub fn (client &RemoteClient) downgrade() WeakRemoteClient { return WeakRemoteClient{owner: client.owner.downgrade()} }
pub fn (mut state RemoteClientState) drop() { state.runtime.drop(); drop_owned(state.shell) }
pub fn (mut client RemoteClient) drop() { client.owner.drop() }
pub fn (mut client WeakRemoteClient) drop() { client.owner.drop() }
pub struct ShellCommand { pub: program string arguments []string }
pub struct CommandRequest { pub: program string arguments []string environment map[string]string directory string }
pub struct CommandOutput { pub: success bool status string stdout string stderr string }
pub struct RemoteRequest { pub: project_id u64 shell Shell directory string }
pub enum LogLevel { debug error }
pub interface Runtime {
	load_direnv_setting() DirenvSettings
	metadata_is_directory(path &string) !bool
	parent_path(path &string) ?string
	shell_command(shell &Shell) !ShellCommand
	capture_shell(program &string, arguments &[]string, path &string) !map[string]string
	which(program &string) ?string
	run_command(request CommandRequest) !CommandOutput
	remote_environment(request RemoteRequest) !map[string]string
	schedule(task EnvironmentTask) !
	home_directory() !string
	emit(event ProjectEnvironmentEvent)
	log(level LogLevel, message &string)
mut:
	close()
}
pub struct RuntimeState implements Drop { pub mut: host Runtime mut: released bool }
pub fn (mut state RuntimeState) drop() { if state.released { return }; state.released = true; state.host.close() }
pub fn new_runtime(host Runtime) arc.Arc[RuntimeState] { return arc.new(RuntimeState{host: host}) }
pub struct UnavailableRuntime {}
pub fn (host &UnavailableRuntime) load_direnv_setting() DirenvSettings { return .shell_hook }
pub fn (host &UnavailableRuntime) metadata_is_directory(path &string) !bool { return error('filesystem metadata adapter unavailable') }
pub fn (host &UnavailableRuntime) parent_path(path &string) ?string { return none }
pub fn (host &UnavailableRuntime) shell_command(shell &Shell) !ShellCommand { return error('shell adapter unavailable') }
pub fn (host &UnavailableRuntime) capture_shell(program &string, arguments &[]string, path &string) !map[string]string { return error('shell environment capture adapter unavailable') }
pub fn (host &UnavailableRuntime) which(program &string) ?string { return none }
pub fn (host &UnavailableRuntime) run_command(request CommandRequest) !CommandOutput { return error('command executor adapter unavailable') }
pub fn (host &UnavailableRuntime) remote_environment(request RemoteRequest) !map[string]string { return error('remote RPC adapter unavailable') }
pub fn (host &UnavailableRuntime) schedule(task EnvironmentTask) ! { mut owned := task; defer { owned.drop() }; return error('executor adapter unavailable') }
pub fn (host &UnavailableRuntime) home_directory() !string { return error('home-directory adapter unavailable') }
pub fn (host &UnavailableRuntime) emit(event ProjectEnvironmentEvent) {}
pub fn (host &UnavailableRuntime) log(level LogLevel, message &string) {}
pub fn (mut host UnavailableRuntime) close() {}
fn log_message(host &Runtime, level LogLevel, message string) { host.log(level, &message) }

struct Errors { mut: messages []string active bool = true }
pub struct ErrorState { mut: data shared Errors }
pub struct ErrorSender implements IClone, Drop { mut: owner arc.Weak[ErrorState] }
pub fn (mut sender ErrorSender) drop() { sender.owner.drop() }
fn (sender &ErrorSender) send(message string, host &Runtime) {
	mut owner := sender.owner.upgrade() or { return }
	defer { owner.drop() }
	state := owner.get()
	lock state.data {
		if !state.data.active { return }
		state.data.messages << message
	}
	host.emit(ProjectEnvironmentEvent{})
}
pub struct EnvironmentResult implements IClone { pub: has_value bool values map[string]string }
enum TaskKind { ready local remote }
struct TaskData {
mut:
 ready bool
 has_value bool
 values map[string]string
 runtime []arc.Arc[RuntimeState]
 sender []ErrorSender
 shell Shell
 path string
 kind TaskKind
 direnv DirenvSettings
 options BuildOptions
 remote_runtime []arc.Arc[RuntimeState]
 released bool
}
pub struct TaskState implements Drop { mut: data shared TaskData @[required] }
fn release_captures(mut data TaskData) {
 for data.runtime.len > 0 { mut runtime := data.runtime.pop(); runtime.drop() }
 for data.remote_runtime.len > 0 { mut runtime := data.remote_runtime.pop(); runtime.drop() }
 for data.sender.len > 0 { mut sender := data.sender.pop(); sender.drop() }
}
pub fn (mut state TaskState) drop() {
 lock state.data {
  if state.data.released { return }; state.data.released = true
  release_captures(mut state.data)
  unsafe { state.data.runtime.free(); state.data.remote_runtime.free(); state.data.sender.free() }
  state.data.values.clear()
  drop_owned(state.data.shell); drop_owned(state.data.path)
 }
}
pub struct EnvironmentTask implements IClone, Drop { pub mut: owner arc.Arc[TaskState] }
pub fn (mut task EnvironmentTask) drop() { task.owner.drop() }
pub fn (task &EnvironmentTask) run() EnvironmentResult {
 state := task.owner.get()
 // A Shared<Task> executes once, including concurrent readers. The host is the
 // completion boundary for the missing executor; this lock protects its cache.
 lock state.data {
  if state.data.ready { return EnvironmentResult{has_value: state.data.has_value, values: state.data.values.clone()} }
  host := &state.data.runtime[0].get().host
  mut result := EnvironmentResult{}
  if state.data.kind == .local {
   if loaded := load_directory_shell_environment(&state.data.shell, &state.data.path, state.data.direnv, &state.data.sender[0], state.data.options, host) {
    mut values := loaded.clone()
    path := values['PATH'].clone()
    log_message(host, .debug, 'using project environment variables shell launched in ${state.data.path}. PATH=${path}')
    set_origin_marker(mut values, EnvironmentOrigin{kind: .worktree_shell})
    result = EnvironmentResult{has_value: true, values: values}
   } else { log_message(host, .error, 'Failed to load shell environment for directory ${state.data.path}: ${err.msg()}') }
  } else if state.data.kind == .remote {
   remote := &state.data.remote_runtime[0]
   if values := remote.get().host.remote_environment(RemoteRequest{project_id: remote_server_project_id, shell: state.data.shell.clone(), directory: state.data.path.clone()}) { result = EnvironmentResult{has_value: true, values: values.clone()} } else { log_message(host, .error, err.msg()) }
  }
  state.data.ready = true; state.data.has_value = result.has_value; state.data.values = result.values.clone()
  release_captures(mut state.data)
  return result
 }
}
struct CacheEntry implements Drop { shell Shell path string mut: task EnvironmentTask released bool }
fn (mut entry CacheEntry) drop() { if entry.released { return }; entry.released = true; entry.task.drop(); drop_owned(entry.shell); drop_owned(entry.path) }
pub struct ProjectEnvironment implements Drop {
mut:
	cli_environment ?map[string]string
	local_environments []CacheEntry
	remote_environments []CacheEntry
	errors arc.Arc[ErrorState]
	worktree_store WeakWorktreeStore
	remote_client []WeakRemoteClient
	is_remote_project bool
	runtime arc.Arc[RuntimeState]
	options BuildOptions
	released bool
}
pub fn new(cli_environment ?map[string]string, worktree_store WeakWorktreeStore, remote_client ?WeakRemoteClient, is_remote_project bool, runtime arc.Arc[RuntimeState], options BuildOptions) ProjectEnvironment {
	mut remote := []WeakRemoteClient{}
	if client := remote_client { remote << client }
	return ProjectEnvironment{cli_environment: cli_environment, worktree_store: worktree_store, remote_client: remote, is_remote_project: is_remote_project, runtime: runtime, errors: arc.new(ErrorState{}), options: options}
}
pub fn (mut environment ProjectEnvironment) drop() {
	if environment.released { return }; environment.released = true
	state := environment.errors.get()
	lock state.data { state.data.active = false; for state.data.messages.len > 0 { message := state.data.messages.pop(); drop_owned(message) } }
	for environment.local_environments.len > 0 { mut entry := environment.local_environments.pop(); entry.drop() }
	for environment.remote_environments.len > 0 { mut entry := environment.remote_environments.pop(); entry.drop() }
	for environment.remote_client.len > 0 { mut client := environment.remote_client.pop(); client.drop() }
	environment.errors.drop(); environment.worktree_store.drop(); environment.runtime.drop()
	unsafe { environment.local_environments.free(); environment.remote_environments.free(); environment.remote_client.free() }; drop_owned(environment.cli_environment)
}
pub fn (environment &ProjectEnvironment) inherited_cli_environment() ?map[string]string { if values := environment.cli_environment { return values.clone() }; return none }
/// Returns the inherited CLI environment, if this project was opened from the Zed CLI.
pub fn (environment &ProjectEnvironment) get_cli_environment() ?map[string]string {
	if environment.options.test_support { return map[string]string{} }
	if values := environment.cli_environment { mut result := values.clone(); set_origin_marker(mut result, EnvironmentOrigin{kind: .cli}); return result }
	return none
}
fn (environment &ProjectEnvironment) ready(values ?map[string]string) EnvironmentTask {
	data := TaskData{ready: true, has_value: values != none, values: if present := values { present.clone() } else { map[string]string{} }}
	return EnvironmentTask{owner: arc.new(TaskState{data: data})}
}
pub fn (mut environment ProjectEnvironment) buffer_environment(buffer &Buffer, store &WorktreeStore) EnvironmentTask {
	if values := environment.get_cli_environment() { log_message(&environment.runtime.get().host, .debug, 'using project environment variables from CLI'); return environment.ready(values) }
	if id := buffer.worktree_id { for worktree in store.owner.get().worktrees() { if worktree.id == id { return environment.worktree_environment(worktree.clone()) } } }
	return environment.ready(none)
}
pub fn (mut environment ProjectEnvironment) worktree_environment(worktree Worktree) EnvironmentTask {
	if values := environment.get_cli_environment() { log_message(&environment.runtime.get().host, .debug, 'using project environment variables from CLI'); return environment.ready(values) }
	mut path := worktree.absolute_path.clone()
	if worktree.single_file { path = environment.runtime.get().host.parent_path(&path) or { return environment.ready(none) } }
	if environment.remote_client.len > 0 {
		if owner := environment.remote_client[0].owner.upgrade() {
			mut client := RemoteClient{owner: owner}
			defer { client.drop() }
			if shell := client.owner.get().shell { return environment.remote_directory_environment(&Shell{kind: .program, program: shell.clone()}, path, client.clone()) }
			return environment.ready(none)
		}
	}
	return environment.local_directory_environment(&Shell{}, path)
}
pub fn (mut environment ProjectEnvironment) directory_environment(path string) EnvironmentTask {
	if environment.remote_client.len > 0 {
		if owner := environment.remote_client[0].owner.upgrade() {
			mut client := RemoteClient{owner: owner}
			defer { client.drop() }
			if shell := client.owner.get().shell { return environment.remote_directory_environment(&Shell{kind: .program, program: shell.clone()}, path, client.clone()) }
			return environment.ready(none)
		}
	}
	if environment.is_remote_project { return environment.local_directory_environment(&Shell{}, path) }
	// The source maps over successful read_with, rather than flattening its
	// optional find_worktree result. Any live store therefore permits this path.
	if mut store := environment.worktree_store.owner.upgrade() { store.drop(); return environment.local_directory_environment(&Shell{}, path) }
	return environment.ready(none)
}
/// Returns the project environment using the default worktree path.
/// This ensures that project-specific environment variables (e.g. from `.envrc`)
/// are loaded from the project directory rather than the home directory.
pub fn (mut environment ProjectEnvironment) default_environment() EnvironmentTask {
	mut path := ?string(none)
	if mut store := environment.worktree_store.owner.upgrade() {
		trees := store.get().worktrees()
		for worktree in trees { if worktree.visible && !worktree.single_file { path = worktree.absolute_path.clone(); break } }
		if path == none { for worktree in trees { if worktree.visible && worktree.single_file { if parent := environment.runtime.get().host.parent_path(&worktree.absolute_path) { path = parent; break } } } }
		store.drop()
	}
	selected := path or { environment.runtime.get().host.home_directory() or { log_message(&environment.runtime.get().host, .error, err.msg()); return environment.ready(none) } }
	return environment.local_directory_environment(&Shell{}, selected)
}
/// Returns the project environment, if possible.
/// If the project was opened from the CLI, then the inherited CLI environment is returned.
/// If it wasn't opened from the CLI, and an absolute path is given, then a shell is spawned in
/// that directory, to get environment variables as if the user has `cd`'d there.
pub fn (mut environment ProjectEnvironment) local_directory_environment(shell &Shell, path string) EnvironmentTask {
	if values := environment.get_cli_environment() { log_message(&environment.runtime.get().host, .debug, 'using project environment variables from CLI'); return environment.ready(values) }
	for index in 0 .. environment.local_environments.len { entry := &environment.local_environments[index]; if entry.shell == *shell && entry.path == path { return entry.task.clone() } }
	setting := environment.runtime.get().host.load_direnv_setting()
	task := EnvironmentTask{owner: arc.new(TaskState{data: TaskData{runtime: [environment.runtime.clone()], sender: [ErrorSender{owner: environment.errors.downgrade()}], shell: shell.clone(), path: path.clone(), kind: .local, direnv: setting, options: environment.options}})}
	environment.local_environments << CacheEntry{shell: shell.clone(), path: path, task: task.clone()}
	environment.runtime.get().host.schedule(task.clone()) or { log_message(&environment.runtime.get().host, .error, err.msg()) }
	return task
}
pub fn (mut environment ProjectEnvironment) remote_directory_environment(shell &Shell, path string, client RemoteClient) EnvironmentTask {
	mut owned_client := client
	defer { owned_client.drop() }
	if environment.options.test_support { return environment.ready(map[string]string{}) }
	for index in 0 .. environment.remote_environments.len { entry := &environment.remote_environments[index]; if entry.shell == *shell && entry.path == path { return entry.task.clone() } }
	task := EnvironmentTask{owner: arc.new(TaskState{data: TaskData{runtime: [environment.runtime.clone()], shell: shell.clone(), path: path.clone(), kind: .remote, remote_runtime: [owned_client.owner.get().runtime.clone()]}})}
	environment.remote_environments << CacheEntry{shell: shell.clone(), path: path, task: task.clone()}
	environment.runtime.get().host.schedule(task.clone()) or { log_message(&environment.runtime.get().host, .error, err.msg()) }
	return task
}
pub fn (environment &ProjectEnvironment) peek_environment_error() ?string { state := environment.errors.get(); rlock state.data { if state.data.messages.len > 0 { return state.data.messages[0].clone() } }; return none }
pub fn (mut environment ProjectEnvironment) pop_environment_error() ?string { state := environment.errors.get(); lock state.data { if state.data.messages.len > 0 { return state.data.messages.pop_left() } }; return none }

pub fn load_directory_shell_environment(shell &Shell, path &string, setting DirenvSettings, sender &ErrorSender, options BuildOptions, host &Runtime) !map[string]string {
	if setting == .disabled { return map[string]string{} }
	is_directory := host.metadata_is_directory(path) or { sender.send('Failed to open ${*path}', host); return error('stat ${*path}: ${err.msg()}') }
	directory := if is_directory { path.clone() } else { host.parent_path(path) or { sender.send('Failed to open ${*path}', host); return error('getting parent of ${*path}') } }
	command := host.shell_command(shell) or { sender.send('Failed to load environment variables', host); return err }
	mut values := host.capture_shell(&command.program, &command.arguments, path) or { sender.send('Failed to load environment variables', host); return error('capturing shell environment with ${command.program}: ${err.msg()}') }
	if options.windows {
		if 'Path' in values {
			// windows env vars are case-insensitive, so normalize the path var
			// so we can just assume `PATH` in other places
			path_value := values['Path'].clone(); values.delete('Path'); values['PATH'] = path_value
		}
	}
	// If the user selects `Direct` for direnv, it would set an environment
	// variable that later uses to know that it should not run the hook.
	// We would include in `.envs` call so it is okay to run the hook
	// even if direnv direct mode is enabled.
	// Note: direnv is not available on Windows, so we skip direnv processing
	// and just return the shell environment
	if setting == .direct && !options.windows {
		if changes := load_direnv_environment(&values, &directory, host) {
			for key, value in changes { if present := value { values[key] = present.clone() } else { values.delete(key) } }
		} else { sender.send('Failed to load direnv environment', host); log_message(host, .error, 'load direnv environment: ${err.msg()}') }
	}
	return values
}
pub fn load_direnv_environment(environment &map[string]string, directory &string, host &Runtime) !map[string]?string {
	program_name := 'direnv'
	program := host.which(&program_name) or { return map[string]?string{} }
	mut values := (*environment).clone(); values['TERM'] = 'dumb'
	output := host.run_command(CommandRequest{program: program, arguments: ['export', 'json'], environment: values, directory: directory.clone()}) or { return error('running direnv: ${err.msg()}') }
	if !output.success { return error('Loading direnv environment failed (${output.status}), stderr: ${output.stderr}') }
	if output.stdout.len == 0 {
		// direnv outputs nothing when it has no changes to apply to environment variables
		return map[string]?string{}
	}
	return json2.decode[map[string]?string](output.stdout) or { return error('parsing direnv json: ${err.msg()}') }
}
