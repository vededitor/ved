module projecttaskstore

import sync.arc

// platform-dependent warning
pub enum StoreMode {
	noop
	local
	remote
}

// Typed placeholders for the GPUI entities and external provider services.
// Their Arc/Weak wrappers have actual reference-counted ownership, not copied ids.
pub struct Inventory {
pub:
	id u64
}

pub struct GitStore {
pub:
	id u64
}

pub struct LanguageToolchainStore {
pub:
	id u64
}

pub struct ProjectEnvironment {
pub:
	id u64
}

pub struct ProtoClient {
pub:
	id u64
}

pub struct Buffer {
pub:
	remote_id             u64
	worktree_id           ?u64
	language_has_provider bool
}

pub struct BufferStore {
pub:
	buffers map[u64]arc.Arc[Buffer]
}

pub struct Worktree implements IClone {
pub:
	id                  u64
	root_dir            ?string
	visible             bool
	root_entry_exists   bool
	root_is_dir         bool
	absolute_root_entry string
}

pub struct WorktreeStore {
pub:
	worktrees    []Worktree
	fs_available bool
}

pub struct Anchor implements Copy {
pub:
	offset int
}

pub struct ProtoAnchor implements Copy {
pub:
	offset int
	valid  bool = true
}

pub struct Location implements Owned {
pub:
	buffer arc.Arc[Buffer] = arc.new(Buffer{})
	start  Anchor
	end    Anchor
}

pub struct ProtoLocation implements Owned {
pub:
	buffer_id u64
	start     ?ProtoAnchor
	end       ?ProtoAnchor
}

pub struct TaskContextRequest implements Owned {
pub:
	project_id     u64
	location       ?ProtoLocation
	task_variables map[string]string
}

pub struct TaskContext implements IClone {
pub:
	project_env    map[string]string
	cwd            ?string
	task_variables map[string]string
}

pub struct Capture implements IClone {
pub:
	name  string
	value string
}

pub struct Downstream implements Owned {
pub:
	client     arc.Arc[ProtoClient] = arc.new(ProtoClient{})
	project_id u64
}

pub struct TaskStore implements Owned {
	mode            StoreMode
	inventory       arc.Arc[Inventory]              = arc.new(Inventory{})
	buffer_store    arc.Weak[BufferStore]           = empty_buffer_store()
	worktree_store  arc.Arc[WorktreeStore]          = arc.new(WorktreeStore{})
	git_store       arc.Arc[GitStore]               = arc.new(GitStore{})
	toolchain_store arc.Arc[LanguageToolchainStore] = arc.new(LanguageToolchainStore{})
	environment     arc.Arc[ProjectEnvironment]     = arc.new(ProjectEnvironment{})
	upstream_client arc.Arc[ProtoClient]            = arc.new(ProtoClient{})
	project_id      u64
mut:
	downstream []Downstream
}

pub enum SettingsLocationKind {
	global
	worktree
}

pub struct TaskSettingsLocation['a] implements Owned {
pub:
	kind        SettingsLocationKind
	path        &'a string
	worktree_id u64
}

// The missing GPUI scheduler and sibling modules implement these typed calls.
// ContextTask is a move-only pending operation: run_task is its await boundary.
pub interface ContextHost {
mut:
	register_task_context_handler(client &arc.Arc[ProtoClient])
	new_inventory() arc.Arc[Inventory]
	wait_for_remote_buffer(store &arc.Arc[BufferStore], id u64) !arc.Arc[Buffer]
	runnable_captures(buffer &arc.Arc[Buffer], start Anchor, end Anchor) []Capture
	buffer_environment(environment &arc.Arc[ProjectEnvironment], buffer &arc.Arc[Buffer], worktrees &arc.Arc[WorktreeStore]) ?map[string]string
	build_basic_context(captured &map[string]string, fs_available bool, root ?string, location &Location, environment &map[string]string, has_environment bool, worktrees &arc.Arc[WorktreeStore], git &arc.Arc[GitStore], toolchains &arc.Arc[LanguageToolchainStore]) !map[string]string
	build_language_context(captured &map[string]string, fs_available bool, root ?string, location &Location, environment &map[string]string, has_environment bool, toolchains &arc.Arc[LanguageToolchainStore]) !map[string]string
	request_context(client &arc.Arc[ProtoClient], request TaskContextRequest) !TaskContext
	update_file_based_tasks(inventory &arc.Arc[Inventory], kind SettingsLocationKind, path &string, worktree_id u64, json ?string) !
	update_file_based_scenarios(inventory &arc.Arc[Inventory], kind SettingsLocationKind, path &string, worktree_id u64, json ?string) !
	log_error(message string)
}

