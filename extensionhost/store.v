// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

import sync
import sync.arc
import encoding.utf8

pub struct StoreConfig implements IClone {
pub:
	extensions_dir string
	build_dir      ?string
	channel        ReleaseChannel
	path_style     PathStyle
	settings       Settings
}

enum JobKind {
	fetch
	install
	uninstall
	install_dev
	rebuild_dev
	upgrade_list
	rebuild_index
	update_extensions
	prepare_remote
	plugin_language
	remote_sync
}

struct WorkJob implements Owned, Drop {
mut:
	kind        JobKind
	ticket      Task
	run         Runner
	detached    bool
	id          string
	version     string
	path        string
	url         string
	query       []Pair
	operation   ExtensionOperation
	updates     bool
	index       ExtensionIndex
	old_index   ExtensionIndex
	modified    map[string]bool
	extensions  []ExtensionMetadata
	query_files ?[]string
	dev         bool
	client_id   u64
	closed      bool
}

struct ReloadMessage implements IClone {
	extension ?string
}

enum ReloadPhase {
	idle
	rebuilding
	loading
}

pub struct ExtensionStore implements Owned, Drop {
pub:
	dependencies  Dependencies
	installed_dir string
	staging_dir   string
	work_dir      string
	build_dir     string
	index_path    string
	path_style    PathStyle
	channel       ReleaseChannel
pub mut:
	extension_index ExtensionIndex
	settings        Settings
mut:
	operations              map[string]ExtensionOperation
	modified_extensions     map[string]bool
	reload_waiters          []Task
	reload_messages         []ReloadMessage
	reload_phase            ReloadPhase
	reload_deadline         u64
	reload_changed          bool
	serial_load             []Task
	initial_index_load      Task
	initial_actions_started bool
	jobs                    []WorkJob
	watchers                []NativeOperation
	wasm_extensions         []LoadedWasm
	remote_clients          map[u64]RemoteClientState
	closed                  bool
}

struct LoadedWasm implements Owned, IClone, Drop {
	manifest arc.Arc[Manifest]
	resource Service
}

pub fn new_store(config StoreConfig, dependencies Dependencies, host &Host) !ExtensionStore {
	style := config.path_style
	work := child(&config.extensions_dir, 'work', style)
	build := copy_option((&config).build_dir) or { child(&config.extensions_dir, 'build', style) }
	installed := child(&config.extensions_dir, 'installed', style)
	staging := child(&config.extensions_dir, 'staging', style)
	index_path := child(&config.extensions_dir, 'index.json', style)
	// Builder/WasmHost construction belongs to the external sibling modules.
	_ = block_native(host, &dependencies, [NativeRequest{ kind: .initialize_services, path: work.clone(), other_path: build.clone() }])!
	startup := block_native(host, &dependencies, [
		NativeRequest{ kind: .load_file, path: index_path.clone() },
		NativeRequest{ kind: .metadata, path: index_path.clone() },
		NativeRequest{ kind: .metadata, path: installed.clone() },
	])!
	if startup.len != 3 { return error('extensionhost: startup join returned wrong arity') }
	mut index := ExtensionIndex{}
	mut rebuild := true
	if startup[0].failure.len == 0 {
		parsed := block_native(host, &dependencies, [NativeRequest{ kind: .parse_index, text: startup[0].text.clone() }])!
		if parsed.len != 1 { return error('extensionhost: index parser returned wrong arity') }
		if parsed[0].failure.len == 0 {
			index = parsed[0].index.clone()
			if startup[1].failure.len == 0 && startup[2].failure.len == 0 {
				if index_metadata := copy_option(startup[1].metadata) {
					if installed_metadata := copy_option(startup[2].metadata) {
						if index_metadata.mtime > installed_metadata.mtime { rebuild = false }
					}
				}
			}
		} else {
			host.log(&parsed[0].failure)
		}
	}
	mut store := ExtensionStore{ dependencies: dependencies, installed_dir: installed, staging_dir: staging, work_dir: work, build_dir: build, index_path: index_path, path_style: style, channel: config.channel, settings: config.settings.clone(), initial_index_load: ready_task(Outcome{}) }
	load := store.extensions_updated(index, host)
	store.serial_load = [load]
	store.reload_phase = .loading
	if rebuild { store.initial_index_load = store.reload(none, host) }
	if watcher := host.begin(&store.dependencies, NativeRequest{ kind: .watch_directory, path: store.installed_dir.clone(), latency_ms: fs_watch_latency_ms }) {
		store.watchers = [watcher]
	} else {
		message := err.msg()
		host.log(&message)
	}
	return store
}

fn (mut store ExtensionStore) spawn(job WorkJob) Task {
	ticket := job.ticket.clone()
	store.jobs << job
	return ticket
}

fn (store &ExtensionStore) job(kind JobKind) WorkJob {
	return WorkJob{ kind: kind, ticket: pending_task(), run: Runner{ dependencies: store.dependencies.clone() } }
}

