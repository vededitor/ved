// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import sync.arc

// Owning Rust callback boundaries use these records. Stateless conveniences
// require noncapturing dispatch; retained state belongs in CallbackCapture.
fn (mut app App) register_owned_observer(kind ObserverKind, key u64, type_id string, callback OwnedObserverCallback, pending bool) Subscription {
	active := arc.new_atomic(if pending { 0 } else { 1 })
	id := app.next_observer_id
	app.next_observer_id++
	captures := [callback.owner.clone()]
	app.observers << Observer{ id: id, kind: kind, key: key, type_id: type_id, active: active.clone(), owned_callback: [callback] }
	if pending {
		app.push_effect(Effect{ kind: .activate_subscription, activation: [active.clone()] })
	}
	return Subscription{ active: active, capture_owners: captures }
}

fn invoke_registered_observer(observer &Observer, event &ObserverEvent, values &[]Value, mut app App) bool {
	if window_id := observer.window_id {
		if window_id !in app.windows_by_id || app.windows_by_id[window_id].len == 0 { return false }
	}
	if observer.owned_callback.len > 0 {
		return observer.owned_callback[0].invoke(event, values, mut app)
	}
	return observer.callback(event, values, mut app)
}

pub fn (mut app App) observe_owned(entity &Entity, callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.entity, entity.id, '', callback, true)
}

pub fn (mut app App) subscribe_owned(entity &Entity, event_type string, callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.event, entity.id, event_type, callback, true)
}

pub fn (mut app App) observe_global_owned(type_id string, callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.global, 0, type_id, callback, true)
}

pub fn (mut app App) observe_new_owned(type_id string, callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.new_entity, 0, type_id, callback, false)
}

pub fn (mut app App) on_app_quit_owned(callback OwnedQuitCallback) Subscription {
	active := arc.new_atomic(1)
	id := app.next_observer_id
	app.next_observer_id++
	captures := [callback.owner.clone()]
	app.quit_observers << QuitObserver{ id: id, active: active.clone(), owned_callback: [callback] }
	return Subscription{ active: active, capture_owners: captures }
}

pub fn (mut app App) observe_release_owned(entity &Entity, callback OwnedReleaseCallback) Subscription {
	active := arc.new_atomic(1)
	id := app.next_observer_id
	app.next_observer_id++
	captures := [callback.owner.clone()]
	app.observers << Observer{ id: id, kind: .release, key: entity.id, active: active.clone(), release_callback: [callback] }
	return Subscription{ active: active, capture_owners: captures }
}

pub fn (mut app App) observe_release_in_owned(entity &Entity, window &Window, callback OwnedReleaseInCallback) Subscription {
	active := arc.new_atomic(1)
	id := app.next_observer_id
	app.next_observer_id++
	captures := [callback.owner.clone()]
	app.observers << Observer{ id: id, kind: .release, key: entity.id, active: active.clone(), release_in_callback: [callback], window_id: window.handle.id }
	return Subscription{ active: active, capture_owners: captures }
}

fn (mut app App) invoke_release_observers(entity_id u64, mut values []Value) {
	type_id := ''
	mut selected := app.take_observers(.release, entity_id, &type_id)
	for selected.len > 0 {
		mut pending := []Observer{}
		pending << selected.pop_left()
		if pending[0].active.load() == 1 && values.len > 0 {
			if pending[0].release_callback.len > 0 {
				pending[0].release_callback[0].invoke(mut values[0], mut app)
			} else if pending[0].release_in_callback.len > 0 {
				if window_id := pending[0].window_id {
					// The pending array cannot be changed until the synchronous call returns.
					app.invoke_release_in_window(window_id, unsafe { &pending[0].release_in_callback[0] }, mut values[0])
				}
			} else {
				// The pending array and values outlive this synchronous dispatch.
				invoke_registered_observer(unsafe { &pending[0] }, &ObserverEvent{ entity_id: entity_id }, &values, mut app)
			}
		}
		// Release observers are one-shot, including the missing-window path.
		pending.clear()
	}
}

