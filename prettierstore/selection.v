// SPDX-License-Identifier: GPL-3.0-or-later
// Pollable translations of source-local selection and default-start futures.
module prettierstore

pub enum DefaultStartStage {
	read
	wait_installation
	done
}

pub struct DefaultStartTask {
mut:
	store        WeakEntity @[required]
	node         Entity     @[required]
	worktree_id  ?u64
	stage        DefaultStartStage
	installation ?InstallationTicket
	result       ?PrettierTask
	state        TaskState
	failure      string
}

pub fn start_default_prettier['a](context &StartContext['a], worktree_id ?u64) DefaultStartTask {
	return DefaultStartTask{ store: context.identity.downgrade(), node: context.node.clone(), worktree_id: worktree_id }
}

fn (mut task DefaultStartTask) failed(message string) TaskState {
	task.failure = message
	task.state = .failed
	task.stage = .done
	task.installation = none
	return .failed
}

fn (mut task DefaultStartTask) finish(result PrettierTask) TaskState {
	task.result = result
	task.state = .ready
	task.stage = .done
	task.installation = none
	return .ready
}

pub fn (task &DefaultStartTask) task_result() ?PrettierTask {
	if result := task.result { return result.clone() }
	return none
}

pub fn (task &DefaultStartTask) error_message() string { return task.failure.clone() }

fn (task &DefaultStartTask) start(store &PrettierStore, mut host Host) PrettierTask {
	context := StartContext{ node: &task.node, languages: &store.languages, identity: &store.identity, config: &store.config }
	return start_prettier(&context, store.config.default_dir.clone(), task.worktree_id, mut host)
}

pub fn (mut task DefaultStartTask) poll(mut store PrettierStore, mut host Host) TaskState {
	if task.state != .pending { return task.state }
	if task.stage == .read {
		if !task.store.matches(&store) {
			return task.failed('PrettierStore was dropped before default prettier start')
		}
		if store.default_prettier.installed {
			if cached := store.default_prettier.instance_value.task_owner() {
				return task.finish(cached)
			}
			result := task.start(&store, mut host)
			attempt := store.default_prettier.instance_value.attempt + 1
			store.default_prettier.instance_value = PrettierInstance{ attempt: attempt, task: result.clone() }
			return task.finish(result)
		}
		task.installation = store.default_prettier.installation_owner()
		if task.installation == none {
			return task.failed('Default prettier is not installed and cannot be started')
		}
		host.log('info', 'Waiting for default prettier to install')
		task.stage = .wait_installation
	}
	mut installation := task.installation_owner() or { return task.failed('Default prettier installation task disappeared') }
	defer { installation.release() }
	result := host.poll_installation(&installation)
	if result.state == .pending { return .pending }
	if !task.store.matches(&store) {
		return task.failed('PrettierStore was dropped while waiting for default installation')
	}
	if result.state == .failed {
		if !store.default_prettier.installed {
			store.default_prettier.installation = none
			store.default_prettier.installation_attempts++
		}
		return task.failed('Cannot start default prettier due to its installation failure: ${result.failure}')
	}
	started := task.start(&store, mut host)
	store.default_prettier.installed = true
	store.default_prettier.installation = none
	store.default_prettier.not_installed_plugins = []string{}
	store.default_prettier.instance_value = PrettierInstance{ task: started.clone() }
	return task.finish(started)
}

pub struct AcquisitionTask {
mut:
	default_task []DefaultStartTask
	result       ?PrettierTask
	state        TaskState
	failure      string
}

pub fn (task &AcquisitionTask) task_result() ?PrettierTask {
	if result := task.result { return result.clone() }
	return none
}

pub fn (task &AcquisitionTask) error_message() string { return task.failure.clone() }

pub fn (mut task AcquisitionTask) poll(mut store PrettierStore, mut host Host) TaskState {
	if task.state != .pending { return task.state }
	if task.default_task.len > 0 {
		state := task.default_task[0].poll(mut store, mut host)
		if state == .pending { return .pending }
		task.failure = task.default_task[0].error_message()
		task.result = task.default_task[0].task_result()
		task.state = state
		task.default_task = []DefaultStartTask{}
		return state
	}
	task.state = .ready
	return .ready
}

pub fn (mut default DefaultPrettier) prettier_task['a](context &StartContext['a], worktree_id ?u64, mut host Host) ?AcquisitionTask {
	if !default.installed {
		return AcquisitionTask{ default_task: [start_default_prettier(context, worktree_id)] }
	}
	return default.instance_value.prettier_task(context, none, worktree_id, mut host)
}

pub fn (mut instance PrettierInstance) prettier_task['a](context &StartContext['a], directory ?string, worktree_id ?u64, mut host Host) ?AcquisitionTask {
	if instance.attempt > context.config.fail_threshold {
		if path := directory {
			host.log('warn', 'Prettier from path ${debug_path(&path)} exceeded launch threshold, not starting')
		} else {
			host.log('warn', 'Default prettier exceeded launch threshold, not starting')
		}
		return none
	}
	if task := instance.task_owner() { return AcquisitionTask{ state: .ready, result: task } }
	if path := directory {
		task := start_prettier(context, path.clone(), worktree_id, mut host)
		instance.attempt++
		instance.task = task.clone()
		return AcquisitionTask{ state: .ready, result: task }
	}
	instance.attempt++
	return AcquisitionTask{ default_task: [start_default_prettier(context, worktree_id)] }
}

