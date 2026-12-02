// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

import sync.arc
import sync

pub const drag_threshold = f32(2)
pub const default_tooltip_show_delay_ms = i64(500)
pub const hoverable_tooltip_hide_delay_ms = i64(500)

pub struct Point {
pub mut:
	x f32
	y f32
}
pub struct Size {
pub mut:
	width f32
	height f32
}
pub struct Bounds {
pub mut:
	origin Point
	size Size
}
pub struct Edges {
pub mut:
	top f32
	right f32
	bottom f32
	left f32
}
pub enum Overflow { visible hidden scroll }
pub enum Display { flex grid none }
pub enum Visibility { visible hidden }
pub enum DispatchPhase { capture bubble }
pub enum MouseButton { left right middle back forward }
pub enum TouchPhase { started moved ended cancelled }
pub enum HoverListenerMode { input_modality_aware input_modality_independent }
pub enum HitboxBehavior { normal block_mouse block_mouse_except_scroll }
pub enum ScrollStrategy { first_visible top }
pub enum EventKind {
	mouse_down mouse_up mouse_pressure mouse_move mouse_exit file_drop_exit
	scroll pinch back_gesture key_down key_up modifiers_changed action
	click aux_click drag_move drop hover a11y_action long_press
}
pub enum Key { other enter space }
pub enum CursorStyle { arrow pointing_hand text crosshair grabbing grab hidden }
pub enum WindowControlArea { none drag minimize maximize close }
pub enum Role { generic_container button text_input listbox list_item menu menu_item slider other }
pub enum Toggled { off on mixed }
pub enum Orientation { horizontal vertical }
pub enum A11yAction { click focus blur increment decrement expand collapse custom }
pub enum ScopeKind { image_cache text_style content_mask opacity style_paint tab_group element_offset }

pub struct Event {
pub mut:
	kind EventKind
	phase DispatchPhase
	position Point
	button MouseButton
	pressure f32
	delta Point
	precise bool
	delta_in_lines bool
	touch_phase TouchPhase
	key Key
	modified bool
	type_id u64
	bool_value bool
	down_position Point
	bounds Bounds
	keyboard_click bool
	a11y_action A11yAction
	payload_id u64
	timestamp_ms i64
}

struct ResourceCore implements Owned, Drop {
	id u64
	release fn (u64) @[required]
}
pub struct HostResource implements Owned, IClone, Drop {
	core arc.Arc[ResourceCore]
pub:
	id u64
}

// Native callbacks retain their captured environment through an owned lease.
// Arc clones share that environment; ordinary callback arguments are borrowed.
pub struct Listener implements Owned, IClone {
pub:
	owner HostResource
	call fn (&HostResource, &Event, mut Window, mut App) @[required]
}
pub struct Predicate implements Owned, IClone {
pub:
	owner HostResource
	call fn (&HostResource, &HostResource, mut Window, mut App) bool @[required]
}
pub struct Builder implements Owned, IClone {
pub:
	owner HostResource
	call fn (&HostResource, mut Window, mut App) []HostResource @[required]
}
pub struct DragRenderer implements Owned, IClone {
pub:
	owner HostResource
	call fn (&HostResource, &HostResource, Point, mut Window, mut App) HostResource @[required]
}
pub struct PayloadResolver implements Owned, IClone {
pub:
	owner HostResource
	call fn (&HostResource, &HostResource, mut Window, mut App) []HostResource @[required]
}
pub struct StyleBuilder implements Owned, IClone {
pub:
	owner HostResource
	call fn (&HostResource, &HostResource, mut Window, mut App) StyleRefinement @[required]
}
pub struct PrepaintListener implements Owned {
pub:
	owner HostResource
	call fn (&HostResource, []Bounds, mut Window, mut App) @[required]
}
pub struct PrepaintOrder implements Owned {
pub:
	owner HostResource
	call fn (&HostResource, mut Window, mut App) []int @[required]
}
pub struct SyntheticChildren implements Owned {
pub:
	owner HostResource
	call fn (&HostResource, mut A11yNode, mut Window, mut App) @[required]
}
pub struct FocusHandle implements Owned, IClone {
pub:
	owner HostResource
pub mut:
	tab_stop bool
	tab_index ?int
}
pub struct Element implements Owned {
pub:
	owner HostResource
	layout fn (&HostResource, mut Window, mut App) u64 @[required]
	prepaint fn (&HostResource, mut Window, mut App) @[required]
	paint fn (&HostResource, mut Window, mut App) @[required]
}

