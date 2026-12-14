// SPDX-License-Identifier: Apache-2.0
module gpuiapp

pub fn (mut app App) bind_keys(bindings []KeyBinding) {
	mut incoming := bindings
	for incoming.len > 0 { app.keymap << incoming.pop_left() }
	app.refresh_windows()
}

pub fn (mut app App) clear_key_bindings() {
	app.keymap.clear()
	app.refresh_windows()
}

pub fn (app &App) key_bindings(inspect fn (&[]KeyBinding)) { inspect(&app.keymap) }

pub fn (app &App) copy_key_bindings() []KeyBinding { return app.keymap.clone() }

@[unsafe]
pub fn (mut app App) on_action(action_type string, callback fn (&Action, mut App)) {
	app.global_action_listeners[action_type.clone()] << ActionListener{ action_type: action_type, bubble_callback: callback, bubble_only: true }
}

fn no_bubble_action(_ &Action, mut _ App) {}

pub fn (mut app App) stop_propagation() { app.propagate_event = false }

pub fn (mut app App) propagate() { app.propagate_event = true }

pub fn (app &App) build_action(name &string, data []string) !Action {
	if *name !in app.actions { return error('unknown action: ${name}') }
	// The key/index is validated above; the borrow remains tied to this source, and no map mutation occurs while it is used.
	action := unsafe { &app.actions[*name] }
	return Action{
		type_id: action.type_id.clone()
		name:    action.name.clone()
		data:    if data.len > 0 {
			data[0].clone()
		} else {
			action.data.clone()
		}
	}
}

pub fn (app &App) all_action_names() []string { return app.actions.keys() }

pub fn (app &App) all_bindings_for_input(input &[]string) []KeyBinding {
	mut bindings := []KeyBinding{}
	for index in 0 .. app.keymap.len {
		if app.keymap[index].keystrokes == *input { bindings << app.keymap[index].clone() }
	}
	return bindings
}

pub fn (app &App) action_schemas() map[string][]string { return app.action_schema_values.clone() }

pub fn (app &App) action_schema_by_name(name &string) ?[]string {
	if *name !in app.actions { return none }
	return app.action_schema_values[*name].clone()
}

pub fn (app &App) deprecated_actions_to_preferred_actions(inspect fn (&map[string]string)) {
	inspect(&app.action_deprecated)
}

pub fn (app &App) copy_deprecated_actions_to_preferred_actions() map[string]string {
	return app.action_deprecated.clone()
}

pub fn (app &App) action_deprecation_messages(inspect fn (&map[string]string)) {
	inspect(&app.action_deprecations)
}

pub fn (app &App) copy_action_deprecation_messages() map[string]string {
	return app.action_deprecations.clone()
}

pub fn (app &App) action_documentation(inspect fn (&map[string]string)) {
	inspect(&app.action_docs)
}

pub fn (app &App) copy_action_documentation() map[string]string { return app.action_docs.clone() }

pub fn (mut app App) is_action_available(action &Action) bool {
	mut available := false
	if window := app.active_window() {
		if window.id in app.windows_by_id && app.windows_by_id[window.id].len > 0 {
			available = action.type_id in app.windows_by_id[window.id][0].available_actions
		}
	}
	return available || action.type_id in app.global_action_listeners
}

pub fn (mut app App) dispatch_action(action &Action) {
	if handle := app.active_window() {
		if handle.id in app.windows_by_id && app.windows_by_id[handle.id].len > 0 {
			app.windows_by_id[handle.id][0].operations << WindowOperation{ kind: .dispatch_action, action: [action.clone()] }
			app.platform.request(.dispatch_window_action, [action.type_id.clone(), action.name.clone(),
				action.data.clone()], [], [handle.id], false, 0)
		} else {
			app.logs << 'window not found'
		}
	} else {
		app.dispatch_global_action(action)
	}
}

fn (mut app App) take_action_listeners(type_id &string) []ActionListener {
	mut result := []ActionListener{}
	if *type_id in app.global_action_listeners {
		for app.global_action_listeners[*type_id].len > 0 {
			result << app.global_action_listeners[*type_id].pop_left()
		}
		app.global_action_listeners.delete(*type_id)
	}
	return result
}

fn (mut app App) restore_action_listeners(type_id &string, mut listeners []ActionListener) {
	mut newly_registered := app.take_action_listeners(type_id)
	for newly_registered.len > 0 { listeners << newly_registered.pop_left() }
	mut result := []ActionListener{}
	for listeners.len > 0 { result << listeners.pop_left() }
	app.global_action_listeners[type_id.clone()] = result
}

pub fn (mut app App) dispatch_global_action(action &Action) {
	app.propagate_event = true
	mut capture := app.take_action_listeners(&action.type_id)
	for index in 0 .. capture.len {
		invoke_registered_action(unsafe { &capture[index] }, action, .capture, mut app)
		if !app.propagate_event { break }
	}
	app.restore_action_listeners(&action.type_id, mut capture)
	if app.propagate_event {
		mut bubble := app.take_action_listeners(&action.type_id)
		for index := bubble.len - 1; index >= 0; index-- {
			invoke_registered_action(unsafe { &bubble[index] }, action, .bubble, mut app)
			if !app.propagate_event { break }
		}
		app.restore_action_listeners(&action.type_id, mut bubble)
	}
}