fn (mut store PrettierStore) default_task(worktree_id ?u64, mut host Host) ?AcquisitionTask {
	context := StartContext{ node: &store.node, languages: &store.languages, identity: &store.identity, config: &store.config }
	return store.default_prettier.prettier_task(&context, worktree_id, mut host)
}

pub enum SelectionStage {
	locate
	acquire
	done
}

pub struct SelectionTask {
mut:
	store                   WeakEntity @[required]
	node                    Entity     @[required]
	fs                      Entity     @[required]
	worktree_id             ?u64
	request                 ?Entity
	acquisition             []AcquisitionTask
	path                    ?string
	log_acquisition_failure bool
	state                   TaskState
	stage                   SelectionStage
	result                  ?Selection
}

pub fn (selection &Selection) clone() Selection {
	return Selection{ path: selection.selected_path(), task: selection.task.clone() }
}

pub fn (selection &Selection) selected_path() ?string {
	if path := selection.path { return path.clone() }
	return none
}

pub fn (task &SelectionTask) selection() ?Selection {
	if selected := task.result { return selected.clone() }
	return none
}

pub fn (mut store PrettierStore) prettier_instance_for_buffer(buffer &Entity, mut host Host) SelectionTask {
	info := host.buffer_info(buffer)
	mut task := SelectionTask{ store: store.downgrade(), node: store.node.clone(), fs: store.fs.clone() }
	if info.language == none {
		task.state = .ready
		task.stage = .done
		return task
	}
	if file := info.file {
		installed := store.instances.keys()
		task.worktree_id = file.worktree_id
		task.request = host.begin_locate_installation(&store.fs, &installed, &file.absolute_path)
		return task
	}
	if acquisition := store.default_task(none, mut host) { task.acquisition << acquisition }
	task.log_acquisition_failure = true
	task.stage = .acquire
	return task
}

fn (mut task SelectionTask) finish(result ?Selection) TaskState {
	task.result = result
	task.request = none
	task.acquisition = []AcquisitionTask{}
	task.stage = .done
	task.state = .ready
	return .ready
}

pub fn (mut task SelectionTask) poll(mut store PrettierStore, mut host Host) TaskState {
	if task.state != .pending { return task.state }
	if task.stage == .locate {
		mut request := task.request_owner() or { return task.finish(none) }
		defer { request.release() }
		located := host.poll_location(&request)
		if located.state == .pending { return .pending }
		if located.state == .failed {
			host.log('error', 'Failed to determine prettier path for buffer: ${located.failure}')
			return task.finish(none)
		}
		if located.value.kind == .disabled { return task.finish(none) }
		if !task.store.matches(&store) { return task.finish(none) }
		id := task.worktree_id or { return task.finish(none) }
		if located.value.kind == .not_found {
			empty := ''
			store.record_path(id, &empty)
			if acquisition := store.default_task(id, mut host) { task.acquisition << acquisition }
		} else {
			path := located.value.path.clone()
			store.record_path(id, &path)
			task.path = path.clone()
			if mut instance := store.instance_owner(&path) {
				context := StartContext{ node: &task.node, languages: &store.languages, identity: &store.identity, config: &store.config }
				if acquisition := instance.prettier_task(&context, path.clone(), id, mut host) {
					task.acquisition << acquisition
				}
				store.instances[path] = instance
			}
			if task.acquisition.len > 0 {
				host.log('debug', 'Found already started prettier in ${debug_path(&path)}')
				task.log_acquisition_failure = true
			} else {
				host.log('info', 'Found prettier in ${debug_path(&path)}, starting.')
				started := task.start(&store, path.clone(), id, mut host)
				store.instances[path] = PrettierInstance{ task: started.clone() }
				return task.finish(Selection{ path: path, task: started })
			}
		}
		task.request = none
		task.stage = .acquire
	}
	mut result := ?PrettierTask(none)
	if task.acquisition.len > 0 {
		state := task.acquisition[0].poll(mut store, mut host)
		if state == .pending { return .pending }
		if state == .failed && task.log_acquisition_failure {
			host.log('error', task.acquisition[0].error_message())
		}
		result = task.acquisition[0].task_result()
	}
	task.acquisition = []AcquisitionTask{}
	started := result or { return task.finish(none) }
	return task.finish(Selection{ path: task.selected_path(), task: started })
}

pub struct IgnoreTask {
mut:
	store       WeakEntity @[required]
	fs          Entity     @[required]
	worktree_id ?u64
	request     ?Entity
	state       TaskState
	result      ?string
}

