// SPDX-License-Identifier: Apache-2.0
module gpuidiv

import math

pub struct ActiveDrag implements Owned {
pub:
	value         Value
	view          Resource
	cursor_offset Point
	cursor_style  ?Cursor
mut:
	external_payload  []Callback
	external_resolved bool
}

pub struct App implements Owned {
pub mut:
	active_drag   []ActiveDrag
	propagating   bool = true
	notifications []u64
	groups        GroupHitboxes
	debug_below   bool
}

pub fn (mut app App) stop_propagation() { app.propagating = false }

pub fn (mut app App) propagate() { app.propagating = true }

pub fn (mut app App) notify(view u64) { app.notifications << view }

pub fn (app &App) has_active_drag() bool { return app.active_drag.len > 0 }

pub struct PaintRecord implements IClone {
pub:
	bounds        Bounds
	style         Style
	opacity       f32
	text_style_id u64
	content_mask  ?Bounds
}

pub struct FocusRegistration implements IClone {
pub:
	id        u64
	tab_index i64
	tab_stop  bool
	tab_path  []i64
}

struct DeferredHover implements Owned {
	state    InteractiveElementState
	callback Callback
	hovered  bool
}

// This is the typed host adapter for Window/App services used by div.rs. Layout
// and child element implementations are injected callbacks; painting is emitted
// as owned records as well as an optional native callback. Input, timers and
// frames are explicitly driven, allowing the real host executor to supply them.
pub struct Window implements Owned {
pub mut:
	mouse_position         Point
	last_input_keyboard    bool
	last_input_touch       bool
	pointer_capture        []u64
	has_active_prompt      bool
	default_prevented      bool
	focus_id               ?u64
	focus_ancestors        []u64
	focus_generation       u64
	current_view           u64
	rem_size               f32 = 16
	line_height            f32 = 16
	scale_factor           f32 = 1
	now_ms                 i64
	refreshes              int
	inspector_picking      bool
	inspector_enabled      bool
	debug_enabled          bool
	test_support           bool
	secondary_modifier     bool
	working_directory      string
	a11y_active            bool
	a11y_focus             ?u64
	a11y_active_descendant ?u64
	a11y_focusable         map[u64]u64
	a11y_nodes             map[u64]A11yNode
	diagnostics            []string
	debug_bounds           map[string]Bounds
	inspector_states       map[u64]DivInspectorState
	inspector_hitboxes     map[u64]u64
	window_controls        map[u64]WindowControlArea
	window_cursor          ?Cursor
	cursor_styles          map[u64]Cursor
	layout_bounds          map[u64]Bounds
	paint_records          []PaintRecord
	layout_adapter         []Callback
	paint_adapter          []Callback
	debug_adapter          []Callback
	element_offset         Point
	text_style_id          u64
	element_opacity        f32 = 1
	content_mask           ?Bounds
	image_cache            []Resource
	tab_path               []i64
	tab_stops              []FocusRegistration
	key_contexts           []string
	// Root-to-leaf dispatch-tree path supplied by the native keymap/focus adapter.
	dispatch_path         []u64
	current_dispatch_node u64
mut:
	next_id              u64 = 1
	hitboxes             map[u64]Hitbox
	hitbox_order         []u64
	hovered_ids          []u64
	scroll_ids           []u64
	states               map[u64]InteractiveElementState
	state_ids_this_frame []u64
	listeners            []FrameListener
	deferred_hover       []DeferredHover
	next_frame_anchors   []ScrollAnchor
	tasks                []TooltipTask
	tooltips             []TooltipView
	dispatching          bool
}

pub fn new_window() Window { return Window{} }

pub fn (mut window Window) refresh() { window.refreshes++ }

pub fn (mut window Window) prevent_default() { window.default_prevented = true }

pub fn (window &Window) pixel_snap(value f32) f32 {
	return f32(math.round(value * window.scale_factor) / window.scale_factor)
}

fn (mut window Window) allocate_id() u64 {
	value := window.next_id
	window.next_id++
	return value
}

pub fn (mut window Window) focus(handle &FocusHandle) {
	id := handle.owner.id()
	if (window.focus_id or { u64(0) }) != id || window.focus_id == none {
		window.focus_id = id
		window.focus_generation++
	}
}

