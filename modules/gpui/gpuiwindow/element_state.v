// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub struct ElementStateKey implements IClone {
pub mut:
	global_id string
	type_name string
}

fn element_state_key(id &GlobalElementId, type_name string) string {
	return json2.encode(ElementStateKey{ global_id: id.key(), type_name: type_name })
}

pub fn (frame &Frame) element_state(key string) ?ElementStateBox {
	if value := frame.element_states[key] { return value.clone() }
	return none
}

// Move a box from the current frame first, then the previous one. Only its key
// is retained in the access log; Frame.finish performs the cross-frame transfer.
pub fn (mut window Window) take_element_state(id &GlobalElementId, type_name string) (string, ?ElementStateBox) {
	key := element_state_key(id, type_name)
	window.next_frame.accessed_element_states << key.clone()
	if state := window.next_frame.element_state(key) {
		window.next_frame.element_states.delete(key)
		return key, state
	}
	if state := window.rendered_frame.element_state(key) {
		window.rendered_frame.element_states.delete(key)
		return key, state
	}
	return key, none
}

pub fn (mut window Window) insert_element_state(key string, state ElementStateBox) ?ElementStateBox {
	previous := window.next_frame.element_state(key)
	window.next_frame.element_states[key.clone()] = state.clone()
	return previous
}

// Plain payloads are freed by V. A retained native box runs its real destructor
// through the ordered host effect; entity-only boxes release their Arc lease.
pub fn drop_element_state(state ElementStateBox, mut cx App) {
	if native_id := state.native_id {
		cx.emit(HostEffect{ kind: 'element_state.drop', entity_id: native_id, payload: json2.encode(state.clone()) })
	} else if entity_id := state.entity_id {
		cx.emit(HostEffect{ kind: 'entity.release', entity_id: entity_id })
	}
}

// The extra availability bit corresponds to Option<S> inside the Rust box;
// an existing box with an empty inner value produces the source reentry error.
pub fn (mut window Window) with_element_state(id &GlobalElementId, type_name string, callback StateCallback, mut cx App) !string {
	window.invalidator.debug_assert_paint_or_prepaint(&cx)
	key := element_state_key(id, type_name)
	_, previous := window.take_element_state(id, type_name)
	mut callback_state := ?ElementStateBox(none)
	if value := previous {
		callback_state = value.clone()
		if value.type_name != type_name {
			return error('invalid element state type for id, requested ${type_name}, actual: ${value.type_name}')
		}
		if !value.available {
			return error('reentrant call to with_element_state for the same state type and element id')
		}
	}
	result, updated := callback(callback_state, mut window, mut cx)!
	if updated.type_name != type_name {
		return error('element state callback returned ${updated.type_name}, expected ${type_name}')
	}
	if previous_value := window.insert_element_state(key, updated) {
		drop_element_state(previous_value, mut cx)
	}
	return result
}

// has_id distinguishes no identifier from an identifier whose state has never
// been initialized, preserving both options in Option<Option<S>>.
pub fn (mut window Window) with_optional_element_state(id ?GlobalElementId, type_name string, callback OptionalStateCallback, mut cx App) !string {
	window.invalidator.debug_assert_paint_or_prepaint(&cx)
	if global_id := id {
		key := element_state_key(&global_id, type_name)
		_, previous := window.take_element_state(&global_id, type_name)
		mut callback_state := ?ElementStateBox(none)
		if old := previous {
			callback_state = old.clone()
			if old.type_name != type_name || !old.available {
				return error('invalid or reentrant element state')
			}
		}
		result, updated := callback(OptionalStateInput{ has_id: true, state: callback_state }, mut window, mut cx)!
		state := updated or { return error('you must return some state when you pass some element id') }
		if state.type_name != type_name {
			return error('element state callback returned an incompatible type')
		}
		if previous_value := window.insert_element_state(key, state) {
			drop_element_state(previous_value, mut cx)
		}
		return result
	}
	result, state := callback(OptionalStateInput{}, mut window, mut cx)!
	if cx.core.debug_assertions {
		assert state == none, 'you must not return an element state when passing None for the global id'
	}
	if discarded := state { drop_element_state(discarded, mut cx) }
	return result
}

pub struct KeyedStateObserver {
pub mut:
	state_entity u64
	view_entity  u64
}

