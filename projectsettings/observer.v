module projectsettings

import os
import json2
import sync.arc

pub const remote_server_project_id = u64(0)

pub enum LocalSettingsKind {
	settings
	tasks
	editorconfig
	debug
}

pub enum ProtoLocalSettingsKind {
	settings
	tasks
	editorconfig
	debug
}

pub fn local_settings_kind_from_proto(kind ProtoLocalSettingsKind) LocalSettingsKind {
	return match kind {
		.settings { .settings }
		.tasks { .tasks }
		.editorconfig { .editorconfig }
		.debug { .debug }
	}
}

pub fn local_settings_kind_to_proto(kind LocalSettingsKind) ProtoLocalSettingsKind {
	return match kind {
		.settings { .settings }
		.tasks { .tasks }
		.editorconfig { .editorconfig }
		.debug { .debug }
	}
}

pub struct SettingsPath implements IClone {
pub:
	path             string
	outside_worktree bool
}

pub struct SettingUpdate implements IClone {
pub:
	path    SettingsPath
	kind    LocalSettingsKind
	content ?string
}

pub struct WorktreeSettingsMessage implements IClone {
pub:
	project_id       u64
	worktree_id      u64
	path             string
	content          ?string
	kind             ?int
	outside_worktree ?bool
}

pub struct UserSettingsMessage implements IClone {
pub:
	project_id u64
	contents   string
}

pub struct ClientHandle {
pub:
	id u64
}

pub struct EntityHandle {
pub:
	id u64
}

pub struct FileSystemHandle {
pub:
	id u64
}

pub struct ObserverIdentity {
pub:
	id u64
}

pub enum WatchKind {
	worktree_store
	trusted_worktrees
	editorconfig
	user_settings
	global_tasks
	global_debug
	worktree
}

// The native subscription/executor retains a clone of this cancellation signal.
// Ownership cleanup cancels subscriptions and queued stream work on drop.
pub struct WatchHandle implements Drop {
pub:
	cancelled arc.Atomic[bool]
}

pub fn new_watch_handle() WatchHandle { return WatchHandle{ cancelled: arc.new_atomic(false) } }

fn (mut watch WatchHandle) drop() {
	watch.cancelled.store(true)
	watch.cancelled.drop()
}

pub struct WatchRegistration {
pub:
	handle  WatchHandle
	initial ?string
}

pub struct WorktreeInfo implements IClone {
pub:
	id            u64
	absolute_path string
}

pub struct SnapshotSetting implements IClone {
pub:
	path    string
	content json2.Any
}

pub enum ObserverMode {
	local
	remote
}

pub enum InvalidKind {
	other
	local_settings
	tasks
	debug
}

pub struct SettingsError implements IClone {
pub:
	kind    InvalidKind
	path    string
	message string
}

pub struct ApplyResult implements IClone {
pub:
	error ?SettingsError
}

pub enum ObserverEventKind {
	local_settings
	local_tasks
	local_debug
	global_tasks
	global_debug
}

pub struct ObserverEvent implements IClone {
pub:
	kind  ObserverEventKind
	path  string
	error ?SettingsError
}

pub struct TaskScope implements IClone {
pub:
	worktree_id ?u64
	path        string
}

pub struct Paths implements IClone {
pub:
	local_settings  string = '.zed/settings.json'
	local_tasks     string = '.zed/tasks.json'
	local_debug     string = '.zed/debug.json'
	vscode_tasks    string = '.vscode/tasks.json'
	vscode_launch   string = '.vscode/launch.json'
	editorconfig    string = '.editorconfig'
	task_file       string = 'tasks.json'
	debug_task_file string = 'debug.json'
	global_tasks    string
	global_debug    string
}

struct PendingSetting implements IClone {
	worktree_id u64
	update      SettingUpdate
}

pub struct TrustPath {
pub:
	worktree_id ?u64
}

pub enum PathChange {
	loaded
	added
	updated
	removed
}

pub struct ChangedPath implements IClone {
pub:
	path   string
	change PathChange
}

pub enum WorktreeEvent {
	added
	removed
	other
}

