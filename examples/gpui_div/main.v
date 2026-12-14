// SPDX-License-Identifier: Apache-2.0
module main

import modules.gpui.gpuidiv as d

__global released = [128]int{}
__global built_tooltips = 0
__global built_drags = 0
__global external_payloads = 0

fn release_resource(id u64) { if id < 128 { released[int(id)]++ } }

fn owner(id u64) d.Resource {
	return d.resource(id, 'capture-${id}', [u8(1), 2, 3], unsafe { d.static_release(release_resource) })
}

fn handler(id u64) d.Callback { return d.callback(owner(id), unsafe { d.static_callback(native) }) }

fn native(resource &d.Resource, event &d.Event, mut window d.Window, mut app d.App) d.CallbackResult {
	id := resource.id()
	match event.kind {
		.request_layout { return d.CallbackResult{ layout_id: 100 } }
		.child_layout {
			window.layout_bounds[id] = if id == 10 {
				d.Bounds{ origin: d.Point{0, 0}, size: d.Size{80, 20} }
			} else {
				d.Bounds{ origin: d.Point{0, 20}, size: d.Size{80, 20} }
			}
			return d.CallbackResult{ layout_id: id }
		}
		.child_prepaint { window.diagnostics << 'prepaint:${id}:${window.element_offset.y}' }
		.child_paint { window.diagnostics << 'paint:${id}' }
		.prepaint_order { return d.CallbackResult{ indices: [1, 99, 0] } }
		.children_prepainted { window.diagnostics << 'children:${event.child_bounds.len}' }
		.build_tooltip {
			built_tooltips++
			return d.CallbackResult{ view: [owner(60)] }
		}
		.render_drag {
			built_drags++
			assert event.dragged.len == 1
			return d.CallbackResult{ view: [owner(61)] }
		}
		.external_drag_payload {
			external_payloads++
			assert app.has_active_drag()
			return d.CallbackResult{ view: [owner(62)] }
		}
		.synthetic_a11y { return d.CallbackResult{ nodes: [d.A11yNode{}] } }
		else {
			window.diagnostics << '${id}:${event.kind}:${event.hovered}'
			if id == 50 { return d.CallbackResult{ accepted: false } }
			if id == 51 { app.stop_propagation() }
		}
	}
	return d.CallbackResult{}
}

fn has(window &d.Window, expected string) bool { return expected in window.diagnostics }

fn count(window &d.Window, expected string) int {
	mut result := 0
	for text in window.diagnostics { if text == expected { result++ } }
	return result
}

fn send(kind d.EventKind, position d.Point, mut window d.Window, mut app d.App) {
	event := d.Event{ kind: kind, position: position }
	window.dispatch(&event, mut app)
}

fn key(kind d.EventKind, name string, modifiers u32, mut window d.Window, mut app d.App) {
	event := d.Event{ kind: kind, key: name, modifiers: modifiers }
	window.dispatch(&event, mut app)
}

fn bounds() d.Bounds { return d.Bounds{ origin: d.Point{}, size: d.Size{100, 40} } }

