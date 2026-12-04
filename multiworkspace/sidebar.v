// SPDX-License-Identifier: GPL-3.0-or-later
// Sidebar trait defaults, Entity forwarding, deferred actions, and menu closures.
module multiworkspace

import sync.arc

pub struct SidebarCallbacks implements Copy {
pub mut:
	width                       fn (&NativeResource) !f32         = missing_sidebar_width
	set_width                   fn (&NativeResource, ?f32) !      = missing_sidebar_set_width
	focus_handle                fn (&NativeResource) !Native      = missing_sidebar_focus
	has_notifications           fn (&NativeResource) !bool        = missing_sidebar_notifications
	side                        fn (&NativeResource) !SidebarSide = missing_sidebar_side
	is_threads_list_view_active fn (&NativeResource) !bool        = sidebar_default_threads_active
	retains_project_group       fn (&NativeResource, &WorktreePaths, &WorktreePaths) !bool = sidebar_default_retains
	prepare_for_focus           fn (&NativeResource, u64) !          = sidebar_default_prepare
	toggle_thread_switcher      fn (&NativeResource, bool, u64) !    = sidebar_default_toggle
	cycle_project               fn (&NativeResource, bool, u64) !    = sidebar_default_cycle_project
	cycle_thread                fn (&NativeResource, bool, u64) !    = sidebar_default_cycle_thread
	serialized_state            fn (&NativeResource) ![]string       = sidebar_default_serialized
	restore_serialized_state    fn (&NativeResource, &string, u64) ! = sidebar_default_restore
}

fn missing_sidebar_width(_ &NativeResource) !f32 {
	return error('Sidebar.width adapter unavailable')
}

fn missing_sidebar_set_width(_ &NativeResource, _ ?f32) ! {
	return error('Sidebar.set_width adapter unavailable')
}

fn missing_sidebar_focus(_ &NativeResource) !Native {
	return error('Sidebar Focusable adapter unavailable')
}

fn missing_sidebar_notifications(_ &NativeResource) !bool {
	return error('Sidebar.has_notifications adapter unavailable')
}

fn missing_sidebar_side(_ &NativeResource) !SidebarSide {
	return error('Sidebar.side adapter unavailable')
}

pub fn sidebar_default_threads_active(_ &NativeResource) !bool { return true }

pub fn sidebar_default_retains(_ &NativeResource, _ &WorktreePaths, _ &WorktreePaths) !bool {
	return false
}

pub fn sidebar_default_prepare(_ &NativeResource, _ u64) ! {}

pub fn sidebar_default_toggle(_ &NativeResource, _ bool, _ u64) ! {}

pub fn sidebar_default_cycle_project(_ &NativeResource, _ bool, _ u64) ! {}

pub fn sidebar_default_cycle_thread(_ &NativeResource, _ bool, _ u64) ! {}

pub fn sidebar_default_serialized(_ &NativeResource) ![]string { return []string{} }

pub fn sidebar_default_restore(_ &NativeResource, _ &string, _ u64) ! {}

pub struct SidebarHandle implements Owned, IClone, Drop {
pub mut:
	native    Native
	host      arc.Arc[Backend]
	callbacks SidebarCallbacks
	window_id u64
}

pub fn sidebar_handle(entity Native, host arc.Arc[Backend], callbacks SidebarCallbacks, window_id u64) SidebarHandle {
	return SidebarHandle{ native: entity, host: host, callbacks: callbacks, window_id: window_id }
}

pub fn (sidebar &SidebarHandle) width() !f32 {
	return sidebar.callbacks.width(sidebar.native.resource())!
}

pub fn (sidebar &SidebarHandle) set_width(width ?f32) ! {
	sidebar.callbacks.set_width(sidebar.native.resource(), width)!
}

pub fn (sidebar &SidebarHandle) focus_handle() !Native {
	return sidebar.callbacks.focus_handle(sidebar.native.resource())!
}

pub fn (sidebar &SidebarHandle) focus() ! {
	mut focus := sidebar.focus_handle()!
	defer { focus.drop() }
	sidebar.host.get().perform(Call{ kind: .focus, objects: [focus.clone()], window_id: sidebar.window_id })!
}

pub fn (sidebar &SidebarHandle) prepare_for_focus() ! {
	sidebar.callbacks.prepare_for_focus(sidebar.native.resource(), sidebar.window_id)!
}

pub fn (sidebar &SidebarHandle) has_notifications() !bool {
	return sidebar.callbacks.has_notifications(sidebar.native.resource())!
}

pub fn (sidebar &SidebarHandle) to_any() Native { return sidebar.native.clone() }

pub fn (sidebar &SidebarHandle) entity_id() u64 { return sidebar.native.resource().id }

pub fn (sidebar &SidebarHandle) toggle_thread_switcher(select_last bool) ! {
	sidebar.defer_action(.toggle_thread_switcher, select_last)!
}

pub fn (sidebar &SidebarHandle) cycle_project(forward bool) ! {
	sidebar.defer_action(.cycle_project, forward)!
}

pub fn (sidebar &SidebarHandle) cycle_thread(forward bool) ! {
	sidebar.defer_action(.cycle_thread, forward)!
}

pub fn (sidebar &SidebarHandle) is_threads_list_view_active() !bool {
	return sidebar.callbacks.is_threads_list_view_active(sidebar.native.resource())!
}

pub fn (sidebar &SidebarHandle) retains_project_group(old_paths &WorktreePaths, new_paths &WorktreePaths) !bool {
	return sidebar.callbacks.retains_project_group(sidebar.native.resource(), old_paths, new_paths)!
}