pub fn (mut store ExtensionStore) reload(modified ?string, host &Host) Task {
	task := pending_task()
	store.reload_waiters << task.clone()
	store.reload_messages << ReloadMessage{ extension: modified }
	host.emit(Event{ kind: .started_reloading })
	return task
}

pub fn (store &ExtensionStore) extensions_dir() string { return store.installed_dir.clone() }

pub fn (store &'a ExtensionStore) outstanding_operations['a]() &'a map[string]ExtensionOperation {
	return &store.operations
}

pub fn (store &'a ExtensionStore) installed_extensions['a]() &'a map[string]ExtensionIndexEntry {
	return &store.extension_index.extensions
}

pub fn (store &ExtensionStore) extension_status(id &string) ExtensionStatus {
	if operation := store.operations[*id] {
		return ExtensionStatus{
			kind: match operation {
				.install { .installing }
				.upgrade { .upgrading }
				.remove { .removing }
			}
		}
	}
	if value := store.extension_index.extensions[*id] {
		return ExtensionStatus{ kind: .installed, version: value.manifest.get().version.clone() }
	}
	return ExtensionStatus{}
}

pub fn (store &ExtensionStore) is_dev_extension(id &string) bool {
	if value := store.extension_index.extensions[*id] { return value.dev }
	return false
}

pub fn (store &ExtensionStore) dev_extensions() []arc.Arc[Manifest] {
	mut values := []arc.Arc[Manifest]{}
	for id in sorted_extension_ids(&store.extension_index) {
		if store.extension_index.extensions[id].dev {
			values << store.extension_index.extensions[id].manifest.clone()
		}
	}
	return values
}

pub fn (store &ExtensionStore) extension_manifest_for_id(id &string) ?arc.Arc[Manifest] {
	if value := store.extension_index.extensions[*id] { return value.manifest.clone() }
	return none
}

pub fn (store &ExtensionStore) extension_themes(id &string) []string {
	mut names := []string{}
	for name in sorted_strings(&store.extension_index.themes) {
		if store.extension_index.themes[name].extension == *id { names << name.clone() }
	}
	return names
}

pub fn (store &ExtensionStore) extension_icon_themes(id &string) []string {
	mut names := []string{}
	for name in sorted_strings(&store.extension_index.icon_themes) {
		if store.extension_index.icon_themes[name].extension == *id { names << name.clone() }
	}
	return names
}

pub fn (store &ExtensionStore) path_to_extension_theme(name &string) ?string {
	value := store.extension_index.themes[*name] or { return none }
	root := joined(store.path_style, &store.installed_dir, &value.extension)
	return joined(store.path_style, &root, &value.path)
}

pub struct IconThemePaths implements IClone {
pub:
	theme      string
	icons_root string
}

pub fn (store &ExtensionStore) path_to_extension_icon_theme(name &string) ?IconThemePaths {
	value := store.extension_index.icon_themes[*name] or { return none }
	root := joined(store.path_style, &store.installed_dir, &value.extension)
	return IconThemePaths{ theme: joined(store.path_style, &root, &value.path), icons_root: root }
}

fn (mut store ExtensionStore) complete_reload() {
	for index in 0 .. store.reload_waiters.len { store.reload_waiters[index].complete(Outcome{}) }
	store.reload_waiters = []Task{}
}

fn (mut store ExtensionStore) poll_reload(host &Host) {
	if store.serial_load.len > 0 {
		if result := store.serial_load[0].poll() {
			store.serial_load = []Task{}
			if store.reload_phase == .rebuilding {
				load := store.extensions_updated(result.index.clone(), host)
				store.serial_load = [load]
				store.reload_phase = .loading
				return
			}
			store.reload_phase = .idle
			store.reload_changed = false
		} else {
			return
		}
	}
	// The biased source select observes an expired debounce before new input.
	if store.reload_changed && host.monotonic_ms() >= store.reload_deadline {
		mut job := store.job(.rebuild_index)
		store.serial_load = [store.spawn(job)]
		store.reload_phase = .rebuilding
		return
	}
	for store.reload_messages.len > 0 {
		message := store.reload_messages.pop_left()
		if id := copy_option((&message).extension) { store.modified_extensions[id] = true }
		store.reload_changed = true
		store.reload_deadline = host.monotonic_ms() + reload_debounce_duration_ms
	}
}

fn (mut store ExtensionStore) poll_watch(host &Host) {
	if store.watchers.len == 0 { return }
	for {
		value := store.watchers[0].poll()
		if value.status == .pending { return }
		if value.status == .done {
			store.watchers = []NativeOperation{}
			return
		}
		if value.reply.failure.len > 0 {
			host.log(&value.reply.failure)
			continue
		}
		for event in value.reply.paths {
			if event.failure.len > 0 { continue }
			relative := strip_prefix(&event.path, &store.installed_dir, store.path_style) or { continue }
			parts := native_path_components(&relative, store.path_style == .windows)
			if parts.parts.len > 0 && parts.parts[0].kind == .normal && utf8.validate_str(parts.parts[0].text) {
				store.reload_messages << ReloadMessage{ extension: parts.parts[0].text.clone() }
			}
		}
	}
}