pub struct SettingsObserver {
	identity       arc.Arc[ObserverIdentity]
	fs             arc.Arc[FileSystemHandle]
	worktree_store arc.Arc[EntityHandle]
	task_store     arc.Arc[EntityHandle]
	mode           ObserverMode
	via_collab     bool
	paths          Paths
mut:
	downstream             ?arc.Arc[ClientHandle]
	upstream               ?arc.Arc[ClientHandle]
	project_id             u64 = remote_server_project_id
	pending                []PendingSetting
	watchers               []WatchHandle
	previous_user_settings ?string
}

// Changes to .zed settings/tasks and protobuf updates are applied locally and
// forwarded downstream. SSH mode also watches global task/debug files.
pub fn init(mut host Host) ! {
	host.register_message_handler('UpdateWorktreeSettings')!
	host.register_message_handler('UpdateUserSettings')!
}

pub fn new_local(identity arc.Arc[ObserverIdentity], fs arc.Arc[FileSystemHandle], worktree_store arc.Arc[EntityHandle], task_store arc.Arc[EntityHandle], watch_global_configs bool, paths Paths, mut host Host) !SettingsObserver {
	mut observer := SettingsObserver{ identity: identity, fs: fs, worktree_store: worktree_store, task_store: task_store, mode: .local, paths: paths }
	observer.watchers << host.subscribe(.worktree_store, observer.identity.downgrade(), observer.worktree_store.get().id)!
	if host.trusted_worktrees_available() {
		observer.watchers << host.subscribe(.trusted_worktrees, observer.identity.downgrade(), 0)!
	}
	observer.watchers << host.subscribe(.editorconfig, observer.identity.downgrade(), 0)!
	if watch_global_configs {
		observer.subscribe_to_global_task_file_changes(mut host)!
		observer.subscribe_to_global_debug_scenarios_changes(mut host)!
	}
	return observer
}

pub fn new_remote(identity arc.Arc[ObserverIdentity], fs arc.Arc[FileSystemHandle], worktree_store arc.Arc[EntityHandle], task_store arc.Arc[EntityHandle], upstream ?arc.Arc[ClientHandle], via_collab bool, paths Paths, mut host Host) !SettingsObserver {
	mut observer := SettingsObserver{ identity: identity, fs: fs, worktree_store: worktree_store, task_store: task_store, mode: .remote, via_collab: via_collab, paths: paths, upstream: upstream }
	if host.settings_store_available() && observer.upstream != none {
		observer.watchers << host.subscribe(.user_settings, observer.identity.downgrade(), 0)!
	}
	observer.subscribe_to_global_task_file_changes(mut host)!
	observer.subscribe_to_global_debug_scenarios_changes(mut host)!
	return observer
}

pub fn (mut observer SettingsObserver) trusted_paths(paths &[]TrustPath, mut host Host) {
	for trust in paths {
		id := trust.worktree_id or { continue }
		mut selected := []PendingSetting{}
		mut retained := []PendingSetting{}
		for pending in observer.pending {
			if pending.worktree_id == id {
				selected << pending.clone()
			} else {
				retained << pending.clone()
			}
		}
		observer.pending = retained
		selected.sort(a.update.path.path < b.update.path.path)
		for pending in selected {
			if worktree := host.worktree(observer.worktree_store.get().id, pending.worktree_id) {
				observer.update_settings(&worktree, [pending.update.clone()], false, mut host)
			}
		}
	}
}

pub fn (mut observer SettingsObserver) external_config_changed(path SettingsPath, content ?string, affected_worktrees &[]u64, mut host Host) {
	update := SettingUpdate{ path: path, kind: .editorconfig, content: content }
	for id in affected_worktrees {
		if worktree := host.worktree(observer.worktree_store.get().id, id) {
			observer.update_settings(&worktree, [update.clone()], false, mut host)
		}
	}
}

pub fn (mut observer SettingsObserver) user_settings_changed(raw &json2.Any, mut host Host) {
	mut client := observer.upstream_client() or { return }
	defer { client.drop() }
	encoded := canonical_json(raw)
	if previous := observer.previous_user_settings {
		if previous == encoded { return }
	}
	observer.previous_user_settings = encoded.clone()
	host.send_user_settings(client.get().id, UserSettingsMessage{ project_id: remote_server_project_id, contents: encoded }) or { host.warn(err.msg()) }
}

