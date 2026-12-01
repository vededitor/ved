// SPDX-License-Identifier: Apache-2.0
module gpuiapp

pub fn (mut app App) reserve_entity(type_id string) Reservation {
	id := app.next_entity_id
	app.next_entity_id++
	entity := Entity{ id: id, type_id: type_id, owner: new_resource(id, unsafe { static_resource_release(no_release) }) }
	app.entities[id] = EntityEntry{ handle: entity.downgrade() }
	return Reservation{ entity: entity }
}

pub fn (mut app App) new_entity(type_id string, builder fn (&Entity, mut App) Value) Entity {
	app.start_update()
	reservation := app.reserve_entity(type_id)
	entity := reservation.entity
	value := builder(&entity, mut app)
	app.entities[entity.id].value = [value]
	window := if app.window_update_stack.len > 0 {
		?u64(app.window_update_stack.last().window_id)
	} else {
		?u64(none)
	}
	app.push_effect(Effect{ kind: .entity_created, emitter: entity.id, event_type: entity.type_id.clone(), entity: [entity.clone()], window: window })
	app.finish_update()
	return entity
}

pub fn (mut app App) insert_entity(reservation Reservation, builder fn (&Entity, mut App) Value) Entity {
	app.start_update()
	entity := reservation.entity
	assert entity.id in app.entities, 'invalid entity reservation'
	assert app.entities[entity.id].value.len == 0, 'entity already initialized'
	value := builder(&entity, mut app)
	app.entities[entity.id].value = [value]
	app.finish_update()
	return entity
}

pub fn (app &App) read_entity[R](entity &Entity, callback fn (&Value, &App) R) R {
	validate_scoped_result[R]()
	app.record_entity_access(entity.id)
	assert entity.id in app.entities, 'entity not found'
	assert app.entities[entity.id].value.len == 1, 'entity is already leased'
	return callback(&app.entities[entity.id].value[0], app)
}

pub fn (mut app App) update_entity(entity &Entity, callback fn (mut Value, mut App)) {
	app.update_entity_erased(entity, &entity.type_id, callback)
}

pub fn (mut app App) update_entity_erased(entity &Entity, type_id &string, callback fn (mut Value, mut App)) {
	app.record_entity_access(entity.id)
	assert entity.id in app.entities, 'entity not found'
	assert app.entities[entity.id].handle.type_id == *type_id, 'invalid entity type'
	app.start_update()
	assert !app.entities[entity.id].lease && app.entities[entity.id].value.len == 1, 'entity is already leased'
	app.entities[entity.id].lease = true
	mut value := app.entities[entity.id].value.pop()
	callback(mut value, mut app)
	app.entities[entity.id].value << value
	app.entities[entity.id].lease = false
	app.finish_update()
}

// The guard owns its value; the App lease is restored before this call returns.
pub fn (mut app App) as_mut(entity &Entity, callback fn (mut GpuiBorrow)) {
	app.record_entity_access(entity.id)
	app.start_update()
	assert entity.id in app.entities && !app.entities[entity.id].lease, 'entity is already leased'
	app.entities[entity.id].lease = true
	mut borrow := GpuiBorrow{ entity: entity.clone(), lease: [app.entities[entity.id].value.pop()] }
	callback(mut borrow)
	app.notify(entity.id)
	app.entities[entity.id].value << borrow.lease.pop()
	app.entities[entity.id].lease = false
	app.finish_update()
	borrow.drop()
}

pub fn (borrow &GpuiBorrow) borrow(callback fn (&Value)) { callback(&borrow.lease[0]) }

pub fn (borrow &GpuiBorrow) deref(callback fn (&Value)) { borrow.borrow(callback) }

pub fn (mut borrow GpuiBorrow) borrow_mut(callback fn (mut Value)) { callback(mut borrow.lease[0]) }

pub fn (mut borrow GpuiBorrow) deref_mut(callback fn (mut Value)) { borrow.borrow_mut(callback) }

@[markused]
pub fn (mut borrow GpuiBorrow) drop() {
	borrow.lease.clear()
	borrow.entity.drop()
}

pub fn (mut app App) release_dropped_entities() {
	for {
		mut dropped := []u64{}
		for id in app.entities.keys() {
			if !app.entities[id].handle.is_alive() && !app.entities[id].lease { dropped << id }
		}
		if dropped.len == 0 { break }
		for id in dropped {
			app.remove_observers(.entity, id)
			app.remove_observers(.event, id)
			app.window_invalidators_by_entity.delete(id)
			app.current_window_by_entity.delete(id)
			mut values := []Value{}
			for app.entities[id].value.len > 0 { values << app.entities[id].value.pop() }
			app.entities.delete(id)
			app.invoke_release_observers(id, mut values)
			values.clear()
			app.remove_observers(.release, id)
		}
	}
}