pub fn init(client ?&arc.Arc[ProtoClient], mut host ContextHost) {
	if value := client { host.register_task_context_handler(value) }
}

pub fn local(buffer_store arc.Weak[BufferStore], worktree_store arc.Arc[WorktreeStore], toolchain_store arc.Arc[LanguageToolchainStore], environment arc.Arc[ProjectEnvironment], git_store arc.Arc[GitStore], mut host ContextHost) TaskStore {
	return TaskStore{ mode: .local, inventory: host.new_inventory(), buffer_store: buffer_store, worktree_store: worktree_store, toolchain_store: toolchain_store, environment: environment, git_store: git_store }
}

pub fn remote(buffer_store arc.Weak[BufferStore], worktree_store arc.Arc[WorktreeStore], toolchain_store arc.Arc[LanguageToolchainStore], upstream_client arc.Arc[ProtoClient], project_id u64, git_store arc.Arc[GitStore], mut host ContextHost) TaskStore {
	return TaskStore{ mode: .remote, inventory: host.new_inventory(), buffer_store: buffer_store, worktree_store: worktree_store, toolchain_store: toolchain_store, upstream_client: upstream_client, project_id: project_id, git_store: git_store }
}

pub fn noop() TaskStore { return TaskStore{} }

pub struct ContextTask implements Owned {
	mode               StoreMode
	captured_variables map[string]string
	location           Location
	worktree_store     arc.Arc[WorktreeStore]          = arc.new(WorktreeStore{})
	git_store          arc.Arc[GitStore]               = arc.new(GitStore{})
	toolchain_store    arc.Arc[LanguageToolchainStore] = arc.new(LanguageToolchainStore{})
	environment        arc.Arc[ProjectEnvironment]     = arc.new(ProjectEnvironment{})
	upstream_client    arc.Arc[ProtoClient]            = arc.new(ProtoClient{})
	project_id         u64
}

pub fn (store &TaskStore) task_context_for_location(captured_variables map[string]string, location Location) ContextTask {
	if store.mode == .noop {
		return ContextTask{ mode: .noop, captured_variables: captured_variables, location: location }
	}
	if store.mode == .local {
		return ContextTask{ mode: .local, captured_variables: captured_variables, location: location, worktree_store: store.worktree_store.clone(), git_store: store.git_store.clone(), toolchain_store: store.toolchain_store.clone(), environment: store.environment.clone() }
	}
	return ContextTask{ mode: .remote, captured_variables: captured_variables, location: location, worktree_store: store.worktree_store.clone(), git_store: store.git_store.clone(), toolchain_store: store.toolchain_store.clone(), upstream_client: store.upstream_client.clone(), project_id: store.project_id }
}

pub struct ContextOutcome implements Owned {
pub:
	context ?TaskContext
}

pub fn run_task(task ContextTask, mut host ContextHost) !ContextOutcome {
	match task.mode {
		.noop { return ContextOutcome{} }
		.local {
			return ContextOutcome{ context: local_task_context_for_location(task, mut host)! }
		}
		.remote {
			return ContextOutcome{ context: remote_task_context_for_location(task, mut host)! }
		}
	}
}

