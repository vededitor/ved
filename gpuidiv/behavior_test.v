// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

// vtest vflags: -ownership -enable-globals
__global (
	release_counts [256]int
	callback_count int
	refresh_count int
	notify_count int
	focus_id u64
	hovered_value bool
	native_calls []string
	callback_trace []u64
)
fn fixture_release(id u64) { if id < 256 { release_counts[int(id)]++ } }
fn fixture_owner(id u64) HostResource { return new_host_resource(id, fixture_release) }
fn fixture_listener_call(_owner &HostResource, _event &Event, mut _window Window, mut _app App) { callback_count++ }
fn fixture_listener(id u64) Listener { return Listener{ owner: fixture_owner(id), call: fixture_listener_call } }
fn fixture_new_focus(_owner &HostResource) HostResource { return fixture_owner(9) }
fn fixture_set_focus(_owner &HostResource, _handle &FocusHandle) {}
fn fixture_focus_state(_owner &HostResource, handle &FocusHandle, _within bool) bool { return handle.owner.id == focus_id }
fn fixture_focus(_owner &HostResource, handle &FocusHandle) { focus_id = handle.owner.id }
fn fixture_refresh(_owner &HostResource) { refresh_count++ }
fn fixture_notify(_owner &HostResource, _view u64) { notify_count++ }
fn fixture_layout(_owner &HostResource, _style &Style, _children &[]u64) u64 { return 1 }
fn fixture_padding(_owner &HostResource, style &Style, _size Size) Edges { return style.padding }
fn fixture_mask(_owner &HostResource, style &Style, bounds Bounds) ?Bounds { if style.overflow_x == .visible && style.overflow_y == .visible { return none }
	return bounds }
fn fixture_bounds(_owner &HostResource, id u64) Bounds { return Bounds{ origin: Point{ y: f32(id - 1) * 20 }, size: Size{ width: 100, height: 20 } } }
fn fixture_hitbox(_owner &HostResource, _bounds Bounds, _behavior HitboxBehavior) u64 { return 1 }
fn fixture_hovered(_owner &HostResource, id u64, _ignore bool) bool { return id != 0 && hovered_value }
fn fixture_should_scroll(_owner &HostResource, _id u64) bool { return hovered_value }
fn fixture_begin_scope(_owner &HostResource, scope &Scope) { native_calls << 'begin ${scope.kind}' }
fn fixture_end_scope(_owner &HostResource, kind ScopeKind) { native_calls << 'end ${kind}' }
fn fixture_cursor(_owner &HostResource, _cursor CursorStyle, _hitbox u64, _window bool) {}
fn fixture_control(_owner &HostResource, _area WindowControlArea, _hitbox Hitbox) {}
fn fixture_focusable(_owner &HostResource, _id &string, _handle &FocusHandle, _focused bool) {}
fn fixture_focus_without_node(_owner &HostResource, _handle &FocusHandle) {}
fn fixture_descendant(_owner &HostResource, _id &string) {}
fn fixture_tab(_owner &HostResource, _handle &FocusHandle) { native_calls << 'tab stop' }
fn fixture_context(_owner &HostResource, _context &string) {}
fn fixture_a11y(_owner &HostResource, _id &string, _binding ListenerBinding) {}
fn fixture_tooltip(_owner &HostResource, _view &HostResource, _position Point, _state WeakTooltipState) u64 { return 5 }
fn fixture_tooltip_hovered(_owner &HostResource, _id u64) bool { return false }
fn fixture_schedule(_owner &HostResource, _delay i64, _timer TooltipTimer) HostResource { return fixture_owner(70) }
fn fixture_anchor(_owner &HostResource, anchor ScrollAnchor) { anchor.apply_next_frame() }
fn fixture_defer(_owner &HostResource, _hover DeferredHover) {}
fn fixture_inspector(_owner &HostResource, _id &string, _state &DivInspectorState, _layout bool) []StyleRefinement { return []StyleRefinement{} }
fn fixture_inspector_hitbox(_owner &HostResource, _box Hitbox, _id &string) {}
fn fixture_debug_text(_owner &HostResource, _text &string, _position Point, _font f32) ?Bounds { return none }
fn fixture_underline(_owner &HostResource, _bounds Bounds) {}
fn fixture_debug_location(_owner &HostResource, _location &string) {}
fn fixture_window() Window {
	return Window{
		owner: fixture_owner(1)
		hooks: NativeHooks{
			new_focus: fixture_new_focus
			set_focus_handle: fixture_set_focus
			focus_state: fixture_focus_state
			focus: fixture_focus
			refresh: fixture_refresh
			notify: fixture_notify
			request_layout: fixture_layout
			resolve_padding: fixture_padding
			overflow_mask: fixture_mask
			layout_bounds: fixture_bounds
			insert_hitbox: fixture_hitbox
			is_hovered: fixture_hovered
			should_scroll: fixture_should_scroll
			begin_scope: fixture_begin_scope
			end_scope: fixture_end_scope
			set_cursor: fixture_cursor
			window_control: fixture_control
			set_focusable: fixture_focusable
			focus_without_node: fixture_focus_without_node
			active_descendant: fixture_descendant
			tab_stop: fixture_tab
			set_key_context: fixture_context
			register_a11y: fixture_a11y
			set_tooltip: fixture_tooltip
			tooltip_hovered: fixture_tooltip_hovered
			schedule_tooltip: fixture_schedule
			next_frame_anchor: fixture_anchor
			defer_hover: fixture_defer
			inspector: fixture_inspector
			inspector_hitbox: fixture_inspector_hitbox
			debug_text: fixture_debug_text
			debug_underline: fixture_underline
			debug_location: fixture_debug_location
		}
	}
}
fn fixture_element_layout(_owner &HostResource, mut _window Window, mut _app App) u64 { return 1 }
fn fixture_element_prepaint(_owner &HostResource, mut _window Window, mut _app App) { native_calls << 'child prepaint' }
fn fixture_element_paint(_owner &HostResource, mut _window Window, mut _app App) { native_calls << 'child paint' }
fn fixture_element() Element { return Element{ owner: fixture_owner(12), layout: fixture_element_layout, prepaint: fixture_element_prepaint, paint: fixture_element_paint } }
fn fixture_style(input StyleRefinement) StyleRefinement { mut style := input
	style.opacity = 0.7
	return style }