fn (mut app App) invoke_release_in_window(id u64, callback &OwnedReleaseInCallback, mut value Value) bool {
	app.start_update()
	if id !in app.windows_by_id || app.windows_by_id[id].len == 0 {
		app.finish_update()
		return false
	}
	mut window := app.windows_by_id[id].pop()
	assert window.root.len == 1, 'window has no root view'
	app.window_update_stack << WindowUpdateEntry{ window_id: window.handle.id, bounds: window.bounds, display_id: window.display_id }
	callback.invoke(mut value, mut window, mut app)
	result := app.trail_window(id, window)
	app.finish_update()
	return result
}

pub fn (mut app App) defer_owned(callback OwnedAppCallback) {
	app.push_effect(Effect{ kind: .deferred, owned_callback: [callback] })
}

pub fn (mut app App) on_action_owned(action_type string, callback OwnedActionCallback) {
	app.global_action_listeners[action_type.clone()] << ActionListener{ action_type: action_type, owned_callback: [callback], bubble_only: true }
}

pub fn (mut app App) on_action_phase_owned(action_type string, callback OwnedActionCallback) {
	app.global_action_listeners[action_type.clone()] << ActionListener{ action_type: action_type, owned_callback: [callback] }
}

fn invoke_registered_action(listener &ActionListener, action &Action, phase DispatchPhase, mut app App) {
	if listener.bubble_only && phase != .bubble { return }
	if listener.owned_callback.len > 0 {
		listener.owned_callback[0].invoke(action, phase, mut app)
	} else if listener.bubble_only {
		listener.bubble_callback(action, mut app)
	} else {
		listener.callback(action, phase, mut app)
	}
}

pub fn (mut slot MissingGlyphCallbackSlot) replace_owned(callback OwnedGlyphCallback, platform &PlatformHost) MissingGlyphSubscription {
	slot.next_id++
	slot.current.store(slot.next_id)
	active := arc.new_atomic(1)
	captures := [callback.owner.clone()]
	slot.entry = [MissingGlyphEntry{ id: slot.next_id, owned_callback: [callback], active: active.clone() }]
	return MissingGlyphSubscription{ active: active, current: slot.current.clone(), id: slot.next_id, platform: platform.clone(), capture_owners: captures }
}

pub fn (mut app App) on_missing_glyphs_owned(callback OwnedGlyphCallback) MissingGlyphSubscription {
	registration := app.missing_glyph_callback.replace_owned(callback, &app.platform)
	if !app.missing_glyph_receiver_started {
		app.platform.command(.receive_missing_glyphs)
		app.missing_glyph_receiver_started = true
	}
	app.missing_glyph_reporting = true
	app.platform.command(.enable_missing_glyphs)
	return registration
}

pub fn (application &Application) on_open_urls_owned(callback OwnedUrlsCallback) {
	core := application.cells[0].core.get()
	lock core.state {
		core.state.open_urls_callbacks.clear()
		core.state.owned_open_urls_callbacks = [callback]
		core.state.open_urls_generation++
	}
}

pub fn (application &Application) on_reopen_owned(callback OwnedAppCallback) {
	core := application.cells[0].core.get()
	lock core.state {
		core.state.reopen_callbacks.clear()
		core.state.owned_reopen_callbacks = [callback]
		core.state.reopen_generation++
	}
}

pub fn (mut app App) on_system_notification_response_owned(callback OwnedNotificationCallback) {
	app.notification_callbacks.clear()
	app.owned_notification_callbacks = [callback]
	app.notification_generation++
}

fn (mut app App) invoke_owned_reopen() {
	if app.owned_reopen_callbacks.len == 0 { return }
	generation := app.reopen_generation
	mut pending := []OwnedAppCallback{}
	pending << app.owned_reopen_callbacks.pop()
	pending[0].invoke(mut app)
	if app.reopen_generation == generation { app.owned_reopen_callbacks << pending.pop() }
	pending.clear()
}

