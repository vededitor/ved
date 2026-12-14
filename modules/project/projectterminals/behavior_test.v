// vtest vflags: -ownership
module projectterminals

import sync.arc
import modules.foundation.shellutil

fn fixture_env(name &string) ?string {
	if *name == 'SHELL' { return '/bin/bash' }
	return none
}

fn windows_shell() string { return 'powershell.exe' }

fn fixture(remote bool) Project {
	return Project{
		id:               1
		remote:           remote
		remote_shell:     '/bin/sh'
		remote_host:      'test-host'
		home_directory:   '/home/me'
		runtime:          shellutil.ShellRuntime{ get_env: fixture_env, windows_system_shell: windows_shell }
		active_entry:     u64(10)
		worktrees:        [
			Worktree{ id: 1, root: '/a', entries: [Entry{ id: 10, path: 'src/main.v' }] },
			Worktree{ id: 2, root: '/b', entries: [Entry{ id: 20, path: 'pkg', is_dir: true }] },
		]
		default_settings: TerminalSettings{
			shell:       shellutil.program_shell('/bin/zsh')
			env:         {
				'ORDER': 'settings'
			}
			detect_venv: true
		}
		settings:         [SettingsEntry{
			worktree_id: 2
			settings:    TerminalSettings{
				shell:       shellutil.program_shell('/bin/bash')
				env:         {
					'ORDER': 'settings-b'
				}
				detect_venv: true
			}
		}]
	}
}

struct Backend {
mut:
	plans                []TerminalPlan
	activation_worktrees []u64
	environment_remote   []bool
	remote_interactive   []bool
	remote_cwds          []Path
	remote_env           map[string]string
	remote_commands      []RemoteCommand
	shell_request_count  int
	clone_count          int
	observed             []u64
	remote_shell_fail    bool
}

fn (mut b Backend) directory_environment(_ &string, _ &string, remote bool) ?map[string]string {
	b.environment_remote << remote
	return {
		'ORDER': 'directory'
		'BASE':  'base'
	}
}

fn (mut b Backend) activation_script(id u64, _ &string, _ shellutil.ShellKind) []string {
	b.activation_worktrees << id
	return if id == 2 { ['source activate-b'] } else { []string{} }
}

fn (mut b Backend) remote_terminal_shell(_ ?u64) !shellutil.Shell {
	b.shell_request_count++
	if b.remote_shell_fail { return error('connection closed') }
	return shellutil.program_shell('/bin/fish')
}

fn (mut b Backend) insert_zed_terminal_env(mut env map[string]string) { env['ZED_TERM'] = '1' }

fn (mut b Backend) build_remote(command &RemoteCommand, env &map[string]string, directory &Path, interactive bool) !CommandTemplate {
	b.remote_interactive << interactive
	b.remote_cwds << directory.clone()
	b.remote_env = env.clone()
	b.remote_commands << RemoteCommand{ present: command.present, program: command.program.clone(), args: command.args.clone() }
	mut args := [if interactive { '-t' } else { '-T' }]
	args << if command.present { command.program.clone() } else { 'sh' }
	args << command.args.clone()
	return CommandTemplate{
		program: 'mock'
		args:    args
		env:     {
			'TRANSPORT': '1'
		}
	}
}

fn (mut b Backend) spawn(plan TerminalPlan) !arc.Arc[TerminalIdentity] {
	is_task := plan.is_task
	b.plans << plan
	return arc.new(TerminalIdentity{ id: u64(b.plans.len), is_task: is_task })
}

fn (mut b Backend) clone_builder(_ u64, directory &Path) !TerminalPlan {
	b.clone_count++
	return TerminalPlan{ local_path: directory.clone(), shell: shellutil.program_shell('/bin/sh') }
}

fn (mut b Backend) observe_terminal_release(id u64, _ u64) { b.observed << id }

fn test_directory_selection_and_settings_are_scoped() {
	project := fixture(false)
	assert project.active_entry_directory() or { '' } == '/a/src'
	assert project.active_project_directory() or { '' } == '/a'
	assert project.first_project_directory() or { '' } == '/a'
	directory := path('/b/pkg')
	assert project.terminal_settings(&directory).env['ORDER'] == 'settings-b'
}

fn test_task_environment_precedence_activation_and_no_cross_worktree_leak() {
	mut project := fixture(false)
	mut backend := Backend{}
	task := SpawnInTerminal{
		cwd:     path('/b/pkg')
		command: 'cargo'
		args:    ['test', 'some test']
		env:     {
			'ORDER': 'task'
		}
	}
	terminal := project.create_terminal_task(task, mut backend) or { panic(err) }
	assert terminal.get().is_task
	assert backend.activation_worktrees == [u64(2)]
	assert backend.plans[0].env['ORDER'] == 'task' && backend.plans[0].env['BASE'] == 'base'
	assert backend.plans[0].local_path.value == '/b/pkg'
	parts := backend.plans[0].shell.program_and_args(&project.runtime)
	assert parts.program == '/bin/bash'
	assert parts.args().to_array() == ['-i', '-c', "source activate-b; cargo test 'some test'"]
	assert project.tracked_terminal_count() == 1 && backend.observed == [u64(1)]
	project.terminal_released(1)
	assert project.tracked_terminal_count() == 0 && project.notifications == 1
}

