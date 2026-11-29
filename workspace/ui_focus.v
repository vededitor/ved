// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

import math

pub enum PartBehavior {
	toolbar
	landmark
}

// A major window region has a container and, for landmarks, an interactive
// content target. Screen readers focus the landmark wrapper; other users focus
// the content. A toolbar always descends to its first usable control.
pub struct FocusablePart {
pub mut:
	container u64
	behavior  PartBehavior
	content   u64
}

pub fn FocusablePart.toolbar(container u64) FocusablePart {
	return FocusablePart{ container: container }
}

pub fn FocusablePart.landmark(wrapper u64, content u64) FocusablePart {
	return FocusablePart{ container: wrapper, behavior: .landmark, content: content }
}

pub fn (part FocusablePart) contains_focused(window &Window) bool {
	return window.contains_focus(part.container) || (part.behavior == .landmark && window.contains_focus(part.content))
}

// These wrapper handles expose the Main/Editor and Complementary/Dock regions
// to assistive technology, which otherwise only sees their inner views.
pub struct RegionFocusHandles {
pub mut:
	left_dock   u64
	right_dock  u64
	bottom_dock u64
	editor      u64
}

pub fn RegionFocusHandles.new(mut cx WorkspaceContext) RegionFocusHandles {
	return RegionFocusHandles{ left_dock: cx.allocate_id(), right_dock: cx.allocate_id(), bottom_dock: cx.allocate_id(), editor: cx.allocate_id() }
}

pub fn (handles RegionFocusHandles) dock(position DockPosition) u64 {
	return match position {
		.left { handles.left_dock }
		.right { handles.right_dock }
		.bottom { handles.bottom_dock }
	}
}

pub fn dock_content_handle(dock &Dock) u64 {
	if panel := dock.active_panel() { return panel.activation_focus_id }
	return dock.focus_id
}

// Stable cyclic order: title bar, left dock, editor, right dock, bottom dock,
// status bar. Closed docks are skipped; toolbars focus their first control.
pub fn (self &Workspace) focusable_parts() []FocusablePart {
	mut parts := []FocusablePart{}
	if self.titlebar_item != none { parts << FocusablePart.toolbar(self.titlebar_focus_handle) }
	for dock in self.docks {
		if dock.position == .left && dock.open {
			parts << FocusablePart.landmark(self.region_focus_handles.left_dock, dock_content_handle(dock))
		}
	}
	mut center_id := self.last_active_center_pane or { u64(0) }
	if self.pane_index(center_id) == none && self.center.pane_ids.len > 0 {
		center_id = self.center.pane_ids[0]
	}
	if index := self.pane_index(center_id) {
		parts << FocusablePart.landmark(self.region_focus_handles.editor, self.panes[index].focus_id)
	}
	for position in [DockPosition.right, .bottom] {
		for dock in self.docks {
			if dock.position == position && dock.open {
				parts << FocusablePart.landmark(self.region_focus_handles.dock(position), dock_content_handle(dock))
			}
		}
	}
	parts << FocusablePart.toolbar(self.status_bar_id)
	return parts
}

pub fn (mut self Workspace) move_part_focus(forward bool, mut window Window, mut cx WorkspaceContext) {
	parts := self.focusable_parts()
	if parts.len == 0 { return }
	mut current := -1
	for i, part in parts {
		if part.contains_focused(window) {
			current = i
			break
		}
	}
	next := if current < 0 {
		0
	} else if forward {
		(current + 1) % parts.len
	} else {
		(current + parts.len - 1) % parts.len
	}
	part := parts[next]
	if part.behavior == .toolbar {
		// Focus the first toolbar control. If none exists, retain its container
		// rather than letting keyboard navigation escape to an unrelated region.
		window.focus(part.container)
		window.advance_focus(true)
		if !window.contains_focus(part.container) { window.focus(part.container) }
	} else {
		window.focus(if window.a11y_active { part.container } else { part.content })
	}
	cx.notify()
}

// Arrow navigation stops at toolbar ends; Tab still leaves the toolbar.
pub fn (mut self Workspace) move_titlebar_item_focus(forward bool, mut window Window, mut cx WorkspaceContext) {
	previous := window.focus_id
	window.advance_focus(forward)
	if !window.contains_focus(self.titlebar_focus_handle) && previous != 0 {
		window.focus(previous)
	}
	cx.notify()
}

