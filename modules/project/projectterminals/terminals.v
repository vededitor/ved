module projectterminals

import sync.arc
import modules.foundation.shellutil
import modules.foundation.shellbuilder

pub struct Path implements IClone {
pub:
	present bool
	value   string
}

pub fn path(value string) Path { return Path{ present: true, value: value } }

pub struct Entry implements IClone {
pub:
	id     u64
	path   string
	is_dir bool
}

pub struct Worktree implements IClone {
pub:
	id          u64
	root        string
	root_exists bool = true
	root_is_dir bool = true
	entries     []Entry
}

pub struct TerminalSettings implements IClone {
pub:
	shell                     shellutil.Shell
	env                       map[string]string
	detect_venv               bool
	cursor_shape              string
	alternate_scroll          bool
	max_scroll_history_lines  int
	path_hyperlink_regexes    []string
	path_hyperlink_timeout_ms u64
}

pub struct SettingsEntry implements IClone {
pub:
	worktree_id u64
	settings    TerminalSettings
}

pub struct SpawnInTerminal implements IClone {
pub:
	cwd     Path
	command ?string
	args    []string
	env     map[string]string
	shell   shellutil.Shell
	label   string
}

pub struct TerminalIdentity {
pub:
	id      u64
	is_task bool
}

pub struct TerminalPlan implements IClone {
pub:
	local_path        Path
	shell             shellutil.Shell
	env               map[string]string
	settings          TerminalSettings
	is_task           bool
	task              SpawnInTerminal
	via_remote        bool
	project_id        u64
	activation_script []string
	windows_paths     bool
}

pub struct CommandTemplate implements IClone {
pub:
	program     string
	args        []string
	env         map[string]string
	cwd         Path
	new_session bool
}

pub struct RemoteCommand {
pub:
	present bool
	program string
	args    []string
}

// Actual terminal construction, environment loading, remote RPC and Python
// activation are missing sibling services. Their inputs and ownership transfers
// are explicit; no placeholder reports a successful terminal without a backend.
pub interface TerminalBackend {
mut:
	directory_environment(shell &string, directory &string, remote bool) ?map[string]string
	activation_script(worktree_id u64, relative_path &string, kind shellutil.ShellKind) []string
	remote_terminal_shell(worktree_id ?u64) !shellutil.Shell
	insert_zed_terminal_env(mut environment map[string]string)
	build_remote(command &RemoteCommand, environment &map[string]string, directory &Path, interactive bool) !CommandTemplate
	spawn(plan TerminalPlan) !arc.Arc[TerminalIdentity]
	clone_builder(terminal_id u64, local_path &Path) !TerminalPlan
	observe_terminal_release(terminal_id u64, project_id u64)
}

struct TerminalHandle {
	id   u64
	weak arc.Weak[TerminalIdentity]
}

pub struct Terminals {
mut:
	local_handles []TerminalHandle
}

pub struct Project implements Owned, Drop {
pub mut:
	id               u64
	worktrees        []Worktree
	active_entry     ?u64
	remote           bool
	remote_shell     ?string
	remote_host      string
	windows_paths    bool
	home_directory   string
	default_settings TerminalSettings
	settings         []SettingsEntry
	runtime          shellutil.ShellRuntime
	terminals        Terminals
	notifications    u64
}

fn join_path(root &string, relative &string, windows bool) string {
	separator := if windows { '\\' } else { '/' }
	if relative.len == 0 { return root.clone() }
	return root.trim_right('/\\') + separator + *relative
}

fn parent_path(value &string, windows bool) ?string {
	normalized := if windows { value.replace('\\', '/') } else { value.clone() }
	index := normalized.last_index('/') or { return none }
	if index == 0 { return '/' }
	if windows && index == 2 && normalized[1] == `:` { return value[..3].clone() }
	return value[..index].clone()
}

fn contains_path(root &string, absolute &string, windows bool) bool {
	a := if windows { absolute.replace('\\', '/') } else { absolute.clone() }
	b := if windows { root.replace('\\', '/') } else { root.clone() }
	return a == b || a.starts_with(b.trim_right('/') + '/')
}

fn (project &Project) find_worktree(directory &Path) ?int {
	if !directory.present { return none }
	for i, tree in project.worktrees {
		if contains_path(&tree.root, &directory.value, project.windows_paths) { return i }
	}
	return none
}

pub fn (project &Project) active_entry_directory() ?string {
	active := project.active_entry or { return none }
	for tree in project.worktrees {
		for entry in tree.entries {
			if entry.id != active { continue }
			absolute := join_path(&tree.root, &entry.path, project.windows_paths)
			if entry.is_dir { return absolute }
			return parent_path(&absolute, project.windows_paths)
		}
	}
	return none
}

pub fn (project &Project) active_project_directory() ?string {
	if active := project.active_entry {
		for tree in project.worktrees {
			for entry in tree.entries {
				if entry.id == active && tree.root_exists && tree.root_is_dir {
					return tree.root.clone()
				}
			}
		}
	}
	for tree in project.worktrees {
		if tree.root_exists && tree.root_is_dir { return tree.root.clone() }
	}
	return none
}

