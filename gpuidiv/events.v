// SPDX-License-Identifier: Apache-2.0
module gpuidiv

enum FrameKind {
	user
	focus
	hover_style
	group_hover_state
	group_hover_notify
	drop
	click
	hover
	tooltip
	active_reset
	active_set
	scroll
	a11y
	debug
}

struct FrameListener implements Owned {
	kind            FrameKind
	hitbox          Hitbox
	group_hitbox    ?u64
	current_view    u64
	was_hovered     bool
	has_hover_style bool
	mode            HoverListenerMode
	focused         bool
	cursor          ?Cursor
	style           Style
	show_delay      i64
	tooltip_id      ?u64
	action          u64
	global_id       u64
mut:
	users               []Listener
	states              []InteractiveElementState
	focus               []FocusHandle
	callbacks           []Callback
	aux_callbacks       []Callback
	drag                []DragListener
	drops               []DropListener
	predicates          []Callback
	scroll              []ScrollHandle
	tooltip             []TooltipCell
	tooltip_builders    []TooltipBuilder
	captured_mouse_down ?MouseDown
	debug_source        []SourceLocation
	debug_text_bounds   Bounds
}

// div.rs adapted L2601-L2608
// Paint this element according to this interactivity state's configured styles
// and bind the element's mouse and keyboard events.
//
// content_size is the size of the content of the element, which may be larger than the
// element's bounds if the element is scrollable.
//
// the final computed style will be passed to the provided function, along
// with the current scroll offset
// div.rs adapted L2653-L2660
// Register the container's own focus handle *inside* its
// tab group, so that focusing the container and then
// calling `focus_next` descends into this group's first
// item. Inserting it before `with_tab_group` would give the
// container a shallower tab path than its children; with
// sibling groups every container would then sort ahead of
// every item, and `focus_next` from a container would jump
// to the first item in the whole window instead of its own.
pub fn (mut interaction Interactivity) paint(global_id ?u64, inspector_id ?u64, bounds Bounds, hitbox ?Hitbox, children &[]NativeElement, mut window Window, mut app App) {
	previous_node := window.current_dispatch_node
	window.current_dispatch_node = global_id or { previous_node }
	defer { window.current_dispatch_node = previous_node }
	if box := hitbox {
		interaction.hovered = window.is_hovered(&box)
	} else {
		interaction.hovered = none
	}
	states := optional_state(global_id, mut window)
	defer { drop_owned(states) }
	style := interaction.compute_style_internal(hitbox, &states, mut window, mut app)
	defer { drop_owned(style) }
	if window.debug_enabled && window.test_support {
		if selector := interaction.debug_selector_value { window.debug_bounds[selector] = bounds }
	}
	interaction.paint_hover_group_handler(mut window, mut app)
	if style.visibility == .hidden { return }
	tab_group := if interaction.tab_group { interaction.tab_index } else { ?i64(none) }
	scope := enter_scope(&style, bounds, Point{}, tab_group, &[]Resource{}, mut window)
	window.paint_records << PaintRecord{ bounds: bounds, style: style.clone(), opacity: window.element_opacity, text_style_id: window.text_style_id, content_mask: window.content_mask }
	if window.paint_adapter.len > 0 {
		callback := window.paint_adapter[0].clone()
		defer { drop_owned(callback) }
		event := Event{ kind: .paint_style, bounds: bounds, styles: [style.clone()] }
		defer { drop_owned(event) }
		callback.invoke_void(&event, mut window, mut app)
	}
	if interaction.tracked_focus_handle.len > 0 {
		focus := &interaction.tracked_focus_handle[0]
		window.tab_stops << FocusRegistration{ id: focus.owner.id(), tab_index: focus.tab_index, tab_stop: focus.tab_stop, tab_path: window.tab_path.clone() }
	}
	if box := hitbox {
		if window.debug_enabled {
			interaction.paint_debug_info(global_id, &box, &style, mut window, mut app)
		}
		if app.active_drag.len > 0 {
			window.window_cursor = app.active_drag[0].cursor_style
		} else if cursor := style.mouse_cursor {
			window.cursor_styles[box.id] = cursor
		}
		if group := interaction.group { app.groups.push(group.clone(), box.id) }
		if area := interaction.window_control { window.window_controls[box.id] = area }
		interaction.paint_mouse_listeners(&box, &states, mut window, mut app)
		interaction.paint_scroll_listener(&box, &style, mut window)
	}
	interaction.paint_keyboard_listeners(mut window)
	if window.a11y_active {
		if id := global_id {
			for interaction.a11y_action_listeners.len > 0 {
				listener := interaction.a11y_action_listeners.pop_left()
				window.listeners << FrameListener{ kind: .a11y, action: listener.action, global_id: id, callbacks: [listener.callback] }
			}
		}
	}
	if style.display != .none {
		for index in 0 .. children.len {
			event := Event{ kind: .child_paint }
			defer { drop_owned(event) }
			children[index].callback.invoke_void(&event, mut window, mut app)
		}
	}
	if box := hitbox {
		if window.inspector_enabled || window.debug_enabled {
			if id := inspector_id { window.inspector_hitboxes[box.id] = id }
		}
		if group := interaction.group { app.groups.pop(&group) }
	}
	leave_scope(scope, mut window)
}

