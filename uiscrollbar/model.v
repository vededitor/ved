// SPDX-License-Identifier: GPL-3.0-or-later
module uiscrollbar

import math

pub const editor_scrollbar_width = f32(15)
pub const scrollbar_padding = f32(4)
pub const border_width = f32(1)
pub const hide_delay_ms = u64(1000)
pub const hide_duration_ms = f64(400)
pub const show_duration_ms = f64(50)

pub enum Axis {
	horizontal
	vertical
}

pub enum ScrollAxes {
	horizontal
	vertical
	both
}

pub enum ShowScrollbar {
	auto
	system
	always
	never
}

pub enum ShowBehavior {
	always
	autohide
	never
}

pub enum ReservedSpace {
	none
	thumb
	track
	stable_track
}

pub enum ScrollbarStyle {
	regular
	editor
}

pub enum RevealPolicy {
	scroll_or_content_change
	scroll_only
}

pub enum VisibilityKind {
	visible
	animating
	thumb_hidden
	hidden
	disabled
}

pub enum ThumbKind {
	inactive
	hover
	dragging
}

pub enum ParentHoverEvent {
	within
	entered
	exited
	outside
}

pub enum DispatchPhase {
	capture
	bubble
}

pub enum HandleKind {
	scroll
	uniform_list
	list
}

pub enum MouseButton {
	none
	left
	right
	middle
}

