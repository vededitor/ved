// SPDX-License-Identifier: GPL-3.0-or-later
module workspacetasks

import sync.arc

pub enum ScheduledTaskResult {
	success
	failure
	spawn_failed
	cancelled
}

pub enum ConnectionState {
	connected
	connecting
	disconnected
	heartbeat_missed
	reconnecting
}

pub enum SaveStrategy {
	all
	current
	none
}

pub enum SpawnKind {
	status
	error
	cancelled
}

pub struct ExitStatus {
pub:
	success bool
	code    ?int
}

pub struct SpawnResult {
pub:
	kind          SpawnKind
	status        ExitStatus
	error_message string
}

pub struct TaskContext implements IClone {
pub:
	cwd         ?string
	variables   map[string]string
	project_env map[string]string
}

// SharedTaskContext is the sibling's Arc<TaskContext>, moved into debugger work.
pub struct SharedTaskContext implements IClone {
	owner arc.Arc[TaskContext]
}

pub fn shared_task_context(context TaskContext) SharedTaskContext {
	return SharedTaskContext{arc.new(context)}
}

pub fn (context &'a SharedTaskContext) value['a]() &'a TaskContext {
	return context.owner.get()
}

pub struct TaskTemplate implements IClone {
pub:
	id      string
	payload string
}

pub struct SpawnInTerminal implements IClone {
pub:
	command string
	args    []string
	cwd     ?string
	save    SaveStrategy
}

pub struct ResolvedTask implements IClone {
pub:
	id       string
	resolved SpawnInTerminal
}

pub struct TaskSourceKind implements IClone {
pub:
	id_base string
}

pub struct DebugScenario {
pub:
	payload string
}

pub struct Lease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease Lease) drop() { lease.release(lease.id) }

pub struct Resource implements IClone {
	owner arc.Arc[Lease]
}

pub fn resource(id u64, release fn (u64)) Resource { return Resource{arc.new(Lease{id, release})} }

pub fn (resource &Resource) id() u64 { return resource.owner.get().id }

// Completion is intentionally not Clone: the native callback registry removes
// its entry when invoked, and its owning lease cancels it when dropped unused.
pub struct Completion {
pub:
	owner Resource
}

pub struct Worktree implements IClone {
pub:
	id                 u64
	abs_path           string
	original_repo_path ?string
	trusted            bool
	templates          []TaskTemplate
}

pub struct Workspace {
	owner Resource
pub mut:
	connection      ?ConnectionState
	has_debugger    bool
	has_terminal    bool
	scheduled_tasks []Resource
}

pub fn new(owner Resource) Workspace { return Workspace{ owner: owner } }

// Enqueue methods are native executor boundaries: they consume jobs and retain
// them until completion/cancellation. Worktree jobs run concurrently with one
// another; each job awaits its own templates sequentially.
pub interface Runtime {
mut:
	warn(message &string)
	debug(message &string)
	log_error(message &string)
	resolve_task(template &TaskTemplate, id_base &string, context &TaskContext) ?ResolvedTask
	debugger_task_scheduled()
	has_inventory() bool
	record_task(source TaskSourceKind, task ResolvedTask)
	enqueue_scheduled(job ScheduledJob) !Resource
	save(workspace &Resource, strategy SaveStrategy) !
	terminal_available(workspace &Resource) bool
	spawn(workspace &Resource, request SpawnInTerminal) SpawnResult
	show_toast(workspace &Resource, message string)
	complete(completion Completion, result ScheduledTaskResult)
	start_debug(scenario DebugScenario, context SharedTaskContext, active_buffer ?Resource, worktree_id ?u64)
	worktrees() ![]Worktree
	trusted_worktrees_available() bool
	enqueue_worktrees(jobs []WorktreeJob) !
}

pub fn (workspace &Workspace) can_schedule_tasks(mut runtime Runtime) bool {
	if connection := workspace.connection {
		if connection != .connected {
			message := 'Cannot schedule tasks when disconnected from a remote host'
			runtime.warn(&message)
			return false
		}
	}
	return true
}

pub fn (mut workspace Workspace) schedule_task(source TaskSourceKind, template &TaskTemplate,
	context &TaskContext, omit_history bool, mut runtime Runtime) ! {
	if !workspace.can_schedule_tasks(mut runtime) { return }
	if resolved := runtime.resolve_task(template, &source.id_base, context) {
		workspace.schedule_resolved_task(source, resolved, omit_history, mut runtime)!
	}
}

pub fn (mut workspace Workspace) schedule_resolved_task(source TaskSourceKind, task ResolvedTask,
	omit_history bool, mut runtime Runtime) ! {
	workspace.schedule_resolved_task_internal(source, task, omit_history, none, mut runtime)!
}

pub fn (mut workspace Workspace) schedule_resolved_task_with_completion(source TaskSourceKind,
	task ResolvedTask, omit_history bool, completion Completion, mut runtime Runtime) ! {
	workspace.schedule_resolved_task_internal(source, task, omit_history, completion, mut runtime)!
}