fn ownership_and_scroll() {
	before := released[90]
	{
		first := owner(90)
		{
			second := first.clone()
			assert first.strong_count() == 2
			assert second.text() == 'capture-90'
			assert second.bytes() == [u8(1), 2, 3]
		}
		assert first.strong_count() == 1
	}
	assert released[90] == before + 1
	handle := d.ScrollHandle.new()
	other := handle.clone()
	assert handle.strong_count() == 2
	other.set_offset(d.Point{-3, -4})
	assert handle.offset() == d.Point{-3, -4}
	mut window := d.new_window()
	mut app := d.App{}
	window.layout_adapter = [handler(1)]
	// A first-frame scroll request must use this frame's viewport and overflow.
	handle.scroll_to_item(2)
	mut interaction := d.Interactivity.new()
	interaction.track_scroll(&handle)
	interaction.base_style.overflow_x = d.Overflow.scroll
	interaction.base_style.overflow_y = d.Overflow.scroll
	interaction.request_layout(1, none, mut window, mut app)
	handle.set_child_bounds([
		d.Bounds{ origin: d.Point{0, 0}, size: d.Size{100, 20} },
		d.Bounds{ origin: d.Point{0, 20}, size: d.Size{100, 20} },
		d.Bounds{ origin: d.Point{0, 40}, size: d.Size{200, 80} },
	])
	// The public imperative pipeline accepts measured content from a host.
	result := interaction.prepaint(1, none, bounds(), d.Size{200, 120}, mut window, mut app)
	assert result.scroll_offset == d.Point{0, -40}
	assert handle.max_offset() == d.Point{100, 80}
	handle.scroll_to_bottom()
	interaction.prepaint(1, none, bounds(), d.Size{200, 120}, mut window, mut app)
	assert handle.offset().y == -80
	handle.scroll_to_top_of_item(1)
	interaction.prepaint(1, none, bounds(), d.Size{200, 120}, mut window, mut app)
	assert handle.offset().y == -20
	assert handle.top_item() == 1
	assert handle.bottom_item() == 2
	ix, top_offset := handle.logical_scroll_top()
	assert ix == 1 && top_offset == 0
	assert handle.children_count() == 3
	assert handle.bounds_for_item(9) == none
	// Vertical percentage padding uses height, not width, on a non-square box.
	interaction.base_style.padding = d.Edges{ top: d.Length{ kind: .fraction, value: 0.1 }, bottom: d.Length{ kind: .fraction, value: 0.1 } }
	interaction.prepaint(1, none, bounds(), d.Size{100, 40}, mut window, mut app)
	assert handle.max_offset().y == 8
	// Snap rem padding first, then suppress insignificant float differences.
	window.rem_size = 15.5
	interaction.base_style.padding = d.Edges{ top: d.Length{ kind: .rems, value: 0.25 }, bottom: d.Length{ kind: .rems, value: 0.25 } }
	interaction.prepaint(1, none, bounds(), d.Size{100, 32.000001}, mut window, mut app)
	assert handle.max_offset().y == 0
	assert d.round_to_two_decimals(0.000009) == 0
	println('gpuidiv: ownership, first-frame scrolling, percentage padding and rounding passed')
}

fn render_click_frame(focus &d.FocusHandle, mut window d.Window, mut app d.App) {
	window.begin_frame()
	mut element := d.div().on_children_prepainted(handler(7)).with_dynamic_prepaint_order(handler(8)).id(2).track_focus(focus).tab_group().tab_index(4).on_click(handler(2)).on_aux_click(handler(3)).on_hover(handler(4)).on_mouse_down_out(handler(5)).on_file_drop_exit(handler(6)).role(.button).aria_label('Open').aria_description('Open the item').aria_selected(true).aria_numeric_value(3).on_a11y_action(20, handler(9)).capture_action(44, handler(20)).on_action(44, handler(21)).on_action(44, handler(22))
	element.extend([d.NativeElement{ callback: handler(10) }, d.NativeElement{ callback: handler(11) }])
	mut node := d.A11yNode{}
	element.write_a11y_info(mut node)
	assert (node.properties.label or { '' }) == 'Open'
	assert (node.properties.description or { '' }) == 'Open the item'
	assert node.properties.selected or { false }
	assert node.actions == [u64(1), 2, 20]
	frame := element.request_layout(2, none, mut window, mut app)
	hitbox := element.prepaint(2, none, bounds(), &frame, mut window, mut app)
	element.paint(2, none, bounds(), hitbox, mut window, mut app)
	window.finish_frame(mut app)
	assert has(&window, 'prepaint:11:0.0') || has(&window, 'prepaint:11:0')
	assert has(&window, 'children:2')
	assert window.tab_stops.len == 1 && window.tab_stops[0].tab_path == [i64(4)]
}

fn safe_snapshots() {
	mut element := d.div().id(900).aria_label('snapshot survives')
	element.set_style(d.StyleRefinement{
		extra: {
			'color': 'red'
		}
	})
	first := element.interactivity()
	second := element.style()
	drop_owned(element)
	assert (first.aria.label or { '' }) == 'snapshot survives'
	assert second.extra['color'] == 'red'
	println('gpuidiv: public read snapshots survive their source builder passed')
}