pub enum HitboxBehavior {
	normal
	block_mouse_except_scroll
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct Edges {
pub:
	top    f32
	right  f32
	bottom f32
	left   f32
}

pub struct Corners {
pub:
	top_left     f32
	top_right    f32
	bottom_right f32
	bottom_left  f32
}

pub struct Color {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct AbsoluteLength {
pub:
	value f32
	rem   bool
}

pub struct ParentStyle {
pub:
	radii   [4]AbsoluteLength
	borders [4]AbsoluteLength
}

pub struct ReservedAxes {
pub:
	x ReservedSpace
	y ReservedSpace
}

pub struct VisibilityState {
pub:
	kind    VisibilityKind
	showing bool
	delta   f32
}

pub struct AnimationState {
pub:
	stale         bool
	current_delta f32
	duration_ms   f64
	showing       bool
}

pub struct ThumbState {
pub:
	kind   ThumbKind
	axis   Axis
	offset f32
}

pub struct TrackColors {
pub:
	background Color
	has_border bool
}

pub struct Hitbox {
pub:
	id     u64
	bounds Bounds
}

pub struct Position {
pub:
	offset     Point
	max_offset Point
}

pub struct ThumbRange {
pub:
	axis     Axis
	start    f32
	end      f32
	reserved ReservedSpace
}

pub struct ScrollbarLayout {
pub:
	thumb_bounds   Bounds
	track_bounds   Bounds
	cursor_hitbox  Hitbox
	reserved_space ReservedSpace
	track_config   ?TrackConfig
	axis           Axis
}

pub struct TrackConfig {
pub:
	bounds Bounds
	colors TrackColors
}

pub struct PrepaintState implements Owned, IClone {
pub:
	parent_bounds_hitbox Hitbox
	thumbs               []ScrollbarLayout
	position             Position
}

pub struct FrameInput {
pub:
	reduce_motion         bool
	now_ms                f64
	previous_animation_ms ?f64
	hovered_hitboxes      []u64
}

pub struct PrepaintFrame implements Owned {
pub:
	state             PrepaintState
	fade              ?f32
	next_animation_ms ?f64
	request_animation bool
}

pub fn (axis Axis) inverse() Axis {
	return if axis == .horizontal { .vertical } else { .horizontal }
}

pub fn (p Point) along(axis Axis) f32 { return if axis == .horizontal { p.x } else { p.y } }

pub fn (p Point) with_along(axis Axis, value f32) Point {
	return if axis == .horizontal { Point{value, p.y} } else { Point{p.x, value} }
}

pub fn (p Point) add(other Point) Point { return Point{p.x + other.x, p.y + other.y} }

pub fn (p Point) negated() Point { return Point{-p.x, -p.y} }

pub fn (s Size) along(axis Axis) f32 { return if axis == .horizontal { s.width } else { s.height } }

pub fn (s Size) with_along(axis Axis, value f32) Size {
	return if axis == .horizontal { Size{value, s.height} } else { Size{s.width, value} }
}

pub fn (b Bounds) contains(p Point) bool {
	return p.x >= b.origin.x && p.y >= b.origin.y && p.x <= b.origin.x + b.size.width && p.y <= b.origin.y + b.size.height
}

pub fn (b Bounds) dilate(amount f32) Bounds {
	return Bounds{Point{b.origin.x - amount, b.origin.y - amount}, Size{b.size.width + 2 * amount, b.size.height + 2 * amount}}
}

pub fn (b Bounds) extend(e Edges) Bounds {
	return Bounds{Point{b.origin.x - e.left, b.origin.y - e.top}, Size{b.size.width + e.left + e.right, b.size.height + e.top + e.bottom}}
}

pub fn (r Corners) clamped(s Size) Corners {
	m := f32(math.min(s.width, s.height)) / 2
	return Corners{f32(math.min(r.top_left, m)), f32(math.min(r.top_right, m)), f32(math.min(r.bottom_right, m)), f32(math.min(r.bottom_left, m))}
}

pub fn (r Corners) largest() f32 {
	return f32(math.max(math.max(r.top_left, r.top_right), math.max(r.bottom_right, r.bottom_left)))
}

pub fn (c Color) alpha(value f32) Color { return Color{c.h, c.s, c.l, value} }

pub fn (c Color) faded(value f32) Color { return c.alpha(c.a * (1 - value)) }

pub fn (c Color) opacity(value f32) Color { return c.alpha(c.a * value) }

pub fn (l AbsoluteLength) pixels(rem f32) f32 { return if l.rem { l.value * rem } else { l.value } }

pub fn (r ReservedAxes) along(axis Axis) ReservedSpace {
	return if axis == .horizontal { r.x } else { r.y }
}

pub fn (axes ScrollAxes) apply_to(point ReservedAxes, value ReservedSpace) ReservedAxes {
	return match axes {
		.horizontal { ReservedAxes{value, point.y} }
		.vertical { ReservedAxes{point.x, value} }
		.both { ReservedAxes{value, value} }
	}
}

pub fn (space ReservedSpace) is_visible() bool { return space != .none }

pub fn (space ReservedSpace) needs_scroll_track() bool { return space in [.track, .stable_track] }

pub fn (space ReservedSpace) needs_space_reserved(max_offset f32) bool {
	return space == .stable_track || (space == .track && max_offset != 0)
}

pub fn (policy RevealPolicy) should_reveal(geometry_changed bool, scroll_changed bool) bool {
	return if policy == .scroll_only { scroll_changed } else { geometry_changed }
}

pub fn (style ScrollbarStyle) to_pixels() f32 { return if style == .editor { 15 } else { 6 } }

pub fn should_hide(auto_hide bool) bool { return auto_hide }

pub fn show_behavior_from_setting(setting ShowScrollbar, system_auto_hide ?bool) ShowBehavior {
	return match setting {
		.never { .never }
		.auto { .autohide }
		.always { .always }
		.system {
			if system_auto_hide or { false } { .autohide } else { .always }
		}
	}
}

pub fn visibility_from_behavior(behavior ShowBehavior) VisibilityState {
	return match behavior {
		.always { VisibilityState{ kind: .visible } }
		.never { VisibilityState{ kind: .disabled } }
		.autohide { visibility_for_show() }
	}
}

pub fn visibility_for_show() VisibilityState {
	return VisibilityState{ kind: .animating, showing: true }
}

pub fn visibility_for_autohide() VisibilityState { return VisibilityState{ kind: .animating } }

pub fn (v VisibilityState) is_visible() bool {
	return v.kind in [.visible, .animating, .thumb_hidden]
}

pub fn (v VisibilityState) is_disabled() bool { return v.kind == .disabled }

pub fn (v VisibilityState) animation_state() ?AnimationState {
	if v.kind == .thumb_hidden { return AnimationState{ stale: true } }
	if v.kind == .animating {
		return AnimationState{
			current_delta: v.delta
			showing:       v.showing
			duration_ms:   if v.showing {
				show_duration_ms
			} else {
				hide_duration_ms
			}
		}
	}
	return none
}

pub fn (v VisibilityState) set_delta(delta f32, keep_track bool) VisibilityState {
	if v.kind != .animating { return v }
	if delta >= 1 {
		return VisibilityState{
			kind: if v.showing {
				.visible
			} else if keep_track {
				.thumb_hidden
			} else {
				.hidden
			}
		}
	}
	return VisibilityState{ kind: .animating, showing: v.showing, delta: delta }
}

pub fn (v VisibilityState) toggle_visible(behavior ShowBehavior) VisibilityState {
	if v.kind in [.hidden, .thumb_hidden] {
		return if behavior == .autohide {
			visibility_for_show()
		} else {
			VisibilityState{ kind: .visible }
		}
	}
	if v.kind == .animating && !v.showing {
		return VisibilityState{ kind: .animating, showing: true, delta: 1 - v.delta }
	}
	return v
}

pub fn (thumb ThumbState) is_dragging() bool { return thumb.kind == .dragging }

pub fn (position Position) changed_independently_of_content(previous Position, axis Axis) bool {
	delta := position.offset.along(axis) - previous.offset.along(axis)
	if delta == 0 { return false }
	return delta != -(position.max_offset.along(axis) - previous.max_offset.along(axis))
}

pub fn (input &FrameInput) hovered(id u64) bool { return id in input.hovered_hitboxes }

pub fn (layout &ScrollbarLayout) compute_click_offset(event Point, max_offset Point, drag_offset ?f32) f32 {
	viewport := layout.track_bounds.size.along(layout.axis)
	thumb := layout.thumb_bounds.size.along(layout.axis)
	start := f32(math.clamp(event.along(layout.axis) - layout.track_bounds.origin.along(layout.axis) - (drag_offset or { thumb / 2 }), 0, viewport - thumb))
	percentage := if viewport > thumb { start / (viewport - thumb) } else { f32(0) }
	return -max_offset.along(layout.axis) * percentage
}

pub fn (layout &ScrollbarLayout) equals(other &ScrollbarLayout) bool {
	if layout.axis != other.axis { return false }
	axis := layout.axis
	return layout.thumb_bounds.origin.along(axis) - layout.track_bounds.origin.along(axis) == other.thumb_bounds.origin.along(axis) - other.track_bounds.origin.along(axis) && layout.thumb_bounds.size.along(axis) == other.thumb_bounds.size.along(axis)
}

pub fn (state &'a PrepaintState) thumb_for_position['a](position Point) ?&'a ScrollbarLayout {
	for i in 0 .. state.thumbs.len {
		if state.thumbs[i].thumb_bounds.contains(position) { return &state.thumbs[i] }
	}
	return none
}

pub fn (state &'a PrepaintState) hit_for_position['a](position Point) ?&'a ScrollbarLayout {
	for i in 0 .. state.thumbs.len {
		bounds := if state.thumbs[i].reserved_space.needs_scroll_track() {
			state.thumbs[i].track_bounds
		} else {
			state.thumbs[i].thumb_bounds
		}
		if bounds.contains(position) { return &state.thumbs[i] }
	}
	return none
}

pub fn (state &PrepaintState) equals(other &PrepaintState) bool {
	if state.thumbs.len != other.thumbs.len { return false }
	for i in 0 .. state.thumbs.len { if !state.thumbs[i].equals(&other.thumbs[i]) { return false } }
	return true
}

pub fn (state &PrepaintState) should_show_scrollbars(previous &[]PrepaintState, policy RevealPolicy) bool {
	if previous.len == 0 { return true }
	mut changed := false
	for i in 0 .. state.thumbs.len {
		if state.position.changed_independently_of_content(previous[0].position, state.thumbs[i].axis) {
			changed = true
			break
		}
	}
	return policy.should_reveal(!state.equals(unsafe { &previous[0] }), changed)
}
