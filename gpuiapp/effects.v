// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import sync.arc

pub fn (mut app App) start_update() { app.pending_updates++ }

pub fn (mut app App) finish_update() {
	assert app.pending_updates > 0, 'unbalanced finish_update'
	if app.pending_updates == 1 { app.flush_effects() }
	app.pending_updates--
}

pub fn (mut app App) update[R](callback fn (mut App) R) R {
	validate_scoped_result[R]()
	app.start_update()
	result := callback(mut app)
	app.finish_update()
	return result
}

pub fn (mut app App) refresh_windows() { app.pending_effects << Effect{ kind: .refresh_windows } }

pub fn (mut app App) push_effect(effect Effect) {
	mut pending := effect
	match pending.kind {
		.notify {
			if pending.emitter in app.pending_notifications {
				pending.drop()
				return
			}
			app.pending_notifications[pending.emitter] = true
		}
		.notify_global_observers {
			if pending.global_type in app.pending_global_notifications {
				pending.drop()
				return
			}
			app.pending_global_notifications[pending.global_type.clone()] = true
		}
		else {}
	}
	app.pending_effects << pending
}

pub fn (effect &Effect) str() string {
	return match effect.kind {
		.notify { 'Notify(${effect.emitter})' }
		.emit { 'Emit(${effect.emitter})' }
		.refresh_windows { 'RefreshWindows' }
		.notify_global_observers { 'NotifyGlobalObservers(${effect.global_type})' }
		.deferred { 'Defer(..)' }
		.entity_created { 'EntityCreated(${effect.emitter})' }
		.activate_subscription { 'ActivateSubscription' }
	}
}

pub fn (mut app App) flush_effects() {
	for {
		app.release_dropped_entities()
		app.release_dropped_focus_handles()
		if app.pending_effects.len == 0 {
			for id in app.windows_by_id.keys() {
				if app.windows_by_id[id].len == 0 { continue }
				dirty := app.windows_by_id[id][0].dirty || app.windows_by_id[id][0].needs_present || app.windows_by_id[id][0].next_frame_callbacks > 0
				if dirty {
					app.windows_by_id[id][0].operations << WindowOperation{ kind: .schedule_frame }
				}
			}
			app.event_arena_generation++
			break
		}
		mut effect := app.pending_effects.pop_left()
		match effect.kind {
			.notify { app.apply_notify_effect(effect.emitter) }
			.emit { app.apply_emit_effect(effect.emitter, &effect.event_type, &effect.event) }
			.refresh_windows { app.apply_refresh_effect() }
			.notify_global_observers {
				app.apply_notify_global_observers_effect(&effect.global_type)
			}
			.deferred {
				if effect.owned_callback.len > 0 {
					invoke_app_callback_once(effect.owned_callback.pop(), mut app)
				} else {
					app.apply_defer_effect(effect.callback)
				}
			}
			.entity_created {
				if effect.entity.len > 0 {
					app.apply_entity_created_effect(effect.entity.pop(), &effect.event_type, effect.window)
				}
			}
			.activate_subscription {
				for index in 0 .. effect.activation.len {
					effect.activation[index].compare_and_swap(0, 1)
				}
			}
		}
		effect.drop()
	}
}

pub fn (mut app App) apply_notify_effect(emitter u64) {
	app.pending_notifications.delete(emitter)
	app.invoke_observers(.entity, emitter, '', ObserverEvent{ entity_id: emitter })
}

pub fn (mut app App) apply_emit_effect(emitter u64, event_type &string, event &[]Value) {
	app.invoke_observers_borrowed(.event, emitter, event_type, &ObserverEvent{ entity_id: emitter, type_id: event_type.clone() }, event)
}

pub fn (mut app App) apply_refresh_effect() {
	for id in app.windows_by_id.keys() {
		if app.windows_by_id[id].len > 0 {
			app.windows_by_id[id][0].refreshing = true
			app.windows_by_id[id][0].dirty = true
		}
	}
}

pub fn (mut app App) apply_notify_global_observers_effect(type_id &string) {
	app.pending_global_notifications.delete(*type_id)
	app.invoke_observers(.global, 0, type_id.clone(), ObserverEvent{ type_id: type_id.clone() })
}

