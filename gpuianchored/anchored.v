module gpuianchored

import math

pub struct Point {
pub mut:
	x f64
	y f64
}
pub struct Size {
pub:
	width f64
	height f64
}
pub struct Bounds {
pub mut:
	origin Point
	size Size
}
pub struct Edges {
pub:
	top f64
	right f64
	bottom f64
	left f64
}
pub enum Anchor { top_left top_center top_right left_center right_center bottom_left bottom_center bottom_right }
pub enum Axis { horizontal vertical }
pub enum AnchoredFitMode { snap_to_window snap_to_window_with_margin switch_anchor }
pub enum AnchoredPositionMode { window local }
enum Placement { in_place at attached }

pub fn side_along(anchor Anchor, axis Axis) int {
	if axis == .horizontal {
		return match anchor {
			.top_left, .bottom_left, .left_center { -1 }
			.top_center, .bottom_center { 0 }
			.top_right, .bottom_right, .right_center { 1 }
		}
	}
	return match anchor {
		.top_left, .top_right, .top_center { -1 }
		.left_center, .right_center { 0 }
		.bottom_left, .bottom_right, .bottom_center { 1 }
	}
}

fn flip(anchor Anchor, axis Axis) Anchor {
	if axis == .horizontal {
		return match anchor {
			.top_left { .top_right }
			.top_right { .top_left }
			.bottom_left { .bottom_right }
			.bottom_right { .bottom_left }
			.left_center { .right_center }
			.right_center { .left_center }
			else { anchor }
		}
	}
	return match anchor {
		.top_left { .bottom_left }
		.top_center { .bottom_center }
		.top_right { .bottom_right }
		.bottom_left { .top_left }
		.bottom_center { .top_center }
		.bottom_right { .top_right }
		else { anchor }
	}
}

fn plus(a Point, b Point) Point { return Point{a.x + b.x, a.y + b.y} }
fn from_anchor_and_size(anchor Anchor, origin Point, size Size) Bounds {
	return Bounds{Point{origin.x - f64(side_along(anchor, .horizontal) + 1) * size.width / 2,
		origin.y - f64(side_along(anchor, .vertical) + 1) * size.height / 2}, size}
}
fn (bounds Bounds) corner(anchor Anchor) Point {
	return Point{bounds.origin.x + f64(side_along(anchor, .horizontal) + 1) * bounds.size.width / 2,
		bounds.origin.y + f64(side_along(anchor, .vertical) + 1) * bounds.size.height / 2}
}
fn (bounds Bounds) right() f64 { return bounds.origin.x + bounds.size.width }
fn (bounds Bounds) bottom() f64 { return bounds.origin.y + bounds.size.height }
fn (a Bounds) union(b Bounds) Bounds {
	x := math.min(a.origin.x, b.origin.x)
	y := math.min(a.origin.y, b.origin.y)
	return Bounds{Point{x, y}, Size{math.max(a.right(), b.right()) - x, math.max(a.bottom(), b.bottom()) - y}}
}
fn overflow_along(bounds Bounds, visible Bounds, axis Axis) f64 {
	if axis == .horizontal {
		return math.max(visible.origin.x - bounds.origin.x, 0.0) + math.max(bounds.right() - visible.right(), 0.0)
	}
	return math.max(visible.origin.y - bounds.origin.y, 0.0) + math.max(bounds.bottom() - visible.bottom(), 0.0)
}

// GPUI's layout engine and element implementation are typed sibling adapters.
pub struct Style {
pub:
	absolute bool = true
	flex bool = true
}
pub struct App {}
pub interface Window {
mut:
	request_layout(style Style, children &[]int, mut app App) int
	layout_bounds(id int) Bounds
	viewport_size() Size
	client_inset() ?f64
	element_offset() Point
	set_element_offset(offset Point)
}
pub interface Child {
mut:
	request_layout(mut window Window, mut app App) int
	prepaint(mut window Window, mut app App)
	paint(mut window Window, mut app App)
}

pub struct AnchoredState {
pub:
	child_layout_ids []int
}

pub struct Anchored {
mut:
	children []Child
	anchor_value Anchor
	fit_mode AnchoredFitMode = .switch_anchor
	margin Edges
	placement Placement
	position_value Point
	target Bounds
	corner Anchor
	position_mode_value AnchoredPositionMode
	offset_value ?Point
}

pub fn anchored() Anchored { return Anchored{} }

pub fn anchor(element Anchored, value Anchor) Anchored {
	mut result := element
	result.anchor_value = value
	return result
}
pub fn position(element Anchored, value Point) Anchored {
	mut result := element
	result.placement = .at
	result.position_value = value
	return result
}
pub fn attach(element Anchored, target Bounds, corner Anchor) Anchored {
	mut result := element
	result.placement = .attached
	result.target = target
	result.corner = corner
	return result
}
pub fn offset(element Anchored, value Point) Anchored {
	mut result := element
	result.offset_value = value
	return result
}
pub fn position_mode(element Anchored, value AnchoredPositionMode) Anchored {
	mut result := element
	result.position_mode_value = value
	return result
}
pub fn snap_to_window(element Anchored) Anchored {
	mut result := element
	result.fit_mode = .snap_to_window
	return result
}
pub fn snap_to_window_with_margin(element Anchored, value Edges) Anchored {
	mut result := element
	result.fit_mode = .snap_to_window_with_margin
	result.margin = value
	return result
}
pub fn (mut element Anchored) extend(elements []Child) { element.children << elements }
pub fn (element &Anchored) id() ?int { return none }
pub fn (element &Anchored) source_location() ?string { return none }