// The native style payload supplies properties defined by sibling style.rs.
// Div owns the refinement ordering and projects the properties its own logic uses.
pub struct StyleRefinement implements Owned, IClone {
pub mut:
	native []HostResource
	display ?Display
	visibility ?Visibility
	overflow_x ?Overflow
	overflow_y ?Overflow
	padding ?Edges
	opacity ?f32
	mouse_cursor ?CursorStyle
	allow_concurrent_scroll ?bool
	restrict_scroll_to_axis ?bool
	debug ?bool
	debug_below ?bool
}
pub struct Style implements Owned, IClone {
pub mut:
	native []HostResource
	display Display
	visibility Visibility
	overflow_x Overflow
	overflow_y Overflow
	padding Edges
	opacity f32 = 1
	mouse_cursor ?CursorStyle
	allow_concurrent_scroll bool
	restrict_scroll_to_axis bool
	debug bool
	debug_below bool
}
pub struct GroupStyle implements Owned, IClone {
pub:
	group string
	style StyleRefinement
}
pub struct DragStyle implements Owned, IClone {
pub:
	type_id u64
	builder StyleBuilder
}
pub struct GroupDragStyle implements Owned, IClone {
pub:
	type_id u64
	group GroupStyle
}
pub struct AriaProperties implements Owned, IClone {
pub mut:
	author_id ?string
	label ?string
	description ?string
	keyshortcuts ?string
	selected ?bool
	expanded ?bool
	toggled ?Toggled
	numeric_value ?f64
	min_numeric_value ?f64
	max_numeric_value ?f64
	numeric_value_step ?f64
	value ?string
	placeholder ?string
	orientation ?Orientation
	level ?int
	position_in_set ?int
	size_of_set ?int
	row_index ?int
	column_index ?int
	row_count ?int
	column_count ?int
}
pub struct A11yNode implements Owned {
pub mut:
	properties AriaProperties
	actions []A11yAction
}

pub struct ListenerBinding implements Owned, IClone {
pub:
	listener Listener
	kind EventKind
	phase DispatchPhase
	both_phases bool
	hit_test HitTest
	button ?MouseButton
	type_id u64
	propagate_other_phase bool
	prevent_and_stop bool
	boxed_action []HostResource
	a11y_action A11yAction
}
pub enum HitTest { always hovered outside_bounds outside_hover scroll drag_type hovered_ignoring_input }
pub struct DragListener implements Owned, IClone {
pub:
	value HostResource
	type_id u64
	render DragRenderer
pub mut:
	external_payload []PayloadResolver
}
pub struct ActiveDrag implements Owned, IClone {
pub:
	value HostResource
	view HostResource
	type_id u64
	cursor_offset Point
	cursor_style ?CursorStyle
pub mut:
	external_payload []PayloadResolver
	payload_resolved bool
}
pub struct TooltipBuilder implements Owned, IClone {
pub:
	builder Builder
	hoverable bool
}
pub struct DragMoveEvent implements Owned {
pub:
	event Event
	bounds Bounds
	value HostResource
	type_id u64
}
pub struct Hitbox {
pub:
	id u64
	bounds Bounds
}
pub struct ElementClickedState {
pub mut:
	group bool
	element bool
}
pub struct ElementHoverState {
pub mut:
	group bool
	element bool
}
pub struct ScrollActiveItem {
pub:
	index int
	strategy ScrollStrategy
}
struct ScrollData {
mut:
	offset Point
	bounds Bounds
	max_offset Point
	child_bounds []Bounds
	scroll_to_bottom bool
	overflow_x Overflow
	overflow_y Overflow
	active_item ?ScrollActiveItem
	axis int
	last_scroll_ms ?i64
}
@[heap]
struct ScrollCell {
mut:
	mutex &sync.RwMutex @[required]
	state ScrollData
}
struct ScrollCore implements Owned, Drop {
mut:
	cell &ScrollCell @[required]
}
pub struct ScrollHandle implements Owned, IClone, Drop {
	core arc.Arc[ScrollCore]
}
struct AnchorData {
mut:
	origin Point
}
@[heap]
struct AnchorCell {
mut:
	mutex &sync.RwMutex @[required]
	state AnchorData
}
struct AnchorCore implements Owned, Drop {
mut:
	cell &AnchorCell @[required]
}
pub struct ScrollAnchor implements Owned, IClone, Drop {
pub:
	handle ScrollHandle
	core arc.Arc[AnchorCore]
}