pub fn (store &'a TaskStore) task_inventory['a]() ?&'a arc.Arc[Inventory] {
	if store.mode == .noop { return none }
	return &store.inventory
}

pub fn (mut store TaskStore) shared(remote_id u64, new_downstream_client arc.Arc[ProtoClient]) {
	if store.mode == .local {
		store.downstream = [Downstream{ client: new_downstream_client, project_id: remote_id }]
	}
}

pub fn (mut store TaskStore) unshared() {
	if store.mode == .local { store.downstream.clear() }
}

fn normalized_json(raw ?&string) ?string {
	if value := raw {
		trimmed := value.trim_space()
		if trimmed.len > 0 { return trimmed }
	}
	return none
}

pub fn (store &TaskStore) update_user_tasks['a](location TaskSettingsLocation['a], raw ?&string, mut host ContextHost) ! {
	if store.mode == .noop { return }
	host.update_file_based_tasks(&store.inventory, location.kind, location.path, location.worktree_id, normalized_json(raw))!
}

pub fn (store &TaskStore) update_user_debug_scenarios['a](location TaskSettingsLocation['a], raw ?&string, mut host ContextHost) ! {
	if store.mode == .noop { return }
	host.update_file_based_scenarios(&store.inventory, location.kind, location.path, location.worktree_id, normalized_json(raw))!
}

pub fn handle_task_context_for_location(store &TaskStore, request TaskContextRequest, mut host ContextHost) !TaskContext {
	wire_location := request.location or { return error('no location given for task context handling') }
	if store.mode == .noop { return error('empty task store cannot handle task context requests') }
	buffer_store := store.buffer_store.upgrade() or { return error('no buffer store when handling task context request') }
	if wire_location.buffer_id == 0 {
		return error('cannot handle task context request for invalid buffer id: ${wire_location.buffer_id}')
	}
	start_wire := wire_location.start or { return error('missing task context location start') }
	if !start_wire.valid { return error('missing task context location start') }
	end_wire := wire_location.end or { return error('missing task context location end') }
	if !end_wire.valid { return error('missing task context location end') }
	buffer := if store.mode == .remote {
		host.wait_for_remote_buffer(&buffer_store, wire_location.buffer_id)!
	} else {
		buffers := buffer_store.get()
		if wire_location.buffer_id !in buffers.buffers {
			return error('no local buffer with id ${wire_location.buffer_id}')
		}
		buffers.buffers[wire_location.buffer_id].clone()
	}
	location := Location{ buffer: buffer, start: Anchor{ offset: start_wire.offset }, end: Anchor{ offset: end_wire.offset } }
	mut captured := map[string]string{}
	for name, value in request.task_variables {
		if variable_name_valid(&name) { captured[name] = value.clone() }
	}
	for capture in host.runnable_captures(&location.buffer, location.start, location.end) {
		captured['ZED_CUSTOM_${capture.name}'] = capture.value.clone()
	}
	job := store.task_context_for_location(captured, location)
	context := run_task(job, mut host)!
	return context.context or { TaskContext{} }
}

pub fn local_task_context_for_location(task ContextTask, mut host ContextHost) !TaskContext {
	mut cwd := ?string(none)
	if worktree_id := task.location.buffer.get().worktree_id {
		for tree in task.worktree_store.get().worktrees {
			if tree.id == worktree_id {
				if root := tree.root_dir { cwd = root.clone() }
				break
			}
		}
	}
	project_env_option := host.buffer_environment(&task.environment, &task.location.buffer, &task.worktree_store)
	has_environment := project_env_option != none
	project_env := (project_env_option or { map[string]string{} }).clone()
	mut task_variables := combine_task_variables(&task, task.captured_variables.clone(), &project_env, has_environment, mut host)!
	// Remove all custom entries starting with _, as they're not intended for use by the end user.
	for key in task_variables.keys() {
		if key.starts_with('ZED_CUSTOM__') { task_variables.delete(key) }
	}
	return TaskContext{ project_env: project_env, cwd: cwd, task_variables: task_variables }
}