fn test_tilde_expansion_is_local_and_remote_launch_is_interactive() {
	mut local := fixture(false)
	mut backend := Backend{}
	_ = local.create_terminal_task(SpawnInTerminal{ cwd: path('~/work'), command: 'echo', args: ['hello'] }, mut backend) or { panic(err) }
	assert backend.plans[0].local_path.value == '/home/me/work'
	mut remote := fixture(true)
	_ = remote.create_terminal_task(SpawnInTerminal{ cwd: path('~/work'), command: 'echo', args: ['hello'] }, mut backend) or { panic(err) }
	assert !backend.plans[1].local_path.present
	assert backend.remote_cwds.last().value == '~/work' && backend.remote_interactive.last()
	assert backend.remote_env['ZED_TERM'] == '1'
	assert backend.plans[1].env == {
		'TRANSPORT': '1'
	}
	title := backend.plans[1].shell.title_override or { '' }
	assert title == 'test-host — Terminal'
}

fn test_force_local_bypasses_remote_settings_and_task_clone_opens_shell() {
	mut project := fixture(true)
	mut backend := Backend{}
	local := project.create_local_terminal(mut backend) or { panic(err) }
	assert !backend.plans[0].via_remote && !backend.plans[0].local_path.present
	assert backend.shell_request_count == 0 && backend.remote_commands.len == 0
	cloned := project.clone_terminal(&local, path('/tmp'), mut backend) or { panic(err) }
	assert !cloned.get().is_task && backend.clone_count == 1 && !backend.plans[1].local_path.present
	task := arc.new(TerminalIdentity{ id: 999, is_task: true })
	_ = project.clone_terminal(&task, path('/a'), mut backend) or { panic(err) }
	assert backend.clone_count == 1 && backend.shell_request_count == 1
}

fn test_remote_shell_settings_and_noninteractive_exec() {
	mut project := fixture(true)
	mut backend := Backend{}
	_ = project.create_terminal_shell(path('/b'), mut backend) or { panic(err) }
	assert backend.shell_request_count == 1
	assert backend.remote_commands[0].program == '/bin/fish'
	assert backend.environment_remote == [true]
	assert backend.activation_worktrees == [u64(2)]
	command := project.exec_in_shell('echo hello', mut backend) or { panic(err) }
	assert command.program == 'mock' && command.args == ['-T', '/bin/sh', '-c', 'echo hello'] && command.new_session
	assert !backend.remote_cwds.last().present && !backend.remote_interactive.last()
}

fn test_remote_settings_failure_propagates() {
	mut project := fixture(true)
	mut backend := Backend{ remote_shell_fail: true }
	mut failure := ''
	_ = project.create_terminal_shell(path('/a'), mut backend) or {
		failure = err.msg()
		arc.new(TerminalIdentity{})
	}
	assert failure.contains('failed to get terminal shell settings from remote server')
	assert backend.plans.len == 0
}

fn prepared_cmd(text string) SpawnInTerminal {
	return SpawnInTerminal{ command: 'cmd.exe', args: ['/D', '/S', '/C', text], shell: shellutil.shell_with_arguments('cmd.exe', ['/D'], none) }
}

fn test_prepared_cmd_strings_are_not_double_quoted() {
	runtime := shellutil.ShellRuntime{ target: .windows, windows_system_shell: windows_shell }
	task := prepared_cmd('"echo Hi there"')
	powershell := 'powershell.exe'
	cmd := 'cmd.exe'
	assert format_task_for_activation(&task, .powershell, &powershell, true, &runtime) == '&cmd.exe /D /S /C \'"echo Hi there"\''
	assert format_task_for_activation(&task, .cmd, &cmd, true, &runtime) == 'cmd.exe /D /S /C "echo Hi there"'
	quote := prepared_cmd('"echo It\'s fine"')
	assert format_task_for_activation(&quote, .powershell, &powershell, true, &runtime) == '&cmd.exe /D /S /C \'"echo It\'\'s fine"\''
}

#include "@VMODROOT/modules/project/projectterminals/cleanup_probe.h"

fn C.projectterminals_storage_released(address u64) int

fn scoped_project_storage() []u64 {
	project := Project{
		worktrees:        [Worktree{ root: 'root'.clone(), entries: [Entry{ path: 'entry'.clone() }] }]
		remote_shell:     'shell'.clone()
		remote_host:      'host'.clone()
		home_directory:   'home'.clone()
		default_settings: TerminalSettings{ path_hyperlink_regexes: ['pattern'.clone()] }
		settings:         [SettingsEntry{ settings: TerminalSettings{ path_hyperlink_regexes: ['settings'.clone()] } }]
	}
	shell_address := if project.remote_shell != none {
		unsafe { u64(project.remote_shell.str) }
	} else {
		u64(0)
	}
	return unsafe {
		[
			u64(project.worktrees[0].root.str),
			u64(project.worktrees[0].entries[0].path.str),
			shell_address,
			u64(project.remote_host.str),
			u64(project.home_directory.str),
			u64(project.default_settings.path_hyperlink_regexes[0].str),
			u64(project.settings[0].settings.path_hyperlink_regexes[0].str),
		]
	}
}

fn test_project_drop_releases_owned_descendants() {
	addresses := scoped_project_storage()
	for address in addresses {
		assert C.projectterminals_storage_released(address) != 0
	}
}