pub fn (mut store ExtensionStore) poll(host &Host) {
	store.poll_watch(host)
	store.poll_reload(host)
	if !store.initial_actions_started {
		if _ := store.initial_index_load.poll() {
			store.initial_actions_started = true
			store.auto_install_extensions(host)
			store.check_for_updates(host)
		}
	}
	count := store.jobs.len
	for _ in 0 .. count {
		mut job := store.jobs.pop_left()
		if !job.detached && job.ticket.owner.strong_count() == 1 {
			store.finish_job(&job, host)
			job.drop()
			continue
		}
		job.run.restart()
		if result := job.advance(mut store, host) {
			job.ticket.complete(result)
			store.finish_job(&job, host)
			job.drop()
		} else {
			if is_yield(err) {
				store.jobs << job
			} else {
				message := err.msg()
				job.ticket.complete(Outcome{ failure: message.clone() })
				if job.detached { host.log(&message) }
				store.finish_job(&job, host)
				job.drop()
			}
		}
	}
	store.poll_remotes(host)
}

fn (mut store ExtensionStore) finish_job(job &WorkJob, host &Host) {
	for id in job.run.reserved {
		store.operations.delete(id)
		host.notify()
	}
}

@[markused]
fn (mut job WorkJob) drop() {
	if job.closed { return }
	job.closed = true
	job.ticket.complete(Outcome{ failure: 'extension task cancelled or store released' })
	job.ticket.drop()
	job.run.drop()
	job.id = ''
	job.version = ''
	job.path = ''
	job.url = ''
	job.query = []Pair{}
	job.index = ExtensionIndex{}
	job.old_index = ExtensionIndex{}
	job.modified = map[string]bool{}
	job.extensions = []ExtensionMetadata{}
	job.query_files = none
}

@[markused]
pub fn (mut store ExtensionStore) drop() {
	if store.closed { return }
	store.closed = true
	store.complete_reload()
	for index in 0 .. store.jobs.len { store.jobs[index].drop() }
	store.jobs = []WorkJob{}
	store.watchers = []NativeOperation{}
	store.remote_clients = map[u64]RemoteClientState{}
	store.wasm_extensions = []LoadedWasm{}
	store.serial_load = []Task{}
	store.initial_index_load.drop()
	store.extension_index = ExtensionIndex{}
	store.operations = map[string]ExtensionOperation{}
	store.modified_extensions = map[string]bool{}
	store.reload_messages = []ReloadMessage{}
	store.dependencies.drop()
	unsafe {
		store.installed_dir.free()
		store.staging_dir.free()
		store.work_dir.free()
		store.build_dir.free()
		store.index_path.free()
	}
	store.settings = Settings{}
}

struct StoreCell implements Owned, Drop {
mut:
	mutex  sync.RwMutex
	values []ExtensionStore
}

pub struct SharedStore implements Owned, IClone, Drop {
	owner arc.Arc[StoreCell]
}

pub fn shared_store(store ExtensionStore) SharedStore {
	value := SharedStore{ owner: arc.new(StoreCell{ values: [store] }) }
	mut cell := unsafe { value.owner.get() }
	cell.mutex.init()
	return value
}

pub fn (value &SharedStore) clone() SharedStore { return SharedStore{ owner: value.owner.clone() } }

pub fn (value &SharedStore) poll(host &Host) {
	mut cell := unsafe { value.owner.get() }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	cell.values[0].poll(host)
}

@[markused]
pub fn (mut value SharedStore) drop() { value.owner.drop() }

@[markused]
fn (mut value StoreCell) drop() {
	value.mutex.destroy()
	value.values = []ExtensionStore{}
}

pub struct GlobalStore implements Owned {
pub mut:
	values []SharedStore
}

pub fn (global &GlobalStore) try_global() ?SharedStore {
	if global.values.len == 0 { return none }
	return global.values[0].clone()
}

pub fn (global &GlobalStore) global() !SharedStore {
	return global.try_global() or { return error('extensionhost: global store not initialized') }
}

pub fn init(config StoreConfig, dependencies Dependencies, mut global GlobalStore, host &Host) !SharedStore {
	store := shared_store(new_store(config, dependencies, host)!)
	global.values = [store.clone()]
	mut cell := unsafe { store.owner.get() }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	_ = block_native(host, &cell.values[0].dependencies, [
		NativeRequest{ kind: .register_reload_action },
		NativeRequest{ kind: .observe_projects },
	])!
	return store
}

pub fn (value &SharedStore) reload_action(host &Host) {
	mut cell := unsafe { value.owner.get() }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	_ = cell.values[0].reload(none, host)
}

pub fn (value &SharedStore) project_observed(client_id u64, client Service, host &Host) {
	mut cell := unsafe { value.owner.get() }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	cell.values[0].register_remote_client(client_id, client, host)
}

@[markused]
fn (mut value LoadedWasm) drop() {
	value.manifest.drop()
	value.resource.drop()
}
