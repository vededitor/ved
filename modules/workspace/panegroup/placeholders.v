// SPDX-License-Identifier: GPL-3.0-or-later

module panegroup

import sync.arc

// Missing sibling services fail explicitly until the native host is supplied.

pub fn (_ PlaceholderHost) cursor_position(pane &arc.Arc[Native]) ?Point {
	panic('missing panegroup service: cursor_position')
}

pub fn (_ PlaceholderHost) has_focus(pane &arc.Arc[Native]) bool {
	panic('missing panegroup service: has_focus')
}

pub fn (_ PlaceholderHost) settings() Settings { panic('missing panegroup service: settings') }

pub fn (_ PlaceholderHost) theme() Theme { panic('missing panegroup service: theme') }

pub fn (_ PlaceholderHost) project_remote_id(project &arc.Arc[Native]) ?u64 {
	panic('missing panegroup service: project_remote_id')
}

pub fn (_ PlaceholderHost) participant(call &arc.Arc[Native], peer_id u64) []Participant {
	panic('missing panegroup service: participant')
}

pub fn (_ PlaceholderHost) participant_color(index int) Color {
	panic('missing panegroup service: participant_color')
}

pub fn (_ PlaceholderHost) agent_color() Color { panic('missing panegroup service: agent_color') }

pub fn (_ PlaceholderHost) fade_color(color Color, amount f32) Color {
	panic('missing panegroup service: fade_color')
}

pub fn (_ PlaceholderHost) join_project(project_id u64, user_id u64, app_state arc.Arc[Native], error_prompt string) {
	panic('missing panegroup service: join_project')
}

pub fn (_ PlaceholderHost) request_layout(style LayoutStyle) u64 {
	panic('missing panegroup service: request_layout')
}

pub fn (_ PlaceholderHost) drag_state(global_id u64) arc.Arc[DragState] {
	panic('missing panegroup service: drag_state')
}

pub fn (_ PlaceholderHost) insert_hitbox(bounds Bounds, block_mouse bool) arc.Arc[Native] {
	panic('missing panegroup service: insert_hitbox')
}

pub fn (_ PlaceholderHost) layout_as_root(element &Element, size Size) {
	panic('missing panegroup service: layout_as_root')
}

pub fn (_ PlaceholderHost) prepaint_at(element &Element, origin Point) {
	panic('missing panegroup service: prepaint_at')
}

pub fn (_ PlaceholderHost) paint_element(element &Element) {
	panic('missing panegroup service: paint_element')
}

pub fn (_ PlaceholderHost) paint_quad(quad Quad) { panic('missing panegroup service: paint_quad') }

pub fn (_ PlaceholderHost) set_window_cursor(cursor Cursor) {
	panic('missing panegroup service: set_window_cursor')
}

pub fn (_ PlaceholderHost) set_hitbox_cursor(cursor Cursor, hitbox &arc.Arc[Native]) {
	panic('missing panegroup service: set_hitbox_cursor')
}

pub fn (_ PlaceholderHost) hitbox_hovered(hitbox &arc.Arc[Native]) bool {
	panic('missing panegroup service: hitbox_hovered')
}

pub fn (_ PlaceholderHost) on_mouse_down(handler MouseDownHandler) {
	panic('missing panegroup service: on_mouse_down')
}

pub fn (_ PlaceholderHost) on_mouse_move(handler MouseMoveHandler) {
	panic('missing panegroup service: on_mouse_move')
}

pub fn (_ PlaceholderHost) on_mouse_up(handler MouseUpHandler) {
	panic('missing panegroup service: on_mouse_up')
}

pub fn (_ PlaceholderHost) serialize_workspace(workspace &arc.Arc[Native]) ! {
	panic('missing panegroup service: serialize_workspace')
}

pub fn (_ PlaceholderHost) stop_propagation() {
	panic('missing panegroup service: stop_propagation')
}

pub fn (_ PlaceholderHost) refresh() { panic('missing panegroup service: refresh') }

pub fn (_ PlaceholderHost) log_error(message &string) {
	panic('missing panegroup service: log_error')
}
