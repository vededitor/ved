// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

fn (window &Window) add_observer(kind string, callback_id u64, entity_id ?u64, type_key string, active bool, once bool, retain_from_callback bool, mut cx App) u64 {
	id := cx.allocate_id()
	cx.retain_callback(callback_id)
	cx.core.observers[id] = CoreObserver{ id: id, window_id: window.window_id_value(), kind: kind, callback_id: callback_id, entity_id: entity_id, type_key: type_key, active: active, once: once, retain_from_callback: retain_from_callback }
	return id
}

pub fn (window &Window) new_focus_listener(callback_id u64, mut cx App) (u64, u64) {
	id := window.add_observer('focus', callback_id, none, '', false, false, true, mut cx)
	activation := cx.allocate_id()
	cx.core.pending_observer_activations[activation] = id
	return id, activation
}

pub fn (mut cx App) activate_observer(activation_id u64) {
	id := (&cx.core).pending_observer_activations[activation_id] or { return }
	cx.core.pending_observer_activations.delete(activation_id)
	mut observer := (&cx.core).observer(id) or { return }
	observer.active = true
	cx.core.observers[id] = observer
}

pub fn (mut cx App) remove_observer(subscription_id u64) {
	observer := (&cx.core).observer(subscription_id) or { return }
	cx.core.observers.delete(subscription_id)
	cx.release_callback(observer.callback_id)
}

// Snapshot only IDs. Registration during notification takes effect on the next
// notification; unsubscription during a callback remains visible immediately.
pub fn (mut window Window) notify_observers(kind string, input CallbackInput, mut cx App) ! {
	mut ids := cx.core.observers.keys()
	ids.sort()
	for id in ids {
		observer := (&cx.core).observer(id) or { continue }
		if !observer.active || observer.window_id != window.window_id_value() || observer.kind != kind {
			continue
		}
		if kind in ['global', 'event'] && observer.type_key != input.message { continue }
		if owner := observer.entity_id {
			if owner != input.entity_id { continue }
			if observer.kind != 'release' && !cx.entity_is_alive(owner)! {
				cx.remove_observer(id)
				continue
			}
		}
		if observer.once { cx.core.observers.delete(id) }
		if window.state.removed {
			if observer.once {
				cx.release_callback(observer.callback_id)
			} else {
				cx.remove_observer(id)
			}
			continue
		}
		if kind == 'release' && observer.type_key != '' && observer.type_key != input.message {
			if observer.once { cx.release_callback(observer.callback_id) }
			return error('invalid ' + kind + ' type')
		}
		result := window.invoke_callback(observer.callback_id, input.clone(), mut cx) or {
			if observer.once { cx.release_callback(observer.callback_id) }
			if kind in ['observe', 'event', 'release'] {
				cx.remove_observer(id)
				continue
			}
			return err
		}
		if observer.once { cx.release_callback(observer.callback_id) }
		if observer.retain_from_callback && !result.retain { cx.remove_observer(id) }
	}
}

pub fn (window &Window) observe_window_visibility(callback_id u64, mut cx App) u64 {
	return window.add_observer('visibility', callback_id, none, '', true, false, false, mut cx)
}

pub fn (window &Window) observe_window_appearance(callback_id u64, mut cx App) u64 {
	return window.add_observer('appearance', callback_id, none, '', true, false, false, mut cx)
}

pub fn (window &Window) observe_button_layout_changed(callback_id u64, mut cx App) u64 {
	return window.add_observer('button_layout', callback_id, none, '', true, false, false, mut cx)
}

pub fn (window &Window) observe_window_display(callback_id u64, mut cx App) u64 {
	return window.add_observer('display', callback_id, none, '', true, false, false, mut cx)
}

pub fn (mut window Window) observe(entity_id u64, callback_id u64, mut cx App) u64 {
	return window.add_observer('observe', callback_id, entity_id, '', true, false, false, mut cx)
}

pub fn (mut window Window) subscribe(entity_id u64, event_type string, callback_id u64, mut cx App) u64 {
	return window.add_observer('event', callback_id, entity_id, event_type, true, false, false, mut cx)
}

pub fn (window &Window) observe_release(entity_id u64, callback_id u64, mut cx App) u64 {
	type_key := if entity := (&cx.core).entity(entity_id) { entity.type_key.clone() } else { '' }
	return window.add_observer('release', callback_id, entity_id, type_key, true, true, false, mut cx)
}

