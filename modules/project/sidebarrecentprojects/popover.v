// SPDX-License-Identifier: GPL-3.0-or-later
module sidebarrecentprojects

import sync.arc

pub struct SidebarRecentProjects implements Drop {
pub:
	picker arc.Arc[Picker]
mut:
	subscriptions []Subscription
}

pub fn (mut popover SidebarRecentProjects) drop() {
	for popover.subscriptions.len > 0 { drop_owned(popover.subscriptions.pop()) }
	popover.picker.drop()
	unsafe { popover.subscriptions.free() }
}

struct PopoverInputs implements Drop {
	workspace arc.Weak[Workspace]
mut:
	groups      []arc.Arc[GroupIdentity]
	filesystems []arc.Arc[Fs]
	disposed    bool
}

fn (mut inputs PopoverInputs) drop() {
	if inputs.disposed { return }
	inputs.disposed = true
	inputs.workspace.drop()
	for inputs.groups.len > 0 {
		mut key := inputs.groups.pop()
		key.drop()
	}
	for inputs.filesystems.len > 0 {
		mut fs := inputs.filesystems.pop()
		fs.drop()
	}
	unsafe {
		inputs.groups.free()
		inputs.filesystems.free()
	}
}

pub fn popover(workspace arc.Weak[Workspace], window_project_groups []arc.Arc[GroupIdentity], ignored_focus arc.Arc[FocusHandle], host &Host) !arc.Arc[SidebarRecentProjects] {
	mut unused := ignored_focus
	defer { unused.drop() }
	mut inputs := PopoverInputs{ workspace: workspace, groups: window_project_groups }
	defer { inputs.drop() }
	if mut owner := inputs.workspace.upgrade() {
		inputs.filesystems << owner.get().app_state.get().fs.clone()
		owner.drop()
	}
	initial_focus := host.new_focus_handle()!
	mut groups := []arc.Arc[GroupIdentity]{}
	for i in 0 .. inputs.groups.len { groups << inputs.groups[i].clone() }
	delegate := new_delegate(inputs.workspace.clone(), groups, initial_focus)
	mut picker := host.new_picker(delegate, PickerConfig{})!
	defer { picker.drop() }
	mut delegate_state := unsafe { picker.get().delegate.core.get() }
	delegate_state.focus.drop()
	delegate_state.focus = picker.get().focus.clone()
	mut result := arc.new(SidebarRecentProjects{ picker: picker.clone() })
	defer { result.drop() }
	lease := host.subscribe_picker(&result.get().picker, PickerDismissBinding{ owner: result.downgrade() })!
	mut state := unsafe { result.get() }
	state.subscriptions << lease
	database := host.global_database()!
	mut filesystems := []arc.Arc[Fs]{}
	for i in 0 .. inputs.filesystems.len { filesystems << inputs.filesystems[i].clone() }
	host.schedule_load(LoadTask{ owner: result.downgrade(), database: database, filesystems: filesystems })!
	host.focus(&result.get().picker.get().focus)!
	return result.clone()
}

pub fn (popover &SidebarRecentProjects) focus_handle() arc.Arc[FocusHandle] {
	return popover.picker.get().focus.clone()
}

pub fn (popover &SidebarRecentProjects) render() PopoverRender {
	return PopoverRender{ picker: popover.picker.clone() }
}

pub struct PickerDismissBinding implements Drop {
	owner arc.Weak[SidebarRecentProjects]
}

pub fn (mut listener PickerDismissBinding) drop() { listener.owner.drop() }

pub fn (listener &PickerDismissBinding) invoke(host &Host) !bool {
	mut owner := listener.owner.upgrade() or { return false }
	defer { owner.drop() }
	host.dismiss_popover(&owner)!
	return true
}

pub struct LoadTask implements Owned, Drop {
	owner    arc.Weak[SidebarRecentProjects]
	database arc.Arc[WorkspaceDb]
mut:
	filesystems []arc.Arc[Fs]
	disposed    bool
}

pub fn (mut task LoadTask) drop() {
	if task.disposed { return }
	task.disposed = true
	task.owner.drop()
	task.database.drop()
	for task.filesystems.len > 0 {
		mut owner := task.filesystems.pop()
		owner.drop()
	}
	unsafe { task.filesystems.free() }
}

struct WorkspaceBatch implements Drop {
mut:
	values   []RecentWorkspace
	disposed bool
}

fn (mut batch WorkspaceBatch) drop() {
	if batch.disposed { return }
	batch.disposed = true
	for batch.values.len > 0 { drop_owned(batch.values.pop()) }
	unsafe { batch.values.free() }
}

pub fn (task LoadTask) run(host &Host) ! {
	mut pending := task
	defer { pending.drop() }
	if pending.filesystems.len == 0 { return }
	mut loaded := WorkspaceBatch{
		values: host.recent_projects(&pending.database, &pending.filesystems[0]) or {
			host.log_error(err.msg())!
			[]RecentWorkspace{}
		}
	}
	defer { loaded.drop() }
	mut owner := pending.owner.upgrade() or { return }
	defer { owner.drop() }
	picker := &owner.get().picker
	mut workspaces := []RecentWorkspace{}
	for loaded.values.len > 0 { workspaces << loaded.values.pop_left() }
	picker.get().delegate.set_workspaces(workspaces)
	host.update_picker_matches(picker, picker.get().query.clone())!
}

pub struct LocalOpenTask implements Owned, Drop {
	window arc.Arc[MultiWorkspaceWindow]
mut:
	paths    []Path
	disposed bool
}

pub fn (mut task LocalOpenTask) drop() {
	if task.disposed { return }
	task.disposed = true
	task.window.drop()
	for task.paths.len > 0 { drop_owned(task.paths.pop()) }
	unsafe { task.paths.free() }
}

pub fn (task LocalOpenTask) run(host &Host) ! {
	mut pending := task
	defer { pending.drop() }
	host.open_local_and_detach_log(&pending.window, clone_paths(&pending.paths), .activate)!
}

pub struct RemoteOpenTask implements Owned, Drop {
	connection RemoteConnection
	app_state  arc.Arc[AppState]
	options    OpenOptions
mut:
	paths    []Path
	disposed bool
}

pub fn (mut task RemoteOpenTask) drop() {
	if task.disposed { return }
	task.disposed = true
	task.connection.drop()
	task.app_state.drop()
	task.options.drop()
	for task.paths.len > 0 { drop_owned(task.paths.pop()) }
	unsafe { task.paths.free() }
}

pub fn (task RemoteOpenTask) run(host &Host) ! {
	mut pending := task
	defer { pending.drop() }
	host.open_remote(pending.connection.clone(), clone_paths(&pending.paths), pending.app_state.clone(), pending.options.clone())!
}