fn (interaction &Interactivity) paint_debug_info(global_id ?u64, hitbox &Hitbox, style &Style, mut window Window, mut app App) {
	if id := global_id {
		if !(style.debug || style.debug_below || app.debug_below) || !window.is_hovered(hitbox) {
			return
		}
		// Shaping and painting debug text belong to GPUI's text system. A failed
		// or absent shaping result skips decoration exactly as the Rust Option.
		if window.debug_adapter.len == 0 { return }
		adapter := window.debug_adapter[0].clone()
		defer { drop_owned(adapter) }
		event := Event{ kind: .debug_shape, type_id: id, bounds: hitbox.bounds, key: '${id}' }
		defer { drop_owned(event) }
		result := adapter.invoke(&event, mut window, mut app)
		defer { drop_owned(result) }
		if result.bounds.len == 0 { return }
		text_bounds := result.bounds[0]
		if interaction.source.len > 0 && text_bounds.contains(window.mouse_position) && window.secondary_modifier {
			window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .debug, hitbox: *hitbox, current_view: window.current_view, was_hovered: window.is_hovered(hitbox), debug_source: [interaction.source[0].clone()], debug_text_bounds: text_bounds }
			window.diagnostics << 'Debug source underline at ${text_bounds.origin.x},${text_bounds.origin.y + 8}'
		}
	}
}