pub fn (mut window Window) blur() {
	if window.focus_id != none {
		window.focus_id = none
		window.focus_generation++
	}
}

pub fn (window &Window) is_focused(handle &FocusHandle) bool {
	return (window.focus_id or { return false }) == handle.owner.id()
}

fn (window &Window) within_focused(handle &FocusHandle) bool {
	return window.is_focused(handle) || handle.owner.id() in window.focus_ancestors
}

pub fn (mut window Window) element_state(id u64) InteractiveElementState {
	if id !in window.state_ids_this_frame { window.state_ids_this_frame << id }
	if id !in window.states { window.states[id] = new_element_state() }
	return window.states[id].clone()
}

fn optional_state(id ?u64, mut window Window) []InteractiveElementState {
	if value := id { return [window.element_state(value)] }
	return []InteractiveElementState{}
}

pub fn (mut window Window) insert_hitbox(bounds Bounds, behavior HitboxBehavior) Hitbox {
	hitbox := Hitbox{ id: window.allocate_id(), bounds: bounds, behavior: behavior }
	window.hitboxes[hitbox.id] = hitbox
	window.hitbox_order << hitbox.id
	window.hit_test()
	return hitbox
}

pub fn (mut window Window) hit_test() {
	window.hovered_ids.clear()
	window.scroll_ids.clear()
	mut mouse_blocked := false
	mut scroll_blocked := false
	for i := window.hitbox_order.len - 1; i >= 0; i-- {
		hitbox := window.hitboxes[window.hitbox_order[i]] or { continue }
		if !hitbox.bounds.contains(window.mouse_position) { continue }
		if !mouse_blocked { window.hovered_ids << hitbox.id }
		if !scroll_blocked { window.scroll_ids << hitbox.id }
		match hitbox.behavior {
			.block_mouse {
				mouse_blocked = true
				scroll_blocked = true
			}
			.block_mouse_except_scroll { mouse_blocked = true }
			.normal {}
		}
	}
}

pub fn (window &Window) is_hovered_ignoring_last_input(id u64) bool {
	return id in window.hovered_ids || id in window.pointer_capture
}

pub fn (window &Window) is_hovered(hitbox &Hitbox) bool {
	return (!window.last_input_keyboard || hitbox.id in window.pointer_capture) && window.is_hovered_ignoring_last_input(hitbox.id)
}

pub fn (window &Window) should_handle_scroll(hitbox &Hitbox) bool {
	return hitbox.id in window.scroll_ids
}

fn (window &Window) group_hovered(id ?u64) bool {
	if value := id {
		if hitbox := window.hitboxes[value] { return window.is_hovered(&hitbox) }
	}
	return false
}

pub fn (mut window Window) begin_frame() {
	window.listeners.clear()
	window.hitboxes.clear()
	window.hitbox_order.clear()
	window.hovered_ids.clear()
	window.scroll_ids.clear()
	window.tab_stops.clear()
	window.key_contexts.clear()
	window.paint_records.clear()
	window.state_ids_this_frame.clear()
	window.inspector_hitboxes.clear()
	window.window_controls.clear()
	window.cursor_styles.clear()
	window.debug_bounds.clear()
	anchors := take_array(mut window.next_frame_anchors)
	defer { drop_owned(anchors) }
	window.next_frame_anchors = []ScrollAnchor{}
	for i in 0 .. anchors.len { anchors[i].apply() }
}

pub fn (mut window Window) finish_frame(mut app App) {
	ids := window.states.keys()
	for id in ids { if id !in window.state_ids_this_frame { window.states.delete(id) } }
	deferred := take_array(mut window.deferred_hover)
	defer { drop_owned(deferred) }
	window.deferred_hover = []DeferredHover{}
	for i in 0 .. deferred.len {
		update_hover(&deferred[i].state, &deferred[i].callback, deferred[i].hovered, mut window, mut app)
	}
}

