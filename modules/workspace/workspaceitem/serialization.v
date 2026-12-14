// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

pub struct SerializableItemHandle implements IClone, Drop {
mut:
	item ItemHandle @[required]
}

pub fn (handle &SerializableItemHandle) clone() SerializableItemHandle {
	return SerializableItemHandle{ item: handle.item.clone() }
}

@[markused]
pub fn (mut handle SerializableItemHandle) drop() { handle.item.drop() }

pub fn (handle &ItemHandle) to_serializable_item_handle(cx &App) []SerializableItemHandle {
	if !cx.host().registry_serializable(handle.type_id()) { return []SerializableItemHandle{} }
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	api := &guard.get().values[0]
	if api is SerializableItem { return [SerializableItemHandle{ item: handle.clone() }] }
	return []SerializableItemHandle{}
}

pub fn (handle &SerializableItemHandle) serialized_item_kind() string {
	mut guard := read_recover(&handle.item.owner.get().value)
	defer { guard.drop() }
	api := &guard.get().values[0]
	if api is SerializableItem { return api.serialized_item_kind() }
	panic('registered item does not implement SerializableItem')
}

pub fn (handle &SerializableItemHandle) serialize(workspace &Workspace, closing bool, cx &App) []Task {
	mut guard := write_recover(&handle.item.owner.get().value)
	mut context := cx.for_item(&handle.item)
	defer {
		context.drop()
		guard.drop()
	}
	mut boxed := unsafe { guard.get() }
	mut api := &boxed.values[0]
	if mut api is SerializableItem {
		return api.serialize(workspace, handle.item.item_id(), closing, &context)
	}
	return []Task{}
}

pub fn (handle &SerializableItemHandle) should_serialize(event &Event, _cx &App) bool {
	if event.type_id() != handle.item.event_type_id() { return false }
	mut guard := read_recover(&handle.item.owner.get().value)
	defer { guard.drop() }
	api := &guard.get().values[0]
	if api is SerializableItem { return api.should_serialize(event) }
	return false
}