// div.rs adapted L2873-L2875
// If this element can be focused, register a mouse down listener
// that will automatically transfer focus when hitting the element.
// This behavior can be suppressed by using `cx.prevent_default()`.
// div.rs adapted L2884-L2885
// If there is a parent that is also focusable, prevent it
// from transferring focus because we already did so.
// div.rs adapted L3126-L3134
// Record the focus generation at which an enter/space key
// down event happened on this element. The next key up
// event will be mapped to a click event if both of the
// following are true:
// - no other key events happen in between
// - the focus generation is the same (implying focus did not move)
//
// This design avoids an ABA problem that happens if you
// store the focus handle that registered the keypress.
// div.rs adapted L3149-L3149
// Press enter, space to trigger click, when the element is focused.
// div.rs adapted L3182-L3184
// Releasing any other key mid-press means
// this isn't a clean activation, so cancel
// the pending keydown.
// div.rs adapted L3196-L3198
// Clear the pending mouse down during the capture phase,
// so that it happens even if another event handler stops
// propagation.
// div.rs adapted L3205-L3209
// Clear the pending mouse down event (without firing click handlers)
// if the hitbox is not being hovered.
// This avoids dragging elements that changed their position
// immediately after being clicked.
// See https://github.com/zed-industries/zed/issues/24600 for more details
// div.rs adapted L3214-L3214
// Fire click handlers during the bubble phase.
// div.rs adapted L3287-L3288
// The pointer can leave the window without a final MouseMove, so also
// clear hover on MouseExited.
// div.rs adapted L3314-L3314
// Use bounds instead of testing hitbox since this is called during prepaint.
// div.rs adapted L3342-L3343
// We unconditionally bind both the mouse up and mouse down active state handlers
// Because we might not get a chance to render a frame before the mouse up event arrives.
fn (mut interaction Interactivity) paint_mouse_listeners(hitbox &Hitbox, states &[]InteractiveElementState, mut window Window, mut app App) {
	focused := interaction.tracked_focus_handle.len > 0 && window.is_focused(&interaction.tracked_focus_handle[0])
	if interaction.tracked_focus_handle.len > 0 {
		window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .focus, hitbox: *hitbox, focus: [interaction.tracked_focus_handle[0].clone()] }
	}
	mut keyboard := []Listener{}
	for interaction.listeners.len > 0 {
		listener := interaction.listeners.pop_left()
		if listener.kind in [.key_down, .key_up, .modifiers_changed, .action] {
			keyboard << listener
		} else {
			window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .user, hitbox: *hitbox, users: [listener] }
		}
	}
	interaction.listeners = keyboard
	if interaction.hover_style.len > 0 || interaction.base_style.mouse_cursor != none || (app.has_active_drag() && interaction.drag_over_styles.len > 0) {
		window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .hover_style, hitbox: *hitbox, states: states.clone(), has_hover_style: interaction.hover_style.len > 0, current_view: window.current_view }
	}
	if interaction.group_hover_style.len > 0 {
		if group := app.groups.get(&interaction.group_hover_style[0].group) {
			window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .group_hover_state, hitbox: *hitbox, group_hitbox: group, states: states.clone(), current_view: window.current_view }
		}
	}
	drag := take_array(mut interaction.drag_listener)
	interaction.drag_listener = []DragListener{}
	drops := take_array(mut interaction.drop_listeners)
	interaction.drop_listeners = []DropListener{}
	clicks := take_array(mut interaction.click_listeners)
	interaction.click_listeners = []Callback{}
	aux := take_array(mut interaction.aux_click_listeners)
	interaction.aux_click_listeners = []Callback{}
	predicates := take_array(mut interaction.can_drop_predicate)
	interaction.can_drop_predicate = []Callback{}
	if drops.len > 0 {
		window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .drop, hitbox: *hitbox, drops: drops, predicates: predicates }
	} else {
		drop_owned(drops)
		drop_owned(predicates)
	}
	if states.len == 0 {
		drop_owned(drag)
		drop_owned(clicks)
		drop_owned(aux)
		return
	}
	if clicks.len > 0 || aux.len > 0 || drag.len > 0 {
		window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .click, hitbox: *hitbox, states: states.clone(), callbacks: clicks, aux_callbacks: aux, drag: drag, focused: focused, cursor: interaction.base_style.mouse_cursor }
	} else {
		drop_owned(drag)
		drop_owned(clicks)
		drop_owned(aux)
	}
	if interaction.hover_listener.len > 0 {
		callback := interaction.hover_listener.pop()
		core := states[0].core.get()
		mut should_defer := false
		mut hovered := false
		rlock core.state {
			if core.state.pending_mouse_down == none {
				hovered = !app.has_active_drag() && interaction.hover_mode.is_hovered(hitbox, &window)
				should_defer = hovered != core.state.hover_listener_hovered
			}
		}
		if should_defer {
			window.deferred_hover << DeferredHover{ state: states[0].clone(), callback: callback.clone(), hovered: hovered }
		}
		window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .hover, hitbox: *hitbox, states: states.clone(), callbacks: [callback], mode: interaction.hover_mode }
	}
	if interaction.tooltip_builder.len > 0 {
		cell := state_tooltip(states[0])
		defer { drop_owned(cell) }
		builder := interaction.tooltip_builder.pop()
		register_tooltip_mouse_handlers(&cell, interaction.tooltip_id, builder, states[0], *hitbox, interaction.tooltip_delay, mut window)
	}
	// Register both edges unconditionally: a mouse-up can precede the next frame.
	window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .active_reset, hitbox: *hitbox, states: states.clone() }
	mut group := ?u64(none)
	if interaction.group_active_style.len > 0 {
		group = app.groups.get(&interaction.group_active_style[0].group)
	}
	window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .active_set, hitbox: *hitbox, states: states.clone(), group_hitbox: group }
}

