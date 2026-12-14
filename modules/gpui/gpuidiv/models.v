// SPDX-License-Identifier: Apache-2.0
// V translation of GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

import math

pub const drag_threshold = f64(2)
pub const default_tooltip_show_delay = i64(500)
pub const hoverable_tooltip_hide_delay = i64(500)

pub struct Point {
pub mut:
	x f32
	y f32
}

pub struct Size {
pub mut:
	width  f32
	height f32
}

pub struct Bounds {
pub mut:
	origin Point
	size   Size
}

pub fn (b &Bounds) top() f32 { return b.origin.y }

pub fn (b &Bounds) bottom() f32 { return b.origin.y + b.size.height }

pub fn (b &Bounds) left() f32 { return b.origin.x }

pub fn (b &Bounds) right() f32 { return b.origin.x + b.size.width }

pub fn (b &Bounds) contains(p Point) bool {
	return p.x >= b.left() && p.x < b.right() && p.y >= b.top() && p.y < b.bottom()
}

pub fn add(a Point, b Point) Point { return Point{a.x + b.x, a.y + b.y} }

pub fn subtract(a Point, b Point) Point { return Point{a.x - b.x, a.y - b.y} }

fn magnitude(p Point) f64 { return math.sqrt(f64(p.x) * p.x + f64(p.y) * p.y) }

fn clamp(value f32, low f32, high f32) f32 { return f32(math.min(math.max(value, low), high)) }

pub enum LengthKind {
	pixels
	rems
	fraction
}

pub struct Length {
pub:
	kind  LengthKind
	value f32
}

pub fn (length Length) pixels(reference f32, rem_size f32) f32 {
	return match length.kind {
		.pixels { length.value }
		.rems { length.value * rem_size }
		.fraction { length.value * reference }
	}
}

pub struct Edges {
pub:
	top    Length
	right  Length
	bottom Length
	left   Length
}

pub enum Overflow {
	visible
	hidden
	scroll
}

pub struct OverflowAxes {
pub mut:
	x Overflow
	y Overflow
}

pub enum Display {
	flex
	block
	none
}

pub enum Visibility {
	visible
	hidden
}

pub enum Cursor {
	arrow
	pointer
	text
	grab
	grabbing
	crosshair
}

pub enum WindowControlArea {
	drag
	minimize
	maximize
	close
}

pub enum HitboxBehavior {
	normal
	block_mouse
	block_mouse_except_scroll
}

pub enum Phase {
	capture
	bubble
}

pub enum HoverListenerMode {
	input_modality_aware
	input_modality_independent
}

pub enum MouseButton {
	left
	middle
	right
	back
	forward
}

pub enum TouchPhase {
	started
	moved
	ended
	cancelled
}

pub enum EventKind {
	mouse_down
	mouse_up
	mouse_pressure
	mouse_move
	mouse_exit
	file_drop_exit
	scroll
	pinch
	back_gesture
	key_down
	key_up
	modifiers_changed
	action
	click
	aux_click
	hover
	drop
	drag_move
	long_press
	a11y_action
	request_layout
	child_layout
	child_prepaint
	child_paint
	paint_style
	image_cache
	children_prepainted
	prepaint_order
	build_tooltip
	render_drag
	external_drag_payload
	synthetic_a11y
	debug_shape
}

pub struct MouseDown {
pub:
	position    Point
	button      MouseButton
	click_count int
	modifiers   u32
}

pub struct Event implements IClone {
pub:
	kind           EventKind
	position       Point
	button         MouseButton
	click_count    int
	modifiers      u32
	pressure       f32
	delta          Point
	delta_is_lines bool
	precise        bool
	touch_phase    TouchPhase
	key            string
	type_id        u64
	data           []u8
	hovered        bool
	keyboard_click bool
	from_touch     bool
	down           MouseDown
	bounds         Bounds
	dragged        []Value
	styles         []Style
	layout_ids     []u64
	child_bounds   []Bounds
}

pub struct Hitbox {
pub:
	id       u64
	bounds   Bounds
	behavior HitboxBehavior
}

// Style and layout are sibling-module contracts. Known fields are evaluated
// here; extra refinements remain owned and are delivered to the layout/painter.
pub struct StyleRefinement implements IClone {
pub mut:
	display                 ?Display
	visibility              ?Visibility
	overflow_x              ?Overflow
	overflow_y              ?Overflow
	opacity                 ?f32
	mouse_cursor            ?Cursor
	padding                 ?Edges
	restrict_scroll_to_axis ?bool
	allow_concurrent_scroll ?bool
	text_style_id           ?u64
	debug                   ?bool
	debug_below             ?bool
	extra                   map[string]string
}