pub fn (sidebar &SidebarHandle) side() !SidebarSide {
	return sidebar.callbacks.side(sidebar.native.resource())!
}

pub fn (sidebar &SidebarHandle) serialized_state() ![]string {
	return sidebar.callbacks.serialized_state(sidebar.native.resource())!
}

pub fn (sidebar &SidebarHandle) restore_serialized_state(state &string) ! {
	sidebar.callbacks.restore_serialized_state(sidebar.native.resource(), state, sidebar.window_id)!
}

pub enum DeferredKind {
	sync_sidebar
	toggle_thread_switcher
	cycle_project
	cycle_thread
}

pub struct Deferred implements Owned, IClone, Drop {
pub mut:
	kind       DeferredKind
	owners     []MultiWorkspace
	sidebars   []SidebarHandle
	workspaces []Native
	flag       bool
}

fn (sidebar &SidebarHandle) defer_action(kind DeferredKind, flag bool) ! {
	mut deferred := Deferred{ kind: kind, sidebars: [sidebar.clone()], flag: flag }
	defer { deferred.drop() }
	sidebar.host.get().defer_call(sidebar.host.get().resource.resource(), &deferred)!
}

pub fn (deferred &Deferred) run() ! {
	if deferred.kind == .sync_sidebar {
		if deferred.owners.len != 1 || deferred.workspaces.len != 1 {
			return error('invalid sidebar synchronization capture')
		}
		deferred.owners[0].sync_sidebar_to_workspace(&deferred.workspaces[0])!
		return
	}
	if deferred.sidebars.len != 1 { return error('missing deferred sidebar owner') }
	sidebar := &deferred.sidebars[0]
	match deferred.kind {
		.toggle_thread_switcher {
			sidebar.callbacks.toggle_thread_switcher(sidebar.native.resource(), deferred.flag, sidebar.window_id)!
		}
		.cycle_project {
			sidebar.callbacks.cycle_project(sidebar.native.resource(), deferred.flag, sidebar.window_id)!
		}
		.cycle_thread {
			sidebar.callbacks.cycle_thread(sidebar.native.resource(), deferred.flag, sidebar.window_id)!
		}
		.sync_sidebar {}
	}
}

pub enum BindingKind {
	settings
	project_paths
	activate
	sidebar_changed
	sidebar_serialize
}

pub struct Binding implements Owned, IClone, Drop {
pub mut:
	kind      BindingKind
	owner     WeakMultiWorkspace
	workspace []WeakNative
	object    []Native
}

pub fn (binding &Binding) dispatch(old_paths &WorktreePaths) ! {
	mut owner := binding.owner.upgrade() or { return }
	defer { owner.drop() }
	match binding.kind {
		.settings { owner.settings_changed()! }
		.sidebar_changed { owner.notify()! }
		.sidebar_serialize { owner.serialize()! }
		.activate {
			if binding.workspace.len == 0 { return }
			mut workspace := binding.workspace[0].upgrade() or { return }
			defer { workspace.drop() }
			owner.activate(workspace.clone(), []WeakNative{})!
		}
		.project_paths {
			if binding.workspace.len == 0 { return }
			mut workspace := binding.workspace[0].upgrade() or { return }
			defer { workspace.drop() }
			mut snapshot := owner.host().workspace_snapshot(&workspace)!
			defer { snapshot.drop() }
			mut old_key := ProjectGroupKey{ paths: old_paths.main.clone(), host: snapshot.remote.clone() }
			defer { old_key.drop() }
			owner.handle_project_group_key_change(&workspace, &old_key, old_paths)!
		}
	}
}

pub struct SideContextMenu implements Owned, IClone, Drop {
pub mut:
	id               string
	current_position SidebarSide
	host             arc.Arc[Backend]
}

pub struct SideMenuEntry implements Owned, IClone, Drop {
pub mut:
	side          SidebarSide
	label         string
	checked       bool
	icon_at_start bool
}

pub struct SideMenu implements Owned, IClone, Drop {
pub mut:
	entries []SideMenuEntry
	fs      Native
	host    arc.Arc[Backend]
}

pub fn sidebar_side_context_menu(id string, host arc.Arc[Backend]) !SideContextMenu {
	mut owned := host
	defer { owned.drop() }
	settings := owned.get().get_settings()!
	return SideContextMenu{ id: id, current_position: settings.position, host: owned.clone() }
}

pub fn (menu &SideContextMenu) build() !SideMenu {
	mut fs := menu.host.get().one_native(Call{ kind: .global_fs })!
	defer { fs.drop() }
	return SideMenu{
		host:    menu.host.clone()
		fs:      fs.clone()
		entries: [
			SideMenuEntry{ side: .left, label: 'Left', checked: menu.current_position == .left, icon_at_start: true },
			SideMenuEntry{ side: .right, label: 'Right', checked: menu.current_position == .right, icon_at_start: true },
		]
	}
}

pub fn (menu &SideMenu) click(index int) ! {
	if index < 0 || index >= menu.entries.len { return error('sidebar menu index out of bounds') }
	side := menu.entries[index].side
	menu.host.get().perform(Call{ kind: .telemetry, text: 'Sidebar Side Changed', side: side })!
	// The native settings callback inserts the default agent object and sets Some(position).
	menu.host.get().perform(Call{ kind: .update_sidebar_position, objects: [menu.fs.clone()], side: side, flag: true })!
}

pub struct DraggedSidebar implements Copy {}

pub struct Empty implements Copy {}

pub fn (_ DraggedSidebar) render() Empty { return Empty{} }