fn (mut interaction Interactivity) paint_keyboard_listeners(mut window Window) {
	if context := interaction.key_context { window.key_contexts << context.clone() }
	for interaction.listeners.len > 0 {
		listener := interaction.listeners.pop_left()
		window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .user, users: [listener] }
	}
}

fn (interaction &Interactivity) paint_hover_group_handler(mut window Window, mut app App) {
	if interaction.group_hover_style.len > 0 {
		if group := app.groups.get(&interaction.group_hover_style[0].group) {
			window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .group_hover_notify, group_hitbox: group, was_hovered: window.group_hovered(group), current_view: window.current_view }
		}
	}
}

fn (interaction &Interactivity) paint_scroll_listener(hitbox &Hitbox, style &Style, mut window Window) {
	if interaction.scroll_handle.len > 0 {
		window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .scroll, hitbox: *hitbox, scroll: [interaction.scroll_handle[0].clone()], style: style.clone(), current_view: window.current_view }
	}
}

fn (mut frame FrameListener) dispatch(event &Event, phase Phase, mut window Window, mut app App) {
	match frame.kind {
		.user { frame.dispatch_user(event, phase, mut window, mut app) }
		.focus {
			if event.kind == .mouse_down && phase == .bubble && window.is_hovered(&frame.hitbox) && !window.default_prevented {
				window.focus(&frame.focus[0])
				window.prevent_default()
			}
		}
		.hover_style, .group_hover_state {
			if event.kind != .mouse_move || phase != .capture || frame.states.len == 0 { return }
			if frame.kind == .hover_style && !frame.has_hover_style { return }
			core := frame.states[0].core.get()
			hovered := if frame.kind == .hover_style {
				window.is_hovered(&frame.hitbox)
			} else {
				window.group_hovered(frame.group_hitbox)
			}
			mut changed := false
			lock core.state {
				if !core.state.has_hover_state { return }
				if frame.kind == .hover_style {
					changed = core.state.hover.element != hovered
					core.state.hover.element = hovered
				} else {
					changed = core.state.hover.group != hovered
					core.state.hover.group = hovered
				}
			}
			if changed { app.notify(frame.current_view) }
		}
		.group_hover_notify {
			if event.kind == .mouse_move && phase == .capture && window.group_hovered(frame.group_hitbox) != frame.was_hovered {
				app.notify(frame.current_view)
			}
		}
		.drop { frame.dispatch_drop(event, phase, mut window, mut app) }
		.click { frame.dispatch_click(event, phase, mut window, mut app) }
		.hover {
			if phase != .bubble { return }
			if event.kind == .mouse_move {
				hovered := frame.states[0].pending_mouse() == none && !app.has_active_drag() && frame.mode.is_hovered(&frame.hitbox, &window)
				update_hover(&frame.states[0], &frame.callbacks[0], hovered, mut window, mut app)
			} else if event.kind == .mouse_exit {
				update_hover(&frame.states[0], &frame.callbacks[0], false, mut window, mut app)
			}
		}
		.tooltip { frame.dispatch_tooltip(event, phase, mut window, mut app) }
		.active_reset {
			if event.kind != .mouse_up || phase != .capture { return }
			core := frame.states[0].core.get()
			lock core.state {
				if core.state.clicked.is_clicked() {
					core.state.clicked = ElementClickedState{}
					window.refresh()
				}
			}
		}
		.active_set {
			if event.kind != .mouse_down || phase != .bubble || window.default_prevented { return }
			group := window.group_hovered(frame.group_hitbox)
			element := window.is_hovered(&frame.hitbox)
			if group || element {
				core := frame.states[0].core.get()
				lock core.state {
					core.state.clicked = ElementClickedState{ group: group, element: element }
				}
				window.refresh()
			}
		}
		.scroll {
			if event.kind == .scroll && phase == .bubble && window.should_handle_scroll(&frame.hitbox) {
				if scroll_event(&frame.scroll[0], &frame.style, event, window.line_height, window.now_ms) {
					app.notify(frame.current_view)
				}
			}
		}
		.a11y {
			if event.kind == .a11y_action && phase == .bubble && event.type_id == frame.action {
				frame.callbacks[0].invoke_void(event, mut window, mut app)
			}
		}
		.debug {
			if event.kind == .modifiers_changed && frame.debug_text_bounds.contains(window.mouse_position) {
				window.refresh()
			}
			if event.kind == .mouse_move && phase == .capture && window.is_hovered(&frame.hitbox) != frame.was_hovered {
				app.notify(frame.current_view)
			}
			if event.kind == .mouse_down && phase == .capture && frame.debug_text_bounds.contains(event.position) && window.is_hovered(&frame.hitbox) {
				app.stop_propagation()
				if window.working_directory.len > 0 {
					source := &frame.debug_source[0]
					window.diagnostics << 'This element was created at:\n${window.working_directory}/${source.file}:${source.line}:${source.column}'
				}
			}
		}
	}
}

