// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/project/src/prettier_store.rs.
module prettierstore

import sync.arc

pub struct PrettierStore {
mut:
	identity         Entity @[required]
	node             Entity @[required]
	fs               Entity @[required]
	languages        Entity @[required]
	worktree_store   Entity @[required]
	config           Configuration
	default_prettier DefaultPrettier
	// Empty paths are the None/default set entry; installations are absolute.
	prettiers_per_worktree map[u64][]string
	ignores_per_worktree   map[u64][]string
	instances              map[string]PrettierInstance
}

pub fn new_store(node Entity, fs Entity, languages Entity, worktree_store Entity, config Configuration, mut host Host) PrettierStore {
	return PrettierStore{
		identity:         host.resource('prettier_store')
		node:             node
		fs:               fs
		languages:        languages
		worktree_store:   worktree_store
		config:           config
		default_prettier: default_prettier()
	}
}

pub fn default_prettier() DefaultPrettier { return DefaultPrettier{} }

pub fn (store &PrettierStore) downgrade() WeakEntity { return store.identity.downgrade() }

pub fn (store &PrettierStore) default_installed() bool { return store.default_prettier.installed }

pub fn (store &PrettierStore) installed_plugins() []string {
	return store.default_prettier.installed_plugins.clone()
}

fn (store &'a PrettierStore) start_context['a]() StartContext['a] {
	return StartContext['a]{ node: &store.node, languages: &store.languages, identity: &store.identity, config: &store.config }
}

fn (weak &WeakEntity) matches(store &PrettierStore) bool {
	mut owner := weak.upgrade() or { return false }
	defer { owner.release() }
	return owner.id() == store.identity.id()
}

fn (mut store PrettierStore) record_path(worktree_id u64, path &string) {
	mut paths := store.paths_for_worktree(worktree_id)
	add_unique(mut paths, path)
	store.prettiers_per_worktree[worktree_id] = paths
}

pub fn (mut store PrettierStore) remove_worktree(id u64, mut host Host) {
	store.ignores_per_worktree.delete(id)
	paths := store.paths_for_worktree(id)
	store.prettiers_per_worktree.delete(id)
	for path in paths {
		if path.len == 0 { continue }
		if mut instance := store.instance_owner(&path) {
			defer { instance.release() }
			server := instance.server()
			store.instances.delete(path)
			host.queue_removal(RemovalJob{ store: store.downgrade(), server_task: server })
		}
	}
}

pub fn start_prettier['a](context &StartContext['a], directory string, worktree_id ?u64, mut host Host) PrettierTask {
	timeout := host.request_timeout_ms()
	host.log('info', 'Starting prettier at path ${debug_path(&directory)}')
	server_id := host.next_server_id(context.languages)
	request := host.start_prettier(server_id, &directory, context.node, timeout)
	task := PrettierTask{
		request:     request
		node:        context.node.clone()
		store:       context.identity.downgrade()
		registered:  arc.new_atomic(false)
		directory:   directory
		worktree_id: worktree_id
		server_id:   server_id
	}
	host.attach_start_observer(&task.request, StartObserver{
		request:     task.request.downgrade()
		store:       task.store.clone()
		registered:  task.registered.clone()
		worktree_id: worktree_id
		server_id:   server_id
	})
	return task
}

pub fn (task &PrettierTask) poll_result(mut host Host) StartPoll {
	mut result := host.poll_start(&task.request)
	defer { result.release() }
	if result.state == .failed {
		return StartPoll{ state: .failed, failure: 'default prettier spawn: ${result.failure}' }
	}
	if result.state == .pending { return StartPoll{} }
	mut prettier := result.prettier() or { return StartPoll{ state: .failed, failure: 'default prettier spawn: missing result' } }
	defer { prettier.drop() }
	return StartPoll{ state: .ready, value: prettier.clone() }
}

pub fn (observer &StartObserver) completed(store &PrettierStore, result &Prettier, mut host Host) {
	mut request := observer.request.upgrade() or { return }
	defer { request.release() }
	if observer.registered.compare_and_swap(false, true) {
		register_new_prettier(&observer.store, store, result, observer.worktree_id, observer.server_id, mut host)
	}
}

