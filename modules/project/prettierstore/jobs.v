// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/project/src/prettier_store.rs.
module prettierstore

import sync.arc

pub struct RemovalJob {
mut:
	store       WeakEntity @[required]
	server_task ServerTask
	state       TaskState
}

pub fn (mut job RemovalJob) poll(mut host Host) TaskState {
	if job.state != .pending { return job.state }
	if job.server_task.poll(mut host) == .pending { return .pending }
	if mut server := job.server_task.server_result() {
		defer { server.release() }
		mut identity := job.store.upgrade() or {
			job.state = .ready
			return .ready
		}
		defer { identity.release() }
		host.emit(&identity, StoreEvent{ kind: .removed, server_id: server.server_id })
	}
	job.state = .ready
	return .ready
}

pub struct CacheClearJob {
mut:
	task        PrettierTask @[required]
	worktree_id u64
	path        ?string
	timeout_ms  i64
	prettier    ?arc.Arc[Prettier]
	request     ?Entity
	state       TaskState
}

pub fn (mut job CacheClearJob) poll(mut host Host) TaskState {
	if job.state != .pending { return job.state }
	if job.request == none {
		mut result := job.task.poll_result(mut host)
		defer { result.release() }
		if result.state == .pending { return .pending }
		if result.state == .failed {
			if path := job.path {
				host.log('error', 'Failed to clear prettier ${debug_path(&path)} cache for worktree ${job.worktree_id} on prettier settings update: ${result.failure}')
			} else {
				host.log('error', 'Failed to clear default prettier cache for worktree ${job.worktree_id} on prettier settings update: ${result.failure}')
			}
			job.state = .ready
			return .ready
		}
		mut prettier := result.prettier() or {
			job.state = .ready
			return .ready
		}
		defer { prettier.drop() }
		job.request = host.begin_clear_cache(prettier.get(), job.timeout_ms)
		job.prettier = prettier.clone()
	}
	mut request := job.request_owner() or {
		job.state = .ready
		return .ready
	}
	defer { request.release() }
	result := host.poll_void(&request)
	if result.state == .pending { return .pending }
	if result.state == .failed { host.log('error', result.failure.clone()) }
	job.request = none
	job.prettier = none
	job.state = .ready
	return .ready
}

pub fn (store &PrettierStore) update_prettier_settings(worktree_id u64, changes &[]ChangedPath, mut host Host) {
	mut changed := ?string(none)
	for change in *changes {
		if change.change == .loaded || 'node_modules' in change.path.split('/') { continue }
		if change.path in store.config.config_file_names {
			changed = change.path.clone()
			break
		}
	}
	path := changed or { return }
	host.log('info', 'Prettier config file ${debug_path(&path)} changed, reloading prettier instances for worktree ${worktree_id}')
	timeout := host.request_timeout_ms()
	paths := store.paths_for_worktree(worktree_id)
	for prettier_path in paths {
		if prettier_path.len == 0 { continue }
		if mut instance := store.instance_owner(&prettier_path) {
			defer { instance.release() }
			if task := instance.task_owner() {
				host.queue_cache_clear(CacheClearJob{ task: task, worktree_id: worktree_id, path: prettier_path.clone(), timeout_ms: timeout })
			}
		}
	}
	if store.default_prettier.installed {
		if task := store.default_prettier.instance_value.task_owner() {
			host.queue_cache_clear(CacheClearJob{ task: task, worktree_id: worktree_id, timeout_ms: timeout })
		}
	}
}

pub enum InstallationStage {
	delay
	locate
	check_wrapper
	previous
	prepare
	packages
	save
	apply
	done
}

pub struct InstallationJob {
mut:
	ticket         InstallationTicket @[required]
	previous       ?InstallationTicket
	store          WeakEntity @[required]
	node           Entity     @[required]
	fs             Entity     @[required]
	worktree_store Entity     @[required]
	config         Configuration
	worktree_id    ?u64
	plugins        []string
	attempt        uint
	needs_install  bool
	request        ?Entity
	wrapper        []ShouldWriteTask
	packages       []PackageTask
	save           []SaveTask
	stage          InstallationStage
	state          TaskState
	failure        string
}