fn (frame &FrameListener) dispatch_user(event &Event, phase Phase, mut window Window, mut app App) {
	listener := &frame.users[0]
	if listener.kind != event.kind { return }
	if listener.kind == .action && listener.type_id != event.type_id { return }
	if listener.kind == .action && phase == .bubble { app.stop_propagation() }
	if phase != listener.phase {
		if listener.propagate_other_phase { app.propagate() }
		return
	}
	if button := listener.button {
		if event.button != button { return }
	}
	allowed := match listener.condition {
		.hovered {
			if event.kind == .file_drop_exit {
				window.is_hovered_ignoring_last_input(frame.hitbox.id)
			} else {
				window.is_hovered(&frame.hitbox)
			}
		}
		.outside_bounds {
			!window.has_active_prompt && !frame.hitbox.bounds.contains(window.mouse_position)
		}
		.outside_hitbox { !window.is_hovered(&frame.hitbox) }
		.anywhere { true }
		.scroll_hover { window.should_handle_scroll(&frame.hitbox) }
		.drag_type {
			app.active_drag.len > 0 && app.active_drag[0].value.type_id == listener.type_id
		}
	}
	if !allowed { return }
	if listener.condition == .drag_type {
		drag_event := Event{ kind: .drag_move, position: event.position, bounds: frame.hitbox.bounds, type_id: listener.type_id, dragged: [app.active_drag[0].value.clone()] }
		defer { drop_owned(drag_event) }
		listener.callback.invoke_void(&drag_event, mut window, mut app)
	} else if listener.boxed_action.len > 0 {
		listener.callback.invoke_void(&listener.boxed_action[0], mut window, mut app)
	} else {
		listener.callback.invoke_void(event, mut window, mut app)
	}
	if listener.claim_gesture {
		window.prevent_default()
		app.stop_propagation()
	}
}

fn (frame &FrameListener) dispatch_drop(event &Event, phase Phase, mut window Window, mut app App) {
	if event.kind != .mouse_up || phase != .bubble || !window.is_hovered(&frame.hitbox) || app.active_drag.len == 0 {
		return
	}
	type_id := app.active_drag[0].value.type_id
	for index in 0 .. frame.drops.len {
		if frame.drops[index].type_id != type_id { continue }
		// Taking the drag happens before can_drop, so rejection still consumes it.
		assert app.active_drag.len > 0, 'checked for type drag state type above'
		drag := app.active_drag.pop()
		defer { drop_owned(drag) }
		drop_event := Event{ kind: .drop, type_id: type_id, dragged: [drag.value.clone()] }
		defer { drop_owned(drop_event) }
		mut allowed := true
		if frame.predicates.len > 0 {
			result := frame.predicates[0].invoke(&drop_event, mut window, mut app)
			defer { drop_owned(result) }
			allowed = result.accepted
		}
		if allowed {
			frame.drops[index].callback.invoke_void(&drop_event, mut window, mut app)
			window.refresh()
			app.stop_propagation()
		}
	}
}

