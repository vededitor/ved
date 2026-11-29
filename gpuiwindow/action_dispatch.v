// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub fn (mut window Window) dispatch_action_on_node(node_id u64, action &Action, mut cx App) ! {
	window.dispatch_action_on_node_inner(node_id, action, mut cx)!
	if !cx.input.propagate_event && cx.input.cursor_hide_mode == .on_typing_and_action && window.input.last_input_modality == .keyboard {
		cx.emit(HostEffect{ kind: 'platform.hide_cursor_until_mouse_moves', window_id: window.window_id_value() })
	}
}

fn (mut window Window) invoke_action_listener(callback u64, action &Action, phase DispatchPhase, mut cx App) ! {
	if cx.core.profiler_enabled {
		cx.emit(HostEffect{ kind: 'profiler.begin_action_handler', window_id: window.window_id_value(), callback_id: callback, payload: json2.encode(action) })
	}
	window.invoke_callback(callback, CallbackInput{ action: action.clone(), phase: phase }, mut cx) or {
		if cx.core.profiler_enabled {
			cx.emit(HostEffect{ kind: 'profiler.end_action_handler', window_id: window.window_id_value() })
		}
		return err
	}
	if cx.core.profiler_enabled {
		cx.emit(HostEffect{ kind: 'profiler.end_action_handler', window_id: window.window_id_value() })
	}
}

fn (mut cx App) restore_global_action_listeners(action_type string, previous []u64) {
	mut listeners := previous.clone()
	if added := (&cx.input).global_listeners(action_type) { listeners << added }
	cx.input.global_action_listeners.delete(action_type)
	cx.input.global_action_listeners[action_type] = listeners
}

fn (mut window Window) dispatch_action_on_node_inner(node_id u64, action &Action, mut cx App) ! {
	path := window.rendered_frame.dispatch_tree.dispatch_path(node_id)
	// Capture phase for global actions. Temporarily removing the list lets a
	// callback append new listeners; they are retained after this traversal.
	cx.input.propagate_event = true
	if listeners := (&cx.input).global_listeners(action.type_id) {
		cx.input.global_action_listeners.delete(action.type_id)
		for callback in listeners {
			window.invoke_action_listener(callback, action, .capture, mut cx) or {
				cx.restore_global_action_listeners(action.type_id.clone(), listeners.clone())
				return err
			}
			if !cx.input.propagate_event { break }
		}
		cx.restore_global_action_listeners(action.type_id.clone(), listeners.clone())
	}
	if !cx.input.propagate_event { return }
	// Capture phase for window actions traverses root toward the focused node.
	for id in path {
		node := window.rendered_frame.dispatch_tree.node(id)
		for listener in node.action_listeners {
			if listener.action_type == action.type_id {
				window.invoke_action_listener(listener.callback_id, action, .capture, mut cx)!
				if !cx.input.propagate_event { return }
			}
		}
	}
	// Window actions stop propagation by default in the bubble phase.
	for i := path.len - 1; i >= 0; i-- {
		node := window.rendered_frame.dispatch_tree.node(path[i])
		for listener in node.action_listeners {
			if listener.action_type == action.type_id {
				cx.input.propagate_event = false
				window.invoke_action_listener(listener.callback_id, action, .bubble, mut cx)!
				if !cx.input.propagate_event { return }
			}
		}
	}
	// Global bubbling visits the snapshot backwards, then appends listeners
	// registered by the callbacks before restoring the registry.
	if listeners := (&cx.input).global_listeners(action.type_id) {
		cx.input.global_action_listeners.delete(action.type_id)
		for i := listeners.len - 1; i >= 0; i-- {
			cx.input.propagate_event = false
			window.invoke_action_listener(listeners[i], action, .bubble, mut cx) or {
				cx.restore_global_action_listeners(action.type_id.clone(), listeners.clone())
				return err
			}
			if !cx.input.propagate_event { break }
		}
		cx.restore_global_action_listeners(action.type_id.clone(), listeners.clone())
	}
}

pub fn (window &Window) context_stack() []KeyContext {
	node := window.focus_node_id_in_rendered_frame(window.state.focus)
	return window.context_stack_for_node(node)
}

