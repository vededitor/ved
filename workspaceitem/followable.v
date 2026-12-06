// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

pub struct FollowableItemHandle implements IClone, Drop {
pub mut:
	item ItemHandle @[required]
}

pub fn (handle &FollowableItemHandle) clone() FollowableItemHandle {
	return FollowableItemHandle{ item: handle.item.clone() }
}

@[markused]
pub fn (mut handle FollowableItemHandle) drop() { handle.item.drop() }

pub fn (handle &ItemHandle) to_followable_item_handle(cx &App) []FollowableItemHandle {
	if !cx.host().registry_followable(handle.type_id()) { return []FollowableItemHandle{} }
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	api := &guard.get().values[0]
	if api is FollowableItem { return [FollowableItemHandle{ item: handle.clone() }] }
	return []FollowableItemHandle{}
}

pub fn (handle &FollowableItemHandle) remote_id(workspace_id u64, _window &Window, cx &App) ?ViewId {
	mut guard := read_recover(&handle.item.owner.get().value)
	defer { guard.drop() }
	api := &guard.get().values[0]
	if api is FollowableItem {
		if id := api.remote_id() { return id }
	}
	if peer_id := cx.host().client_peer_id(workspace_id) {
		return ViewId{ creator: CollaboratorId{ kind: .peer_id, peer_id: peer_id }, id: handle.item.item_id() }
	}
	return none
}

pub struct WeakFollowableItemHandle implements IClone, Drop {
mut:
	item WeakItemHandle @[required]
}

pub fn (handle &FollowableItemHandle) downgrade() WeakFollowableItemHandle {
	return WeakFollowableItemHandle{ item: handle.item.downgrade_item() }
}

pub fn (weak &WeakFollowableItemHandle) clone() WeakFollowableItemHandle {
	return WeakFollowableItemHandle{ item: weak.item.clone() }
}

pub fn (weak &WeakFollowableItemHandle) upgrade() ?FollowableItemHandle {
	if item := weak.item.upgrade() { return FollowableItemHandle{ item: item } }
	return none
}

@[markused]
pub fn (mut weak WeakFollowableItemHandle) drop() { weak.item.drop() }

pub fn (handle &FollowableItemHandle) set_leader_id(leader ?CollaboratorId, window &Window, cx &App) {
	mut guard := write_recover(&handle.item.owner.get().value)
	mut context := cx.for_item(&handle.item)
	defer {
		context.drop()
		guard.drop()
	}
	mut boxed := unsafe { guard.get() }
	mut api := &boxed.values[0]
	if mut api is FollowableItem { api.set_leader_id(leader, window, &context) }
}

pub fn (handle &FollowableItemHandle) to_state_proto(window &Window, cx &App) []ProtocolValue {
	mut guard := write_recover(&handle.item.owner.get().value)
	mut context := cx.for_item(&handle.item)
	defer {
		context.drop()
		guard.drop()
	}
	mut boxed := unsafe { guard.get() }
	mut api := &boxed.values[0]
	if mut api is FollowableItem { return api.to_state_proto(window, &context) }
	return []ProtocolValue{}
}

pub fn (handle &FollowableItemHandle) add_event_to_update_proto(event &Event, mut update UpdateSlot, window &Window, cx &App) bool {
	if event.type_id() != handle.item.event_type_id() { return false }
	mut guard := write_recover(&handle.item.owner.get().value)
	mut context := cx.for_item(&handle.item)
	defer {
		context.drop()
		guard.drop()
	}
	mut boxed := unsafe { guard.get() }
	mut api := &boxed.values[0]
	if mut api is FollowableItem {
		return api.add_event_to_update_proto(event, mut update, window, &context)
	}
	return false
}

pub fn (handle &FollowableItemHandle) to_follow_event(event &Event) ?FollowEvent {
	if event.type_id() != handle.item.event_type_id() { return none }
	mut guard := read_recover(&handle.item.owner.get().value)
	defer { guard.drop() }
	api := &guard.get().values[0]
	if api is FollowableItem { return api.to_follow_event(event) }
	return none
}

pub fn (handle &FollowableItemHandle) apply_update_proto(project &Entity, message ProtocolValue, window &Window, cx &App) Task {
	mut guard := write_recover(&handle.item.owner.get().value)
	mut context := cx.for_item(&handle.item)
	defer {
		context.drop()
		guard.drop()
	}
	mut boxed := unsafe { guard.get() }
	mut api := &boxed.values[0]
	if mut api is FollowableItem {
		return api.apply_update_proto(project, message, window, &context)
	}
	drop_owned(message)
	return failed_task(error('registered item does not implement FollowableItem'))
}

pub fn (handle &FollowableItemHandle) is_project_item(window &Window, cx &App) bool {
	mut guard := read_recover(&handle.item.owner.get().value)
	defer { guard.drop() }
	api := &guard.get().values[0]
	if api is FollowableItem { return api.is_project_item(window, cx) }
	return false
}

pub fn (handle &FollowableItemHandle) dedup(existing &FollowableItemHandle, window &Window, cx &App) ?Dedup {
	if existing.item.type_id() != handle.item.type_id() { return none }
	mut guard := read_recover(&handle.item.owner.get().value)
	mut other := read_recover(&existing.item.owner.get().value)
	defer {
		other.drop()
		guard.drop()
	}
	api := &guard.get().values[0]
	if api is FollowableItem { return api.dedup(&other.get().values[0], window, cx) }
	return none
}

pub fn (handle &FollowableItemHandle) update_agent_location(location Anchor, window &Window, cx &App) {
	mut guard := write_recover(&handle.item.owner.get().value)
	mut context := cx.for_item(&handle.item)
	defer {
		context.drop()
		guard.drop()
	}
	mut boxed := unsafe { guard.get() }
	mut api := &boxed.values[0]
	if mut api is FollowableItem { api.update_agent_location(location, window, &context) }
}