fn (mut app App) invoke_owned_urls(urls &[]string) {
	if app.owned_open_urls_callbacks.len == 0 { return }
	generation := app.open_urls_generation
	mut pending := []OwnedUrlsCallback{}
	pending << app.owned_open_urls_callbacks.pop()
	pending[0].invoke(urls)
	if app.open_urls_generation == generation { app.owned_open_urls_callbacks << pending.pop() }
	pending.clear()
}

fn (mut app App) invoke_owned_notification(response &SystemNotificationResponse) {
	if app.owned_notification_callbacks.len == 0 { return }
	generation := app.notification_generation
	mut pending := []OwnedNotificationCallback{}
	pending << app.owned_notification_callbacks.pop()
	pending[0].invoke(response, mut app)
	if app.notification_generation == generation {
		app.owned_notification_callbacks << pending.pop()
	}
	pending.clear()
}

pub fn (mut app App) set_prompt_builder_owned(renderer OwnedPromptCallback) {
	app.prompt_builder.clear()
	app.owned_prompt_builder = [renderer]
	app.prompt_default = false
}

pub fn (mut app App) set_inspector_renderer_owned(renderer OwnedInspectorCallback) {
	app.inspector_renderer.clear()
	app.owned_inspector_renderer = [renderer]
}

pub fn (mut app App) register_inspector_element_owned(type_id string, renderer OwnedInspectorCallback) {
	app.inspector_elements.delete(type_id)
	app.owned_inspector_elements[type_id] = [renderer]
}

pub fn (app &App) spawn_owned(callback OwnedAsyncCallback) Task {
	return app.platform.submit(PlatformRequest{ operation: .spawn_foreground, async_context: [app.prepare_spawn()], owned_async_callback: [callback] })
}

pub fn (app &App) spawn_with_priority_owned(priority Priority, callback OwnedAsyncCallback) Task {
	return app.platform.submit(PlatformRequest{ operation: .spawn_priority, number: i64(priority), async_context: [app.prepare_spawn()], owned_async_callback: [callback] })
}

pub fn (app &App) background_spawn_owned(callback OwnedAsyncCallback) Task {
	return app.platform.submit(PlatformRequest{ operation: .spawn_background, async_context: [app.to_async()], owned_async_callback: [callback] })
}

pub fn run_embedded_owned(application Application, callback OwnedAppCallback) ApplicationHandle {
	mut incoming := application
	handle := ApplicationHandle{ cell: incoming.cells.pop() }
	core := handle.cell.core.get()
	rlock core.state {
		core.state.platform.submit(PlatformRequest{ operation: .run, launch_context: [handle.cell.clone()], owned_launch_callback: [callback] })
	}
	return handle
}

pub fn (mut app App) on_keyboard_layout_change_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.keyboard_layout, 0, '', callback, false)
}

pub fn (mut app App) on_text_scale_factor_change_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.text_scale, 0, '', callback, false)
}

pub fn (mut app App) on_thermal_state_change_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.thermal, 0, '', callback, false)
}

pub fn (mut app App) on_system_sleep_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.sleep, 0, '', callback, false)
}

pub fn (mut app App) on_system_wake_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.wake, 0, '', callback, false)
}

pub fn (mut app App) on_app_lifecycle_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.lifecycle, 0, '', callback, false)
}

pub fn (mut app App) on_memory_warning_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.memory_warning, 0, '', callback, false)
}

pub fn (mut app App) observe_displays_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.display, 0, '', callback, false)
}

pub fn (mut app App) on_app_restart_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.restart, 0, '', callback, false)
}

pub fn (mut app App) on_window_closed_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.window_closed, 0, '', callback, false)
}

pub fn (mut app App) observe_keystrokes_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.keystroke, 0, '', callback, false)
}

pub fn (mut app App) intercept_keystrokes_owned(callback OwnedObserverCallback) Subscription {
	return app.register_owned_observer(.interceptor, 0, '', callback, false)
}
