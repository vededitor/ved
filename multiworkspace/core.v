// SPDX-License-Identifier: GPL-3.0-or-later
module multiworkspace

import sync.arc

pub fn multi_workspace(workspace Native, host arc.Arc[Backend], window_id u64) !MultiWorkspace {
	mut member := workspace
	defer { member.drop() }
	mut services := host
	defer { services.drop() }
	settings := services.get().get_settings()!
	mut owner := MultiWorkspace{
		owner: arc.new(Session{
			window_id:           window_id
			host:                services.clone()
			active_workspace_id: share(member.resource().id)
			state:               share(State{ held: [HeldWorkspace{ workspace: member.clone(), activated_at: u64(0) }], previous_enabled: !settings.disable_ai && settings.agent_enabled })
		})
	}
	defer { owner.drop() }
	owner.add_binding(Binding{ kind: .settings, owner: owner.downgrade() })!
	owner.subscribe_to_workspace(&member)!
	owner.set_parent(&member)!
	return owner.clone()
}

fn (value &MultiWorkspace) add_binding(binding Binding) ! {
	mut capture := binding
	defer { capture.drop() }
	mut subscription := value.host().bind(value.host().resource.resource(), &capture)!
	defer { subscription.drop() }
	mut state := value.snapshot()
	defer { state.drop() }
	state.subscriptions << subscription.clone()
	value.session().state.replace(state.clone())
}

fn (value &MultiWorkspace) set_parent(workspace &Native) ! {
	value.host().perform(Call{ kind: .set_multi_workspace, objects: [workspace.clone()], owners: [value.downgrade()], active_ids: [value.session().active_workspace_id.clone()], window_id: value.session().window_id })!
}

pub fn (value &MultiWorkspace) subscribe_to_workspace(workspace &Native) ! {
	mut snapshot := value.host().workspace_snapshot(workspace)!
	defer { snapshot.drop() }
	value.add_binding(Binding{ kind: .project_paths, owner: value.downgrade(), workspace: [workspace.downgrade()], object: [snapshot.project.clone()] })!
	value.add_binding(Binding{ kind: .activate, owner: value.downgrade(), workspace: [workspace.downgrade()], object: [workspace.clone()] })!
}

pub fn (value &MultiWorkspace) settings_changed() ! {
	enabled := value.multi_workspace_enabled()!
	mut state := value.snapshot()
	defer { state.drop() }
	previous := state.previous_enabled
	if previous && !enabled { value.collapse_to_single_workspace()! }
	mut current := value.snapshot()
	defer { current.drop() }
	current.previous_enabled = enabled
	value.session().state.replace(current.clone())
}

pub fn (value &MultiWorkspace) register_sidebar(sidebar SidebarHandle) ! {
	mut incoming := sidebar
	defer { incoming.drop() }
	value.add_binding(Binding{ kind: .sidebar_changed, owner: value.downgrade(), object: [incoming.native.clone()] })!
	value.add_binding(Binding{ kind: .sidebar_serialize, owner: value.downgrade(), object: [incoming.native.clone()] })!
	mut state := value.snapshot()
	defer { state.drop() }
	state.sidebar = [incoming.clone()]
	value.session().state.replace(state.clone())
}

pub fn (value &MultiWorkspace) sidebar() ?SidebarHandle {
	mut state := value.snapshot()
	defer { state.drop() }
	if state.sidebar.len > 0 { return state.sidebar[0].clone() }
	return none
}

pub fn (value &MultiWorkspace) sidebar_side() !SidebarSide {
	mut state := value.snapshot()
	defer { state.drop() }
	if state.sidebar.len > 0 { return state.sidebar[0].side()! }
	return .left
}

pub fn (value &MultiWorkspace) sidebar_render_state() !SidebarRenderState {
	return SidebarRenderState{ open: value.sidebar_open() && value.multi_workspace_enabled()!, side: value.sidebar_side()! }
}

pub fn (value &MultiWorkspace) sidebar_open() bool {
	mut state := value.snapshot()
	defer { state.drop() }
	return state.sidebar_open
}

pub fn (value &MultiWorkspace) set_sidebar_overlay(overlay []Native) ! {
	mut incoming := NativeList{ values: overlay }
	defer { incoming.drop() }
	mut state := value.snapshot()
	defer { state.drop() }
	state.sidebar_overlay = incoming.values.clone()
	value.session().state.replace(state.clone())
	value.notify()!
}

pub fn (value &MultiWorkspace) set_pending_bindings_popup(popup []Native) ! {
	mut incoming := NativeList{ values: popup }
	defer { incoming.drop() }
	mut state := value.snapshot()
	defer { state.drop() }
	if incoming.values.len == 0 && state.pending_bindings_popup.len == 0 { return }
	state.pending_bindings_popup = incoming.values.clone()
	value.session().state.replace(state.clone())
	value.notify()!
}

pub fn (value &MultiWorkspace) pending_bindings_popup() NativeList {
	mut state := value.snapshot()
	defer { state.drop() }
	return NativeList{ values: state.pending_bindings_popup.clone() }
}

pub fn (value &MultiWorkspace) sidebar_has_notifications() !bool {
	mut state := value.snapshot()
	defer { state.drop() }
	if state.sidebar.len == 0 { return false }
	return state.sidebar[0].has_notifications()!
}

pub fn (value &MultiWorkspace) is_threads_list_view_active() !bool {
	mut state := value.snapshot()
	defer { state.drop() }
	if state.sidebar.len == 0 { return false }
	return state.sidebar[0].is_threads_list_view_active()!
}

pub fn (value &MultiWorkspace) multi_workspace_enabled() !bool {
	settings := value.host().get_settings()!
	return !settings.disable_ai && settings.agent_enabled
}

