// SPDX-License-Identifier: GPL-3.0-or-later
module panegroup

import sync.arc

// Typed GPUI, workspace, theme and call services live outside this source.
// Returned native owners and registered callbacks transfer ownership. Borrowed
// render nodes are valid only for the duration of the native method call.
pub interface Host {
	cursor_position(pane &arc.Arc[Native]) ?Point
	has_focus(pane &arc.Arc[Native]) bool
	settings() Settings
	theme() Theme
	project_remote_id(project &arc.Arc[Native]) ?u64
	participant(call &arc.Arc[Native], peer_id u64) []Participant
	participant_color(index int) Color
	agent_color() Color
	fade_color(color Color, amount f32) Color
	join_project(project_id u64, user_id u64, app_state arc.Arc[Native], error_prompt string)
	request_layout(style LayoutStyle) u64
	drag_state(global_id u64) arc.Arc[DragState]
	insert_hitbox(bounds Bounds, block_mouse bool) arc.Arc[Native]
	layout_as_root(element &Element, size Size)
	prepaint_at(element &Element, origin Point)
	paint_element(element &Element)
	paint_quad(quad Quad)
	set_window_cursor(cursor Cursor)
	set_hitbox_cursor(cursor Cursor, hitbox &arc.Arc[Native])
	hitbox_hovered(hitbox &arc.Arc[Native]) bool
	on_mouse_down(handler MouseDownHandler)
	on_mouse_move(handler MouseMoveHandler)
	on_mouse_up(handler MouseUpHandler)
	serialize_workspace(workspace &arc.Arc[Native]) !
	stop_propagation()
	refresh()
	log_error(message &string)
}

pub struct PlaceholderHost {}

pub struct LayoutStyle implements Copy {
pub:
	grow            f32 = 1
	shrink          f32 = 1
	basis_relative  f32
	width_relative  f32 = 1
	height_relative f32 = 1
}

pub enum Cursor {
	resize_row
	resize_column
}

pub enum QuadKind {
	fill
	border
}

pub struct Quad implements Copy {
pub:
	kind         QuadKind
	bounds       Bounds
	background   Color
	border       Color
	border_width f32
}

pub enum LocationKind {
	shared_project
	unshared_project
	external
}

pub struct Participant implements IClone, Drop {
pub mut:
	username   string
	legacy_id  u64
	index      int
	location   LocationKind
	project_id u64
}

@[markused]
pub fn (mut participant Participant) drop() { participant.username = '' }

pub enum CollaboratorKind {
	peer
	agent
}

pub struct CollaboratorId implements Copy {
pub:
	kind    CollaboratorKind
	peer_id u64
}

pub struct FollowerState implements IClone, Drop {
pub mut:
	leader       CollaboratorId
	center_pane  arc.Arc[Native] @[required]
	active_view  ?u64
	shared_views []u64
	dock_panes   []arc.Arc[Native]
}

@[markused]
pub fn (mut state FollowerState) drop() {
	state.center_pane.drop()
	state.shared_views = []u64{}
	state.dock_panes = []arc.Arc[Native]{}
}