pub fn (mut observer SettingsObserver) share(project_id u64, downstream arc.Arc[ClientHandle], mut host Host) {
	observer.project_id = project_id
	observer.downstream = downstream.clone()
	worktrees := host.worktrees(observer.worktree_store.get().id)
	for worktree in worktrees {
		for setting in host.local_settings(worktree.id) {
			content := json2.encode(&setting.content)
			host.send_worktree_settings(downstream.get().id, WorktreeSettingsMessage{ project_id: project_id, worktree_id: worktree.id, path: setting.path.clone(), content: content, kind: int(local_settings_kind_to_proto(.settings)), outside_worktree: false }) or { host.warn(err.msg()) }
		}
		for setting in host.local_editorconfig(worktree.id) {
			host.send_worktree_settings(downstream.get().id, WorktreeSettingsMessage{ project_id: project_id, worktree_id: worktree.id, path: setting.path.path.clone(), content: if text := setting.content {
				text.clone()
			} else {
				none
			}, kind: int(local_settings_kind_to_proto(.editorconfig)), outside_worktree: setting.path.outside_worktree }) or { host.warn(err.msg()) }
		}
	}
}

pub fn (mut observer SettingsObserver) unshared() { observer.downstream = none }

pub fn (mut observer SettingsObserver) handle_update_worktree_settings(message WorktreeSettingsMessage, mut host Host) ! {
	raw := message.kind or { int(ProtoLocalSettingsKind.settings) }
	if raw < 0 || raw > 3 { return error('unknown kind ${raw}') }
	kind := match raw {
		0 { LocalSettingsKind.settings }
		1 { .tasks }
		2 { .editorconfig }
		else { .debug }
	}
	path := host.settings_path_from_proto(&message.path, message.outside_worktree or { false })!
	worktree := host.worktree(observer.worktree_store.get().id, message.worktree_id) or { return }
	observer.update_settings(&worktree, [SettingUpdate{ path: path, kind: kind, content: message.content }], observer.mode == .remote && observer.via_collab, mut host)
}

pub fn handle_update_user_settings(message UserSettingsMessage, mut host Host) ! {
	result := host.set_user_settings(&message.contents)
	if problem := result.error { return error('setting new user settings: ${problem.message}') }
}

pub fn (mut observer SettingsObserver) on_worktree_store_event(event WorktreeEvent, worktree_id u64, mut host Host) {
	match event {
		.added {
			if watcher := host.subscribe(.worktree, observer.identity.downgrade(), worktree_id) {
				observer.watchers << watcher
			} else {
				host.warn(err.msg())
			}
		}
		.removed {
			if host.has_local_settings(worktree_id) {
				host.clear_local_settings(worktree_id) or { host.warn(err.msg()) }
			}
		}
		.other {}
	}
}

fn path_ends_with(path &string, suffix &string) bool {
	return *path == *suffix || path.ends_with('/' + *suffix)
}

fn ancestor(path &string, count int) string {
	mut current := path.clone()
	for _ in 0 .. count {
		parent := os.dir(current.clone())
		current = if parent == '.' { '' } else { parent.clone() }
	}
	return current
}

pub fn (mut observer SettingsObserver) update_local_worktree_settings(worktree &WorktreeInfo, changes &[]ChangedPath, mut host Host) {
	if observer.mode != .local { return }
	mut contents := []SettingUpdate{}
	for change in changes {
		mut kind := LocalSettingsKind.settings
		mut directory := ''
		mut conversion := false
		if path_ends_with(&change.path, &observer.paths.local_settings) {
			directory = ancestor(&change.path, observer.paths.local_settings.split('/').len)
		} else if path_ends_with(&change.path, &observer.paths.local_tasks) {
			kind = .tasks
			directory = ancestor(&change.path, observer.paths.local_tasks.split('/').len - 1)
		} else if path_ends_with(&change.path, &observer.paths.vscode_tasks) {
			kind = .tasks
			directory = ancestor(&change.path, observer.paths.vscode_tasks.split('/').len - 1)
			conversion = true
		} else if path_ends_with(&change.path, &observer.paths.local_debug) {
			kind = .debug
			directory = ancestor(&change.path, observer.paths.local_debug.split('/').len - 1)
		} else if path_ends_with(&change.path, &observer.paths.vscode_launch) {
			kind = .debug
			directory = ancestor(&change.path, observer.paths.vscode_tasks.split('/').len - 1)
			conversion = true
		} else if path_ends_with(&change.path, &observer.paths.editorconfig) {
			kind = .editorconfig
			directory = ancestor(&change.path, 1)
			if change.change in [.loaded, .added] {
				host.discover_external_editorconfigs(worktree, observer.fs.get().id)
			}
		} else {
			continue
		}
		mut content := ?string(none)
		if change.change != .removed {
			absolute := os.join_path(worktree.absolute_path, change.path)
			if host.is_file(observer.fs.get().id, &absolute) {
				if loaded := host.load(observer.fs.get().id, &absolute) {
					if conversion {
						if converted := host.convert_vscode(kind, &loaded, &absolute) {
							content = converted
						} else {
							host.warn(err.msg())
						}
					} else {
						content = loaded
					}
				} else {
					host.warn(err.msg())
				}
			} else {
				host.warn('${absolute} is not a file')
			}
		}
		contents << SettingUpdate{ path: SettingsPath{ path: directory }, kind: kind, content: content }
	}
	if contents.len > 0 { observer.update_settings(worktree, contents, false, mut host) }
}

