// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub struct NativeGestureInput implements IClone {
pub mut:
	state    GestureState
	event    ?PlatformInput
	touch_id u64
	claimed  bool
}

fn (mut window Window) gesture_call(kind string, event ?PlatformInput, touch_id u64, claimed bool, mut cx App) !NativeGestureResult {
	result := cx.native_value[NativeGestureResult](HostRequest{
		kind:      kind
		window_id: window.window_id_value()
		payload:   json2.encode(NativeGestureInput{ state: window.input.touch_gestures.clone(), event: event, touch_id: touch_id, claimed: claimed })
	})!
	window.input.touch_gestures = result.state.clone()
	return result
}

fn (mut window Window) dispatch_touch_event(input &PlatformInput, mut cx App) ! {
	mut event := input.clone()
	if !window.input.touch_prediction_enabled { event.predicted_position = none }
	result := window.gesture_call('touch_gestures.handle_event', event.clone(), event.touch_id, false, mut cx)!
	if event.phase == .started {
		offer := window.gesture_call('touch_gestures.offer_touch_drag', none, event.touch_id, false, mut cx)!
		if gesture := offer.offered {
			window.dispatch_recognized_touch_gesture(gesture.clone(), mut cx)!
		}
	}
	if event.phase == .started && window.input.touch_gestures.pending_long_press != none {
		window.input.long_press_capture = none
	}
	mut tapped := false
	for gesture in result.gestures {
		tapped = tapped || gesture.kind == .tap
		window.dispatch_recognized_touch_gesture(gesture.clone(), mut cx)!
	}
	if event.phase == .started {
		window.schedule_long_press_timer(mut cx)
	} else if window.input.touch_gestures.pending_long_press == none {
		window.cancel_long_press_timer(mut cx)
	}
	// The platform touch-release callback may immediately inspect the input
	// handler (the web keyboard decision runs inside this user gesture). A tap
	// can change focus, so draw now to register its newly focused input handler.
	if tapped && window.invalidator.is_dirty(&cx) {
		mut clear := window.draw(mut cx)!
		clear.clear(mut cx)
	}
	if window.input.touch_gestures.has_momentum { window.schedule_touch_momentum_tick(mut cx) }
}

fn (mut window Window) dispatch_recognized_touch_gesture(gesture RecognizedTouchGesture, mut cx App) ! {
	match gesture.kind {
		.scroll {
			window.input.mouse_position = gesture.event.position
			cx.input.propagate_event = true
			window.dispatch_mouse_event(&gesture.event, mut cx)!
		}
		.tap {
			window.input.mouse_position = gesture.up.position
			cx.input.propagate_event = true
			window.dispatch_mouse_event(&gesture.down, mut cx)!
			cx.input.propagate_event = true
			window.dispatch_mouse_event(&gesture.up, mut cx)!
		}
		.touch_drag {
			window.input.mouse_position = gesture.event.start_position
			cx.input.propagate_event = true
			window.input.default_prevented = false
			started := gesture.event.phase == .started
			window.dispatch_mouse_event(&gesture.event, mut cx)!
			if started {
				window.gesture_call('touch_gestures.resolve_touch_drag', none, 0, window.input.default_prevented, mut cx)!
			}
		}
		.long_press {
			started := gesture.event.phase == .started
			ended := gesture.event.phase in [.ended, .cancelled]
			window.input.mouse_position = if started {
				gesture.event.start_position
			} else {
				gesture.event.position
			}
			cx.input.propagate_event = true
			window.input.default_prevented = false
			window.dispatch_mouse_event(&gesture.event, mut cx)!
			if started {
				claimed := window.input.default_prevented
				window.gesture_call('touch_gestures.resolve_long_press', none, 0, claimed, mut cx)!
				if !claimed { window.input.long_press_capture = none }
			}
			if ended { window.input.long_press_capture = none }
		}
	}
}

fn (mut window Window) cancel_long_press_timer(mut cx App) {
	if timer := window.input.long_press_timer {
		window.input.long_press_timer = none
		window.input.operations.delete(timer)
		cx.emit(HostEffect{ kind: 'task.cancel', id: timer })
	}
}

fn (mut window Window) schedule_long_press_timer(mut cx App) {
	window.cancel_long_press_timer(mut cx)
	pending := window.input.touch_gestures.pending_long_press or { return }
	id := cx.request(HostRequest{ kind: 'timer', window_id: window.window_id_value(), duration_ns: pending.duration_ns })
	window.input.operations[id] = InputOperation{ id: id, waiting: id, kind: 'long_press', touch_id: pending.touch_id }
	window.input.long_press_timer = id
}

fn (mut window Window) finish_long_press(touch_id u64, mut cx App) ! {
	result := window.gesture_call('touch_gestures.offer_long_press', none, touch_id, false, mut cx)!
	if gesture := result.offered {
		window.dispatch_recognized_touch_gesture(gesture.clone(), mut cx)!
	}
}

fn (mut window Window) schedule_touch_momentum_tick(mut cx App) {
	callback := cx.register_callback(RegisteredCallback{ internal: .momentum_tick })
	window.on_next_frame(callback, mut cx)
}

fn (mut window Window) tick_touch_momentum(mut cx App) ! {
	result := window.gesture_call('touch_gestures.tick_momentum', none, 0, false, mut cx)!
	if gesture := result.offered {
		window.dispatch_recognized_touch_gesture(gesture.clone(), mut cx)!
	}
	if window.input.touch_gestures.has_momentum { window.schedule_touch_momentum_tick(mut cx) }
}
