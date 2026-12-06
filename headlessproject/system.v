// SPDX-License-Identifier: GPL-3.0-or-later
module headlessproject

// TODO: This is a hack, because in a headless project, shutdown isn't executed
// when calling quit, but it should be.
pub fn (project &HeadlessProject) handle_shutdown_remote_server() {
	project.state.get().host.get().api.detach(Job{ kind: .shutdown, hosts: [project.state.get().host.clone()] })
}

pub fn (project &HeadlessProject) handle_ping() {
	project.state.get().host.get().api.log('debug', 'Received ping from client')
}

pub fn (project &HeadlessProject) handle_get_processes() []ProcessInfo {
	mut processes := project.state.get().host.get().api.processes(false, true)
	// Rust's stable sort_by_key retains the native order for equal names.
	for index in 1 .. processes.len {
		mut cursor := index
		for cursor > 0 && processes[cursor].name < processes[cursor - 1].name {
			previous := processes[cursor - 1].clone()
			processes[cursor - 1] = processes[cursor].clone()
			processes[cursor] = previous
			cursor--
		}
	}
	return processes
}

pub fn (project &HeadlessProject) handle_get_remote_profiling_data(foreground_only bool) ProfilingResponse {
	host := project.state.get().host.get()
	timings := host.api.profile_timings(foreground_only, true)
	mut collector := project.service(.profiling_collector)
	defer { collector.drop() }
	deltas := host.api.collect_profile_unseen(&collector, timings)
	mut threads := []ProfileThread{}
	for delta in deltas {
		mut converted := []ProfileTiming{}
		for timing in delta.timings {
			converted << ProfileTiming{ location: ProfileLocation{ file: timing.location.file, line: timing.location.line, column: timing.location.column }, start_nanos: timing.start_nanos, duration_nanos: timing.duration_nanos }
		}
		threads << ProfileThread{ thread_name: delta.thread_name, thread_id: delta.thread_id, timings: converted }
	}
	return ProfilingResponse{ threads: threads, now_nanos: host.api.now_nanos() - project.state.get().startup_nanos }
}

pub fn (project &HeadlessProject) handle_get_directory_environment(shell_input ?Shell, directory string) !map[string]string {
	shell := shell_input or { return error('missing shell') }
	host := project.state.get().host.get()
	decoded := host.api.decode_shell(&shell)!
	mut environment := project.service(.environment)
	defer { environment.drop() }
	return host.api.directory_environment(&environment, &decoded, directory) or { return error('failed to get directory environment: ${err}') }
}

pub fn (project &HeadlessProject) handle_get_terminal_shell(worktree_id ?u64) Shell {
	host := project.state.get().host.get()
	shell := host.api.terminal_shell(worktree_id, '')
	host.api.log('debug', 'handle_get_terminal_shell: resolved remote terminal shell setting: ${shell}')
	return shell
}