fn test_scroll_shared_identity_and_pending_item_request() {
	handle := new_scroll_handle()
	other := handle.clone()
	other.set_offset(Point{ x: -12, y: -30 })
	assert handle.offset() == Point{ x: -12, y: -30 }
	handle.scroll_to_item(1)
	style := Style{ overflow_x: .scroll, overflow_y: .scroll }
	viewport := Bounds{ size: Size{ width: 100, height: 100 } }
	handle.clamp_scroll_position(viewport, Size{ width: 400, height: 400 }, &style, 1)
	handle.set_child_bounds([
		Bounds{ size: Size{ width: 300, height: 20 } },
		Bounds{ origin: Point{ x: 120, y: 140 }, size: Size{ width: 200, height: 150 } },
	])
	handle.clamp_scroll_position(viewport, Size{ width: 400, height: 400 }, &style, 1)
	assert other.offset() == Point{ x: -120, y: -140 }
	ix, offset := other.logical_scroll_top()
	assert ix == 1
	assert offset == 0
	assert other.children_count() == 2
}
fn test_scroll_top_strategy_and_fractional_padding() {
	handle := new_scroll_handle()
	handle.set_child_bounds([Bounds{ origin: Point{ y: 50 }, size: Size{ width: 10, height: 10 } }])
	handle.scroll_to_top_of_item(0)
	style := Style{}
	handle.clamp_scroll_position(Bounds{ size: Size{ width: 100, height: 100 } }, Size{ width: 100, height: 300 }, &style, 1)
	assert handle.offset().y == -50
	handle.scroll_to_bottom()
	fractional := Style{ overflow_y: .scroll, padding: Edges{ top: 0.2, bottom: 0.2 } }
	handle.clamp_scroll_position(Bounds{ size: Size{ width: 100, height: 100 } }, Size{ width: 100, height: 100 }, &fractional, 1)
	assert handle.max_offset().y == 0
	assert handle.offset().y == 0
}
fn test_scroll_anchor_clones_share_origin_and_handle() {
	handle := new_scroll_handle()
	style := Style{}
	handle.clamp_scroll_position(Bounds{ origin: Point{ x: 5, y: 10 }, size: Size{ width: 100, height: 100 } }, Size{}, &style, 1)
	anchor := new_scroll_anchor(handle.clone())
	other := anchor.clone()
	anchor.record_origin(Bounds{ origin: Point{ x: 25, y: 60 } }, Point{ y: -10 })
	other.apply_next_frame()
	assert handle.offset() == Point{ x: -20, y: -60 }
}
fn test_scroll_axis_unlock_and_timeout() {
	handle := new_scroll_handle()
	assert handle.apply_scroll(&Event{ delta: Point{ x: 1, y: 10 }, precise: true, touch_phase: .started, timestamp_ms: 100 }, .scroll, .scroll, true, true, 16)
	assert handle.offset() == Point{ y: 10 }
	handle.apply_scroll(&Event{ delta: Point{ x: 8, y: 2 }, precise: true, touch_phase: .moved, timestamp_ms: 110 }, .scroll, .scroll, true, true, 16)
	assert handle.offset() == Point{ x: 8, y: 12 }
	handle.apply_scroll(&Event{ delta: Point{ x: 2, y: 8 }, precise: true, touch_phase: .moved, timestamp_ms: 150 }, .scroll, .scroll, true, true, 16)
	assert handle.offset() == Point{ x: 8, y: 20 }
}
fn cloned_capture() Listener {
	listener := fixture_listener(45)
	return listener.clone()
}
fn use_capture() {
	listener := cloned_capture()
	assert release_counts[45] == 0
	mut window := fixture_window()
	mut app := App{}
	run_listener(&listener, &Event{ kind: .click }, mut window, mut app)
	assert callback_count == 1
}
fn test_callback_capture_is_retained_and_released_once() {
	release_counts[45] = 0
	callback_count = 0
	use_capture()
	assert release_counts[45] == 1
}
fn dropped_tooltip() WeakTooltipState {
	state := new_tooltip_state()
	mut core := state.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		core.state.phase = .visible
		core.state.view = [fixture_owner(46)]
		core.state.task = [fixture_owner(47)]
	}
	return state.downgrade()
}
fn test_weak_tooltip_does_not_keep_resources_alive() {
	release_counts[46] = 0
	release_counts[47] = 0
	weak := dropped_tooltip()
	assert weak.upgrade().len == 0
	assert release_counts[46] == 1
	assert release_counts[47] == 1
}
fn test_capture_bubble_predicates_and_prompt_suppression() {
	callback_count = 0
	hovered_value = false
	mut window := fixture_window()
	window.mouse_position = Point{ x: 150 }
	mut app := App{}
	mut i := new_interactivity()
	i.on_mouse_down_out(fixture_listener(50))
	mut binding := PaintedBindings{ hitbox: Hitbox{ id: 1, bounds: Bounds{ size: Size{ width: 100, height: 100 } } }, listeners: i.listeners.clone() }
	window.active_prompt = true
	binding.dispatch(&Event{ kind: .mouse_down, phase: .capture }, mut window, mut app)
	assert callback_count == 0
	window.active_prompt = false
	binding.dispatch(&Event{ kind: .mouse_down, phase: .bubble }, mut window, mut app)
	assert callback_count == 0
	binding.dispatch(&Event{ kind: .mouse_down, phase: .capture }, mut window, mut app)
	assert callback_count == 1
}
fn test_keyboard_activation_uses_focus_generation() {
	callback_count = 0
	hovered_value = true
	state := new_element_state()
	mut window := fixture_window()
	window.focus_generation = 7
	mut app := App{}
	mut binding := PaintedBindings{ state: [state.clone()], focused: true, hitbox: Hitbox{ id: 1 }, click_listeners: [fixture_listener(51)] }
	binding.dispatch(&Event{ kind: .key_down, phase: .bubble, key: .enter }, mut window, mut app)
	window.focus_generation = 9
	binding.dispatch(&Event{ kind: .key_up, phase: .bubble, key: .enter }, mut window, mut app)
	assert callback_count == 0
	binding.dispatch(&Event{ kind: .key_down, phase: .bubble, key: .enter }, mut window, mut app)
	binding.dispatch(&Event{ kind: .key_up, phase: .bubble, key: .space }, mut window, mut app)
	assert callback_count == 1
	binding.dispatch(&Event{ kind: .key_down, phase: .bubble, key: .enter }, mut window, mut app)
	binding.dispatch(&Event{ kind: .key_down, phase: .bubble, key: .other }, mut window, mut app)
	binding.dispatch(&Event{ kind: .key_up, phase: .bubble, key: .enter }, mut window, mut app)
	assert callback_count == 1
}
fn test_mouse_up_capture_cancels_click_outside() {
	callback_count = 0
	hovered_value = true
	state := new_element_state()
	mut window := fixture_window()
	mut app := App{}
	mut binding := PaintedBindings{ state: [state.clone()], hitbox: Hitbox{ id: 1 }, click_listeners: [fixture_listener(52)] }
	binding.dispatch(&Event{ kind: .mouse_down, phase: .bubble }, mut window, mut app)
	hovered_value = false
	binding.dispatch(&Event{ kind: .mouse_up, phase: .capture }, mut window, mut app)
	binding.dispatch(&Event{ kind: .mouse_up, phase: .bubble }, mut window, mut app)
	assert state.snapshot().pending_mouse_down == none
	assert callback_count == 0
}
fn fixture_tooltip_builder(_owner &HostResource, mut _window Window, mut _app App) []HostResource { return [fixture_owner(61)] }
fn test_long_press_tooltip_lives_until_touch_ends() {
	hovered_value = true
	release_counts[61] = 0
	state := new_element_state()
	mut window := fixture_window()
	mut app := App{}
	binding := PaintedBindings{ state: [state.clone()], hitbox: Hitbox{ id: 1 }, tooltip_builder: [TooltipBuilder{ builder: Builder{ owner: fixture_owner(60), call: fixture_tooltip_builder } }] }
	register_tooltip_mouse_handlers(&binding, &Event{ kind: .long_press, phase: .bubble, touch_phase: .started }, mut window, mut app)
	assert state.tooltip.phase() == .visible
	assert window.default_prevented
	assert app.propagation_stopped
	register_tooltip_mouse_handlers(&binding, &Event{ kind: .long_press, phase: .bubble, touch_phase: .ended }, mut window, mut app)
	assert state.tooltip.phase() == .empty
	assert release_counts[61] == 1
}
fn test_stateful_div_builder_and_render_paths() {
	hovered_value = true
	native_calls.clear()
	mut window := fixture_window()
	mut app := App{}
	state := new_element_state()
	states := [state.clone()]
	handle := new_scroll_handle()
	mut element := div().with_id('example'.to_owned()).group('group'.to_owned()).tab_group().tab_index(0).focusable().overflow_y_scroll().track_scroll(&handle).hover(fixture_style).role(.button).aria_label('Example'.to_owned()).on_click(fixture_listener(62))
	element.extend([fixture_element()])
	assert (element.element_id() or { '' }) == 'example'
	assert (element.a11y_role() or { Role.other }) == .button
	mut node := A11yNode{}
	element.write_a11y_info(mut node)
	assert (node.properties.label or { '' }) == 'Example'
	inspector := ''
	_, frame := element.request_layout(&states, &inspector, mut window, mut app)
	bounds := Bounds{ size: Size{ width: 100, height: 100 } }
	hitbox := element.prepaint(&states, &inspector, bounds, &frame, mut window, mut app)
	element.paint(&states, &inspector, bounds, hitbox, mut window, mut app)
	assert 'child prepaint' in native_calls
	assert 'child paint' in native_calls
	assert native_calls.index('begin tab_group') < native_calls.index('tab stop')
	assert window.bindings.len > 0
}