pub fn (mut store PrettierStore) install_default_prettier(worktree_id ?u64, plugins []string, mut host Host) {
	$if test_support ? {
		extend_unique(mut store.default_prettier.installed_plugins, &plugins)
		store.default_prettier.installed = true
		store.default_prettier.instance_value = PrettierInstance{}
		store.default_prettier.installation = none
		return
	}
	mut new_plugins := without_installed(&plugins, &store.default_prettier.installed_plugins)
	mut attempt := uint(0)
	mut previous := ?InstallationTicket(none)
	if !store.default_prettier.installed {
		attempt = store.default_prettier.installation_attempts
		if attempt > store.config.fail_threshold {
			store.default_prettier.installation = none
			host.log('warn', 'Default prettier installation had failed ${attempt} times, not attempting again')
			return
		}
		extend_unique(mut new_plugins, &store.default_prettier.not_installed_plugins)
		previous = store.default_prettier.installation_owner()
	} else if new_plugins.len == 0 {
		return
	}
	ticket := InstallationTicket{ request: host.resource('installation_task') }
	job := InstallationJob{
		ticket:         ticket.clone()
		previous:       previous
		store:          store.downgrade()
		node:           store.node.clone()
		fs:             store.fs.clone()
		worktree_store: store.worktree_store.clone()
		config:         store.config.clone()
		worktree_id:    worktree_id
		plugins:        new_plugins.clone()
		attempt:        attempt
		request:        host.begin_delay_ms(30)
	}
	store.default_prettier.installed = false
	store.default_prettier.installation_attempts = attempt
	store.default_prettier.installation = ticket
	store.default_prettier.not_installed_plugins = new_plugins
	store.default_prettier.instance_value = PrettierInstance{}
	host.queue_installation(job)
}

pub fn (job &InstallationJob) ticket_id() u64 { return job.ticket.id() }

pub fn (job &InstallationJob) error_message() string { return job.failure.clone() }

fn (mut job InstallationJob) finish(state TaskState, message string, mut host Host) TaskState {
	job.state = state
	job.failure = message
	job.stage = .done
	job.request = none
	job.wrapper = []ShouldWriteTask{}
	job.packages = []PackageTask{}
	job.save = []SaveTask{}
	job.previous = none
	host.finish_installation(&job.ticket, if state == .failed {
		?string(job.failure.clone())
	} else {
		none
	})
	return state
}

fn (mut job InstallationJob) lost(mut host Host) TaskState {
	return job.finish(.failed, 'PrettierStore was dropped during installation', mut host)
}

pub fn (mut job InstallationJob) poll(mut store PrettierStore, mut host Host) TaskState {
	if job.state != .pending { return job.state }
	if job.stage == .delay {
		mut request := job.request_owner() or { return job.finish(.failed, 'installation delay request missing', mut host) }
		defer { request.release() }
		result := host.poll_void(&request)
		if result.state == .pending { return .pending }
		if result.state == .failed { return job.finish(.failed, result.failure.clone(), mut host) }
		if !job.store.matches(&store) { return job.lost(mut host) }
		mut locate_from := ?string(none)
		if id := job.worktree_id { locate_from = host.worktree_path(&store.worktree_store, id) }
		if path := locate_from {
			installed := store.instances.keys()
			job.request = host.begin_locate_installation(&job.fs, &installed, &path)
			job.stage = .locate
		} else {
			job.request = none
			job.wrapper << should_write_prettier_server_file(&job.fs, &job.config, mut host)
			job.stage = .check_wrapper
		}
	}
	if job.stage == .locate {
		mut request := job.request_owner() or { return job.finish(.failed, 'installation locate request missing', mut host) }
		defer { request.release() }
		result := host.poll_location(&request)
		if result.state == .pending { return .pending }
		if result.state == .failed {
			return job.finish(.failed, 'locate prettier installation: ${result.failure}', mut host)
		}
		if result.value.kind == .disabled { return job.finish(.ready, '', mut host) }
		if result.value.kind == .found { job.plugins = []string{} }
		job.request = none
		job.wrapper << should_write_prettier_server_file(&job.fs, &job.config, mut host)
		job.stage = .check_wrapper
	}
	if job.stage == .check_wrapper {
		if job.wrapper.len > 0 {
			if job.wrapper[0].poll(mut host) == .pending { return .pending }
			job.needs_install = job.wrapper[0].should_write()
		}
		job.wrapper = []ShouldWriteTask{}
		job.stage = .previous
	}
	if job.stage == .previous {
		if mut previous := job.previous_owner() {
			defer { previous.release() }
			result := host.poll_installation(&previous)
			if result.state == .pending { return .pending }
			if result.state == .failed {
				host.log('error', 'Failed to install default prettier: ${result.failure}')
				if !job.store.matches(&store) { return job.lost(mut host) }
				if !store.default_prettier.installed {
					store.default_prettier.installation_attempts++
					extend_unique(mut job.plugins, &store.default_prettier.not_installed_plugins)
					job.attempt = store.default_prettier.installation_attempts
					job.needs_install = true
				}
			}
		}
		job.previous = none
		job.stage = .prepare
	}
	if job.stage == .prepare {
		if !job.store.matches(&store) { return job.lost(mut host) }
		if job.attempt > job.config.fail_threshold {
			if !store.default_prettier.installed { store.default_prettier.installation = none }
			host.log('warn', 'Default prettier installation had failed ${job.attempt} times, not attempting again')
			return job.finish(.ready, '', mut host)
		}
		job.plugins = without_installed(&job.plugins, &store.default_prettier.installed_plugins)
		if !store.default_prettier.installed {
			store.default_prettier.not_installed_plugins = without_installed(&store.default_prettier.not_installed_plugins, &store.default_prettier.installed_plugins)
			extend_unique(mut store.default_prettier.not_installed_plugins, &job.plugins)
		}
		job.needs_install = job.needs_install || job.plugins.len > 0
		if job.needs_install {
			host.log('info', 'Initializing default prettier with plugins ${job.plugins}')
			job.packages << install_prettier_packages(&job.fs, &job.plugins, &job.node, &job.config, mut host)
			job.stage = .packages
		} else {
			job.stage = .apply
		}
	}
	if job.stage == .packages {
		mut failure := ?string(none)
		if job.packages.len > 0 {
			state := job.packages[0].poll(mut host)
			if state == .pending { return .pending }
			if state == .failed { failure = job.packages[0].error_message() }
		}
		job.packages = []PackageTask{}
		if message := failure {
			return job.finish(.failed, 'prettier & plugins install: ${message}', mut host)
		}
		// Save the server file last, so the reinstall need could be determined by the absence of the file.
		job.save << save_prettier_server_file(&job.fs, &job.config, mut host)
		job.stage = .save
	}
	if job.stage == .save {
		mut failure := ?string(none)
		if job.save.len > 0 {
			state := job.save[0].poll(mut host)
			if state == .pending { return .pending }
			if state == .failed { failure = job.save[0].error_message() }
		}
		job.save = []SaveTask{}
		if message := failure {
			return job.finish(.failed, 'prettier & plugins install: ${message}', mut host)
		}
		host.log('info', 'Initialized default prettier with plugins: ${job.plugins}')
		job.stage = .apply
	}
	if !job.store.matches(&store) { return job.lost(mut host) }
	if job.needs_install || !store.default_prettier.installed {
		store.default_prettier.installed = true
		store.default_prettier.installation = none
		store.default_prettier.not_installed_plugins = []string{}
		store.default_prettier.instance_value = PrettierInstance{}
		if job.needs_install {
			extend_unique(mut store.default_prettier.installed_plugins, &job.plugins)
		}
	}
	return job.finish(.ready, '', mut host)
}