// The native entity registry owns the detached subscription; the notify
// closure is translated here and is invoked by the host's observation event.
pub fn observe_keyed_state(state &EntityValue, current_view u64, mut cx App) {
	cx.render.keyed_state_observers << KeyedStateObserver{ state_entity: state.id, view_entity: current_view }
	cx.emit(HostEffect{ kind: 'entity.observe_keyed_state.detach', entity_id: state.id, ids: [current_view] })
}

pub fn (mut cx App) keyed_state_changed(entity u64) {
	observers := cx.render.keyed_state_observers.clone()
	for observer in observers {
		if observer.state_entity == entity {
			cx.emit(HostEffect{ kind: 'entity.notify', entity_id: observer.view_entity })
		}
	}
}

pub struct EntityValue implements Owned {
pub mut:
	id          u64
	type_name   string
	payload     string
	owned_lease bool = true
}

// Native entity snapshots do not create Arc leases. Explicit retain is the
// source Entity::clone operation, and release is its corresponding Drop.
pub fn (entity &EntityValue) clone() EntityValue {
	return EntityValue{ id: entity.id, type_name: entity.type_name.clone(), payload: entity.payload.clone(), owned_lease: false }
}

pub fn (entity &EntityValue) retain(mut cx App) EntityValue {
	cx.emit(HostEffect{ kind: 'entity.retain', entity_id: entity.id })
	return EntityValue{ id: entity.id, type_name: entity.type_name.clone(), payload: entity.payload.clone(), owned_lease: true }
}

pub fn (mut entity EntityValue) release(mut cx App) {
	if !entity.owned_lease { return }
	cx.emit(HostEffect{ kind: 'entity.release', entity_id: entity.id })
	entity.owned_lease = false
}

pub fn (mut window Window) use_keyed_state(key ElementId, type_name string, init StateInitializer, mut cx App) !EntityValue {
	window.invalidator.debug_assert_paint_or_prepaint(&cx)
	current_view := window.current_view(&cx)
	window.render.element_id_stack.push(key)
	defer { window.render.element_id_stack.pop() }
	id := window.render.element_id_stack.global_id()
	state_type := 'Entity<${type_name}>'
	state_key, previous := window.take_element_state(&id, state_type)
	if value := previous {
		if value.type_name != state_type || !value.available {
			return error('invalid or reentrant keyed state')
		}
		entity := value.entity_id or { return error('keyed state does not hold an entity') }
		snapshot := EntityValue{ id: entity, type_name: type_name, payload: value.payload.clone(), owned_lease: false }
		result := snapshot.retain(mut cx)
		if previous_value := window.insert_element_state(state_key, value) {
			drop_element_state(previous_value, mut cx)
		}
		return result
	}
	// App::new owns the native entity allocation and Context<S>. Its actual
	// adapter invokes init within that context, rather than initializing a
	// detached value first or inventing an entity ID after the fact.
	create := cx.render.create_state_entity or { return error('native App.new state entity callback is unavailable') }
	result := create(type_name, init, mut window, mut cx)!
	observe_keyed_state(&result, current_view, mut cx)
	// One native entity reference remains in the frame's box; the original
	// owned result is returned to the caller as the source cloned Entity.
	cx.emit(HostEffect{ kind: 'entity.retain', entity_id: result.id })
	if previous_value := window.insert_element_state(state_key, ElementStateBox{ type_name: state_type, payload: result.payload.clone(), entity_id: result.id }) {
		drop_element_state(previous_value, mut cx)
	}
	return result
}

// V receives the caller's location explicitly. Callers rendering repeated
// children should supply their own unique key through use_keyed_state instead.
pub fn (mut window Window) use_state(location CodeLocation, type_name string, init StateInitializer, mut cx App) !EntityValue {
	return window.use_keyed_state(ElementId{ kind: .code_location, location: location }, type_name, init, mut cx)!
}

pub struct AssetSource implements IClone {
pub mut:
	type_name string
	payload   string
}

pub struct AssetResult implements IClone {
pub mut:
	output     ?ElementStateBox
	pending_id ?u64
}

// The external asset entry shares one in-flight load and records the current
// view as a user. A pending result stays None until the real loader completes.
pub fn (mut window Window) use_asset(source AssetSource, mut cx App) !AssetResult {
	result := cx.native_value[AssetResult](HostRequest{ kind: 'asset_entry.use_by', entity_id: window.current_view(&cx), payload: json2.encode(source) })!
	return result
}

pub fn (mut window Window) get_asset(source AssetSource, mut cx App) !AssetResult {
	result := cx.native_value[AssetResult](HostRequest{ kind: 'app.fetch_asset', payload: json2.encode(source) })!
	return result
}
