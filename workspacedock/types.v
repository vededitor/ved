// SPDX-License-Identifier: GPL-3.0-or-later
module workspacedock

pub const resize_handle_size = f32(6)
pub const panel_size_state_key = 'dock_panel_size'

pub enum PanelEvent {
	zoom_in
	zoom_out
	activate
	close
}

pub enum DockPosition {
	left
	bottom
	right
}

pub enum SettingsDockPosition {
	left
	bottom
	right
}

pub enum TerminalDockPosition {
	left
	bottom
	right
}

pub enum Axis {
	horizontal
	vertical
}

pub enum Anchor {
	bottom_left
	top_left
	bottom_right
	top_right
}

pub enum SubscriptionKind {
	dock_focus
	workspace_zoom
	workspace_focus_in
	dock_observe
	panel_observe
	panel_position
	panel_default_size
	panel_event
	buttons_observe
	settings
}

pub enum MenuKind {
	position
	flex_width
	fixed_width
	hide
	separator
}

pub struct FocusHandle implements Copy {
pub:
	id u64
}

pub struct Action implements Owned {
pub:
	name string
}

pub fn (a &Action) clone() Action { return Action{ name: a.name.clone() } }

pub struct HideStatusItem implements Owned {
pub:
	setting string
	value   bool
}

pub fn (h &HideStatusItem) clone() HideStatusItem {
	return HideStatusItem{ setting: h.setting.clone(), value: h.value }
}

pub struct PanelSizeState implements Copy {
pub mut:
	size ?f32
	flex ?f32
}

pub struct WorkspaceSettings {
pub:
	resize_all_panels_in_dock [3]bool
	focus_follows_mouse       bool
}

pub struct DockData implements Owned {
pub:
	visible      bool
	active_panel []string
	zoom         bool
}

pub fn (d &DockData) clone() DockData {
	mut names := []string{}
	for i in 0 .. d.active_panel.len { names << d.active_panel[i].clone() }
	return DockData{ visible: d.visible, active_panel: names, zoom: d.zoom }
}

pub fn dock_position_from_settings(p SettingsDockPosition) DockPosition {
	return match p {
		.left { .left }
		.bottom { .bottom }
		.right { .right }
	}
}

pub fn (p DockPosition) into_settings() SettingsDockPosition {
	return match p {
		.left { .left }
		.bottom { .bottom }
		.right { .right }
	}
}

pub fn dock_position_from_terminal(p TerminalDockPosition) DockPosition {
	return match p {
		.left { .left }
		.bottom { .bottom }
		.right { .right }
	}
}

pub fn (p DockPosition) label() string {
	return match p {
		.left { 'Left' }
		.bottom { 'Bottom' }
		.right { 'Right' }
	}
}

pub fn (p DockPosition) axis() Axis {
	return match p {
		.left, .right { .horizontal }
		.bottom { .vertical }
	}
}

fn (state &PanelSizeState) copy() PanelSizeState {
	mut size := ?f32(none)
	mut flex := ?f32(none)
	if value := state.size { size = value }
	if value := state.flex { flex = value }
	return PanelSizeState{ size: size, flex: flex }
}