fn events_and_builders() {
	mut window := d.new_window()
	mut app := d.App{}
	window.layout_adapter = [handler(1)]
	window.a11y_active = true
	window.mouse_position = d.Point{10, 10}
	focus := d.FocusHandle{ owner: owner(80) }
	window.focus(&focus)
	render_click_frame(&focus, mut window, mut app)
	assert has(&window, '4:hover:true')
	action := d.Event{ kind: .action, type_id: 44 }
	window.dispatch(&action, mut app)
	assert count(&window, '20:action:false') == 1
	assert count(&window, '21:action:false') == 1
	assert !has(&window, '22:action:false') && !app.propagating
	send(.mouse_down, d.Point{10, 10}, mut window, mut app)
	assert window.default_prevented
	state := window.element_state(2)
	assert state.clicked().element
	send(.mouse_up, d.Point{10, 10}, mut window, mut app)
	assert has(&window, '2:click:false')
	assert !state.clicked().is_clicked() && state.pending_mouse() == none
	aux_down := d.Event{ kind: .mouse_down, position: d.Point{10, 10}, button: .right }
	aux_up := d.Event{ kind: .mouse_up, position: d.Point{10, 10}, button: .right }
	window.dispatch(&aux_down, mut app)
	window.dispatch(&aux_up, mut app)
	assert has(&window, '3:aux_click:false')
	clicks := count(&window, '2:click:false')
	send(.mouse_down, d.Point{10, 10}, mut window, mut app)
	send(.mouse_up, d.Point{200, 200}, mut window, mut app)
	assert state.pending_mouse() == none && count(&window, '2:click:false') == clicks
	window.has_active_prompt = true
	send(.mouse_down, d.Point{200, 200}, mut window, mut app)
	assert !has(&window, '5:mouse_down:false')
	window.has_active_prompt = false
	send(.mouse_down, d.Point{200, 200}, mut window, mut app)
	assert has(&window, '5:mouse_down:false')
	key(.key_down, 'enter', 0, mut window, mut app)
	key(.key_up, 'enter', 0, mut window, mut app)
	assert count(&window, '2:click:false') == clicks + 1
	key(.key_down, 'space', 0, mut window, mut app)
	window.blur()
	window.focus(&focus)
	key(.key_up, 'space', 0, mut window, mut app)
	assert count(&window, '2:click:false') == clicks + 1
	key(.key_down, 'enter', 0, mut window, mut app)
	key(.key_up, 'x', 0, mut window, mut app)
	key(.key_up, 'enter', 0, mut window, mut app)
	assert count(&window, '2:click:false') == clicks + 1
	send(.mouse_move, d.Point{10, 10}, mut window, mut app)
	send(.mouse_exit, d.Point{10, 10}, mut window, mut app)
	assert has(&window, '4:hover:false')
	window.last_input_keyboard = true
	send(.file_drop_exit, d.Point{}, mut window, mut app)
	assert has(&window, '6:file_drop_exit:false')
	println('gpuidiv: consuming builders, layout ordering, ARIA, clicks, focus ABA and hover passed')
}

fn drag_and_scroll_events() {
	mut window := d.new_window()
	mut app := d.App{}
	window.layout_adapter = [handler(1)]
	window.mouse_position = d.Point{10, 10}
	handle := d.ScrollHandle.new()
	mut element := d.div().id(3).on_drag(d.Value{ type_id: 7, owner: owner(70) }, handler(12)).external_drag_payload(7, handler(13)).on_drag_move(7, handler(14)).on_drop(7, handler(15)).track_scroll(&handle).overflow_scroll().restrict_scroll_to_axis()
	frame := element.request_layout(3, none, mut window, mut app)
	hitbox := element.prepaint(3, none, bounds(), &frame, mut window, mut app)
	element.paint(3, none, bounds(), hitbox, mut window, mut app)
	send(.mouse_down, d.Point{10, 10}, mut window, mut app)
	send(.mouse_move, d.Point{12, 10}, mut window, mut app)
	assert !app.has_active_drag()
	send(.mouse_move, d.Point{13, 10}, mut window, mut app)
	assert app.has_active_drag() && built_drags == 1
	send(.mouse_move, d.Point{300, 300}, mut window, mut app)
	assert has(&window, '14:drag_move:false')
	{
		payload := app.resolve_external_drag(mut window)
		assert payload.len == 1
		drop_owned(payload)
	}
	assert app.resolve_external_drag(mut window).len == 0 && external_payloads == 1
	send(.mouse_up, d.Point{10, 10}, mut window, mut app)
	assert !app.has_active_drag() && has(&window, '15:drop:false')
	assert released[61] == 1
	assert released[62] == 1
	assert released[70] == 1
	start := d.Event{ kind: .scroll, position: d.Point{10, 10}, delta: d.Point{-3, -8}, precise: true, touch_phase: .started }
	window.dispatch(&start, mut app)
	assert handle.offset() == d.Point{0, -8}
	window.now_ms = 5
	continued := d.Event{ kind: .scroll, position: d.Point{10, 10}, delta: d.Point{-2, -4}, precise: true, touch_phase: .moved }
	window.dispatch(&continued, mut app)
	assert handle.offset() == d.Point{0, -12}
	println('gpuidiv: drag threshold, retained payloads, drop transfer and scroll-axis locking passed')
}

