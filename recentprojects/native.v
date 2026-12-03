// SPDX-License-Identifier: GPL-3.0-or-later
module recentprojects

import sync.arc

pub enum EntityKind {
	workspace
	picker
	focus
	filesystem
	app_state
	project
}

pub enum SubscriptionKind {
	dismissal
	focus_out
	worktree_updates
}

pub enum OperationKind {
	load_recent
	delete_recent
	open_paths
	open_workspace
	open_remote
	find_or_create_group
	move_group
	remove_group
	prompt_paths
	prompt_and_open
	prompt_critical
	update_wsl_settings
}

pub enum NoticeKind {
	dismiss
	notify
	focus
	cycle_selection
	toggle_modal
	show_menu
	hide_menu
	stop_propagation
	prevent_default
	propagate
	log_error
	critical_prompt
	connect_modal
	dispatch_action
	register_action
	register_disconnected_overlay
	subscribe_worktree_updates
	register_workspace_observer
	suggest_dev_container
	open_dev_container_cli
	open_remote_modal
	open_wsl_modal
	open_dev_container_modal
	preserve_scroll
	select_index
	delete_history
}

pub struct Notice implements IClone {
pub:
	kind              NoticeKind
	target            u64
	value             u64
	action            Action
	text              string
	details           string
	create_new_window bool
	paths             []Path
	connection        Connection
	group             ProjectGroupKey
	ids               []i64
}

pub struct Operation implements IClone {
pub:
	kind              OperationKind
	workspace         u64
	window            ?u64
	paths             []Path
	group             ProjectGroupKey
	recent            RecentWorkspace
	connection        Connection
	create_new_window bool
	files             bool
	directories       bool
	multiple          bool
	visible_all       bool
	prompt            string
	message           string
	buttons           []string
	captures          []Entity
}

pub struct OperationReply implements IClone {
pub:
	workspaces  []RecentWorkspace
	deleted_ids []i64
	paths       []Path
	cancelled   bool
	choice      int
}

pub struct PickerIdentity implements Copy {
pub:
	picker u64
	focus  u64
}

// These are dependency primitives, not replacements for this file's algorithms.
// Functions are capture-free; their environment is owned by HostCore. Async start
// copies native arguments before returning; no borrow can escape a call. The
// executor retains DetachedTask values until completion and drives V continuations
// through RecentProjects.finish_pending on the serialized UI thread.
pub struct NativeApi {
pub:
	retain_entity           fn (u64, EntityKind, u64) !                         = missing_retain
	release_entity          fn (u64, EntityKind, u64)                           = missing_release_entity
	downgrade_entity        fn (u64, EntityKind, u64) !u64                      = missing_downgrade
	upgrade_entity          fn (u64, EntityKind, u64) ?u64                      = missing_upgrade
	release_weak            fn (u64, u64)                                       = missing_release
	release_host            fn (u64)                                            = missing_host_release
	workspace_snapshot      fn (u64, u64) !WorkspaceSnapshot                    = missing_workspace
	window_for_handle       fn (u64, u64) !WindowSnapshot                       = missing_window_for_handle
	window_snapshot         fn (u64) !WindowSnapshot                            = missing_window
	default_open_behavior   fn (u64) !DefaultOpenBehavior                       = missing_default
	local_path_style        fn (u64) PathStyle                                  = missing_path_style
	path_starts_with        fn (u64, &Path, &Path) bool                         = missing_path_prefix
	path_suffix             fn (u64, &Path, int) !string                        = missing_path_suffix
	disambiguation_details  fn (u64, &[]Path) ![]int                            = missing_disambiguation
	lowercase               fn (u64, &string) !string                           = missing_lowercase
	fuzzy_match             fn (u64, &[]Candidate, &string, int) ![]StringMatch = missing_match
	live_path_style         fn (u64, &ProjectGroupKey) ?PathStyle               = missing_live_path_style
	last_active_workspace   fn (u64, u64, &ProjectGroupKey) !OptionalId         = missing_last_active
	activate_workspace      fn (u64, u64, u64) !                      = missing_activate
	set_active_repo         fn (u64, u64, u64) !                      = missing_active_repo
	remove_worktree         fn (u64, u64, u64) !                      = missing_remove_worktree
	fill_ssh_options        fn (u64, &Connection) !Connection         = missing_fill_ssh
	register                fn (u64, Registration) !                  = missing_register
	menu_state              fn (u64, u64) !MenuState                  = missing_menu_state
	create_picker           fn (u64, f32, bool, bool) !PickerIdentity = missing_picker
	subscribe               fn (u64, u64, SubscriptionKind) !u64      = missing_subscribe
	release_subscription    fn (u64, u64)                      = missing_release
	enqueue_pending         fn (u64, PendingJob) !             = missing_enqueue
	defer_job               fn (u64, Deferred) !               = missing_defer
	defer_global            fn (u64, GlobalDeferred) !         = missing_defer_global
	workspace_focus         fn (u64, u64) !u64                 = missing_focus
	active_or_new_workspace fn (u64) !u64                      = missing_active_or_new
	install_recent_modal    fn (u64, RecentProjects) !         = missing_install_modal
	open_external_modal     fn (u64, ExternalModal) !          = missing_external_modal
	dev_container_context   fn (u64, u64) !DevContainerContext = missing_dev_context
	update_wsl_settings     fn (u64, WslSettingsUpdate) !      = missing_update_wsl
	enqueue_wsl_folder      fn (u64, WslFolderJob) !           = missing_enqueue_wsl
	new_wsl_connection      fn (u64, &string) !Connection      = missing_new_wsl
	start_operation         fn (u64, &Operation) !u64          = missing_start
	await_operation         fn (u64, u64) !OperationReply      = missing_await
	cancel_task             fn (u64, u64)                      = missing_release
	release_task            fn (u64, u64)                      = missing_release
	detach_task             fn (u64, u64, DetachedTask) !      = missing_detach
	notice                  fn (u64, &Notice) !                = missing_notice
	wsl_path                fn (u64, &Path) ?WslPath           = missing_wsl_path
	local_to_wsl            fn (u64, &Path) ?Path              = missing_local_to_wsl
}