fn (mut frame FrameListener) dispatch_click(event &Event, phase Phase, mut window Window, mut app App) {
	core := frame.states[0].core.get()
	if event.kind == .mouse_down && phase == .bubble && (event.button == .left || frame.aux_callbacks.len > 0) && window.is_hovered(&frame.hitbox) {
		lock core.state {
			core.state.pending_mouse_down = MouseDown{ position: event.position, button: event.button, click_count: event.click_count, modifiers: event.modifiers }
		}
		window.refresh()
	} else if event.kind == .mouse_move && phase == .bubble {
		pending := frame.states[0].pending_mouse()
		if down := pending {
			if !app.has_active_drag() && magnitude(subtract(event.position, down.position)) > drag_threshold && frame.drag.len > 0 {
				// Rust takes the one-shot drag constructor before checking the button.
				mut listener := frame.drag.pop()
				defer { drop_owned(listener) }
				if down.button != .left { return }
				lock core.state {
					core.state.clicked = ElementClickedState{}
				}
				offset := subtract(event.position, frame.hitbox.bounds.origin)
				drag_event := Event{ kind: .render_drag, position: offset, type_id: listener.value.type_id, dragged: [listener.value.clone()] }
				defer { drop_owned(drag_event) }
				mut result := listener.render.invoke(&drag_event, mut window, mut app)
				defer { drop_owned(result) }
				assert result.view.len == 1, 'drag constructor must return one owned view'
				view := result.view.pop()
				payload := take_array(mut listener.external_payload)
				listener.external_payload = []Callback{}
				app.active_drag << ActiveDrag{ value: listener.value.clone(), view: view, cursor_offset: offset, cursor_style: frame.cursor, external_payload: payload }
				lock core.state {
					core.state.pending_mouse_down = none
				}
				window.refresh()
				app.stop_propagation()
			}
		}
	} else if event.kind == .mouse_up {
		if phase == .capture {
			mut had_pending := false
			lock core.state {
				had_pending = core.state.pending_mouse_down != none
				if had_pending && window.is_hovered(&frame.hitbox) {
					frame.captured_mouse_down = core.state.pending_mouse_down
				}
				core.state.pending_mouse_down = none
			}
			if had_pending { window.refresh() }
		} else if down := frame.captured_mouse_down {
			frame.captured_mouse_down = none
			click := Event{
				kind:        if down.button == .left {
					EventKind.click
				} else {
					EventKind.aux_click
				}
				position:    event.position
				button:      event.button
				down:        down
				modifiers:   event.modifiers
				click_count: event.click_count
			}
			if down.button == .left {
				invoke_listeners(&frame.callbacks, &click, mut window, mut app)
			} else {
				invoke_listeners(&frame.aux_callbacks, &click, mut window, mut app)
			}
		}
	} else if frame.focused && phase == .bubble && !window.default_prevented {
		if event.kind == .key_down {
			lock core.state {
				core.state.pending_keyboard_down = if event.key in ['enter', 'space'] && event.modifiers == 0 {
					window.focus_generation
				} else {
					?u64(none)
				}
			}
		} else if event.kind == .key_up {
			mut pending := ?u64(none)
			lock core.state {
				pending = core.state.pending_keyboard_down
				core.state.pending_keyboard_down = none
			}
			if event.key in ['enter', 'space'] && event.modifiers == 0 && (pending or { u64(0) }) == window.focus_generation && pending != none {
				click := Event{ kind: .click, keyboard_click: true, key: event.key.clone(), bounds: frame.hitbox.bounds }
				defer { drop_owned(click) }
				invoke_listeners(&frame.callbacks, &click, mut window, mut app)
			}
		}
	}
}

fn update_hover(state &InteractiveElementState, callback &Callback, hovered bool, mut window Window, mut app App) {
	core := state.core.get()
	mut changed := false
	lock core.state {
		changed = hovered != core.state.hover_listener_hovered
		core.state.hover_listener_hovered = hovered
	}
	if changed {
		event := Event{ kind: .hover, hovered: hovered }
		defer { drop_owned(event) }
		callback.invoke_void(&event, mut window, mut app)
	}
}