pub fn (mut element Anchored) request_layout(mut window Window, mut app App) (int, AnchoredState) {
	mut ids := []int{cap: element.children.len}
	for mut child in element.children { ids << child.request_layout(mut window, mut app) }
	layout := window.request_layout(Style{}, &ids, mut app)
	return layout, AnchoredState{ids}
}

pub fn (mode AnchoredPositionMode) get_position_and_bounds(anchor_position ?Point,
	anchor Anchor, size Size, bounds Bounds, offset ?Point) (Point, Bounds) {
	delta := offset or { Point{} }
	if mode == .window {
		origin := anchor_position or { bounds.origin }
		return origin, from_anchor_and_size(anchor, plus(origin, delta), size)
	}
	origin := anchor_position or { Point{} }
	return origin, from_anchor_and_size(anchor, plus(plus(bounds.origin, origin), delta), size)
}

pub fn (element &Anchored) fitted_bounds(children Bounds, bounds Bounds, viewport Size,
	client_inset f64) Bounds {
	anchor_position := match element.placement {
		.in_place { ?Point(none) }
		.at { ?Point(element.position_value) }
		.attached { ?Point(element.target.corner(element.corner)) }
	}
	origin, initial := element.position_mode_value.get_position_and_bounds(anchor_position,
		element.anchor_value, children.size, bounds, element.offset_value)
	mut desired := initial
	limits := Bounds{size: viewport}
	if element.placement == .attached {
		visible := Bounds{Point{client_inset, client_inset}, Size{viewport.width - 2 * client_inset, viewport.height - 2 * client_inset}}
		mut corner := element.corner
		mut current_anchor := element.anchor_value
		mut delta := element.offset_value or { Point{} }
		for axis in [Axis.horizontal, .vertical] {
			side := side_along(corner, axis)
			outside := side != 0 && side_along(current_anchor, axis) == -side
			overflow := overflow_along(desired, visible, axis)
			if !outside || overflow == 0 { continue }
			flipped_corner := flip(corner, axis)
			flipped_anchor := flip(current_anchor, axis)
			flipped_delta := if axis == .horizontal { Point{-delta.x, delta.y} } else { Point{delta.x, -delta.y} }
			_, flipped := element.position_mode_value.get_position_and_bounds(element.target.corner(flipped_corner),
				flipped_anchor, children.size, bounds, flipped_delta)
			if overflow_along(flipped, visible, axis) < overflow {
				corner = flipped_corner
				current_anchor = flipped_anchor
				delta = flipped_delta
				desired = flipped
			}
		}
	} else if element.fit_mode == .switch_anchor {
		mut current_anchor := element.anchor_value
		if desired.origin.x < 0 || desired.right() > limits.right() {
			switched := from_anchor_and_size(flip(current_anchor, .horizontal), origin, children.size)
			if !(switched.origin.x < 0 || switched.right() > limits.right()) {
				current_anchor = flip(current_anchor, .horizontal)
				desired = switched
			}
		}
		if desired.origin.y < 0 || desired.bottom() > limits.bottom() {
			switched := from_anchor_and_size(flip(current_anchor, .vertical), origin, children.size)
			if !(switched.origin.y < 0 || switched.bottom() > limits.bottom()) { desired = switched }
		}
	}
	margins := if element.fit_mode == .snap_to_window_with_margin { element.margin } else { Edges{} }
	if desired.right() > limits.right() { desired.origin.x -= desired.right() - limits.right() + margins.right + client_inset }
	if desired.origin.x < 0 { desired.origin.x = margins.left + client_inset }
	if desired.bottom() > limits.bottom() { desired.origin.y -= desired.bottom() - limits.bottom() + margins.bottom + client_inset }
	if desired.origin.y < 0 { desired.origin.y = margins.top + client_inset }
	return desired
}

pub fn (mut element Anchored) prepaint(bounds Bounds, state &AnchoredState, mut window Window, mut app App) {
	if state.child_layout_ids.len == 0 { return }
	mut children := window.layout_bounds(state.child_layout_ids[0])
	for id in state.child_layout_ids[1..] { children = children.union(window.layout_bounds(id)) }
	viewport := window.viewport_size()
	inset := window.client_inset() or { 0.0 }
	desired := element.fitted_bounds(children, bounds, viewport, inset)
	delta := Point{math.round(desired.origin.x - bounds.origin.x), math.round(desired.origin.y - bounds.origin.y)}
	previous := window.element_offset()
	window.set_element_offset(plus(previous, delta))
	defer { window.set_element_offset(previous) }
	for mut child in element.children { child.prepaint(mut window, mut app) }
}

pub fn (mut element Anchored) paint(mut window Window, mut app App) {
	for mut child in element.children { child.paint(mut window, mut app) }
}