pub fn remote_task_context_for_location(task ContextTask, mut host ContextHost) !TaskContext {
	// We need to gather a client context, as the headless one may lack certain information (e.g. tree-sitter parsing is disabled there, so symbols are not available).
	empty := map[string]string{}
	mut remote_context := host.build_basic_context(&empty, false, worktree_root(&task.worktree_store, &task.location), &task.location, &empty, false, &task.worktree_store, &task.git_store, &task.toolchain_store) or {
		host.log_error(err.msg())
		map[string]string{}
	}
	for name, value in task.captured_variables { remote_context[name] = value.clone() }
	request := TaskContextRequest{ project_id: task.project_id, location: ProtoLocation{ buffer_id: task.location.buffer.get().remote_id, start: ProtoAnchor{ offset: task.location.start.offset }, end: ProtoAnchor{ offset: task.location.end.offset } }, task_variables: remote_context }
	context := host.request_context(&task.upstream_client, request)!
	mut variables := map[string]string{}
	for name, value in context.task_variables {
		if variable_name_valid(&name) {
			variables[name] = value.clone()
		} else {
			host.log_error('Unknown variable name: ${name}')
		}
	}
	return TaskContext{ cwd: context.cwd, task_variables: variables, project_env: context.project_env }
}

pub fn worktree_root(worktree_store &arc.Arc[WorktreeStore], location &Location) ?string {
	worktree_id := location.buffer.get().worktree_id or { return none }
	for tree in worktree_store.get().worktrees {
		if tree.id == worktree_id {
			if !tree.visible || !tree.root_entry_exists || !tree.root_is_dir { return none }
			return tree.absolute_root_entry.clone()
		}
	}
	return none
}

pub fn combine_task_variables(task &ContextTask, captured_variables map[string]string, project_env &map[string]string, has_environment bool, mut host ContextHost) !map[string]string {
	mut variables := captured_variables.clone()
	baseline := host.build_basic_context(&variables, task.worktree_store.get().fs_available, worktree_root(&task.worktree_store, &task.location), &task.location, project_env, has_environment, &task.worktree_store, &task.git_store, &task.toolchain_store) or { return error('building basic default context: ${err.msg()}') }
	for name, value in baseline { variables[name] = value.clone() }
	if task.location.buffer.get().language_has_provider {
		language := host.build_language_context(&variables, task.worktree_store.get().fs_available, worktree_root(&task.worktree_store, &task.location), &task.location, project_env, has_environment, &task.toolchain_store)!
		for name, value in language { variables[name] = value.clone() }
	}
	return variables
}

// task::VariableName parser adapter; custom captures retain their serialized prefix.
pub fn variable_name_valid(name &string) bool {
	return *name in ['ZED_FILE', 'ZED_FILENAME', 'ZED_RELATIVE_FILE', 'ZED_RELATIVE_DIR', 'ZED_DIRNAME',
		'ZED_STEM', 'ZED_WORKTREE_ROOT', 'ZED_SYMBOL', 'ZED_RUNNABLE_SYMBOL', 'ZED_SELECTED_TEXT',
		'ZED_LANGUAGE', 'ZED_ROW', 'ZED_COLUMN', 'ZED_MAIN_GIT_WORKTREE', 'ZED_GIT_SHA',
		'ZED_GIT_SHA_SHORT', 'ZED_GIT_REPOSITORY_NAME', 'ZED_GIT_REPOSITORY_PATH', 'ZED_GIT_REF'] || name.starts_with('ZED_CUSTOM_')
}

fn empty_buffer_store() arc.Weak[BufferStore] {
	owner := arc.new(BufferStore{})
	return owner.downgrade()
}