fn (mut observer SettingsObserver) queue_pending(worktree_id u64, update &SettingUpdate) {
	for i, pending in observer.pending {
		if pending.worktree_id == worktree_id && pending.update.path.path == update.path.path && pending.update.kind == update.kind {
			observer.pending[i] = PendingSetting{ worktree_id: worktree_id, update: update.clone() }
			return
		}
	}
	observer.pending << PendingSetting{ worktree_id: worktree_id, update: update.clone() }
}

pub fn (mut observer SettingsObserver) update_settings(worktree &WorktreeInfo, contents []SettingUpdate, is_via_collab bool, mut host Host) {
	mut checked := is_via_collab
	mut trusted := is_via_collab
	for update in contents {
		if update.kind != .editorconfig {
			if !checked {
				trusted = host.can_trust(observer.worktree_store.get().id, worktree.id) or { true }
				checked = true
			}
			if !trusted {
				if !update.path.outside_worktree { observer.queue_pending(worktree.id, &update) }
				continue
			}
		}
		if update.path.outside_worktree && update.kind != .editorconfig {
			host.warn('OutsideWorktree path ${update.path.path} with kind ${update.kind} is only supported by editorconfig')
			continue
		}
		match update.kind {
			.settings, .editorconfig {
				apply_local_settings(worktree.id, &update, &observer.paths, mut host)
			}
			.tasks, .debug {
				scope := TaskScope{ worktree_id: worktree.id, path: update.path.path.clone() }
				result := if update.kind == .tasks {
					host.update_tasks(observer.task_store.get().id, &scope, &update)
				} else {
					host.update_debug(observer.task_store.get().id, &scope, &update)
				}
				event_kind := if update.kind == .tasks {
					ObserverEventKind.local_tasks
				} else {
					ObserverEventKind.local_debug
				}
				expected := if update.kind == .tasks {
					InvalidKind.tasks
				} else {
					InvalidKind.debug
				}
				if problem := result.error {
					host.warn('Failed to set local ${update.kind} in ${problem.path}: ${problem.message}')
					if problem.kind == expected {
						host.emit(ObserverEvent{ kind: event_kind, error: problem })
					}
				} else {
					filename := if update.kind == .tasks {
						observer.paths.task_file.clone()
					} else {
						observer.paths.debug_task_file.clone()
					}
					host.emit(ObserverEvent{ kind: event_kind, path: os.join_path(update.path.path, filename) })
				}
			}
		}
		if observer.downstream != none {
			mut client := observer.downstream_client() or { continue }
			defer { client.drop() }
			host.send_worktree_settings(client.get().id, WorktreeSettingsMessage{ project_id: observer.project_id, worktree_id: worktree.id, path: update.path.path.clone(), content: if text := update.content {
				text.clone()
			} else {
				none
			}, kind: int(local_settings_kind_to_proto(update.kind)), outside_worktree: update.path.outside_worktree }) or { host.warn(err.msg()) }
		}
	}
}

pub fn (mut observer SettingsObserver) subscribe_to_global_task_file_changes(mut host Host) ! {
	registration := host.watch_config(.global_tasks, observer.fs.get().id, &observer.paths.global_tasks, observer.identity.downgrade())!
	if content := registration.initial {
		observer.global_config_changed(.tasks, &observer.paths.global_tasks, &content, mut host)
	}
	observer.watchers << registration.handle
}