pub enum TooltipPhase { empty waiting_for_show visible waiting_for_hide }
struct TooltipData {
mut:
	phase TooltipPhase
	view []HostResource
	task []HostResource
	hoverable bool
	mouse_position Point
	long_press bool
	source_bounds Bounds
	pending []PendingState
	generation u64
}
@[heap]
struct TooltipCell {
mut:
	mutex &sync.RwMutex @[required]
	state TooltipData
}
struct TooltipCore implements Owned, Drop {
mut:
	cell &TooltipCell @[required]
}
pub struct TooltipState implements Owned, IClone, Drop {
	core arc.Arc[TooltipCore]
}
pub struct WeakTooltipState implements Owned, IClone, Drop {
	core arc.Weak[TooltipCore]
}
pub struct TooltipTimer implements Owned {
pub:
	state WeakTooltipState
	generation u64
	show bool
	builder []TooltipBuilder
	source_bounds Bounds
	pending PendingState
}

struct StateData {
mut:
	focus []FocusHandle
	scroll []ScrollHandle
	clicked ElementClickedState
	hover ElementHoverState
	hover_listener_state bool
	pending_mouse_down ?Event
	captured_mouse_down ?Event
	pending_keyboard_down ?u64
}
@[heap]
struct StateCell {
mut:
	mutex &sync.RwMutex @[required]
	state StateData
}
struct StateCore implements Owned, Drop {
mut:
	cell &StateCell @[required]
}
pub struct ElementState implements Owned, IClone, Drop {
	core arc.Arc[StateCore]
pub:
	tooltip TooltipState
}
pub struct StateSnapshot {
pub:
	clicked ElementClickedState
	hover ElementHoverState
	hover_listener_state bool
	pending_mouse_down ?Event
	pending_keyboard_down ?u64
}