fn (window &Window) context_stack_for_node(node u64) []KeyContext {
	mut contexts := []KeyContext{}
	for id in window.rendered_frame.dispatch_tree.dispatch_path(node) {
		entry := window.rendered_frame.dispatch_tree.node(id)
		if context := entry.context { contexts << context.clone() }
	}
	return contexts
}

pub fn (window &Window) available_actions(mut cx App) ![]Action {
	node := window.focus_node_id_in_rendered_frame(window.state.focus)
	result := cx.native_value[NativeActionResult](HostRequest{ kind: 'dispatch_tree.available_actions', entity_id: node, payload: json2.encode(window.rendered_frame.dispatch_tree) })!
	mut actions := result.actions.clone()
	for action_type in cx.input.global_action_listeners.keys() {
		mut lower := 0
		mut upper := actions.len
		for lower < upper {
			mid := lower + (upper - lower) / 2
			if actions[mid].type_id < action_type { lower = mid + 1 } else { upper = mid }
		}
		if lower < actions.len && actions[lower].type_id == action_type { continue }
		// A native action constructor may decline an action type, as Rust's
		// build_action_type(...).ok() does. No action is synthesized here.
		built := cx.native_value[Action](HostRequest{ kind: 'actions.build_action_type', text: action_type, entity_id: window.rendered_frame.dispatch_tree.actions_id }) or { continue }
		actions.insert(lower, built)
	}
	return actions
}

pub fn (window &Window) bindings_for_action(action Action, mut cx App) ![]KeyBinding {
	return window.rendered_frame.dispatch_tree.bindings_for_action(action, window.rendered_frame.dispatch_tree.context_stack.clone(), mut cx)!
}

pub fn (window &Window) highest_precedence_binding_for_action(action Action, mut cx App) !OptionalKeyBinding {
	return window.rendered_frame.dispatch_tree.highest_precedence_binding_for_action(action, window.rendered_frame.dispatch_tree.context_stack.clone(), mut cx)!
}

pub fn (window &Window) bindings_for_action_in_context(action Action, context KeyContext, mut cx App) ![]KeyBinding {
	return window.rendered_frame.dispatch_tree.bindings_for_action(action, [context], mut cx)!
}

pub fn (window &Window) highest_precedence_binding_for_action_in_context(action Action, context KeyContext, mut cx App) !OptionalKeyBinding {
	return window.rendered_frame.dispatch_tree.highest_precedence_binding_for_action(action, [context], mut cx)!
}

pub fn (window &Window) bindings_for_action_in(action Action, focus_handle FocusHandle, mut cx App) ![]KeyBinding {
	stack := window.context_stack_for_focus_handle(focus_handle) or { return []KeyBinding{} }
	return window.rendered_frame.dispatch_tree.bindings_for_action(action, stack, mut cx)!
}

pub fn (window &Window) highest_precedence_binding_for_action_in(action Action, focus_handle FocusHandle, mut cx App) !OptionalKeyBinding {
	stack := window.context_stack_for_focus_handle(focus_handle) or { return OptionalKeyBinding{} }
	return window.rendered_frame.dispatch_tree.highest_precedence_binding_for_action(action, stack, mut cx)!
}

pub fn (window &Window) possible_bindings_for_input(input []Keystroke, mut cx App) ![]KeyBinding {
	return window.rendered_frame.dispatch_tree.possible_next_bindings_for_input(input, window.context_stack(), mut cx)!
}

fn (window &Window) context_stack_for_focus_handle(focus_handle FocusHandle) ?[]KeyContext {
	node := window.rendered_frame.dispatch_tree.focusable_node_id(focus_handle.id) or { return none }
	return window.context_stack_for_node(node)
}

pub fn (window &Window) keystroke_text_for(action Action, mut cx App) !string {
	binding := window.highest_precedence_binding_for_action(action.clone(), mut cx)!
	if value := binding.value {
		mut pieces := []string{}
		for keystroke in value.keystrokes {
			piece := cx.native_value[NativeInputString](HostRequest{ kind: 'keystroke.display', text: cx.core.platform.str(), payload: json2.encode(keystroke) })!
			pieces << piece.value.clone()
		}
		return pieces.join(' ')
	}
	return action.name.clone()
}