pub fn leader_border_for_pane(states map[string]FollowerState, pane_id u64, cx &WorkspaceContext) ?Element {
	mut leader := ?CollaboratorId(none)
	for key, state in states {
		if state.pane() == pane_id {
			leader = collaborator_from_key(key)
			break
		}
	}
	id := leader or { return none }
	mut color := cx.agent_cursor_color.clone()
	if id.kind == .peer {
		call := cx.active_call or { return none }
		participant := call.remote_participant_for_peer_id(id.peer_id) or { return none }
		if cx.participant_colors.len == 0 {
			color = 'participant:${participant.participant_index}'
		} else {
			color = cx.participant_colors[participant.participant_index % cx.participant_colors.len].clone()
		}
	}
	return Element{ kind: 'leader_border', properties: {
		'position':         'absolute'
		'size':             'full'
		'left':             '0'
		'top':              '0'
		'border_width':     '2'
		'border_color':     color
		'alpha_multiplier': '0.7'
	} }
}

pub fn px_with_ui_font_fallback(value u32, cx &WorkspaceContext) f32 {
	return if value == 0 { cx.ui_font_size } else { f32(value) }
}

pub fn adjust_active_dock_size_by_px(delta f32, mut view Workspace, mut window Window, mut cx WorkspaceContext) {
	for dock in view.docks {
		if window.contains_focus(dock.focus_id) || dock.contains_focus(window.focus_id) {
			if size := view.dock_size(dock.clone()) {
				view.resize_dock(dock.position, f32(size) + delta, mut window, mut cx)
			}
			return
		}
	}
}

pub fn adjust_open_docks_size_by_px(delta f32, mut view Workspace, mut window Window, mut cx WorkspaceContext) {
	mut positions := []DockPosition{}
	mut sizes := []f32{}
	for dock in view.docks {
		if dock.open {
			if size := view.dock_size(dock.clone()) {
				positions << dock.position
				sizes << f32(size) + delta
			}
		}
	}
	for i, position in positions { view.resize_dock(position, sizes[i], mut window, mut cx) }
}

pub fn (mut self Workspace) resize_dock(position DockPosition, new_size f32, mut window Window, mut cx WorkspaceContext) {
	match position {
		.left { self.resize_left_dock(new_size, mut window, mut cx) }
		.right { self.resize_right_dock(new_size, mut window, mut cx) }
		.bottom { self.resize_bottom_dock(new_size, mut window, mut cx) }
	}
}

fn (mut self Workspace) apply_dock_size(position DockPosition, size f64, flex ?f64, mut cx WorkspaceContext) {
	mut persist_keys := []string{}
	mut persist_states := []PanelSizeState{}
	for mut dock in self.docks {
		if dock.position != position { continue }
		active := dock.active_panel() or { continue }
		active_flexible := position != .bottom && active.flexible
		dock.size = math.round(math.max(size, 6))
		for mut panel in dock.panels {
			flexible := position != .bottom && panel.flexible
			if panel.id != active.id && (!dock.resize_all_panels || flexible != active_flexible) {
				continue
			}
			if flexible {
				panel.size_state.flex = flex
			} else {
				panel.size_state.size = math.round(math.max(size, 6))
			}
			persist_keys << panel.key.clone()
			persist_states << panel.size_state.clone()
			cx.emit('panel.size_state_changed', panel.id, {})
		}
	}
	for index, key in persist_keys {
		self.persist_panel_size_state(key.clone(), persist_states[index].clone(), mut cx)
	}
	cx.notify()
	cx.emit('dock.resize_panel_sizes', self.id, {
		'position': position.str()
		'size':     size.str()
		'flex':     if value := flex { value.str() } else { '' }
	})
}

pub fn (mut self Workspace) resize_left_dock(new_size f32, mut window Window, mut cx WorkspaceContext) {
	mut size := math.min(f64(new_size), f64(self.bounds.width - 6))
	for dock in self.docks {
		if dock.position == .right && dock.open {
			if panel := dock.active_panel() {
				opposite := panel.size_state.size or { panel.default_size }
				if opposite + size > self.bounds.width { size = self.bounds.width - opposite }
			}
		}
	}
	flex := self.dock_flex_for_size(.left, size)
	self.apply_dock_size(.left, size, flex, mut cx)
}

pub fn (mut self Workspace) resize_right_dock(new_size f32, mut window Window, mut cx WorkspaceContext) {
	mut size := math.min(f64(new_size), f64(self.bounds.width - 6))
	for dock in self.docks {
		if dock.position == .left && dock.open {
			if panel := dock.active_panel() {
				opposite := panel.size_state.size or { panel.default_size }
				if opposite + size > self.bounds.width { size = self.bounds.width - opposite }
			}
		}
	}
	flex := self.dock_flex_for_size(.right, size)
	self.apply_dock_size(.right, size, flex, mut cx)
}

pub fn (mut self Workspace) resize_bottom_dock(new_size f32, mut window Window, mut cx WorkspaceContext) {
	self.apply_dock_size(.bottom, math.min(f64(new_size), f64(self.bounds.height - 6)), none, mut cx)
}
