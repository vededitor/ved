// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

// Native Entity<T> leases are explicit: capturing metadata does not acquire
// another Arc reference. Source Entity::clone corresponds to retain(mut cx).
pub fn (entity &NativeEntitySnapshot) clone() NativeEntitySnapshot {
	return NativeEntitySnapshot{
		id:          entity.id
		type_key:    entity.type_key.clone()
		type_name:   entity.type_name.clone()
		alive:       entity.alive
		owned_lease: false
	}
}

pub fn (entity &NativeEntitySnapshot) retain(mut cx App) NativeEntitySnapshot {
	cx.emit(HostEffect{ kind: 'entity.retain', entity_id: entity.id })
	return NativeEntitySnapshot{
		id:          entity.id
		type_key:    entity.type_key.clone()
		type_name:   entity.type_name.clone()
		alive:       entity.alive
		owned_lease: true
	}
}

pub fn (mut entity NativeEntitySnapshot) release(mut cx App) {
	if !entity.owned_lease { return }
	cx.emit(HostEffect{ kind: 'entity.release', entity_id: entity.id })
	entity.owned_lease = false
}