struct HostCore implements Drop {
	id u64
mut:
	api NativeApi
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore]
}

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? {
		$compile_error('recentprojects requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() {
	core.api.release_host(core.id)
	core.api = NativeApi{}
}

struct EntityCore implements Drop {
	host Host
	kind EntityKind
	id   u64
}

pub struct Entity implements Owned, IClone, Drop {
	core arc.Arc[EntityCore]
}

struct WeakCore implements Drop {
	host  Host
	kind  EntityKind
	token u64
}

pub struct WeakEntity implements Owned, IClone, Drop {
	core arc.Arc[WeakCore]
}

pub fn retain_entity(host &Host, kind EntityKind, id u64) !Entity {
	core := host.core.get()
	retain_id := id
	core.api.retain_entity(core.id, kind, retain_id)!
	return adopt_entity(host, kind, id)
}

fn adopt_entity(host &Host, kind EntityKind, id u64) Entity {
	return Entity{ core: arc.new(EntityCore{ host: host.clone(), kind: kind, id: id }) }
}

pub fn (entity &Entity) id() u64 { return entity.core.get().id }

pub fn (entity &Entity) clone() Entity { return Entity{ core: entity.core.clone() } }

pub fn (entity &Entity) strong_count() u64 { return entity.core.strong_count() }

pub fn (entity &Entity) downgrade() !WeakEntity {
	value := entity.core.get()
	host := value.host.core.get()
	token := host.api.downgrade_entity(host.id, value.kind, value.id)!
	return WeakEntity{ core: arc.new(WeakCore{ host: value.host.clone(), kind: value.kind, token: token }) }
}

pub fn invalid_workspace(host &Host) WeakEntity {
	return WeakEntity{ core: arc.new(WeakCore{ host: host.clone(), kind: .workspace, token: 0 }) }
}

pub fn (weak &WeakEntity) clone() WeakEntity { return WeakEntity{ core: weak.core.clone() } }

pub fn (weak &WeakEntity) upgrade() ?Entity {
	value := weak.core.get()
	if value.token == 0 { return none }
	host := value.host.core.get()
	id := host.api.upgrade_entity(host.id, value.kind, value.token) or { return none }
	return adopt_entity(&value.host, value.kind, id)
}

@[markused]
pub fn (mut entity Entity) drop() { entity.core.drop() }

@[markused]
fn (mut value EntityCore) drop() {
	core := value.host.core.get()
	core.api.release_entity(core.id, value.kind, value.id)
	value.host.drop()
}

@[markused]
pub fn (mut weak WeakEntity) drop() { weak.core.drop() }

@[markused]
fn (mut value WeakCore) drop() {
	if value.token != 0 {
		core := value.host.core.get()
		core.api.release_weak(core.id, value.token)
	}
	value.host.drop()
}

pub struct Subscription implements Owned, Drop {
	host Host
	id   u64
mut:
	released bool
}

fn subscribe(host &Host, picker u64, kind SubscriptionKind) !Subscription {
	core := host.core.get()
	id := core.api.subscribe(core.id, picker, kind)!
	return Subscription{ host: host.clone(), id: id }
}

@[markused]
pub fn (mut subscription Subscription) drop() {
	if subscription.released { return }
	core := subscription.host.core.get()
	core.api.release_subscription(core.id, subscription.id)
	subscription.released = true
	subscription.host.drop()
}

// Task owns the actual operation/capture payload, not a numeric ownership token.
// Await failure completes the native receiver; drop still releases its ticket.
pub struct Task implements Owned, Drop {
	host Host
pub:
	ticket u64
mut:
	operation Operation
	complete  bool
	detached  bool
	released  bool
}

pub struct DetachedTask implements Owned {
pub:
	host          Host
	operation     Operation
	error_title   string
	prompt_errors bool
}

pub fn start_task(host &Host, operation Operation) !Task {
	core := host.core.get()
	ticket := core.api.start_operation(core.id, &operation)!
	return Task{ host: host.clone(), ticket: ticket, operation: operation }
}

pub fn (mut task Task) wait() !OperationReply {
	if task.complete || task.detached || task.released {
		return error('recent-project task was already consumed')
	}
	core := task.host.core.get()
	reply := core.api.await_operation(core.id, task.ticket) or {
		task.complete = true
		return err
	}
	task.complete = true
	return reply
}

pub fn (mut task Task) detach(title string, prompt_errors bool) ! {
	if task.complete || task.detached || task.released {
		return error('recent-project task was already consumed')
	}
	core := task.host.core.get()
	captures := DetachedTask{ host: task.host.clone(), operation: task.operation.clone(), error_title: title, prompt_errors: prompt_errors }
	core.api.detach_task(core.id, task.ticket, captures)!
	task.detached = true
}

@[markused]
pub fn (mut task Task) drop() {
	if task.released { return }
	core := task.host.core.get()
	if !task.detached {
		if !task.complete { core.api.cancel_task(core.id, task.ticket) }
		core.api.release_task(core.id, task.ticket)
	}
	task.released = true
	task.operation = Operation{}
	task.host.drop()
}

fn notice(host &Host, value Notice) ! {
	core := host.core.get()
	core.api.notice(core.id, &value)!
}

fn workspace_snapshot(host &Host, workspace &Entity) !WorkspaceSnapshot {
	core := host.core.get()
	return core.api.workspace_snapshot(core.id, workspace.id())
}

fn window_snapshot(host &Host) !WindowSnapshot {
	core := host.core.get()
	return core.api.window_snapshot(core.id)
}

fn default_behavior(host &Host) !DefaultOpenBehavior {
	core := host.core.get()
	return core.api.default_open_behavior(core.id)
}

fn detach_operation(host &Host, operation Operation, title string, prompt_errors bool) ! {
	mut task := start_task(host, operation)!
	task.detach(title, prompt_errors)!
}

fn missing_retain(_ u64, _ EntityKind, _ u64) ! {
	return error('missing GPUI entity retain adapter')
}

fn missing_release_entity(_ u64, _ EntityKind, _ u64) {
	panic('missing GPUI entity release adapter')
}

fn missing_downgrade(_ u64, _ EntityKind, _ u64) !u64 {
	return error('missing GPUI native weak lease adapter')
}

fn missing_upgrade(_ u64, _ EntityKind, _ u64) ?u64 {
	panic('missing GPUI native weak upgrade adapter')
}

fn missing_release(_ u64, _ u64) { panic('missing recent-project native resource release adapter') }

fn missing_host_release(id u64) {
	if id != 0 { panic('missing recent-project host release adapter') }
}

fn missing_workspace(_ u64, _ u64) !WorkspaceSnapshot {
	return error('missing Workspace snapshot adapter')
}

fn missing_window(_ u64) !WindowSnapshot { return error('missing MultiWorkspace snapshot adapter') }

fn missing_default(_ u64) !DefaultOpenBehavior { return error('missing WorkspaceSettings adapter') }

fn missing_path_style(_ u64) PathStyle { panic('missing PathStyle.local adapter') }

fn missing_path_prefix(_ u64, _ &Path, _ &Path) bool {
	panic('missing native Path.starts_with adapter')
}

fn missing_path_suffix(_ u64, _ &Path, _ int) !string {
	return error('missing project.path_suffix adapter')
}

fn missing_disambiguation(_ u64, _ &[]Path) ![]int {
	return error('missing disambiguation helper adapter')
}

fn missing_match(_ u64, _ &[]Candidate, _ &string, _ int) ![]StringMatch {
	return error('missing fuzzy_nucleo match_strings adapter')
}

fn missing_live_path_style(_ u64, _ &ProjectGroupKey) ?PathStyle {
	panic('missing live workspace path-style adapter')
}

fn missing_last_active(_ u64, _ u64, _ &ProjectGroupKey) !OptionalId {
	return error('missing MultiWorkspace last-active adapter')
}

fn missing_activate(_ u64, _ u64, _ u64) ! {
	return error('missing MultiWorkspace activate adapter')
}

fn missing_active_repo(_ u64, _ u64, _ u64) ! {
	return error('missing GitStore.set_active_repo_for_worktree adapter')
}

fn missing_remove_worktree(_ u64, _ u64, _ u64) ! {
	return error('missing Project.remove_worktree adapter')
}

fn missing_fill_ssh(_ u64, _ &Connection) !Connection {
	return error('missing RemoteSettings.fill_connection_options adapter')
}

fn missing_picker(_ u64, _ f32, _ bool, _ bool) !PickerIdentity {
	return error('missing GPUI Picker construction adapter')
}

fn missing_subscribe(_ u64, _ u64, _ SubscriptionKind) !u64 {
	return error('missing GPUI subscription adapter')
}

fn missing_start(_ u64, _ &Operation) !u64 {
	return error('missing typed recent-project operation adapter')
}

fn missing_await(_ u64, _ u64) !OperationReply { return error('missing executor await adapter') }

fn missing_detach(_ u64, _ u64, _ DetachedTask) ! {
	return error('missing executor detach adapter')
}

fn missing_notice(_ u64, _ &Notice) ! { return error('missing GPUI/application notice adapter') }

fn missing_wsl_path(_ u64, _ &Path) ?WslPath { panic('missing WslPath.from_path adapter') }

fn missing_local_to_wsl(_ u64, _ &Path) ?Path {
	panic('missing SanitizedPath.local_to_wsl adapter')
}

fn missing_lowercase(_ u64, _ &string) !string { return error('missing Unicode lowercase adapter') }

fn missing_enqueue(_ u64, _ PendingJob) ! { return error('missing executor pending-job adapter') }

fn missing_defer(_ u64, _ Deferred) ! { return error('missing App.defer adapter') }

fn missing_defer_global(_ u64, _ GlobalDeferred) ! {
	return error('missing global App.defer adapter')
}

fn missing_focus(_ u64, _ u64) !u64 { return error('missing Workspace.focus_handle adapter') }

fn missing_active_or_new(_ u64) !u64 {
	return error('missing with_active_or_new_workspace adapter')
}

fn missing_install_modal(_ u64, _ RecentProjects) ! {
	return error('missing recent-project modal installation adapter')
}

fn missing_external_modal(_ u64, _ ExternalModal) ! {
	return error('missing remote/dev-container modal adapter')
}

fn missing_dev_context(_ u64, _ u64) !DevContainerContext {
	return error('missing dev-container context/configuration adapter')
}

fn missing_update_wsl(_ u64, _ WslSettingsUpdate) ! {
	return error('missing atomic SettingsStore update adapter')
}

fn missing_enqueue_wsl(_ u64, _ WslFolderJob) ! {
	return error('missing WSL prompt executor adapter')
}

fn missing_new_wsl(_ u64, _ &string) !Connection {
	return error('missing RemoteConnectionOptions WSL constructor')
}

pub struct OptionalId {
pub:
	present bool
	value   u64
}

pub struct NativeIdentity implements Copy {
pub:
	kind EntityKind
	id   u64
}

fn missing_window_for_handle(_ u64, _ u64) !WindowSnapshot {
	return error('missing MultiWorkspace handle snapshot adapter')
}

pub struct MenuState implements Copy {
pub:
	focused  bool
	deployed bool
}

fn missing_menu_state(_ u64, _ u64) !MenuState {
	return error('missing PopoverMenuHandle state adapter')
}

fn missing_register(_ u64, _ Registration) ! {
	return error('missing owned application registration adapter')
}
