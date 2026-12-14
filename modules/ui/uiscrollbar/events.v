// SPDX-License-Identifier: GPL-3.0-or-later
module uiscrollbar

pub enum EventKind {
	mouse_down
	scroll
	mouse_move
	mouse_up
}

pub struct MouseEvent {
pub:
	kind           EventKind
	position       Point
	button         MouseButton
	pressed_button MouseButton
	dragging       bool
}

pub struct EventHandler implements Owned {
pub:
	state         State
	kind          EventKind
	capture_phase DispatchPhase
}

pub fn (handler &EventHandler) dispatch(event MouseEvent, phase DispatchPhase, input &FrameInput) bool {
	if handler.kind != event.kind { return false }
	return match event.kind {
		.mouse_down { handler.mouse_down(event, phase) }
		.scroll {
			handler.scroll(event, phase, input)
			false
		}
		.mouse_move { handler.mouse_move(event, phase, input) }
		.mouse_up {
			handler.mouse_up(event, phase, input)
			false
		}
	}
}

fn (handler &EventHandler) mouse_down(event MouseEvent, phase DispatchPhase) bool {
	if phase != handler.capture_phase || event.button != .left { return false }
	guard := handler.state.owner.get().borrow_mut()
	mut hit := ?ScrollbarLayout(none)
	if layout := guard.data.hit_for_position(event.position) { hit = *layout }
	drop_owned(guard)
	if layout := hit {
		mut effects := Effects{}
		if layout.thumb_bounds.contains(event.position) {
			offset := event.position.along(layout.axis) - layout.thumb_bounds.origin.along(layout.axis)
			mut update := handler.state.owner.get().borrow_mut()
			update.data.set_dragging(layout.axis, offset, mut effects)
			drop_owned(update)
		} else {
			handle := handler.state.scroll_handle()
			max_offset := handle.max_offset()
			offset := handle.offset()
			drop_owned(handle)
			clicked := layout.compute_click_offset(event.position, max_offset, none)
			mut update := handler.state.owner.get().borrow_mut()
			update.data.set_offset(offset.with_along(layout.axis, clicked), mut effects)
			drop_owned(update)
		}
		handler.state.execute(effects)
		return true
	}
	return false
}

fn (handler &EventHandler) scroll(event MouseEvent, phase DispatchPhase, input &FrameInput) {
	mut effects := Effects{}
	mut guard := handler.state.owner.get().borrow_mut()
	if phase == .capture && guard.data.parent_hovered(input) {
		guard.data.update_hovered_thumb(event.position, input, mut effects)
	}
	drop_owned(guard)
	handler.state.execute(effects)
}

fn (handler &EventHandler) mouse_move(event MouseEvent, phase DispatchPhase, input &FrameInput) bool {
	if phase != handler.capture_phase { return false }
	first := handler.state.owner.get().borrow_mut()
	thumb := first.data.thumb_state
	mut hit := ?ScrollbarLayout(none)
	if thumb.is_dragging() && event.dragging {
		if layout := first.data.thumb_for_axis(thumb.axis) { hit = *layout }
	}
	drop_owned(first)
	mut effects := Effects{}
	mut stopped := false
	if thumb.is_dragging() && event.dragging {
		if layout := hit {
			handle := handler.state.scroll_handle()
			max_offset := handle.max_offset()
			offset := handle.offset()
			drop_owned(handle)
			drag := layout.compute_click_offset(event.position, max_offset, thumb.offset)
			mut update := handler.state.owner.get().borrow_mut()
			update.data.set_offset(offset.with_along(thumb.axis, drag), mut effects)
			drop_owned(update)
			stopped = true
		}
	} else {
		mut update := handler.state.owner.get().borrow_mut()
		hover := update.data.update_parent_hovered(input)
		if hover in [.entered, .within] && event.pressed_button == .none {
			if hover == .entered { update.data.show_scrollbars(mut effects) }
			update.data.update_hovered_thumb(event.position, input, mut effects)
			stopped = update.data.thumb_state.kind != .inactive
		} else if hover == .exited {
			update.data.set_thumb_state(ThumbState{}, mut effects)
		}
		drop_owned(update)
	}
	handler.state.execute(effects)
	return stopped
}

fn (handler &EventHandler) mouse_up(event MouseEvent, phase DispatchPhase, input &FrameInput) {
	if phase != handler.capture_phase { return }
	mut effects := Effects{}
	mut update := handler.state.owner.get().borrow_mut()
	if update.data.is_dragging() { effects.items << Effect{ kind: .drag_end } }
	if !update.data.parent_hovered(input) {
		update.data.schedule_auto_hide(mut effects)
	} else {
		update.data.update_hovered_thumb(event.position, input, mut effects)
	}
	drop_owned(update)
	handler.state.execute(effects)
}