fn (value &MultiWorkspace) capture_previous_focus() ! {
	mut focus := value.host().native_list(Call{ kind: .window_focused, window_id: value.session().window_id })!
	defer { focus.drop() }
	mut state := value.snapshot()
	defer { state.drop() }
	state.previous_focus_handle = focus.values.clone()
	value.session().state.replace(state.clone())
}

fn (value &MultiWorkspace) prepare_and_focus_sidebar() ! {
	mut state := value.snapshot()
	defer { state.drop() }
	if state.sidebar.len > 0 {
		state.sidebar[0].prepare_for_focus()!
		state.sidebar[0].focus()!
	}
}

fn (value &MultiWorkspace) sidebar_contains_focus() !bool {
	mut state := value.snapshot()
	defer { state.drop() }
	if state.sidebar.len == 0 { return false }
	mut focus := state.sidebar[0].focus_handle()!
	defer { focus.drop() }
	return value.host().flag(Call{ kind: .focus_contains, objects: [focus.clone()], window_id: value.session().window_id })!
}

pub fn (value &MultiWorkspace) toggle_sidebar() ! {
	if !value.multi_workspace_enabled()! { return }
	if value.sidebar_open() {
		value.close_sidebar()!
	} else {
		value.capture_previous_focus()!
		value.open_sidebar()!
		value.prepare_and_focus_sidebar()!
	}
}

pub fn (value &MultiWorkspace) close_sidebar_action() ! {
	if !value.multi_workspace_enabled()! { return }
	if value.sidebar_open() { value.close_sidebar()! }
}

pub fn (value &MultiWorkspace) focus_sidebar() ! {
	if !value.multi_workspace_enabled()! { return }
	if value.sidebar_open() {
		if value.sidebar_contains_focus()! {
			value.restore_previous_focus(false)!
		} else {
			value.capture_previous_focus()!
			value.prepare_and_focus_sidebar()!
		}
	} else {
		value.capture_previous_focus()!
		value.open_sidebar()!
		value.prepare_and_focus_sidebar()!
	}
}

pub fn (value &MultiWorkspace) open_sidebar() ! {
	value.host().perform(Call{ kind: .telemetry, text: 'Sidebar Toggled', action: 'open', side: value.sidebar_side()! })!
	value.apply_open_sidebar()!
}

pub fn (value &MultiWorkspace) restore_open_sidebar() ! { value.apply_open_sidebar()! }

pub fn (value &MultiWorkspace) apply_open_sidebar() ! {
	mut state := value.snapshot()
	defer { state.drop() }
	state.sidebar_open = true
	value.session().state.replace(state.clone())
	value.retain_active_workspace()!
	mut current := value.snapshot()
	defer { current.drop() }
	mut focus := NativeList{}
	defer { focus.drop() }
	if current.sidebar.len > 0 { focus.values << current.sidebar[0].focus_handle()! }
	for i in 0 .. current.held.len {
		mut objects := NativeList{ values: [current.held[i].workspace.clone()] }
		defer { objects.drop() }
		objects.values << focus.values.clone()
		value.host().perform(Call{ kind: .set_sidebar_focus, objects: objects.values.clone(), flag: focus.values.len > 0 })!
	}
	value.serialize()!
	value.notify()!
}

pub fn (value &MultiWorkspace) close_sidebar() ! {
	value.host().perform(Call{ kind: .telemetry, text: 'Sidebar Toggled', action: 'close', side: value.sidebar_side()! })!
	mut state := value.snapshot()
	defer { state.drop() }
	state.sidebar_open = false
	value.session().state.replace(state.clone())
	for i in 0 .. state.held.len {
		value.host().perform(Call{ kind: .set_sidebar_focus, objects: [state.held[i].workspace.clone()] })!
	}
	if value.sidebar_contains_focus()! {
		value.restore_previous_focus(true)!
	} else {
		mut current := value.snapshot()
		defer { current.drop() }
		current.previous_focus_handle.clear()
		value.session().state.replace(current.clone())
	}
	value.serialize()!
	value.notify()!
}

pub fn (value &MultiWorkspace) restore_previous_focus(clear bool) ! {
	mut state := value.snapshot()
	defer { state.drop() }
	mut focus := NativeList{ values: state.previous_focus_handle.clone() }
	defer { focus.drop() }
	if clear {
		state.previous_focus_handle.clear()
		value.session().state.replace(state.clone())
	}
	if focus.values.len > 0 && value.host().flag(Call{ kind: .focus_rendered, objects: [focus.values[0].clone()], window_id: value.session().window_id })! {
		value.host().perform(Call{ kind: .focus, objects: [focus.values[0].clone()], window_id: value.session().window_id })!
	} else {
		value.focus_active_workspace()!
	}
}

pub fn (value &MultiWorkspace) sync_sidebar_to_workspace(workspace &Native) ! {
	mut state := value.snapshot()
	defer { state.drop() }
	if !state.sidebar_open { return }
	mut objects := NativeList{ values: [workspace.clone()] }
	defer { objects.drop() }
	if state.sidebar.len > 0 { objects.values << state.sidebar[0].focus_handle()! }
	value.host().perform(Call{ kind: .set_sidebar_focus, objects: objects.values.clone(), flag: objects.values.len == 2 })!
}

pub fn (value &MultiWorkspace) focus_active_workspace() ! {
	mut workspace := value.workspace()
	defer { workspace.drop() }
	mut focus := value.host().one_native(Call{ kind: .fallback_focus, objects: [workspace.clone()], window_id: value.session().window_id })!
	defer { focus.drop() }
	value.host().perform(Call{ kind: .focus, objects: [focus.clone()], window_id: value.session().window_id })!
}