pub struct ScheduledJob {
	workspace  arc.Weak[Lease]
	request    SpawnInTerminal
	completion ?Completion
}

pub fn (mut workspace Workspace) schedule_resolved_task_internal(source TaskSourceKind,
	task ResolvedTask, omit_history bool, completion ?Completion, mut runtime Runtime) ! {
	request := task.resolved.clone()
	if !omit_history {
		if workspace.has_debugger { runtime.debugger_task_scheduled() }
		if runtime.has_inventory() { runtime.record_task(source, task) }
	}
	if workspace.has_terminal {
		job := ScheduledJob{workspace.owner.owner.downgrade(), request, completion}
		workspace.scheduled_tasks << runtime.enqueue_scheduled(job)!
	}
}

pub fn save_for_task(workspace &arc.Weak[Lease], strategy SaveStrategy, mut runtime Runtime) {
	if strategy == .none { return }
	if owner := workspace.upgrade() {
		resource := Resource{owner}
		runtime.save(&resource, strategy) or {
			message := err.msg()
			runtime.log_error(&message)
		}
	}
}

pub fn run_scheduled(job ScheduledJob, mut runtime Runtime) {
	save_for_task(&job.workspace, job.request.save, mut runtime)
	mut result := ScheduledTaskResult.cancelled
	if owner := job.workspace.upgrade() {
		workspace := Resource{owner}
		if runtime.terminal_available(&workspace) {
			spawned := runtime.spawn(&workspace, job.request)
			match spawned.kind {
				.status {
					if spawned.status.success {
						message := 'Task spawn succeeded'
						runtime.debug(&message)
						result = .success
					} else {
						message := 'Task spawn failed, code: ${spawned.status.code}'
						runtime.debug(&message)
						result = .failure
					}
				}
				.error {
					message := 'Task spawn failed: ${spawned.error_message}'
					runtime.log_error(&message)
					runtime.show_toast(&workspace, message)
					result = .spawn_failed
				}
				.cancelled {
					message := 'Task spawn got cancelled'
					runtime.debug(&message)
				}
			}
		}
	}
	if completion := job.completion { runtime.complete(completion, result) }
}

pub fn (mut workspace Workspace) start_debug_session(scenario DebugScenario, context SharedTaskContext,
	active_buffer ?Resource, worktree_id ?u64, mut runtime Runtime) {
	if workspace.has_debugger { runtime.start_debug(scenario, context, active_buffer, worktree_id) }
}

pub fn (workspace &Workspace) spawn_in_terminal(request SpawnInTerminal, mut runtime Runtime) SpawnResult {
	if workspace.has_terminal { return runtime.spawn(&workspace.owner, request) }
	return SpawnResult{ kind: .cancelled }
}

pub struct WorktreeJob {
	workspace arc.Weak[Lease]
pub:
	worktree_id u64
	context     TaskContext
	templates   []TaskTemplate
}

pub fn (mut workspace Workspace) run_create_worktree_tasks(mut runtime Runtime) ! {
	worktrees := runtime.worktrees()!
	filter_trust := runtime.trusted_worktrees_available()
	if !runtime.has_inventory() { return }
	mut jobs := []WorktreeJob{}
	for ix in 0 .. worktrees.len {
		worktree := &worktrees[ix]
		if filter_trust && !worktree.trusted { continue }
		if worktree.templates.len == 0 { continue }
		mut variables := map[string]string{}
		variables['ZED_WORKTREE_ROOT'] = worktree.abs_path.clone()
		if path := worktree.original_repo_path { variables['ZED_MAIN_GIT_WORKTREE'] = path.clone() }
		context := TaskContext{ cwd: worktree.abs_path.clone(), variables: variables }
		jobs << WorktreeJob{workspace.owner.owner.downgrade(), worktree.id, context, worktree.templates.clone()}
	}
	if jobs.len == 0 { return }
	runtime.enqueue_worktrees(jobs)!
}

pub fn run_worktree_job(job WorktreeJob, mut runtime Runtime) ! {
	id_base := 'worktree_setup_${job.worktree_id}'
	for ix in 0 .. job.templates.len {
		if resolved := runtime.resolve_task(&job.templates[ix], &id_base, &job.context) {
			owner := job.workspace.upgrade() or { return error('workspace has been released') }
			workspace := Resource{owner}
			if !runtime.terminal_available(&workspace) { continue }
			status := runtime.spawn(&workspace, resolved.resolved)
			match status.kind {
				.status {
					if !status.status.success {
						message := 'Git worktree setup task failed with status: ${status.status.code}'
						runtime.log_error(&message)
						break
					}
				}
				.error {
					message := 'Git worktree setup task error: ${status.error_message}'
					runtime.log_error(&message)
					break
				}
				.cancelled {}
			}
		}
	}
}
