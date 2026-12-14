// vtest vflags: -ownership
module workspacetasks

fn release(_ u64) {}

struct Host {
mut:
	jobs           []ScheduledJob
	worktree_jobs  []WorktreeJob
	result_kind    SpawnKind
	exit_success   bool = true
	terminal       bool = true
	inventory      bool = true
	trust          bool = true
	worktrees_list []Worktree
	calls          []string
	completed      []ScheduledTaskResult
	history_count  int
	debug_count    int
	toast_count    int
	warn_count     int
	resolve_ids    []string
	spawn_count    int
}

fn (mut host Host) warn(message &string) { host.warn_count++ }

fn (mut host Host) debug(message &string) {}

fn (mut host Host) log_error(message &string) { host.calls << 'error' }

fn (mut host Host) resolve_task(template &TaskTemplate, id_base &string, context &TaskContext) ?ResolvedTask {
	host.resolve_ids << id_base.clone()
	if template.id == 'skip' { return none }
	return ResolvedTask{ id: template.id.clone(), resolved: SpawnInTerminal{ command: template.payload.clone(), save: .all } }
}

fn (mut host Host) debugger_task_scheduled() { host.debug_count++ }

fn (mut host Host) has_inventory() bool { return host.inventory }

fn (mut host Host) record_task(source TaskSourceKind, task ResolvedTask) { host.history_count++ }

fn (mut host Host) enqueue_scheduled(job ScheduledJob) !Resource {
	host.jobs << job
	return resource(20, release)
}

fn (mut host Host) save(workspace &Resource, strategy SaveStrategy) ! {
	host.calls << 'save'
	if strategy == .current { return error('save failed') }
}

fn (mut host Host) terminal_available(workspace &Resource) bool { return host.terminal }

fn (mut host Host) spawn(workspace &Resource, request SpawnInTerminal) SpawnResult {
	host.calls << 'spawn'
	host.spawn_count++
	return SpawnResult{ kind: host.result_kind, status: ExitStatus{ success: host.exit_success, code: 3 }, error_message: 'failure' }
}

fn (mut host Host) show_toast(workspace &Resource, message string) { host.toast_count++ }

fn (mut host Host) complete(completion Completion, result ScheduledTaskResult) {
	host.calls << 'complete'
	host.completed << result
}

fn (mut host Host) start_debug(scenario DebugScenario, context SharedTaskContext, active_buffer ?Resource, worktree_id ?u64) {
	host.debug_count++
}

fn (mut host Host) worktrees() ![]Worktree { return host.worktrees_list.clone() }

fn (mut host Host) trusted_worktrees_available() bool { return host.trust }

fn (mut host Host) enqueue_worktrees(jobs []WorktreeJob) ! { host.worktree_jobs = jobs }

fn test_schedule_rejects_disconnected_and_respects_history_omit() {
	mut host := Host{}
	mut workspace := new(resource(1, release))
	workspace.connection = .disconnected
	workspace.has_terminal = true
	workspace.has_debugger = true
	workspace.schedule_task(TaskSourceKind{'source'}, &TaskTemplate{'a', 'echo'}, &TaskContext{}, false, mut host)!
	assert host.jobs.len == 0 && host.warn_count == 1
	workspace.connection = .connected
	workspace.schedule_task(TaskSourceKind{'source'}, &TaskTemplate{'a', 'echo'}, &TaskContext{}, true, mut host)!
	assert host.jobs.len == 1 && host.history_count == 0 && host.debug_count == 0
}

fn test_save_precedes_spawn_and_completion_maps_all_results() {
	for case_ix in 0 .. 4 {
		mut host := Host{
			result_kind:  if case_ix < 2 {
				.status
			} else if case_ix == 2 {
				.error
			} else {
				.cancelled
			}
			exit_success: case_ix == 0
		}
		mut workspace := new(resource(1, release))
		workspace.has_terminal = true
		workspace.has_debugger = true
		workspace.schedule_resolved_task_with_completion(TaskSourceKind{'source'}, ResolvedTask{ resolved: SpawnInTerminal{ save: .all } }, false, Completion{resource(2, release)}, mut host)!
		assert host.history_count == 1 && host.debug_count == 1
		job := host.jobs.pop()
		run_scheduled(job, mut host)
		assert host.calls[0] == 'save' && host.calls[1] == 'spawn' && host.calls.last() == 'complete'
		expected := [ScheduledTaskResult.success, .failure, .spawn_failed, .cancelled]
		assert host.completed == [expected[case_ix]]
		assert host.toast_count == if case_ix == 2 { 1 } else { 0 }
	}
}

fn test_save_failure_still_spawns_and_removed_terminal_cancels() {
	mut host := Host{}
	mut workspace := new(resource(1, release))
	workspace.has_terminal = true
	workspace.schedule_resolved_task_with_completion(TaskSourceKind{}, ResolvedTask{ resolved: SpawnInTerminal{ save: .current } }, true, Completion{resource(2, release)}, mut host)!
	job := host.jobs.pop()
	run_scheduled(job, mut host)
	assert host.calls == ['save', 'error', 'spawn', 'complete']
	workspace.schedule_resolved_task_with_completion(TaskSourceKind{}, ResolvedTask{}, true, Completion{resource(3, release)}, mut host)!
	host.terminal = false
	cancelled := host.jobs.pop()
	run_scheduled(cancelled, mut host)
	assert host.completed.last() == .cancelled
}

fn test_create_worktree_jobs_filter_trust_set_context_and_stop_on_failure() {
	mut host := Host{
		exit_success:   false
		worktrees_list: [
			Worktree{
				id:                 1
				abs_path:           '/safe'
				original_repo_path: '/main'
				trusted:            true
				templates:          [
					TaskTemplate{'skip', 'skip'},
					TaskTemplate{'a', 'a'},
					TaskTemplate{'b', 'b'},
				]
			},
			Worktree{ id: 2, abs_path: '/unsafe', trusted: false, templates: [TaskTemplate{'a', 'a'}] },
			Worktree{ id: 3, abs_path: '/empty', trusted: true },
		]
	}
	mut workspace := new(resource(1, release))
	workspace.run_create_worktree_tasks(mut host)!
	assert host.worktree_jobs.len == 1
	assert host.worktree_jobs[0].context.cwd? == '/safe'
	assert host.worktree_jobs[0].context.variables['ZED_MAIN_GIT_WORKTREE'] == '/main'
	job := host.worktree_jobs.pop()
	run_worktree_job(job, mut host)!
	assert host.resolve_ids == ['worktree_setup_1', 'worktree_setup_1']
	assert host.spawn_count == 1
}

fn test_debug_context_keeps_shared_ownership_and_provider_gate() {
	mut host := Host{}
	mut workspace := new(resource(1, release))
	context := shared_task_context(TaskContext{ cwd: '/project'.to_owned() })
	workspace.start_debug_session(DebugScenario{}, context.clone(), none, none, mut host)
	assert host.debug_count == 0
	workspace.has_debugger = true
	workspace.start_debug_session(DebugScenario{}, context.clone(), none, 7, mut host)
	assert host.debug_count == 1
	assert context.value().cwd? == '/project'
}