pub fn (mut window Window) dispatch_keystroke_observers(keystroke &Keystroke, preference InputPreference, action ?Action, context_stack []KeyContext, mut cx App) ! {
	event := KeystrokeEvent{ keystroke: keystroke.clone(), input_preference: preference, action: action, context_stack: context_stack.clone() }
	for id in cx.input.keystroke_observers.clone() {
		result := window.invoke_callback(id, CallbackInput{ keystroke: event.clone() }, mut cx)!
		if !result.retain {
			cx.input.keystroke_observers = cx.input.keystroke_observers.filter(it != id)
			cx.release_callback(id)
		}
	}
}

pub fn (mut window Window) dispatch_keystroke_interceptors(keystroke &Keystroke, preference InputPreference, context_stack []KeyContext, mut cx App) ! {
	event := KeystrokeEvent{ keystroke: keystroke.clone(), input_preference: preference, context_stack: context_stack.clone() }
	for id in cx.input.keystroke_interceptors.clone() {
		result := window.invoke_callback(id, CallbackInput{ keystroke: event.clone() }, mut cx)!
		if !result.retain {
			cx.input.keystroke_interceptors = cx.input.keystroke_interceptors.filter(it != id)
			cx.release_callback(id)
		}
	}
}

pub fn (mut window Window) dispatch_action(action Action, mut cx App) {
	mut focus_id := ?u64(none)
	if mut focused := window.focused(mut cx) {
		focus_id = focused.id
		focused.release(mut cx)
	}
	window.queue_deferred(CoreOperation{ kind: 'dispatch_action', focus_id: focus_id, action: action }, mut cx)
}

pub fn (window &Window) defer_callback(callback_id u64, mut cx App) {
	window.queue_deferred(CoreOperation{ kind: 'callback', callback_id: callback_id }, mut cx)
}

fn (window &Window) queue_deferred(input CoreOperation, mut cx App) {
	mut operation := input.clone()
	operation.id = cx.allocate_id()
	operation.waiting = window.window_id_value()
	cx.core.deferred_operations << operation.clone()
	cx.emit(HostEffect{ kind: 'app.defer.window_operation', window_id: window.window_id_value(), id: operation.id })
}

// Called by the host at the end of its effect cycle. Work queued by callbacks
// is retained for a subsequent cycle, matching App::defer's ownership boundary.
pub fn (mut window Window) run_deferred(mut cx App) ! {
	mut operations := []CoreOperation{}
	mut remaining := []CoreOperation{}
	mut blocked := false
	for operation in cx.core.deferred_operations.clone() {
		if !blocked && operation.waiting == window.window_id_value() {
			operations << operation.clone()
		} else {
			blocked = true
			remaining << operation.clone()
		}
	}
	// Only drain the prefix belonging to this window. The host next borrows
	// the window identified by the head of the remaining App-wide queue.
	// Newly deferred work follows all older operations, including other windows.
	cx.core.deferred_operations = remaining
	for operation in operations {
		match operation.kind {
			'close' {
				if (&cx.core).windows_alive[window.window_id_value()] or { false } {
					window.remove_window()
				}
				cx.emit(HostEffect{ kind: 'system_tabs.remove_tab', window_id: window.window_id_value() })
			}
			'appearance' {
				if !window.state.removed {
					window.appearance_changed(mut cx) or { cx.log_error(err.msg()) }
				}
			}
			'dispatch_action' {
				if window.state.removed {
					cx.log_error('dispatching action for closed window ${window.window_id_value()}')
					continue
				}
				node := window.focus_node_id_in_rendered_frame(operation.focus_id)
				action := operation.action or {
					cx.log_error('deferred action is missing')
					continue
				}
				window.dispatch_action_on_node(node, &action, mut cx) or { cx.log_error(err.msg()) }
			}
			'callback' {
				if !window.state.removed {
					window.invoke_callback(operation.callback_id, CallbackInput{}, mut cx) or {}
				}
				cx.release_callback(operation.callback_id)
			}
			else { cx.log_error('unknown deferred window operation ' + operation.kind) }
		}
	}
}

pub fn (window &Window) to_async(cx &App) AsyncWindowContext {
	return AsyncWindowContext{ app_id: cx.core.app_id, handle: window.state.handle.clone() }
}

pub fn (window &Window) spawn(callback_id u64, mut cx App) u64 {
	return window.spawn_with_priority('default', callback_id, mut cx)
}

pub fn (window &Window) spawn_with_priority(priority string, callback_id u64, mut cx App) u64 {
	return cx.request(HostRequest{
		kind:        'foreground.spawn'
		window_id:   window.window_id_value()
		callback_id: callback_id
		payload:     json2.encode(window.to_async(&cx))
		properties:  {
			'priority': priority
		}
	})
}

pub fn (mut window Window) advance(mut cx App) ! {
	window.advance_input(mut cx)!
	window.run_deferred(mut cx)!
}
