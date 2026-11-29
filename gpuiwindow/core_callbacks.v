// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub struct PlatformEvent implements IClone {
pub mut:
	kind        string
	flag        bool
	entity_id   u64
	position    Point
	frame       RequestFrameOptions
	input       ?PlatformInput
	a11y_action ?A11yActionRequest
}

pub struct PlatformCallbackReply implements IClone {
pub mut:
	input_result DispatchEventResult
	control      ?WindowControlArea
	native_view  ?u64
	intercepted  bool
	initial_tree ?InitialAccessibilityTree
}

// The native platform owns this ingress separately from App. Reentrant native
// destruction/appearance notifications and AccessKit channels enqueue here
// without an App borrow; immediate input/hit tests are delivered only once the
// host can safely borrow the live Window and App.
pub struct PlatformCallbackIngress implements IClone {
pub mut:
	window_id             u64
	initial_tree          InitialAccessibilityTree
	a11y_active           bool
	deferred_force_render bool
	queued                []PlatformEvent
	log                   []HostEffect
}

pub struct PlatformIngressReply implements IClone {
pub mut:
	deferred     bool
	reentrant    bool
	forward      ?PlatformEvent
	initial_tree ?InitialAccessibilityTree
}

pub fn (window &Window) platform_ingress() PlatformCallbackIngress {
	return PlatformCallbackIngress{ window_id: window.window_id_value(), initial_tree: InitialAccessibilityTree{ label: window.state.initial_window_title } }
}

pub fn (mut ingress PlatformCallbackIngress) receive(input PlatformEvent, draw_active_on_thread bool) PlatformIngressReply {
	mut event := input.clone()
	if event.kind == 'request_frame' {
		if draw_active_on_thread {
			ingress.deferred_force_render = ingress.deferred_force_render || event.frame.force_render
			ingress.log << HostEffect{ kind: 'log.debug', message: 'deferring re-entrant window draw request', window_id: ingress.window_id }
			return PlatformIngressReply{ deferred: true, reentrant: true }
		}
		deferred_force := ingress.deferred_force_render
		ingress.deferred_force_render = false
		event.frame.force_render = deferred_force || event.frame.force_render
	}
	if event.kind in ['close', 'appearance_changed', 'a11y_activate', 'a11y_deactivate', 'a11y_action'] {
		mut tree := ?InitialAccessibilityTree(none)
		if event.kind == 'a11y_activate' {
			ingress.a11y_active = true
			tree = ingress.initial_tree.clone()
			ingress.log << HostEffect{ kind: 'log.info', message: 'Accessibility activated' }
		} else if event.kind == 'a11y_deactivate' {
			ingress.a11y_active = false
			ingress.log << HostEffect{ kind: 'log.info', message: 'Accessibility deactivated' }
		}
		ingress.queued << event
		return PlatformIngressReply{ deferred: true, initial_tree: tree }
	}
	return PlatformIngressReply{ forward: event }
}

pub fn (mut window Window) drain_platform_ingress(mut ingress PlatformCallbackIngress, mut cx App) ! {
	if ingress.window_id != window.window_id_value() {
		return error('platform ingress belongs to a different window')
	}
	for effect in ingress.log.clone() { cx.emit(effect) }
	ingress.log.clear()
	window.state.a11y_active_flag = ingress.a11y_active
	window.input.a11y.active = ingress.a11y_active
	events := ingress.queued.clone()
	ingress.queued.clear()
	for event in events {
		// The atomic flag already reflects the latest native activation. These
		// queued channel messages request redraws; an older message must not
		// overwrite the current flag after a later deactivation.
		if event.kind in ['a11y_activate', 'a11y_deactivate'] {
			window.refresh(mut cx)
			continue
		}
		window.platform_callback_event(event, mut cx) or { cx.log_error('handling platform callback: ' + err.msg()) }
	}
}