pub fn (mut window Window) dispatch(event &Event, mut app App) {
	assert !window.dispatching, 'recursive dispatch is supplied by the host event loop'
	window.dispatching = true
	window.default_prevented = false
	app.propagating = true
	if event.kind in [.mouse_move, .mouse_down, .mouse_up, .mouse_pressure, .scroll, .pinch,
		.back_gesture] {
		window.mouse_position = event.position
		if event.kind in [.mouse_move, .mouse_down] {
			window.last_input_keyboard = false
			window.last_input_touch = event.from_touch
		}
		window.hit_test()
	} else if event.kind == .long_press {
		window.mouse_position = event.position
		window.last_input_keyboard = false
		window.last_input_touch = true
		window.hit_test()
	} else if event.kind in [.key_down, .key_up] {
		window.last_input_keyboard = true
		window.last_input_touch = false
	}
	mut listeners := take_array(mut window.listeners)
	window.listeners = []FrameListener{}
	keyed := event.kind in [.key_down, .key_up, .modifiers_changed, .action, .a11y_action]
	if keyed {
		mut nodes := window.dispatch_path.clone()
		if nodes.len == 0 {
			for i in 0 .. listeners.len {
				if listeners[i].global_id !in nodes { nodes << listeners[i].global_id }
			}
		}
		if event.kind != .modifiers_changed {
			for node in nodes {
				for i in 0 .. listeners.len {
					if !app.propagating { break }
					if listeners[i].global_id == node {
						listeners[i].dispatch(event, .capture, mut window, mut app)
					}
				}
				if !app.propagating { break }
			}
		}
		if app.propagating {
			for n := nodes.len - 1; n >= 0; n-- {
				for i in 0 .. listeners.len {
					if !app.propagating { break }
					if listeners[i].global_id == nodes[n] {
						listeners[i].dispatch(event, .bubble, mut window, mut app)
					}
				}
				if !app.propagating { break }
			}
		}
	} else {
		for i in 0 .. listeners.len {
			if !app.propagating { break }
			listeners[i].dispatch(event, .capture, mut window, mut app)
		}
		if app.propagating {
			for i := listeners.len - 1; i >= 0; i-- {
				if !app.propagating { break }
				listeners[i].dispatch(event, .bubble, mut window, mut app)
			}
		}
	}
	window.listeners = listeners
	window.dispatching = false
}

// Called by the platform when an internal drag first leaves the viewport.
// Resolution is at most once, even when the resolver declines a payload.
pub fn (mut app App) resolve_external_drag(mut window Window) []Resource {
	if app.active_drag.len == 0 || app.active_drag[0].external_resolved { return []Resource{} }
	app.active_drag[0].external_resolved = true
	if app.active_drag[0].external_payload.len == 0 { return []Resource{} }
	resolver := app.active_drag[0].external_payload.pop()
	defer { drop_owned(resolver) }
	value := app.active_drag[0].value.clone()
	event := Event{ kind: .external_drag_payload, type_id: value.type_id, dragged: [value] }
	defer { drop_owned(event) }
	mut response := resolver.invoke(&event, mut window, mut app)
	defer { drop_owned(response) }
	result := take_array(mut response.view)
	response.view = []Resource{}
	return result
}

struct ScopeSnapshot implements Owned {
	offset        Point
	text_style_id u64
	opacity       f32
	content_mask  ?Bounds
	tab_path      []i64
	image_cache   []Resource
}

fn enter_scope(style &Style, bounds ?Bounds, offset Point, tab_group ?i64, image_cache &[]Resource, mut window Window) ScopeSnapshot {
	previous := ScopeSnapshot{ offset: window.element_offset, text_style_id: window.text_style_id, opacity: window.element_opacity, content_mask: window.content_mask, tab_path: window.tab_path.clone(), image_cache: window.image_cache.clone() }
	window.element_offset = add(window.element_offset, offset)
	if style.text_style_id != 0 { window.text_style_id = style.text_style_id }
	window.element_opacity *= style.opacity
	if current := bounds {
		if style.overflow.x != .visible || style.overflow.y != .visible {
			window.content_mask = current
		}
	}
	if index := tab_group { window.tab_path << index }
	if image_cache.len > 0 { window.image_cache = image_cache.clone() }
	return previous
}

fn leave_scope(previous ScopeSnapshot, mut window Window) {
	window.element_offset = previous.offset
	window.text_style_id = previous.text_style_id
	window.element_opacity = previous.opacity
	window.content_mask = previous.content_mask
	window.tab_path = previous.tab_path
	window.image_cache = previous.image_cache
}
