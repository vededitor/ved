// SPDX-License-Identifier: GPL-3.0-or-later
module workspacestatusbar

import sync.arc

/// Describes how a status-bar item can be hidden by the user.
///
/// Every [`StatusItemView`] must either provide this (so that the user gets a
/// "Hide Button" entry in the right-click menu) or explicitly return `None`
/// to opt out. Returning `None` should be reserved for items that are
/// already conditional on some other setting exposed elsewhere (e.g., the
/// activity indicator, which disappears on its own once there's no work to
/// display).
pub struct HideStatusItem implements Drop {
	hide arc.Arc[HideAction]
}

pub fn new_hide_status_item(hide HideAction) HideStatusItem {
	return HideStatusItem{ hide: arc.new(hide) }
}

pub fn (mut item HideStatusItem) drop() { item.hide.drop() }

pub fn (item &HideStatusItem) clone() HideStatusItem {
	return HideStatusItem{ hide: item.hide.clone() }
}

/// Persists the hide by updating the user settings file.
pub fn (item &HideStatusItem) apply(host &Host) ! {
	fs := host.global_fs()!
	host.update_settings_file(fs, item.clone())!
}

pub fn (item &HideStatusItem) update(mut settings SettingsContent) ! {
	item.hide.get().apply(mut settings)!
}

pub struct SidebarStatus implements Owned {
pub:
	open              bool
	side              SidebarSide
	has_notifications bool
	show_toggle       bool
}

pub fn query_sidebar(multi_workspace &[]arc.Weak[MultiWorkspace]) SidebarStatus {
	if (*multi_workspace).len == 0 { return SidebarStatus{} }
	mut owner := (*multi_workspace)[0].upgrade() or { return SidebarStatus{} }
	defer { owner.drop() }
	value := owner.get()
	return SidebarStatus{ open: value.sidebar_open && value.enabled, side: value.side, has_notifications: value.has_notifications, show_toggle: value.enabled }
}

pub struct StatusBarState implements Drop {
mut:
	left_items      []StatusItemViewHandle
	right_items     []StatusItemViewHandle
	active_pane     arc.Arc[Pane]
	multi_workspace []arc.Weak[MultiWorkspace]
	focus           arc.Arc[FocusHandle]
	observations    []Subscription
}

pub fn (mut state StatusBarState) drop() {
	for state.left_items.len > 0 { drop_owned(state.left_items.pop()) }
	for state.right_items.len > 0 { drop_owned(state.right_items.pop()) }
	for state.multi_workspace.len > 0 {
		mut value := state.multi_workspace.pop()
		value.drop()
	}
	for state.observations.len > 0 { drop_owned(state.observations.pop()) }
	state.active_pane.drop()
	state.focus.drop()
	unsafe {
		state.left_items.free()
		state.right_items.free()
		state.multi_workspace.free()
		state.observations.free()
	}
}

pub struct StatusBar implements Drop {
	core arc.Arc[StatusBarState]
}

pub fn (mut bar StatusBar) drop() { bar.core.drop() }

pub fn new_status_bar(active_pane &arc.Arc[Pane], multi_workspace []arc.Weak[MultiWorkspace], host &Host) !StatusBar {
	focus := host.new_focus_handle()!
	core := arc.new(StatusBarState{ active_pane: active_pane.clone(), multi_workspace: multi_workspace, focus: focus })
	observation := host.observe_pane(active_pane, PaneObserver{ owner: core.downgrade() })!
	mut state := unsafe { core.get() }
	state.observations << observation
	result := StatusBar{ core: core }
	result.update_active_pane_item()!
	return result
}

pub struct PaneObserver implements Drop {
	owner arc.Weak[StatusBarState]
}

pub fn (mut observer PaneObserver) drop() { observer.owner.drop() }

pub fn (observer &PaneObserver) invoke() !bool {
	owner := observer.owner.upgrade() or { return false }
	mut bar := StatusBar{ core: owner }
	defer { bar.drop() }
	bar.update_active_pane_item()!
	return true
}

pub fn (bar &StatusBar) focus_handle() arc.Arc[FocusHandle] { return bar.core.get().focus.clone() }

pub fn (bar &StatusBar) set_multi_workspace(workspace arc.Weak[MultiWorkspace], host &Host) ! {
	mut state := unsafe { bar.core.get() }
	for state.multi_workspace.len > 0 {
		mut previous := state.multi_workspace.pop()
		previous.drop()
	}
	state.multi_workspace << workspace
	host.notify(&bar.core)!
}