// These are the closure bodies registered by Window::new. The external host
// provides window borrowing and native services; the branches execute in V.
pub fn (mut window Window) platform_callback_event(event PlatformEvent, mut cx App) !PlatformCallbackReply {
	mut reply := PlatformCallbackReply{}
	match event.kind {
		'close' { window.queue_deferred(CoreOperation{ kind: 'close' }, mut cx) }
		'appearance_changed' { window.queue_deferred(CoreOperation{ kind: 'appearance' }, mut cx) }
		'request_frame' { window.request_frame(event.frame.clone(), mut cx)! }
		'visual_viewport_changed', 'insets_changed' { window.refresh(mut cx) }
		'resize', 'moved' { window.bounds_changed(mut cx)! }
		'display_changed' { window.display_changed(mut cx)! }
		'button_layout_changed' { window.button_layout_changed(mut cx)! }
		'active_status_change' {
			window.state.active = event.flag
			snapshot := window.native_snapshot(mut cx)!
			window.input.modifiers = snapshot.modifiers
			window.input.capslock = snapshot.capslock
			window.notify_observers('activation', CallbackInput{}, mut cx)!
			window.bounds_changed(mut cx)!
			window.refresh(mut cx)
			cx.emit(HostEffect{ kind: 'system_tabs.update_last_active', window_id: window.window_id_value() })
		}
		'visibility_change' { window.refresh_visibility(mut cx)! }
		'hover_status_change' {
			window.state.hovered = event.flag
			window.refresh(mut cx)
		}
		'input' {
			input := event.input or { return error('native input callback omitted its event') }
			reply.input_result = window.dispatch_event(input, mut cx) or {
				cx.log_error('dispatching input for window ${window.window_id_value()}: ' + err.msg())
				DispatchEventResult{}
			}
		}
		'hit_test_window_control' {
			for control in window.rendered_frame.window_control_hitboxes {
				if control.hitbox.id in window.input.mouse_hit_test.ids {
					reply.control = control.area
					break
				}
			}
		}
		'hit_test_native_view' {
			native := window.native_window_operation(HostRequest{ kind: 'native_view.hit_test', payload: json2.encode(event.position) }, mut cx) or { return reply }
			result := json2.decode[NativeOptionalId](native.payload) or { NativeOptionalId{} }
			reply.native_view = result.value
		}
		'key_down_before_native_view' {
			input := event.input or { return error('native key callback omitted its event') }
			native := window.native_window_operation(HostRequest{ kind: 'native_view.dispatch_key_down_before', payload: json2.encode(input) }, mut cx) or { return reply }
			result := json2.decode[NativeBool](native.payload) or { NativeBool{} }
			reply.intercepted = result.value
		}
		'native_view_focused' {
			window.native_window_operation(HostRequest{ kind: 'native_view.focus', entity_id: event.entity_id }, mut cx)!
		}
		'move_tab_to_new_window', 'merge_all_windows', 'select_next_tab', 'select_previous_tab' {
			cx.emit(HostEffect{ kind: 'system_tabs.' + event.kind, window_id: window.window_id_value() })
		}
		'toggle_tab_bar' {
			visible := window.native_snapshot(mut cx)!.tab_bar_visible
			cx.emit(HostEffect{ kind: 'system_tabs.set_visible', window_id: window.window_id_value(), flag: visible })
		}
		'a11y_activate' {
			window.state.a11y_active_flag = true
			window.input.a11y.active = true
			reply.initial_tree = InitialAccessibilityTree{ label: window.state.initial_window_title }
			window.refresh(mut cx)
		}
		'a11y_deactivate' {
			window.state.a11y_active_flag = false
			window.input.a11y.active = false
			window.refresh(mut cx)
		}
		'a11y_action' {
			request := event.a11y_action or { return error('accessibility callback omitted action') }
			window.handle_a11y_action(request, mut cx)!
		}
		else { return error('unknown platform callback ' + event.kind) }
	}
	return reply
}