pub fn (project &Project) first_project_directory() ?string {
	if project.worktrees.len == 0 { return none }
	tree := &project.worktrees[0]
	if !tree.root_exists || !tree.root_is_dir { return none }
	return tree.root.clone()
}

pub fn (project &'a Project) terminal_settings['a](directory &Path) &'a TerminalSettings {
	if i := project.find_worktree(directory) {
		id := project.worktrees[i].id
		for j in 0 .. project.settings.len {
			if project.settings[j].worktree_id == id { return &project.settings[j].settings }
		}
	}
	return &project.default_settings
}

pub fn (project &Project) resolve_directory_environment(shell &string, directory &Path, remote bool, mut backend TerminalBackend) map[string]string {
	if !directory.present { return map[string]string{} }
	return backend.directory_environment(shell, &directory.value, remote) or { map[string]string{} }
}

fn extend_env(mut environment map[string]string, overlay &map[string]string) {
	for key, value in overlay { environment[key] = value.clone() }
}

fn (project &Project) activation(directory &Path, enabled bool, kind shellutil.ShellKind, mut backend TerminalBackend) []string {
	if !enabled { return []string{} }
	index := project.find_worktree(directory) or { return []string{} }
	tree := &project.worktrees[index]
	relative := directory.value[tree.root.len..].trim_left('/\\')
	// Look up only the destination worktree: toolchains in another open project
	// must never inject (for example) `conda activate base` into this terminal.
	return backend.activation_script(tree.id, &relative, kind)
}

fn (project &Project) connection_shell() string {
	return if value := project.remote_shell {
		value.clone()
	} else {
		shellutil.get_default_system_shell(&project.runtime)
	}
}

fn (mut project Project) subscribe(plan TerminalPlan, mut backend TerminalBackend) !arc.Arc[TerminalIdentity] {
	terminal := backend.spawn(plan)!
	project.terminals.local_handles << TerminalHandle{ id: terminal.get().id, weak: terminal.downgrade() }
	backend.observe_terminal_release(terminal.get().id, project.id)
	return terminal
}

pub fn (mut project Project) terminal_released(id u64) {
	for i, handle in project.terminals.local_handles {
		if handle.id != id { continue }
		project.terminals.local_handles.delete(i)
		project.notifications++
		return
	}
}

pub fn (project &Project) tracked_terminal_count() int {
	return project.terminals.local_handles.len
}

pub fn (mut project Project) create_terminal_task(task SpawnInTerminal, mut backend TerminalBackend) !arc.Arc[TerminalIdentity] {
	mut directory := task.cwd.clone()
	if directory.present && !project.remote && project.home_directory.len > 0 {
		if directory.value == '~' {
			directory = path(project.home_directory.clone())
		} else if directory.value.starts_with('~/') {
			directory = path(project.home_directory + directory.value[1..])
		}
	} else if !directory.present {
		if active := project.active_project_directory() { directory = path(active) }
	}
	settings := project.terminal_settings(&directory)
	shell_program := if project.remote {
		project.connection_shell()
	} else {
		shellutil.get_system_shell(&project.runtime)
	}
	kind := shellutil.new_kind(&shell_program, project.windows_paths, &project.runtime)
	// Prepare the destination's environment before overlaying terminal settings
	// and task-specific variables, in that order.
	mut environment := project.resolve_directory_environment(&shell_program, &directory, project.remote, mut backend)
	extend_env(mut environment, &settings.env)
	activation := project.activation(&directory, settings.detect_venv, kind, mut backend)
	extend_env(mut environment, &task.env)
	mut selected := shellutil.Shell{}
	if activation.len > 0 {
		command := format_task_for_activation(&task, kind, &shell_program, project.windows_paths, &project.runtime)
		separator := kind.sequential_commands_separator().str()
		combined := activation.join(separator + ' ') + separator + ' ' + command
		args := kind.args_for_shell(true, combined)
		if project.remote {
			request := RemoteCommand{ present: true, program: shell_program.clone(), args: args }
			selected, environment = create_remote_shell(&request, environment, &directory, &project.remote_host, mut backend)!
		} else {
			selected = shellutil.shell_with_arguments(shell_program.clone(), args, none)
		}
	} else if project.remote {
		request := if command := task.command {
			RemoteCommand{ present: true, program: command.clone(), args: task.args.clone() }
		} else {
			RemoteCommand{}
		}
		selected, environment = create_remote_shell(&request, environment, &directory, &project.remote_host, mut backend)!
	} else if command := task.command {
		selected = shellutil.shell_with_arguments(command.clone(), task.args.clone(), none)
	}
	local_path := if project.remote { Path{} } else { directory.clone() }
	plan := TerminalPlan{ local_path: local_path, shell: selected, env: environment, settings: settings.clone(), is_task: true, task: task, via_remote: project.remote, project_id: project.id, activation_script: activation, windows_paths: project.windows_paths }
	return project.subscribe(plan, mut backend)
}