pub fn (mut app App) apply_defer_effect(callback DeferCallback) { callback(mut app) }

pub fn (mut app App) apply_entity_created_effect(entity Entity, type_id &string, window ?u64) {
	mut owner := entity
	if id := window { app.current_window_by_entity[owner.id] = id }
	if id := window {
		assert id in app.windows_by_id && app.windows_by_id[id].len > 0, 'All windows should be off the stack when flushing effects'
	}
	app.invoke_observers(.new_entity, 0, type_id.clone(), ObserverEvent{ entity_id: owner.id, type_id: type_id.clone(), window_id: window })
	owner.drop()
}

@[unsafe]
pub fn (mut app App) defer_call(callback DeferCallback) {
	app.push_effect(Effect{ kind: .deferred, callback: callback })
}

pub fn (mut app App) emit(entity_id u64, event_type string, event Value) {
	app.push_effect(Effect{ kind: .emit, emitter: entity_id, event_type: event_type, event: [event] })
}

@[unsafe]
fn (mut app App) register_observer(kind ObserverKind, key u64, type_id string, callback ObserverCallback, pending bool) Subscription {
	active := arc.new_atomic(if pending { 0 } else { 1 })
	id := app.next_observer_id
	app.next_observer_id++
	app.observers << Observer{ id: id, kind: kind, key: key, type_id: type_id, active: active.clone(), callback: callback }
	if pending {
		app.push_effect(Effect{ kind: .activate_subscription, activation: [active.clone()] })
	}
	return Subscription{ active: active }
}

fn (mut app App) take_observers(kind ObserverKind, key u64, type_id &string) []Observer {
	mut selected := []Observer{}
	mut retained := []Observer{}
	for app.observers.len > 0 {
		mut pending := []Observer{}
		pending << app.observers.pop_left()
		if pending[0].active.load() < 0 {
			pending.clear()
			continue
		}
		if pending[0].kind == kind && pending[0].key == key && pending[0].type_id == *type_id && pending[0].active.load() == 1 {
			selected << pending.pop()
		} else {
			retained << pending.pop()
		}
		pending.clear()
	}
	app.observers = retained
	return selected
}

fn (mut app App) restore_observers(mut observers []Observer) {
	for observers.len > 0 { app.observers << observers.pop_left() }
	app.observers.sort(a.id < b.id)
}

fn (mut app App) invoke_observers(kind ObserverKind, key u64, type_id string, event ObserverEvent) {
	mut selected := app.take_observers(kind, key, &type_id)
	mut retained := []Observer{}
	for selected.len > 0 {
		mut pending := []Observer{}
		pending << selected.pop_left()
		if pending[0].active.load() == 1 && invoke_registered_observer(unsafe { &pending[0] }, &event, &event.event, mut app) && pending[0].active.load() == 1 {
			retained << pending.pop()
		}
		pending.clear()
	}
	app.restore_observers(mut retained)
}

// The Any event is borrowed separately so emitting does not clone/move its payload
// between listeners; handlers inspect it through with_event_payload below.
fn (mut app App) invoke_observers_borrowed(kind ObserverKind, key u64, type_id &string, event &ObserverEvent, payload &[]Value) {
	mut selected := app.take_observers(kind, key, type_id)
	mut retained := []Observer{}
	for selected.len > 0 {
		mut pending := []Observer{}
		pending << selected.pop_left()
		if pending[0].active.load() == 1 && invoke_registered_observer(unsafe { &pending[0] }, event, payload, mut app) && pending[0].active.load() == 1 {
			retained << pending.pop()
		}
		pending.clear()
	}
	app.restore_observers(mut retained)
}

@[unsafe]
pub fn (mut app App) new_observer(key u64, callback ObserverCallback) Subscription {
	return app.register_observer(.entity, key, '', callback, true)
}

@[unsafe]
pub fn (mut app App) observe(entity &Entity, callback ObserverCallback) Subscription {
	return app.observe_internal(entity, callback)
}

@[unsafe]
pub fn (mut app App) observe_internal(entity &Entity, callback ObserverCallback) Subscription {
	// The entity id is resolved against its weak entry at dispatch time.
	return app.new_observer(entity.id, callback)
}