pub fn register_new_prettier(weak &WeakEntity, store &PrettierStore, prettier &Prettier, worktree_id ?u64, server_id u64, mut host Host) {
	host.log('info', if prettier.is_default {
		'Started default prettier in ${debug_path(&prettier.directory)}'
	} else {
		'Started prettier in ${debug_path(&prettier.directory)}'
	})
	mut server := prettier.server_owner() or { return }
	defer { server.release() }
	if !weak.matches(store) { return }
	mut name := 'prettier (default)'.to_owned()
	if !prettier.is_default {
		mut worktree_path := ?string(none)
		if id := worktree_id { worktree_path = host.worktree_path(&store.worktree_store, id) }
		if path := worktree_path {
			normalized := native_path_separators(&path).trim_right('/')
			directory := native_path_separators(&prettier.directory).trim_right('/')
			if directory == normalized {
				name = 'prettier (${native_file_name(&normalized)})'
			} else {
				prefix := normalized + '/'
				display := if directory.starts_with(prefix) {
					directory[prefix.len..]
				} else {
					prettier.directory.clone()
				}
				name = 'prettier (${display})'
			}
		} else {
			name = 'prettier (${prettier.directory})'
		}
	}
	host.emit(&store.identity, StoreEvent{ kind: .added, server_id: server_id, name: name, server: server.clone() })
}

pub fn (default &'a DefaultPrettier) instance['a]() ?InstanceView['a] {
	if default.installed {
		return InstanceView['a]{ source: default, selected: [&default.instance_value] }
	}
	return none
}

pub fn prettier_plugins_for_language['a](settings &'a LanguageSettings) ?PluginsView['a] {
	if Formatter.prettier in settings.formatters || Formatter.auto in settings.formatters {
		return PluginsView['a]{ settings: settings, selected: [&settings.prettier_plugins] }
	}
	return none
}

pub struct ServerTask {
mut:
	task   ?PrettierTask
	state  TaskState
	result ?LanguageServer
}

pub fn (instance &PrettierInstance) server() ServerTask {
	return ServerTask{ task: instance.task_owner() }
}

pub fn (task &ServerTask) server_result() ?LanguageServer {
	if server := task.result { return server.clone() }
	return none
}

pub fn (mut task ServerTask) poll(mut host Host) TaskState {
	if task.state != .pending { return task.state }
	mut start := task.task_owner() or {
		task.state = .ready
		return .ready
	}
	defer { start.release() }
	mut result := start.poll_result(mut host)
	defer { result.release() }
	if result.state == .pending { return .pending }
	if result.state == .ready {
		mut prettier := result.prettier() or {
			task.state = .ready
			task.task = none
			return .ready
		}
		defer { prettier.drop() }
		if mut server := prettier.get().server_owner() {
			task.result = server.clone()
			server.release()
		}
	}
	task.state = .ready
	task.task = none
	return .ready
}

fn (task &ServerTask) task_owner() ?PrettierTask {
	if start := task.task { return start.clone() }
	return none
}

fn (store &PrettierStore) paths_for_worktree(id u64) []string {
	if paths := store.prettiers_per_worktree[id] { return paths.clone() }
	return []string{}
}

fn (store &PrettierStore) ignores_for_worktree(id u64) []string {
	if paths := store.ignores_per_worktree[id] { return paths.clone() }
	return []string{}
}

fn (store &PrettierStore) instance_owner(path &string) ?PrettierInstance {
	if instance := store.instances[*path] { return instance.clone() }
	return none
}

pub fn (observer &StartObserver) completed_orphaned(result &Prettier, mut host Host) {
	mut request := observer.request.upgrade() or { return }
	defer { request.release() }
	if observer.registered.compare_and_swap(false, true) {
		host.log('info', if result.is_default {
			'Started default prettier in ${debug_path(&result.directory)}'
		} else {
			'Started prettier in ${debug_path(&result.directory)}'
		})
	}
}

fn native_path_separators(path &string) string {
	$if windows {
		return path.replace('\\', '/')
	}
	return path.clone()
}

fn native_file_name(normalized &string) string {
	$if windows {
		if normalized.len == 2 && normalized[1] == `:` { return '' }
		if normalized.starts_with('//') {
			parts := normalized[2..].split('/')
			if parts.len <= 2 { return '' }
			if parts.len == 4 && parts[0] == '?' && parts[1].to_upper() == 'UNC' { return '' }
		}
	}
	return normalized.all_after_last('/')
}
