// SPDX-License-Identifier: Apache-2.0
module gpuilist

fn inner_max_scroll_offset(state &StateInner) f32 {
	height := state.scrollbar_drag_start_height or { tree_summary(&state.items).height }
	bounds := state.last_layout_bounds or { Bounds{} }
	return px_max(height - bounds.size.height, 0)
}

pub fn scrollbar_drag_started(state &ListState) {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		core.state.scrollbar_drag_start_height = tree_summary(&core.state.items).height
	}
}

pub fn scrollbar_drag_ended(state &ListState) {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		core.state.scrollbar_drag_start_height = none
	}
}

pub fn is_scrollbar_dragging(state &ListState) bool {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	rlock core.state {
		return core.state.scrollbar_drag_start_height != none
	}
}

pub fn set_offset_from_scrollbar(state &ListState, point Point) {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		inner_set_offset_from_scrollbar(mut core.state, point)
	}
}

pub fn max_offset_for_scrollbar(state &ListState) Point {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	rlock core.state {
		return Point{ y: inner_max_scroll_offset(&core.state) }
	}
}

pub fn scroll_px_offset_for_scrollbar(state &ListState) Point {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	rlock core.state {
		if core.state.scroll_anchor == none && core.state.alignment == .bottom {
			return Point{ y: -inner_max_scroll_offset(&core.state) }
		}
		return Point{ y: -inner_scroll_top(&core.state, inner_logical_scroll_top(&core.state)) }
	}
}

fn inner_set_offset_from_scrollbar(mut state StateInner, point Point) {
	bounds := state.last_layout_bounds or { return }
	padding := state.last_padding or { Edges{} }
	// Drag positions use the content height frozen at drag start.
	height := state.scrollbar_drag_start_height or { tree_summary(&state.items).height }
	maximum := px_max(height + padding.top + padding.bottom - bounds.size.height, 0)
	next := px_min(px_max(-point.y, 0), maximum)
	// Reaching the frozen end resumes tail following even if live content grew.
	dragged_to_end := maximum > 0 && next >= px_max(maximum - 1, 0)
	if dragged_to_end && state.follow_state != .normal {
		state.follow_state = .following
		set_scroll_anchor(mut state, ListOffset{ item_ix: tree_summary(&state.items).count })
		return
	}
	state.follow_state = follow_stop(state.follow_state)
	if state.alignment == .bottom && next == maximum {
		set_scroll_anchor(mut state, none)
	} else {
		found := tree_find_height(&state.items, next, .right)
		set_scroll_anchor(mut state, ListOffset{ item_ix: found.start.count, offset_in_item: next - found.start.height })
	}
}

fn visible_range(items &ItemTree, height f32, scroll_top ListOffset) IndexRange {
	start := tree_prefix(items, scroll_top.item_ix).height + scroll_top.offset_in_item
	found := tree_find_height_from(items, start + height, .left, scroll_top.item_ix)
	return IndexRange{ start: scroll_top.item_ix, end: found.start.count + 1 }
}

fn inner_scroll(mut state StateInner, scroll_top ListOffset, height f32, delta Point, current_view u64, mut window Window, mut app App) {
	if state.reset || delta.y == 0 { return }
	padding := state.last_padding or { Edges{} }
	maximum := px_max(tree_summary(&state.items).height + padding.top + padding.bottom - height, 0)
	next := px_min(px_max(inner_scroll_top(&state, scroll_top) - delta.y, 0), maximum)
	if state.alignment == .bottom && next == maximum {
		set_scroll_anchor(mut state, none)
	} else {
		found := tree_find_height(&state.items, next, .right)
		set_scroll_anchor(mut state, ListOffset{ item_ix: found.start.count, offset_in_item: next - found.start.height })
	}
	if delta.y > 0 { state.follow_state = follow_stop(state.follow_state) }
	if state.scroll_handler.len > 0 {
		event := ListScrollEvent{ visible_range: visible_range(&state.items, height, scroll_top), count: tree_summary(&state.items).count, is_scrolled: state.scroll_anchor != none, is_following_tail: follow_is_following(state.follow_state) }
		state.scroll_handler[0].call(&state.scroll_handler[0].owner, &event, mut window, mut app)
	}
	app.notify(&app.owner, current_view)
}

pub fn request_autoscroll(mut window Window, bounds Bounds) { window.autoscroll = bounds }

pub fn take_autoscroll(mut window Window) ?Bounds {
	result := window.autoscroll
	window.autoscroll = none
	return result
}

pub fn register_child_scroll_handler(mut window Window, callback ChildScrollHandler) {
	window.listeners << MouseListener{ child: [callback] }
}

pub fn clear_mouse_listeners(mut window Window) { window.listeners.clear() }

pub fn mouse_listener_count(window &Window) int { return window.listeners.len }

fn clone_listener(listener &MouseListener) MouseListener {
	return MouseListener{ state: listener.state.clone(), child: listener.child.clone(), height: listener.height, scroll_top: listener.scroll_top, hitbox: listener.hitbox, current_view: listener.current_view, accumulated: listener.accumulated }
}

fn (listener &MouseListener) clone() MouseListener { return clone_listener(listener) }

pub fn dispatch_scroll(mut window Window, mut app App, event ScrollEvent, phase DispatchPhase) {
	// As in GPUI, event callbacks are mutable and may use the window. Temporarily
	// own the registration batch separately to avoid aliasing window.listeners.
	mut listeners := window.listeners.clone()
	window.listeners.clear()
	app.propagation_stopped = false
	if phase == .bubble {
		for i := listeners.len - 1; i >= 0; i-- {
			dispatch_listener(mut listeners[i], event, phase, mut window, mut app)
			if app.propagation_stopped { break }
		}
	} else {
		for i in 0 .. listeners.len {
			dispatch_listener(mut listeners[i], event, phase, mut window, mut app)
			if app.propagation_stopped { break }
		}
	}
	// New registrations made by callbacks follow the batch that was dispatched.
	for i in 0 .. window.listeners.len { listeners << clone_listener(&window.listeners[i]) }
	window.listeners = listeners
}

fn dispatch_listener(mut listener MouseListener, event ScrollEvent, phase DispatchPhase, mut window Window, mut app App) {
	if listener.child.len > 0 {
		listener.child[0].call(&listener.child[0].owner, event, phase, mut window, mut app)
		return
	}
	if phase != .bubble || listener.state.len == 0 || !window.hooks.should_handle_scroll(&window.owner, listener.hitbox) {
		return
	}
	listener.accumulated = coalesce_scroll(listener.accumulated, event.delta)
	delta := pixel_delta(listener.accumulated, 20)
	enter_state(&listener.state[0])
	core := listener.state[0].core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		inner_scroll(mut core.state, listener.scroll_top, listener.height, delta, listener.current_view, mut window, mut app)
	}
}