pub struct Style implements IClone {
pub mut:
	display                 Display    = .flex
	visibility              Visibility = .visible
	overflow                OverflowAxes
	opacity                 f32 = 1
	mouse_cursor            ?Cursor
	padding                 Edges
	restrict_scroll_to_axis bool
	allow_concurrent_scroll bool
	text_style_id           u64
	debug                   bool
	debug_below             bool
	extra                   map[string]string
}

pub fn (mut style Style) refine(refinement &StyleRefinement) {
	if value := refinement.display { style.display = value }
	if value := refinement.visibility { style.visibility = value }
	if value := refinement.overflow_x { style.overflow.x = value }
	if value := refinement.overflow_y { style.overflow.y = value }
	if value := refinement.opacity { style.opacity = value }
	if value := refinement.mouse_cursor { style.mouse_cursor = value }
	if value := refinement.padding { style.padding = value }
	if value := refinement.restrict_scroll_to_axis { style.restrict_scroll_to_axis = value }
	if value := refinement.allow_concurrent_scroll { style.allow_concurrent_scroll = value }
	if value := refinement.text_style_id { style.text_style_id = value }
	if value := refinement.debug { style.debug = value }
	if value := refinement.debug_below { style.debug_below = value }
	for key, value in refinement.extra { style.extra[key] = value.clone() }
}

pub struct GroupStyle implements IClone {
pub:
	group string
	style StyleRefinement
}

pub struct GroupDragStyle implements IClone {
pub:
	type_id u64
	style   GroupStyle
}

pub struct DragStyle {
pub:
	type_id  u64
	callback Callback
}

pub enum A11yRole {
	generic_container
	button
	group
	list
	list_item
	text_input
	slider
	other
}

pub enum Toggled {
	off
	on
	mixed
}

pub enum Orientation {
	horizontal
	vertical
}

pub struct AriaProperties implements IClone {
pub mut:
	author_id          ?string
	label              ?string
	description        ?string
	keyshortcuts       ?string
	selected           ?bool
	expanded           ?bool
	toggled            ?Toggled
	numeric_value      ?f64
	min_numeric_value  ?f64
	max_numeric_value  ?f64
	numeric_value_step ?f64
	value              ?string
	placeholder        ?string
	orientation        ?Orientation
	level              ?int
	position_in_set    ?int
	size_of_set        ?int
	row_index          ?int
	column_index       ?int
	row_count          ?int
	column_count       ?int
}

pub struct A11yNode implements IClone {
pub mut:
	properties AriaProperties
	actions    []u64
}

pub struct ElementClickedState {
pub mut:
	group   bool
	element bool
}

// div.rs adapted L3715-L3716
// The per-frame state of an interactive element. Used for tracking stateful interactions like clicks
// and scroll offsets.
// div.rs adapted L3724-L3730
// Set to the window's [`focus_generation`](crate::Window::focus_generation)
// when an Enter/Space keydown is received while this element is focused,
// recording that we are waiting for the matching keyup to fire a keyboard
// click. On keyup the click only fires if the stored generation still
// matches the window's current one, i.e. focus never moved during the
// press (mirroring the browser clearing a control's pressed state on
// blur). `None` means no activation key is pending.
// div.rs adapted L3738-L3738
// Whether or not the element or a group that contains it is clicked by the mouse.
// div.rs adapted L3741-L3741
// True if this element's group has been clicked, false otherwise
// div.rs adapted L3744-L3744
// True if this element has been clicked, false otherwise
pub fn (state &ElementClickedState) is_clicked() bool { return state.group || state.element }

pub struct ElementHoverState {
pub mut:
	group   bool
	element bool
}

pub struct DivInspectorState implements IClone {
pub mut:
	base_style   StyleRefinement
	bounds       Bounds
	content_size Size
}

pub struct SourceLocation implements IClone {
pub:
	file   string
	line   int
	column int
}

// Result of the sibling KeyContext conversion. Errors are logged by the
// fluent builder and leave its previous context unchanged.
pub struct KeyContextInput implements Owned {
pub:
	value         string
	error_message ?string
}

pub struct GroupHitboxes {
mut:
	stacks map[string][]u64
}

pub fn (groups &GroupHitboxes) get(name &string) ?u64 {
	if stack := groups.stacks[*name] {
		if stack.len > 0 { return stack[stack.len - 1] }
	}
	return none
}

pub fn (mut groups GroupHitboxes) push(name string, hitbox_id u64) {
	if name !in groups.stacks { groups.stacks[name] = []u64{} }
	groups.stacks[name] << hitbox_id
}

pub fn (mut groups GroupHitboxes) pop(name &string) {
	assert *name in groups.stacks
	if groups.stacks[*name].len > 0 { groups.stacks[*name].delete_last() }
}