fn (value &CacheClearJob) request_owner() ?Entity {
	if request := value.request { return request.clone() }
	return none
}

fn (value &InstallationJob) request_owner() ?Entity {
	if request := value.request { return request.clone() }
	return none
}

fn (job &InstallationJob) previous_owner() ?InstallationTicket {
	if previous := job.previous { return previous.clone() }
	return none
}

pub fn (mut job InstallationJob) poll_orphaned(mut host Host) TaskState {
	if job.state != .pending { return job.state }
	if job.stage == .delay {
		mut request := job.request_owner() or { return job.lost(mut host) }
		defer { request.release() }
		if host.poll_void(&request).state == .pending { return .pending }
		return job.lost(mut host)
	}
	if job.stage == .locate {
		mut request := job.request_owner() or { return job.lost(mut host) }
		defer { request.release() }
		located := host.poll_location(&request)
		if located.state == .pending { return .pending }
		if located.state == .failed {
			return job.finish(.failed, 'locate prettier installation: ${located.failure}', mut host)
		}
		if located.value.kind == .disabled { return job.finish(.ready, '', mut host) }
		if located.value.kind == .found { job.plugins = []string{} }
		job.request = none
		job.wrapper << should_write_prettier_server_file(&job.fs, &job.config, mut host)
		job.stage = .check_wrapper
	}
	if job.stage == .check_wrapper {
		if job.wrapper.len > 0 {
			if job.wrapper[0].poll(mut host) == .pending { return .pending }
			job.needs_install = job.wrapper[0].should_write()
		}
		job.wrapper = []ShouldWriteTask{}
		job.stage = .previous
	}
	if job.stage == .previous {
		if mut previous := job.previous_owner() {
			defer { previous.release() }
			result := host.poll_installation(&previous)
			if result.state == .pending { return .pending }
			if result.state == .failed {
				host.log('error', 'Failed to install default prettier: ${result.failure}')
			}
		}
		return job.lost(mut host)
	}
	if job.stage == .prepare || job.stage == .apply { return job.lost(mut host) }
	if job.stage == .packages {
		mut failure := ?string(none)
		if job.packages.len > 0 {
			state := job.packages[0].poll(mut host)
			if state == .pending { return .pending }
			if state == .failed { failure = job.packages[0].error_message() }
		}
		job.packages = []PackageTask{}
		if message := failure {
			return job.finish(.failed, 'prettier & plugins install: ${message}', mut host)
		}
		job.save << save_prettier_server_file(&job.fs, &job.config, mut host)
		job.stage = .save
	}
	if job.stage == .save {
		mut failure := ?string(none)
		if job.save.len > 0 {
			state := job.save[0].poll(mut host)
			if state == .pending { return .pending }
			if state == .failed { failure = job.save[0].error_message() }
		}
		job.save = []SaveTask{}
		if message := failure {
			return job.finish(.failed, 'prettier & plugins install: ${message}', mut host)
		}
		host.log('info', 'Initialized default prettier with plugins: ${job.plugins}')
	}
	return job.lost(mut host)
}