pub fn (mut observer SettingsObserver) subscribe_to_global_debug_scenarios_changes(mut host Host) ! {
	registration := host.watch_config(.global_debug, observer.fs.get().id, &observer.paths.global_debug, observer.identity.downgrade())!
	if content := registration.initial {
		observer.global_config_changed(.debug, &observer.paths.global_debug, &content, mut host)
	}
	observer.watchers << registration.handle
}

pub fn (observer &SettingsObserver) global_config_changed(kind LocalSettingsKind, path &string, content &string, mut host Host) {
	if !host.task_store_alive(observer.task_store.get().id) { return }
	scope := TaskScope{ path: path.clone() }
	update := SettingUpdate{ kind: kind, content: content.clone() }
	result := if kind == .tasks {
		host.update_tasks(observer.task_store.get().id, &scope, &update)
	} else {
		host.update_debug(observer.task_store.get().id, &scope, &update)
	}
	host.emit(ObserverEvent{ kind: if kind == .tasks { .global_tasks } else { .global_debug }, path: path.clone(), error: result.error })
}

pub fn apply_local_settings(worktree_id u64, update &SettingUpdate, paths &Paths, mut host Host) {
	result := host.set_local_settings(worktree_id, update)
	if problem := result.error {
		host.warn('Failed to set local settings in ${problem.path}: ${problem.message}')
		if problem.kind == .local_settings {
			host.emit(ObserverEvent{ kind: .local_settings, error: problem })
		}
	} else {
		path := if update.path.outside_worktree {
			update.path.path.clone()
		} else {
			os.join_path(update.path.path, paths.local_settings)
		}
		host.emit(ObserverEvent{ kind: .local_settings, path: path })
	}
}

pub interface Host {
mut:
	register_message_handler(name string) !
	subscribe(kind WatchKind, observer arc.Weak[ObserverIdentity], entity_id u64) !WatchHandle
	trusted_worktrees_available() bool
	settings_store_available() bool
	worktree(store_id u64, id u64) ?WorktreeInfo
	worktrees(store_id u64) []WorktreeInfo
	local_settings(worktree_id u64) []SnapshotSetting
	local_editorconfig(worktree_id u64) []SettingUpdate
	can_trust(store_id u64, worktree_id u64) ?bool
	settings_path_from_proto(path &string, outside bool) !SettingsPath
	set_user_settings(content &string) ApplyResult
	has_local_settings(worktree_id u64) bool
	clear_local_settings(worktree_id u64) !
	discover_external_editorconfigs(worktree &WorktreeInfo, fs_id u64)
	is_file(fs_id u64, path &string) bool
	load(fs_id u64, path &string) !string
	convert_vscode(kind LocalSettingsKind, content &string, path &string) !string
	set_local_settings(worktree_id u64, update &SettingUpdate) ApplyResult
	update_tasks(task_store_id u64, scope &TaskScope, update &SettingUpdate) ApplyResult
	update_debug(task_store_id u64, scope &TaskScope, update &SettingUpdate) ApplyResult
	send_worktree_settings(client_id u64, message WorktreeSettingsMessage) !
	send_user_settings(client_id u64, message UserSettingsMessage) !
	watch_config(kind WatchKind, fs_id u64, path &string, observer arc.Weak[ObserverIdentity]) !WatchRegistration
	task_store_alive(task_store_id u64) bool
	emit(event ObserverEvent)
	warn(message string)
}

pub struct MissingHost {}

fn (mut h MissingHost) register_message_handler(_ string) ! {
	return error('dependency unavailable: AnyProtoClient.add_entity_message_handler')
}

fn (mut h MissingHost) subscribe(_ WatchKind, _ arc.Weak[ObserverIdentity], _ u64) !WatchHandle {
	return error('dependency unavailable: gpui.subscribe')
}

fn (mut h MissingHost) trusted_worktrees_available() bool {
	panic('dependency unavailable: TrustedWorktrees.try_get_global')
}

fn (mut h MissingHost) settings_store_available() bool {
	panic('dependency unavailable: SettingsStore.try_global')
}

fn (mut h MissingHost) worktree(_ u64, _ u64) ?WorktreeInfo {
	panic('dependency unavailable: WorktreeStore.worktree_for_id')
}