fn tooltip_frame(hoverable bool, delay i64, mut window d.Window, mut app d.App) {
	window.begin_frame()
	mut element := if hoverable {
		d.div().id(4).hoverable_tooltip(handler(16)).tooltip_show_delay(delay)
	} else {
		d.div().id(4).tooltip(handler(16)).tooltip_show_delay(delay)
	}
	frame := element.request_layout(4, none, mut window, mut app)
	hitbox := element.prepaint(4, none, bounds(), &frame, mut window, mut app)
	element.paint(4, none, bounds(), hitbox, mut window, mut app)
	window.finish_frame(mut app)
}

fn tooltip_state_machine() {
	mut window := d.new_window()
	mut app := d.App{}
	window.layout_adapter = [handler(1)]
	window.mouse_position = d.Point{10, 10}
	tooltip_frame(true, 200, mut window, mut app)
	state := window.element_state(4)
	send(.mouse_move, d.Point{10, 10}, mut window, mut app)
	assert state.tooltip_status() == .waiting_for_show
	window.advance_time(199, mut app)
	assert built_tooltips == 0
	window.advance_time(200, mut app)
	assert built_tooltips == 1 && state.tooltip_status() == .visible
	tooltip_frame(true, 200, mut window, mut app)
	ids := window.tooltip_ids()
	assert ids.len == 1
	window.set_tooltip_bounds(ids[0], d.Bounds{ origin: d.Point{100, 0}, size: d.Size{50, 40} })
	send(.mouse_move, d.Point{120, 10}, mut window, mut app)
	window.prepaint_tooltips(mut app)
	assert state.tooltip_status() == .visible
	send(.mouse_move, d.Point{300, 300}, mut window, mut app)
	window.prepaint_tooltips(mut app)
	assert state.tooltip_status() == .waiting_for_hide
	window.advance_time(699, mut app)
	assert state.tooltip_status() == .waiting_for_hide
	send(.mouse_move, d.Point{120, 10}, mut window, mut app)
	window.prepaint_tooltips(mut app)
	assert state.tooltip_status() == .visible
	window.advance_time(700, mut app)
	assert state.tooltip_status() == .visible
	send(.mouse_move, d.Point{300, 300}, mut window, mut app)
	window.prepaint_tooltips(mut app)
	window.advance_time(1200, mut app)
	assert state.tooltip_status() == .empty
	window.prepaint_tooltips(mut app)
	assert window.tooltip_count() == 0
	assert released[60] == 1
	// Long press shows immediately and pins visibility while the gesture lives.
	window.mouse_position = d.Point{10, 10}
	tooltip_frame(false, 9000, mut window, mut app)
	start := d.Event{ kind: .long_press, touch_phase: .started, position: d.Point{10, 10} }
	window.dispatch(&start, mut app)
	assert built_tooltips == 2 && state.tooltip_status() == .visible && window.default_prevented && !app.propagating
	tooltip_frame(false, 9000, mut window, mut app)
	window.mouse_position = d.Point{300, 300}
	window.prepaint_tooltips(mut app)
	assert state.tooltip_status() == .visible
	end := d.Event{ kind: .long_press, touch_phase: .ended, position: d.Point{300, 300} }
	window.dispatch(&end, mut app)
	assert state.tooltip_status() == .empty
	window.prepaint_tooltips(mut app)
	assert window.tooltip_count() == 0
	assert released[60] == 2
	println('gpuidiv: delayed tooltip show/hide, cancellation, hoverable reentry and long press passed')
}

fn weak_timer_cleanup() {
	released_before := released[16]
	mut window := d.new_window()
	mut app := d.App{}
	window.layout_adapter = [handler(1)]
	window.mouse_position = d.Point{10, 10}
	tooltip_frame(false, 500, mut window, mut app)
	send(.mouse_move, d.Point{10, 10}, mut window, mut app)
	before := built_tooltips
	window.begin_frame()
	window.finish_frame(mut app)
	assert released[16] == released_before + 1
	window.advance_time(1000, mut app)
	assert built_tooltips == before
	println('gpuidiv: weak timer owner destruction cancels deferred callbacks passed')
}

fn main() {
	ownership_and_scroll()
	safe_snapshots()
	events_and_builders()
	drag_and_scroll_events()
	tooltip_state_machine()
	weak_timer_cleanup()
	println('gpuidiv: all behavioral and ownership checks passed')
}