pub fn (mut project Project) create_terminal_shell(cwd Path, mut backend TerminalBackend) !arc.Arc[TerminalIdentity] {
	return project.create_terminal_shell_internal(cwd, false, mut backend)
}

// A local terminal in a remote project uses the editor's launch directory,
// bypassing SSH. Local projects retain their ordinary project directory.
pub fn (mut project Project) create_local_terminal(mut backend TerminalBackend) !arc.Arc[TerminalIdentity] {
	mut directory := Path{}
	if !project.remote {
		if active := project.active_project_directory() { directory = path(active) }
	}
	return project.create_terminal_shell_internal(directory, true, mut backend)
}

pub fn (mut project Project) create_terminal_shell_internal(directory Path, force_local bool, mut backend TerminalBackend) !arc.Arc[TerminalIdentity] {
	via_remote := !force_local && project.remote
	settings := project.terminal_settings(&directory)
	remote_worktree := if i := project.find_worktree(&directory) {
		?u64(project.worktrees[i].id)
	} else {
		?u64(none)
	}
	mut actual_shell := settings.shell.clone()
	// Remote shell settings are distinct from the transport's login shell.
	// Both an RPC failure and missing/invalid shell responses propagate as errors.
	if via_remote {
		actual_shell = backend.remote_terminal_shell(remote_worktree) or { return error('failed to get terminal shell settings from remote server: ${err}') }
	}
	environment_shell := if via_remote {
		project.connection_shell()
	} else {
		shellutil.get_system_shell(&project.runtime)
	}
	program := actual_shell.program(&project.runtime)
	kind := shellutil.new_kind(&program, project.windows_paths, &project.runtime)
	mut environment := project.resolve_directory_environment(&environment_shell, &directory, via_remote, mut backend)
	extend_env(mut environment, &settings.env)
	activation := project.activation(&directory, settings.detect_venv, kind, mut backend)
	mut selected := actual_shell.clone()
	if via_remote {
		parts := actual_shell.program_and_args(&project.runtime)
		request := RemoteCommand{ present: actual_shell.kind != .system, program: parts.program.clone(), args: parts.args().to_array() }
		selected, environment = create_remote_shell(&request, environment, &directory, &project.remote_host, mut backend)!
	}
	local_path := if via_remote { Path{} } else { directory.clone() }
	plan := TerminalPlan{ local_path: local_path, shell: selected, env: environment, settings: settings.clone(), via_remote: via_remote, project_id: project.id, activation_script: activation, windows_paths: project.windows_paths }
	return project.subscribe(plan, mut backend)
}

pub fn (mut project Project) clone_terminal(terminal &arc.Arc[TerminalIdentity], cwd Path, mut backend TerminalBackend) !arc.Arc[TerminalIdentity] {
	// Re-running a task can have side effects. Cloning a task opens a shell instead.
	if terminal.get().is_task { return project.create_terminal_shell(cwd, mut backend) }
	local_path := if project.remote { Path{} } else { cwd.clone() }
	plan := backend.clone_builder(terminal.get().id, &local_path)!
	return project.subscribe(plan, mut backend)
}

pub fn (project &Project) exec_in_shell(command string, mut backend TerminalBackend) !CommandTemplate {
	directory := if first := project.first_project_directory() { path(first) } else { Path{} }
	settings := project.terminal_settings(&directory)
	shell := if project.remote {
		shellutil.program_shell(project.connection_shell())
	} else {
		shellutil.Shell{}
	}
	builder := shellbuilder.new(&shell, project.windows_paths, &project.runtime).non_interactive()
	parts := builder.build(shellbuilder.owned_command(command), &[]string{})
	program := shell.program(&project.runtime)
	mut environment := project.resolve_directory_environment(&program, &directory, project.remote, mut backend)
	extend_env(mut environment, &settings.env)
	if project.remote {
		request := RemoteCommand{ present: true, program: parts.program.clone(), args: parts.args.clone() }
		remote := backend.build_remote(&request, &environment, &Path{}, false)!
		return CommandTemplate{ program: remote.program.clone(), args: remote.args.clone(), env: remote.env.clone(), new_session: true }
	}
	return CommandTemplate{ program: parts.program.clone(), args: parts.args.clone(), env: environment, cwd: directory, new_session: true }
}

pub fn create_remote_shell(command &RemoteCommand, environment map[string]string, directory &Path, host &string, mut backend TerminalBackend) !(shellutil.Shell, map[string]string) {
	mut decorated := environment.clone()
	backend.insert_zed_terminal_env(mut decorated)
	template := backend.build_remote(command, &decorated, directory, true)!
	title := '${*host} — Terminal'
	shell := shellutil.shell_with_arguments(template.program.clone(), template.args.clone(), title)
	return shell, template.env.clone()
}

fn (mut project Project) drop() {
	project.worktrees = []Worktree{}
	project.remote_shell = none
	project.remote_host = ''
	project.home_directory = ''
	project.default_settings = TerminalSettings{}
	project.settings = []SettingsEntry{}
	project.runtime = shellutil.ShellRuntime{}
	project.terminals = Terminals{}
}