fn (mut h MissingHost) worktrees(_ u64) []WorktreeInfo {
	panic('dependency unavailable: WorktreeStore.worktrees')
}

fn (mut h MissingHost) local_settings(_ u64) []SnapshotSetting {
	panic('dependency unavailable: SettingsStore.local_settings')
}

fn (mut h MissingHost) local_editorconfig(_ u64) []SettingUpdate {
	panic('dependency unavailable: EditorconfigStore.local_editorconfig_settings')
}

fn (mut h MissingHost) can_trust(_ u64, _ u64) ?bool {
	panic('dependency unavailable: TrustedWorktrees.can_trust')
}

fn (mut h MissingHost) settings_path_from_proto(_ &string, _ bool) !SettingsPath {
	return error('dependency unavailable: LocalSettingsPath.from_proto')
}

fn (mut h MissingHost) set_user_settings(_ &string) ApplyResult {
	panic('dependency unavailable: SettingsStore.set_user_settings')
}

fn (mut h MissingHost) has_local_settings(_ u64) bool {
	panic('dependency unavailable: SettingsStore.has_local_settings')
}

fn (mut h MissingHost) clear_local_settings(_ u64) ! {
	return error('dependency unavailable: SettingsStore.clear_local_settings')
}

fn (mut h MissingHost) discover_external_editorconfigs(_ &WorktreeInfo, _ u64) {
	panic('dependency unavailable: EditorconfigStore.discover_local_external_configs_chain')
}

fn (mut h MissingHost) is_file(_ u64, _ &string) bool {
	panic('dependency unavailable: Fs.is_file')
}

fn (mut h MissingHost) load(_ u64, _ &string) !string {
	return error('dependency unavailable: Fs.load')
}

fn (mut h MissingHost) convert_vscode(_ LocalSettingsKind, _ &string, _ &string) !string {
	return error('dependency unavailable: VsCodeTaskFile/DebugTaskFile conversion')
}

fn (mut h MissingHost) set_local_settings(_ u64, _ &SettingUpdate) ApplyResult {
	panic('dependency unavailable: SettingsStore.set_local_settings')
}

fn (mut h MissingHost) update_tasks(_ u64, _ &TaskScope, _ &SettingUpdate) ApplyResult {
	panic('dependency unavailable: TaskStore.update_user_tasks')
}

fn (mut h MissingHost) update_debug(_ u64, _ &TaskScope, _ &SettingUpdate) ApplyResult {
	panic('dependency unavailable: TaskStore.update_user_debug_scenarios')
}

fn (mut h MissingHost) send_worktree_settings(_ u64, _ WorktreeSettingsMessage) ! {
	return error('dependency unavailable: AnyProtoClient.send(UpdateWorktreeSettings)')
}

fn (mut h MissingHost) send_user_settings(_ u64, _ UserSettingsMessage) ! {
	return error('dependency unavailable: AnyProtoClient.send(UpdateUserSettings)')
}

fn (mut h MissingHost) watch_config(_ WatchKind, _ u64, _ &string, _ arc.Weak[ObserverIdentity]) !WatchRegistration {
	return error('dependency unavailable: settings.watch_config_file')
}

fn (mut h MissingHost) task_store_alive(_ u64) bool {
	panic('dependency unavailable: WeakEntity.update')
}

fn (mut h MissingHost) emit(_ ObserverEvent) { panic('dependency unavailable: Context.emit') }

fn (mut h MissingHost) warn(message string) { eprintln(message) }

fn canonical_json(value &json2.Any) string {
	if value is map[string]json2.Any {
		mut keys := value.keys()
		keys.sort()
		mut fields := []string{}
		for key in keys {
			child := value[key] or { continue }
			fields << json2.encode(key) + ':' + canonical_json(&child)
		}
		return '{' + fields.join(',') + '}'
	}
	if value is []json2.Any {
		mut values := []string{}
		for child in value { values << canonical_json(&child) }
		return '[' + values.join(',') + ']'
	}
	return json2.encode(value)
}

fn (observer &SettingsObserver) upstream_client() ?arc.Arc[ClientHandle] {
	if client := observer.upstream { return client.clone() }
	return none
}

fn (observer &SettingsObserver) downstream_client() ?arc.Arc[ClientHandle] {
	if client := observer.downstream { return client.clone() }
	return none
}