struct ActiveItemSnapshot implements Drop {
mut:
	values []arc.Arc[ItemHandle]
}

fn active_item_snapshot(pane &arc.Arc[Pane]) ActiveItemSnapshot {
	mut items := []arc.Arc[ItemHandle]{}
	if pane.get().active_items.len > 0 { items << pane.get().active_items[0].clone() }
	return ActiveItemSnapshot{ values: items }
}

fn (mut snapshot ActiveItemSnapshot) drop() {
	for snapshot.values.len > 0 {
		mut value := snapshot.values.pop()
		value.drop()
	}
	unsafe { snapshot.values.free() }
}

pub fn (bar &StatusBar) add_left_item(item StatusItemViewHandle, host &Host) ! {
	mut snapshot := active_item_snapshot(&bar.core.get().active_pane)
	defer { snapshot.drop() }
	item.set_active_pane_item(&snapshot.values)!
	mut state := unsafe { bar.core.get() }
	state.left_items << item
	host.notify(&bar.core)!
}

pub fn (bar &StatusBar) add_right_item(item StatusItemViewHandle, host &Host) ! {
	mut snapshot := active_item_snapshot(&bar.core.get().active_pane)
	defer { snapshot.drop() }
	item.set_active_pane_item(&snapshot.values)!
	mut state := unsafe { bar.core.get() }
	state.right_items << item
	host.notify(&bar.core)!
}

pub fn (bar &StatusBar) item_of_type(type_id u64) ?AnyView {
	state := bar.core.get()
	for i in 0 .. state.left_items.len {
		if state.left_items[i].owner.get().type_id() == type_id {
			return state.left_items[i].to_any()
		}
	}
	for i in 0 .. state.right_items.len {
		if state.right_items[i].owner.get().type_id() == type_id {
			return state.right_items[i].to_any()
		}
	}
	return none
}

pub fn (bar &StatusBar) set_active_pane(active_pane &arc.Arc[Pane], host &Host) ! {
	mut state := unsafe { bar.core.get() }
	state.active_pane.drop()
	state.active_pane = active_pane.clone()
	observation := host.observe_pane(active_pane, PaneObserver{ owner: bar.core.downgrade() })!
	for state.observations.len > 0 { drop_owned(state.observations.pop()) }
	state.observations << observation
	bar.update_active_pane_item()!
}

pub fn (bar &StatusBar) update_active_pane_item() ! {
	state := bar.core.get()
	mut snapshot := active_item_snapshot(&state.active_pane)
	defer { snapshot.drop() }
	for i in 0 .. state.left_items.len {
		state.left_items[i].set_active_pane_item(&snapshot.values)!
	}
	for i in 0 .. state.right_items.len {
		state.right_items[i].set_active_pane_item(&snapshot.values)!
	}
}

/// Moves focus between the interactive controls within the status bar in
/// response to arrow keys. Navigation is clamped to the status bar so
/// arrows move between items and stop at the ends (ARIA toolbar semantics);
/// Tab is still used to leave the toolbar.
pub fn (bar &StatusBar) move_item_focus(forward bool, host &Host) ! {
	mut previous := host.focused()!
	defer { previous.drop() }
	if forward { host.focus_next()! } else { host.focus_previous()! }
	mut current := host.focused()!
	defer { current.drop() }
	landed := current.values.len > 0 && host.focus_contains(&bar.core.get().focus, &current.values[0])!
	if !landed && previous.values.len > 0 { host.focus(&previous.values[0])! }
	host.notify(&bar.core)!
}

pub struct KeyDownBinding implements Drop {
	owner arc.Weak[StatusBarState]
}

pub fn (mut binding KeyDownBinding) drop() { binding.owner.drop() }

pub fn (binding &KeyDownBinding) invoke(key string, modified bool, host &Host) !bool {
	if modified || (key != 'right' && key != 'left') { return false }
	owner := binding.owner.upgrade() or { return false }
	mut bar := StatusBar{ core: owner }
	defer { bar.drop() }
	bar.move_item_focus(key == 'right', host)!
	host.stop_propagation()!
	return true
}