fn (mut app App) remove_observers(kind ObserverKind, id u64) {
	mut retained := []Observer{}
	for app.observers.len > 0 {
		mut pending := []Observer{}
		pending << app.observers.pop_left()
		if pending[0].kind != kind || pending[0].key != id { retained << pending.pop() }
		pending.clear()
	}
	app.observers = retained
}

pub fn (mut app App) focus_handle() FocusHandle {
	id := app.next_focus_id
	app.next_focus_id++
	owner := new_resource(id, unsafe { static_resource_release(no_release) })
	app.focus_handles[id] = owner.downgrade()
	return FocusHandle{ id: id, owner: owner }
}

pub fn (mut app App) release_dropped_focus_handles() {
	mut dropped := []u64{}
	for id in app.focus_handles.keys() { if !app.focus_handles[id].is_alive() { dropped << id } }
	if dropped.len == 0 { return }
	mut windows := []WindowHandle{}
	for id in app.windows_by_id.keys() {
		if app.windows_by_id[id].len > 0 {
			if focus := app.windows_by_id[id][0].focus {
				if focus in dropped { windows << app.windows_by_id[id][0].handle }
			}
		}
	}
	for id in dropped { app.focus_handles.delete(id) }
	for handle in windows {
		app.update_window(handle, fn (mut window Window, mut _ App) {
			window.focus = none
			window.operations << WindowOperation{ kind: .blur }
		}) or {}
	}
}

pub fn (app &App) ref_counts_drop_handle() []WeakEntity {
	mut handles := []WeakEntity{}
	for id in app.entities.keys() { handles << app.entities[id].handle.clone() }
	return handles
}

pub fn (app &App) leak_detector_snapshot() LeakDetectorSnapshot {
	return LeakDetectorSnapshot{ entities: app.entities.keys() }
}

pub fn (app &App) assert_no_new_leaks(snapshot &LeakDetectorSnapshot) {
	mut leaks := []string{}
	for id in app.entities.keys() {
		if id !in snapshot.entities && app.entities[id].handle.is_alive() {
			leaks << '${id}: ${app.entities[id].handle.type_id}'
		}
	}
	assert leaks.len == 0, 'new entity handles remain alive: ${leaks.join(', ')}'
}

pub fn (mut app App) detect_accessed_entities(callback fn (mut App)) []u64 {
	lock app.access_tracker {
		app.access_tracker.scopes << []u64{}
	}
	callback(mut app)
	lock app.access_tracker {
		return app.access_tracker.scopes.pop()
	}
}

pub fn (app &App) record_entity_access(id u64) {
	lock app.access_tracker {
		for index in 0 .. app.access_tracker.scopes.len {
			if id !in app.access_tracker.scopes[index] { app.access_tracker.scopes[index] << id }
		}
	}
}

pub fn (mut app App) record_entities_accessed(window WindowHandle, entities &[]u64) {
	previous := app.tracked_entities[window.id] or { []u64{} }
	for entity in previous {
		if entity in app.window_invalidators_by_entity {
			app.window_invalidators_by_entity[entity] = app.window_invalidators_by_entity[entity].filter(it != window.id)
		}
	}
	for entity_ref in entities {
		entity := *entity_ref
		if window.id !in app.window_invalidators_by_entity[entity] {
			app.window_invalidators_by_entity[entity] << window.id
		}
		app.current_window_by_entity[entity] = window.id
	}
	app.tracked_entities[window.id] = entities.clone()
}

pub fn (app &App) is_read_without_view(entity_id u64) bool {
	for window_id, entities in app.tracked_entities {
		if entity_id !in entities { continue }
		if window_id !in app.windows_by_id || app.windows_by_id[window_id].len == 0 { return true }
		if entity_id !in app.windows_by_id[window_id][0].rendered_views { return true }
	}
	return false
}

pub fn (mut app App) notify(entity_id u64) {
	mut live := []u64{}
	for id in app.window_invalidators_by_entity[entity_id] {
		if entity_id in app.tracked_entities[id] { live << id }
	}
	// An old invalidator entry alone does not mean a window still renders this entity.
	if live.len == 0 {
		app.push_effect(Effect{ kind: .notify, emitter: entity_id })
	} else {
		for id in live {
			if id in app.windows_by_id && app.windows_by_id[id].len > 0 {
				app.windows_by_id[id][0].dirty = true
				app.windows_by_id[id][0].operations << WindowOperation{ kind: .invalidate_view, entity_id: entity_id }
			} else {
				app.platform.request(.invalidate_view, [], [], [id, entity_id], false, 0)
			}
		}
	}
}
