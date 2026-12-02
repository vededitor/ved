// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

fn run_listener(listener &Listener, event &Event, mut window Window, mut app App) {
	listener.call(&listener.owner, event, mut window, mut app)
}
fn run_listeners(listeners &[]Listener, event &Event, mut window Window, mut app App) {
	for index in 0 .. listeners.len { run_listener(&listeners[index], event, mut window, mut app) }
}
fn event_matches(binding &ListenerBinding, event &Event, hitbox Hitbox, window &Window, app &App) bool {
	if binding.kind != event.kind { return false }
	if !binding.both_phases && binding.phase != event.phase { return false }
	if button := binding.button { if button != event.button { return false } }
	if binding.kind in [.action, .a11y_action] && binding.type_id != event.type_id { return false }
	return match binding.hit_test {
		.always { true }
		.hovered { hitbox.is_hovered(window) }
		.outside_bounds { !window.active_prompt && !hitbox.bounds.contains(window.mouse_position) }
		.outside_hover { !hitbox.is_hovered(window) }
		.scroll { hitbox.should_handle_scroll(window) }
		.drag_type { app.active_drag.len > 0 && app.active_drag[0].type_id == binding.type_id }
		.hovered_ignoring_input { window.hooks.is_hovered(&window.owner, hitbox.id, true) }
	}
}
pub fn (mut binding PaintedBindings) dispatch(event &Event, mut window Window, mut app App) {
	hovered := binding.hitbox.is_hovered(window)
	// Mouse-up capture clears active state even if bubble propagation stops.
	if event.kind == .mouse_up && event.phase == .capture && binding.state.len > 0 {
		core := binding.state[0].core.get()
		mut refresh := false
		lock core.state {
			if core.state.clicked.is_clicked() {
				core.state.clicked = ElementClickedState{}
				refresh = true
			}
			if pending := core.state.pending_mouse_down {
				if hovered { core.state.captured_mouse_down = pending }
				else { core.state.captured_mouse_down = none }
				core.state.pending_mouse_down = none
				refresh = true
			}
		}
		if refresh { window.refresh() }
	}
	for index in 0 .. binding.listeners.len {
		listener := &binding.listeners[index]
		if listener.kind == event.kind && listener.propagate_other_phase && event.phase != listener.phase {
			app.propagation_stopped = false
		}
		if event_matches(listener, event, binding.hitbox, window, app) {
			mut delivered := *event
			if listener.hit_test == .drag_type {
				delivered.kind = .drag_move
				delivered.bounds = binding.hitbox.bounds
				delivered.type_id = app.active_drag[0].type_id
				delivered.payload_id = app.active_drag[0].value.id
			}
			if listener.boxed_action.len > 0 { delivered.payload_id = listener.boxed_action[0].id }
			run_listener(&listener.listener, &delivered, mut window, mut app)
			if listener.prevent_and_stop { window.default_prevented = true
				app.propagation_stopped = true }
		}
	}
	if event.kind == .mouse_down && event.phase == .bubble && hovered &&
		binding.focus.len > 0 && !window.default_prevented {
		window.hooks.focus(&window.owner, &binding.focus[0])
		// Prevent a focusable ancestor from stealing the focus just assigned.
		window.default_prevented = true
	}
	if event.kind == .mouse_up && event.phase == .bubble && hovered && app.active_drag.len > 0 {
		type_id := app.active_drag[0].type_id
		for index in 0 .. binding.listeners.len {
			listener := &binding.listeners[index]
			if listener.kind == .drop && listener.type_id == type_id {
				assert app.active_drag.len > 0, 'matching drag was already consumed'
				drag := app.active_drag.pop()
				mut allowed := true
				if binding.can_drop_predicate.len > 0 {
					predicate := &binding.can_drop_predicate[0]
					allowed = predicate.call(&predicate.owner, &drag.value, mut window, mut app)
				}
				if allowed {
					mut delivered := *event
					delivered.kind = .drop
					delivered.type_id = drag.type_id
					delivered.payload_id = drag.value.id
					run_listener(&listener.listener, &delivered, mut window, mut app)
					window.refresh()
					app.propagation_stopped = true
				}
			}
		}
	}
	if event.kind == .mouse_move && event.phase == .capture {
		if group := binding.group_hover_hitbox {
			group_hovered := window.hooks.is_hovered(&window.owner, group, false)
			if group_hovered != binding.group_was_hovered { window.notify(binding.current_view) }
		}
		if binding.state.len > 0 {
			core := binding.state[0].core.get()
			mut notify := false
			lock core.state {
				if binding.hover_style && core.state.hover.element != hovered {
					core.state.hover.element = hovered
					notify = true
				}
				if binding.group_hover_style {
					if group := binding.group_hover_hitbox {
						group_hovered := window.hooks.is_hovered(&window.owner, group, false)
						if core.state.hover.group != group_hovered {
							core.state.hover.group = group_hovered
							notify = true
						}
					}
				}
			}
			if notify { window.notify(binding.current_view) }
		}
	}
	if binding.state.len > 0 {
		binding.dispatch_stateful(event, hovered, mut window, mut app)
	}
	if event.kind == .scroll && event.phase == .bubble && binding.hitbox.should_handle_scroll(window) && binding.scroll.len > 0 {
		if binding.scroll[0].apply_scroll(event, binding.style_overflow_x, binding.style_overflow_y, binding.allow_concurrent_scroll, binding.restrict_scroll_to_axis, window.line_height) {
			window.notify(binding.current_view)
		}
	}
	register_tooltip_mouse_handlers(binding, event, mut window, mut app)
	binding.dispatch_debug(event, mut window, mut app)
}
fn (mut binding PaintedBindings) dispatch_stateful(event &Event, hovered bool, mut window Window, mut app App) {
	state := &binding.state[0]
	core := state.core.get()
	clickable := binding.click_listeners.len > 0 || binding.aux_click_listeners.len > 0 || binding.drag_listener.len > 0
	if event.kind == .mouse_down && event.phase == .bubble {
		mut refresh := false
		lock core.state {
			if clickable && (event.button == .left || binding.aux_click_listeners.len > 0) && hovered {
				core.state.pending_mouse_down = *event
				refresh = true
			}
			if !window.default_prevented {
				mut group_hovered := false
				if group := binding.group_active_hitbox { group_hovered = window.hooks.is_hovered(&window.owner, group, false) }
				if group_hovered || hovered {
					core.state.clicked = ElementClickedState{ group: group_hovered, element: hovered }
					refresh = true
				}
			}
		}
		if refresh { window.refresh() }
	}
	if clickable && event.kind == .mouse_move && event.phase == .bubble {
		snapshot := state.snapshot()
		if down := snapshot.pending_mouse_down {
			if app.active_drag.len == 0 && event.position.sub(down.position).magnitude() > drag_threshold &&
				binding.drag_listener.len > 0 && down.button == .left {
				listener := binding.drag_listener.pop()
				lock core.state { core.state.clicked = ElementClickedState{} }
				offset := event.position.sub(binding.hitbox.bounds.origin)
				view := listener.render.call(&listener.render.owner, &listener.value, offset, mut window, mut app)
				app.active_drag = [ActiveDrag{ value: listener.value.clone(), view: view, type_id: listener.type_id, cursor_offset: offset, cursor_style: binding.drag_cursor, external_payload: listener.external_payload.clone() }]
				lock core.state { core.state.pending_mouse_down = none }
				window.refresh()
				app.propagation_stopped = true
			}
		}
	}
	if event.kind == .mouse_up && event.phase == .bubble {
		mut captured := ?Event(none)
		lock core.state { captured = core.state.captured_mouse_down
			core.state.captured_mouse_down = none }
		if down := captured {
			mut clicked := *event
			clicked.kind = if down.button == .left { .click } else { .aux_click }
			clicked.down_position = down.position
			clicked.button = down.button
			if down.button == .left { run_listeners(&binding.click_listeners, &clicked, mut window, mut app) }
			else { run_listeners(&binding.aux_click_listeners, &clicked, mut window, mut app) }
		}
	}
	if clickable && binding.focused && event.phase == .bubble && !window.default_prevented {
		if event.kind == .key_down {
			lock core.state {
				core.state.pending_keyboard_down = if event.key in [.enter, .space] && !event.modified { ?u64(window.focus_generation) } else { none }
			}
		} else if event.kind == .key_up {
			mut generation := ?u64(none)
			lock core.state { generation = core.state.pending_keyboard_down
				core.state.pending_keyboard_down = none }
			if event.key in [.enter, .space] && !event.modified && generation == window.focus_generation {
				mut clicked := *event
				clicked.kind = .click
				clicked.keyboard_click = true
				clicked.bounds = binding.hitbox.bounds
				run_listeners(&binding.click_listeners, &clicked, mut window, mut app)
			}
		}
	}
	if binding.hover_listener.len > 0 && event.phase == .bubble {
		if event.kind == .mouse_move {
			snapshot := state.snapshot()
			value := snapshot.pending_mouse_down == none && app.active_drag.len == 0 &&
				binding.hover_mode.is_hovered(binding.hitbox, window)
			update_hover(state, &binding.hover_listener[0], value, mut window, mut app)
		} else if event.kind == .mouse_exit {
			update_hover(state, &binding.hover_listener[0], false, mut window, mut app)
		}
	}
}
pub fn update_hover(state &ElementState, listener &Listener, value bool, mut window Window, mut app App) {
	core := state.core.get()
	mut changed := false
	lock core.state {
		if core.state.hover_listener_state != value {
			core.state.hover_listener_state = value
			changed = true
		}
	}
	// Release the RefCell-equivalent lock before invoking user code.
	if changed {
		event := Event{ kind: .hover, bool_value: value }
		run_listener(listener, &event, mut window, mut app)
	}
}
pub fn (deferred &DeferredHover) complete(mut window Window, mut app App) {
	update_hover(&deferred.state, &deferred.listener, deferred.value, mut window, mut app)
}
pub fn resolve_external_drag_payload(mut window Window, mut app App) []HostResource {
	if app.active_drag.len == 0 { return []HostResource{} }
	mut drag := app.active_drag.pop()
	mut payload := []HostResource{}
	if !drag.payload_resolved && drag.external_payload.len > 0 {
		drag.payload_resolved = true
		resolver := &drag.external_payload[0]
		payload = resolver.call(&resolver.owner, &drag.value, mut window, mut app)
	}
	app.active_drag.clear()
	app.active_drag << drag
	return payload
}
fn (binding &PaintedBindings) dispatch_debug(event &Event, mut window Window, mut app App) {
	if bounds := binding.debug_bounds {
		if event.kind == .modifiers_changed && window.secondary_modifier != binding.secondary_held && bounds.contains(window.mouse_position) { window.refresh() }
		if event.kind == .mouse_move && event.phase == .capture && binding.hitbox.is_hovered(window) != binding.debug_was_hovered { window.notify(binding.current_view) }
		if event.kind == .mouse_down && event.phase == .capture && bounds.contains(event.position) && binding.hitbox.is_hovered(window) {
			if location := binding.debug_source { app.propagation_stopped = true
				window.hooks.debug_location(&window.owner, &location) }
		}
	}
}
// A host can own PaintedBindings directly. This helper safely transfers a
// registered binding out of Window before callbacks borrow Window mutably.
pub fn dispatch_registered(index int, event &Event, mut window Window, mut app App) {
	if index < 0 || index >= window.bindings.len { return }
	mut tail := []PaintedBindings{}
	for window.bindings.len > index + 1 { tail << window.bindings.pop() }
	mut binding := window.bindings.pop()
	binding.dispatch(event, mut window, mut app)
	window.bindings << binding
	for tail.len > 0 { window.bindings << tail.pop() }
}