@[unsafe]
pub fn (mut app App) new_subscription(key u64, type_id string, callback ObserverCallback) Subscription {
	return app.register_observer(.event, key, type_id, callback, true)
}

@[unsafe]
pub fn (mut app App) subscribe(entity &Entity, event_type string, callback ObserverCallback) Subscription {
	return app.subscribe_internal(entity, event_type, callback)
}

@[unsafe]
pub fn (mut app App) subscribe_internal(entity &Entity, event_type string, callback ObserverCallback) Subscription {
	return app.new_subscription(entity.id, event_type, callback)
}

@[unsafe]
pub fn (mut app App) observe_global(type_id string, callback ObserverCallback) Subscription {
	return app.register_observer(.global, 0, type_id, callback, true)
}

@[unsafe]
pub fn (mut app App) new_entity_observer(type_id string, callback ObserverCallback) Subscription {
	return app.register_observer(.new_entity, 0, type_id, callback, false)
}

@[unsafe]
pub fn (mut app App) observe_new(type_id string, callback ObserverCallback) Subscription {
	return app.new_entity_observer(type_id, callback)
}

@[unsafe]
pub fn (mut app App) observe_release(entity &Entity, callback ObserverCallback) Subscription {
	return app.register_observer(.release, entity.id, '', callback, false)
}

@[unsafe]
pub fn (mut app App) observe_release_in(entity &Entity, window &Window, callback ObserverCallback) Subscription {
	subscription := app.register_observer(.release, entity.id, '', callback, false)
	app.observers[app.observers.len - 1].window_id = window.handle.id
	return subscription
}

@[unsafe]
pub fn (mut app App) on_keyboard_layout_change(callback ObserverCallback) Subscription {
	return app.register_observer(.keyboard_layout, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) on_text_scale_factor_change(callback ObserverCallback) Subscription {
	return app.register_observer(.text_scale, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) on_thermal_state_change(callback ObserverCallback) Subscription {
	return app.register_observer(.thermal, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) on_system_sleep(callback ObserverCallback) Subscription {
	return app.register_observer(.sleep, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) on_system_wake(callback ObserverCallback) Subscription {
	return app.register_observer(.wake, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) on_app_lifecycle(callback ObserverCallback) Subscription {
	return app.register_observer(.lifecycle, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) on_memory_warning(callback ObserverCallback) Subscription {
	return app.register_observer(.memory_warning, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) observe_displays(callback ObserverCallback) Subscription {
	return app.register_observer(.display, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) on_app_restart(callback ObserverCallback) Subscription {
	return app.register_observer(.restart, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) on_window_closed(callback ObserverCallback) Subscription {
	return app.register_observer(.window_closed, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) observe_keystrokes(callback ObserverCallback) Subscription {
	return app.register_observer(.keystroke, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) intercept_keystrokes(callback ObserverCallback) Subscription {
	return app.register_observer(.interceptor, 0, '', callback, false)
}

@[unsafe]
pub fn (mut app App) on_app_quit(callback QuitCallback) Subscription {
	active := arc.new_atomic(1)
	id := app.next_observer_id
	app.next_observer_id++
	app.quit_observers << QuitObserver{ id: id, active: active.clone(), callback: callback }
	return Subscription{ active: active }
}

@[unsafe]
pub fn (application &Application) on_open_urls(callback fn (&[]string)) {
	core := application.cells[0].core.get()
	lock core.state {
		core.state.owned_open_urls_callbacks.clear()
		core.state.open_urls_callbacks = [callback]
		core.state.open_urls_generation++
	}
}

@[unsafe]
pub fn (application &Application) on_reopen(callback DeferCallback) {
	core := application.cells[0].core.get()
	lock core.state {
		core.state.owned_reopen_callbacks.clear()
		core.state.reopen_callbacks = [callback]
		core.state.reopen_generation++
	}
}

@[unsafe]
pub fn (mut app App) on_system_notification_response(callback fn (&SystemNotificationResponse, mut App)) {
	app.owned_notification_callbacks.clear()
	app.notification_callbacks = [callback]
	app.notification_generation++
}

@[markused]
pub fn (mut effect Effect) drop() {
	effect.event.clear()
	effect.owned_callback.clear()
	effect.entity.clear()
	effect.activation.clear()
}