fn fixture_record(owner &HostResource, _event &Event, mut _window Window, mut _app App) { callback_trace << owner.id }
fn fixture_stop(owner &HostResource, _event &Event, mut _window Window, mut app App) {
	callback_trace << owner.id
	app.propagation_stopped = true
}
fn test_mouse_listener_order_and_stop_propagation() {
	hovered_value = true
	callback_trace.clear()
	mut window := fixture_window()
	mut app := App{}
	mut i := new_interactivity()
	i.on_any_mouse_down(Listener{ owner: fixture_owner(80), call: fixture_record })
	i.on_any_mouse_down(Listener{ owner: fixture_owner(81), call: fixture_stop })
	mut child := PaintedBindings{ hitbox: Hitbox{ id: 1 }, listeners: i.listeners.clone() }
	mut parent_i := new_interactivity()
	parent_i.on_any_mouse_down(Listener{ owner: fixture_owner(82), call: fixture_record })
	mut parent := PaintedBindings{ hitbox: Hitbox{ id: 1 }, listeners: parent_i.listeners.clone() }
	child.dispatch(&Event{ kind: .mouse_down, phase: .bubble }, mut window, mut app)
	parent.dispatch(&Event{ kind: .mouse_down, phase: .bubble }, mut window, mut app)
	assert callback_trace == [u64(81)]
	callback_trace.clear()
	app.propagation_stopped = false
	mut capture_i := new_interactivity()
	capture_i.capture_any_mouse_down(Listener{ owner: fixture_owner(83), call: fixture_stop })
	capture_i.capture_any_mouse_down(Listener{ owner: fixture_owner(84), call: fixture_record })
	mut capture := PaintedBindings{ hitbox: Hitbox{ id: 1 }, listeners: capture_i.listeners.clone() }
	capture.dispatch(&Event{ kind: .mouse_down, phase: .capture }, mut window, mut app)
	assert callback_trace == [u64(83)]
}
fn test_compound_click_callback_keeps_its_internal_order() {
	hovered_value = true
	callback_trace.clear()
	mut window := fixture_window()
	mut app := App{}
	state := new_element_state()
	mut binding := PaintedBindings{
		hitbox: Hitbox{ id: 1 }
		state: [state.clone()]
		click_listeners: [
			Listener{ owner: fixture_owner(85), call: fixture_stop },
			Listener{ owner: fixture_owner(86), call: fixture_record },
		]
	}
	binding.dispatch(&Event{ kind: .mouse_down, phase: .bubble }, mut window, mut app)
	binding.dispatch(&Event{ kind: .mouse_up, phase: .capture }, mut window, mut app)
	binding.dispatch(&Event{ kind: .mouse_up, phase: .bubble }, mut window, mut app)
	assert callback_trace == [u64(85), 86]
	assert app.propagation_stopped
}