pub struct Interactivity implements Owned {
pub mut:
	element_id ?string
	active ?bool
	hovered ?bool
	tooltip_id ?u64
	content_size Size
	key_context ?string
	focusable bool
	tracked_focus_handle []FocusHandle
	tracked_scroll_handle []ScrollHandle
	scroll_anchor []ScrollAnchor
	scroll_offset []ScrollHandle
	group ?string
	base_style StyleRefinement
	focus_style []StyleRefinement
	in_focus_style []StyleRefinement
	focus_visible_style []StyleRefinement
	hover_style []StyleRefinement
	group_hover_style []GroupStyle
	active_style []StyleRefinement
	group_active_style []GroupStyle
	drag_over_styles []DragStyle
	group_drag_over_styles []GroupDragStyle
	listeners []ListenerBinding
	can_drop_predicate []Predicate
	click_listeners []Listener
	aux_click_listeners []Listener
	drag_listener []DragListener
	hover_listener []Listener
	hover_mode HoverListenerMode
	tooltip_builder []TooltipBuilder
	tooltip_show_delay ?i64
	window_control ?WindowControlArea
	hitbox_behavior HitboxBehavior
	tab_index ?int
	tab_group bool
	tab_stop bool
	a11y_action_listeners []ListenerBinding
	synthetic_children []SyntheticChildren
	report_active_descendant_focus bool
	override_role ?Role
	aria AriaProperties
	source_location ?string
	debug_selector ?string
}
pub struct Div implements Owned {
pub mut:
	interactivity_value Interactivity
	children []Element
	prepaint_listener []PrepaintListener
	image_cache_provider []Builder
	prepaint_order []PrepaintOrder
}
pub struct Stateful[T] implements Owned {
pub mut:
	element T
}
pub struct DivFrameState implements Owned {
pub mut:
	child_layout_ids []u64
}
pub struct DivInspectorState implements Owned {
pub mut:
	base_style StyleRefinement
	bounds Bounds
	content_size Size
}
pub struct Scope {
pub:
	kind ScopeKind
	bounds Bounds
	offset Point
	opacity f32 = 1
	mask ?Bounds
	tab_group ?int
	native []HostResource
}
pub struct NativeHooks {
pub:
	// These are the only native/sibling service boundaries.
	new_focus fn (&HostResource) HostResource @[required]
	set_focus_handle fn (&HostResource, &FocusHandle) @[required]
	focus_state fn (&HostResource, &FocusHandle, bool) bool @[required]
	focus fn (&HostResource, &FocusHandle) @[required]
	refresh fn (&HostResource) @[required]
	notify fn (&HostResource, u64) @[required]
	request_layout fn (&HostResource, &Style, &[]u64) u64 @[required]
	resolve_padding fn (&HostResource, &Style, Size) Edges @[required]
	overflow_mask fn (&HostResource, &Style, Bounds) ?Bounds @[required]
	layout_bounds fn (&HostResource, u64) Bounds @[required]
	insert_hitbox fn (&HostResource, Bounds, HitboxBehavior) u64 @[required]
	is_hovered fn (&HostResource, u64, bool) bool @[required]
	should_scroll fn (&HostResource, u64) bool @[required]
	begin_scope fn (&HostResource, &Scope) @[required]
	end_scope fn (&HostResource, ScopeKind) @[required]
	set_cursor fn (&HostResource, CursorStyle, u64, bool) @[required]
	window_control fn (&HostResource, WindowControlArea, Hitbox) @[required]
	set_focusable fn (&HostResource, &string, &FocusHandle, bool) @[required]
	focus_without_node fn (&HostResource, &FocusHandle) @[required]
	active_descendant fn (&HostResource, &string) @[required]
	tab_stop fn (&HostResource, &FocusHandle) @[required]
	set_key_context fn (&HostResource, &string) @[required]
	register_a11y fn (&HostResource, &string, ListenerBinding) @[required]
	set_tooltip fn (&HostResource, &HostResource, Point, WeakTooltipState) u64 @[required]
	tooltip_hovered fn (&HostResource, u64) bool @[required]
	schedule_tooltip fn (&HostResource, i64, TooltipTimer) HostResource @[required]
	next_frame_anchor fn (&HostResource, ScrollAnchor) @[required]
	defer_hover fn (&HostResource, DeferredHover) @[required]
	inspector fn (&HostResource, &string, &DivInspectorState, bool) []StyleRefinement @[required]
	inspector_hitbox fn (&HostResource, Hitbox, &string) @[required]
	debug_text fn (&HostResource, &string, Point, f32) ?Bounds @[required]
	debug_underline fn (&HostResource, Bounds) @[required]
	debug_location fn (&HostResource, &string) @[required]
}
pub struct DeferredHover implements Owned {
pub:
	state ElementState
	listener Listener
	value bool
}
pub struct Window implements Owned {
pub:
	owner HostResource
	hooks NativeHooks
pub mut:
	mouse_position Point
	element_offset Point
	last_input_keyboard bool
	last_input_touch bool
	active_prompt bool
	default_prevented bool
	focus_generation u64
	current_view u64
	line_height f32 = 16
	scale_factor f32 = 1
	a11y_active bool
	inspector_picking bool
	debug_enabled bool
	secondary_modifier bool
	bindings []PaintedBindings
}
pub struct GroupEntry implements Owned {
pub:
	name string
pub mut:
	hitboxes []u64
}
pub struct App implements Owned {
pub mut:
	active_drag []ActiveDrag
	groups []GroupEntry
	propagation_stopped bool
	debug_below bool
}
pub struct PaintedBindings implements Owned {
pub:
	hitbox Hitbox
	state []ElementState
	focus []FocusHandle
	listeners []ListenerBinding
	click_listeners []Listener
	aux_click_listeners []Listener
	can_drop_predicate []Predicate
	hover_listener []Listener
	hover_mode HoverListenerMode
	tooltip_builder []TooltipBuilder
	tooltip_id ?u64
	tooltip_show_delay i64
	scroll []ScrollHandle
	style_overflow_x Overflow
	style_overflow_y Overflow
	allow_concurrent_scroll bool
	restrict_scroll_to_axis bool
	current_view u64
	focused bool
	stateful_click bool
	group_hover_hitbox ?u64
	group_active_hitbox ?u64
	hover_style bool
	group_hover_style bool
	group_was_hovered bool
	has_mouse_cursor bool
	drag_style bool
	drag_cursor ?CursorStyle
	debug_source ?string
	debug_bounds ?Bounds
	debug_was_hovered bool
	secondary_held bool
pub mut:
	drag_listener []DragListener
}

pub struct PendingState implements Owned, IClone, Drop {
	core arc.Arc[StateCore]
}

pub struct DebugInfo implements Owned {
pub:
	bounds ?Bounds
	source ?string
}