pub fn (mut store PrettierStore) prettier_ignore_for_buffer(buffer &Entity, mut host Host) IgnoreTask {
	info := host.buffer_info(buffer)
	mut task := IgnoreTask{ store: store.downgrade(), fs: store.fs.clone() }
	if info.language == none {
		task.state = .ready
		return task
	}
	file := info.file or {
		task.state = .ready
		return task
	}
	cached := store.ignores_for_worktree(file.worktree_id)
	task.worktree_id = file.worktree_id
	task.request = host.begin_locate_ignore(&store.fs, &cached, &file.absolute_path)
	return task
}

pub fn (task &IgnoreTask) ignore_directory() ?string {
	if path := task.result { return path.clone() }
	return none
}

fn (mut task IgnoreTask) finish(result ?string) TaskState {
	task.result = result
	task.request = none
	task.state = .ready
	return .ready
}

pub fn (mut task IgnoreTask) poll(mut store PrettierStore, mut host Host) TaskState {
	if task.state != .pending { return task.state }
	mut request := task.request_owner() or { return task.finish(none) }
	defer { request.release() }
	result := host.poll_location(&request)
	if result.state == .pending { return .pending }
	if result.state == .failed {
		host.log('error', 'Failed to determine prettier ignore path for buffer: ${result.failure}')
		return task.finish(none)
	}
	if result.value.kind != .found { return task.finish(none) }
	path := result.value.path.clone()
	host.log('debug', 'Found prettier ignore in ${debug_path(&path)}')
	if task.store.matches(&store) {
		if id := task.worktree_id {
			mut cached := store.ignores_for_worktree(id)
			add_unique(mut cached, &path)
			store.ignores_per_worktree[id] = cached
		}
	}
	return task.finish(path)
}

fn (value &SelectionTask) request_owner() ?Entity {
	if request := value.request { return request.clone() }
	return none
}

fn (value &IgnoreTask) request_owner() ?Entity {
	if request := value.request { return request.clone() }
	return none
}

fn (task &DefaultStartTask) installation_owner() ?InstallationTicket {
	if installation := task.installation { return installation.clone() }
	return none
}

fn (task &SelectionTask) start(store &PrettierStore, path string, id u64, mut host Host) PrettierTask {
	context := StartContext{ node: &task.node, languages: &store.languages, identity: &store.identity, config: &store.config }
	return start_prettier(&context, path, id, mut host)
}

fn (task &SelectionTask) selected_path() ?string {
	if path := task.path { return path.clone() }
	return none
}

// GPUI's scheduler uses these entry points when the captured WeakEntity can no
// longer resolve to a live store. No replacement store or strong owner is needed.
pub fn (mut task DefaultStartTask) poll_orphaned(mut host Host) TaskState {
	if task.state != .pending { return task.state }
	if task.stage == .wait_installation {
		mut installation := task.installation_owner() or { return task.failed('PrettierStore was dropped while waiting for default installation') }
		defer { installation.release() }
		if host.poll_installation(&installation).state == .pending { return .pending }
	}
	return task.failed('PrettierStore was dropped before default prettier start')
}

pub fn (mut task AcquisitionTask) poll_orphaned(mut host Host) TaskState {
	if task.state != .pending { return task.state }
	if task.default_task.len > 0 {
		state := task.default_task[0].poll_orphaned(mut host)
		if state == .pending { return .pending }
		task.failure = task.default_task[0].error_message()
		task.result = task.default_task[0].task_result()
		task.state = state
		task.default_task = []DefaultStartTask{}
		return state
	}
	task.state = .ready
	return .ready
}

pub fn (mut task SelectionTask) poll_orphaned(mut host Host) TaskState {
	if task.state != .pending { return task.state }
	if task.stage == .locate {
		mut request := task.request_owner() or { return task.finish(none) }
		defer { request.release() }
		located := host.poll_location(&request)
		if located.state == .pending { return .pending }
		if located.state == .failed {
			host.log('error', 'Failed to determine prettier path for buffer: ${located.failure}')
		}
		return task.finish(none)
	}
	mut result := ?PrettierTask(none)
	if task.acquisition.len > 0 {
		state := task.acquisition[0].poll_orphaned(mut host)
		if state == .pending { return .pending }
		if state == .failed && task.log_acquisition_failure {
			host.log('error', task.acquisition[0].error_message())
		}
		result = task.acquisition[0].task_result()
	}
	task.acquisition = []AcquisitionTask{}
	started := result or { return task.finish(none) }
	return task.finish(Selection{ path: task.selected_path(), task: started })
}

pub fn (mut task IgnoreTask) poll_orphaned(mut host Host) TaskState {
	if task.state != .pending { return task.state }
	mut request := task.request_owner() or { return task.finish(none) }
	defer { request.release() }
	located := host.poll_location(&request)
	if located.state == .pending { return .pending }
	if located.state == .failed {
		host.log('error', 'Failed to determine prettier ignore path for buffer: ${located.failure}')
		return task.finish(none)
	}
	if located.value.kind != .found { return task.finish(none) }
	host.log('debug', 'Found prettier ignore in ${debug_path(&located.value.path)}')
	return task.finish(located.value.path.clone())
}
