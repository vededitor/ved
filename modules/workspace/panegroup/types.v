// SPDX-License-Identifier: GPL-3.0-or-later
module panegroup

import sync.arc
import math
import x.json2

pub const handle_hitbox_size = f32(4)
pub const horizontal_min_size = f32(80)
pub const vertical_min_size = f32(100)
pub const divider_size = f32(1)

pub enum NativeKind {
	pane
	project
	workspace
	app_state
	active_call
	hitbox
}

pub struct Native implements Drop {
pub:
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

pub fn own_native(id u64, kind NativeKind, release fn (NativeKind, u64)) arc.Arc[Native] {
	return arc.new(Native{ id: id, kind: kind, release: release })
}

@[markused]
pub fn (mut native Native) drop() { native.release(native.kind, native.id) }

fn same(a &arc.Arc[Native], b &arc.Arc[Native]) bool {
	return a.get().id == b.get().id && a.get().kind == b.get().kind
}

pub enum Axis {
	horizontal
	vertical
}

pub fn (axis Axis) invert() Axis {
	return if axis == .horizontal { .vertical } else { .horizontal }
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub fn (point Point) along(axis Axis) f32 {
	return if axis == .horizontal { point.x } else { point.y }
}

pub fn (point Point) with_along(axis Axis, value f32) Point {
	return if axis == .horizontal {
		Point{ x: value, y: point.y }
	} else {
		Point{ x: point.x, y: value }
	}
}

pub struct Size implements Copy {
pub:
	width  f32
	height f32
}

pub fn (size Size) along(axis Axis) f32 {
	return if axis == .horizontal { size.width } else { size.height }
}

pub fn (size Size) with_along(axis Axis, value f32) Size {
	return if axis == .horizontal {
		Size{ width: value, height: size.height }
	} else {
		Size{ width: size.width, height: value }
	}
}

pub fn (size Size) rounded() Size {
	return Size{ width: f32(math.round(size.width)), height: f32(math.round(size.height)) }
}

pub struct Bounds implements Copy {
pub:
	origin Point
	size   Size
}

pub fn (bounds Bounds) contains(point Point) bool {
	return pixel_cmp(point.x, bounds.origin.x) >= 0 && pixel_cmp(point.y, bounds.origin.y) >= 0 && pixel_cmp(point.x, bounds.origin.x + bounds.size.width) < 0 && pixel_cmp(point.y, bounds.origin.y + bounds.size.height) < 0
}

pub fn (bounds Bounds) center() Point {
	return Point{ x: bounds.origin.x + bounds.size.width / 2, y: bounds.origin.y + bounds.size.height / 2 }
}

pub fn (bounds Bounds) union(other Bounds) Bounds {
	x := pixel_min(bounds.origin.x, other.origin.x)
	y := pixel_min(bounds.origin.y, other.origin.y)
	return Bounds{ origin: Point{ x: x, y: y }, size: Size{ width: pixel_max(bounds.origin.x + bounds.size.width, other.origin.x + other.size.width) - x, height: pixel_max(bounds.origin.y + bounds.size.height, other.origin.y + other.size.height) - y } }
}

pub struct BoundsSlot implements Copy {
pub:
	present bool
	value   Bounds
}

struct FlexData {
mut:
	values []f32
}

pub struct Flexes {
mut:
	data shared FlexData
}

pub fn new_flexes(values []f32) arc.Arc[Flexes] {
	return arc.new(Flexes{ data: FlexData{ values: values } })
}

pub fn (flexes &Flexes) snapshot() []f32 {
	rlock flexes.data {
		return flexes.data.values.clone()
	}
}

pub fn (flexes &Flexes) set(values []f32) {
	lock flexes.data {
		flexes.data.values = values
	}
}

pub fn (flexes &Flexes) reset(length int) { flexes.set([]f32{len: length, init: 1.0}) }

struct BoxesData {
mut:
	values []BoundsSlot
}

pub struct Boxes {
mut:
	data shared BoxesData
}

pub fn new_boxes(length int) arc.Arc[Boxes] {
	return arc.new(Boxes{ data: BoxesData{ values: []BoundsSlot{len: length} } })
}

pub fn (boxes &Boxes) snapshot() []BoundsSlot {
	rlock boxes.data {
		return boxes.data.values.clone()
	}
}

pub fn (boxes &Boxes) set(values []BoundsSlot) {
	lock boxes.data {
		boxes.data.values = values
	}
}

struct DragData {
mut:
	index ?int
}

pub struct DragState {
mut:
	data shared DragData
}

pub fn new_drag_state() arc.Arc[DragState] { return arc.new(DragState{ data: DragData{} }) }

pub fn (state &DragState) get() ?int {
	rlock state.data {
		return state.data.index
	}
}

pub fn (state &DragState) set(index ?int) {
	lock state.data {
		state.data.index = index
	}
}

pub enum SplitDirection {
	up
	down
	left
	right
}

pub fn (direction SplitDirection) display() string {
	return match direction {
		.up { 'up' }
		.down { 'down' }
		.left { 'left' }
		.right { 'right' }
	}
}

// serde(rename_all = "snake_case") and JsonSchema for the four unit variants.
pub fn parse_split_direction(value &string) !SplitDirection {
	return match *value {
		'up' { SplitDirection.up }
		'down' { SplitDirection.down }
		'left' { SplitDirection.left }
		'right' { SplitDirection.right }
		else { return error('unknown SplitDirection variant: ${*value}') }
	}
}

pub fn split_direction_from_json(text &string) !SplitDirection {
	name := json2.decode[string](*text)!
	return parse_split_direction(&name)
}

pub fn split_direction_json_schema() string {
	return '{"type":"string","enum":["up","down","left","right"]}'.to_owned()
}

pub fn all_directions() [4]SplitDirection { return [SplitDirection.up, .down, .left, .right]! }

pub fn vertical(settings Settings) SplitDirection { return settings.vertical_direction }

pub fn horizontal(settings Settings) SplitDirection { return settings.horizontal_direction }

pub fn (direction SplitDirection) edge(rect Bounds) f32 {
	return match direction {
		.up { rect.origin.y }
		.down { rect.origin.y + rect.size.height }
		.left { rect.origin.x }
		.right { rect.origin.x + rect.size.width }
	}
}

pub fn (direction SplitDirection) axis() Axis {
	return if direction in [.up, .down] { .vertical } else { .horizontal }
}

pub fn (direction SplitDirection) increasing() bool { return direction in [.down, .right] }

pub fn (direction SplitDirection) opposite() SplitDirection {
	return match direction {
		.up { .down }
		.down { .up }
		.left { .right }
		.right { .left }
	}
}

pub struct Settings implements Copy {
pub:
	vertical_direction   SplitDirection = .right
	horizontal_direction SplitDirection = .down
	inactive_opacity     ?f32
	border_size          ?f32
}

pub struct Color implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1.0
}

pub struct Theme implements Copy {
pub:
	background        Color
	border            Color
	editor_background Color
	border_selected   Color
	pane_group_border Color
}

pub fn flex_values_in_bounds(flexes &[]f32) bool {
	mut sum := f32(0)
	for value in *flexes { sum += value }
	return math.abs(sum - f32(flexes.len)) < 0.001
}

// GPUI Pixels uses ordinary partial comparison when possible, falling back to
// IEEE total order only for NaNs. In particular, +0 and -0 compare equally.
fn pixel_cmp(left f32, right f32) int {
	if left < right { return -1 }
	if left > right { return 1 }
	if left == right { return 0 }
	mut lhs := i32(math.f32_bits(left))
	mut rhs := i32(math.f32_bits(right))
	lhs ^= i32(u32(lhs >> 31) >> 1)
	rhs ^= i32(u32(rhs >> 31) >> 1)
	return if lhs < rhs {
		-1
	} else if lhs > rhs {
		1
	} else {
		0
	}
}

fn pixel_min(left f32, right f32) f32 {
	return if pixel_cmp(left, right) <= 0 { left } else { right }
}

fn pixel_max(left f32, right f32) f32 {
	return if pixel_cmp(left, right) > 0 { left } else { right }
}