pub fn (bar &StatusBar) render(window &Window, theme &Theme) !RenderTree {
	sidebar := query_sidebar(&bar.core.get().multi_workspace)
	mut rounded_left := f32(0)
	mut rounded_right := f32(0)
	mut margin_bottom := f32(0)
	mut margin_top := f32(0)
	mut border_bottom := f32(0)
	if window.decorations == .client {
		if !(window.tiled_bottom || window.tiled_right) && !(sidebar.open && sidebar.side == .right) {
			rounded_right = theme.rounding
		}
		if !(window.tiled_bottom || window.tiled_left) && !(sidebar.open && sidebar.side == .left) {
			rounded_left = theme.rounding
		}
		// This border is to avoid a transparent gap in the rounded corners
		margin_bottom = -1
		// Running on Wayland and using some scaling levels other than 100% causes a
		// 1px gap above the status bar; adding a margin avoids this.
		if window.platform == .linux && window.wayland && window.scale_factor != 1 {
			margin_top = -1
		}
		border_bottom = 1
	}
	// Expose the status bar as an ARIA toolbar so assistive technology
	// announces it as a toolbar and region navigation can reach its
	// controls. The controls inside form a tab group: region navigation
	// lands on the first control (per the ARIA toolbar pattern), Tab
	// steps through them, and arrow keys move between them once focus is
	// inside.
	return RenderTree{ focus: bar.focus_handle(), binding: KeyDownBinding{ owner: bar.core.downgrade() }, gap_rem: theme.base08_rem, padding_rem: theme.base04_rem, background: theme.background, rounded_bottom_left: rounded_left, rounded_bottom_right: rounded_right, margin_bottom: margin_bottom, margin_top: margin_top, border_bottom: border_bottom, border_color: theme.background, left: bar.render_left_tools(&sidebar, theme)!, right: bar.render_right_tools(&sidebar, theme)! }
}

pub fn (bar &StatusBar) render_left_tools(sidebar &SidebarStatus, theme &Theme) !Node {
	mut node := Node{ kind: 'h_flex', styles: ['gap_1', 'min_w_0', 'overflow_x_hidden'] }
	if sidebar.show_toggle && !sidebar.open && sidebar.side == .left {
		node.children << bar.render_sidebar_toggle(sidebar, theme)
	}
	state := bar.core.get()
	for i in 0 .. state.left_items.len {
		node.children << render_hideable_item('status-bar-left', uint(i), &state.left_items[i])!
	}
	return node
}

pub fn (bar &StatusBar) render_right_tools(sidebar &SidebarStatus, theme &Theme) !Node {
	mut node := Node{ kind: 'h_flex', styles: ['flex_shrink_0', 'gap_1', 'overflow_x_hidden'] }
	state := bar.core.get()
	for offset in 0 .. state.right_items.len {
		index := state.right_items.len - 1 - offset
		node.children << render_hideable_item('status-bar-right', uint(index), &state.right_items[index])!
	}
	if sidebar.show_toggle && !sidebar.open && sidebar.side == .right {
		node.children << bar.render_sidebar_toggle(sidebar, theme)
	}
	return node
}

pub fn (_ &StatusBar) render_sidebar_toggle(sidebar &SidebarStatus, theme &Theme) Node {
	right := sidebar.side == .right
	return Node{
		kind:    'sidebar_toggle'
		toggles: [SidebarToggle{
			anchor:           if right {
				'bottom_right'
			} else {
				'bottom_left'
			}
			attach:           if right { 'top_right' } else { 'top_left' }
			icon:             if right {
				'threads_sidebar_right_closed'
			} else {
				'threads_sidebar_left_closed'
			}
			indicator:        sidebar.has_notifications
			indicator_border: theme.background
			divider_before:   right
			divider_after:    !right
		}]
	}
}

pub fn render_hideable_item(side string, index uint, item &StatusItemViewHandle) !Node {
	view := item.to_any()
	mut setting := item.hide_setting()!
	defer { setting.drop() }
	if setting.values.len == 0 { return Node{ kind: 'view', views: [view] } }
	hide := setting.values.pop()
	return Node{ kind: 'right_click_menu', hide_menus: [HideMenu{ id: '${side}-item-menu-${index}', view: view, hide: hide }] }
}

/// Appends a "Hide Button" entry aligned with surrounding toggleable entries.
pub fn add_hide_button_entry(menu ContextMenu, hide HideStatusItem) ContextMenu {
	mut result := menu
	result.entries << MenuEntry{ hide: hide }
	return result
}
