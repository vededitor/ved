// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

import sync.arc

pub enum EntityKind {
	item
	pane
	workspace
	project
	buffer
	focus
	navigation_history
	subscription
	task
	searchable
	custom_view
}

// Native callbacks are transferred to the GPUI adapter. It must retain them
// only until their subscription/task is released, and invoke release observers
// at the final native entity release. Event callbacks cannot reenter the same
// item while its read/update guard is active.
// Scope-owned registrations/jobs are canceled when that workspace is released;
// detached tasks run to completion and log errors like detach_and_log_err.
pub interface RawEventCallback {
	fire(event &Event, window &Window, cx &App)
}

pub interface FocusCallback {
	fire(window &Window, cx &App)
}

pub interface DeferredCallback {
	fire(window &Window, cx &App)
}

pub interface ReleaseHandler {
	fire(cx &App)
}

pub interface ReleaseObserver {
mut:
	fire(window &Window, cx &App)
}

pub interface Job {
mut:
	poll(window &Window, cx &App) !bool
}

pub interface Host {
	release_entity(kind EntityKind, id u64)
	release_host()
	register_item_events(item_id u64, scope u64, callback RawEventCallback) u64
	register_focus_out(focus_id u64, scope u64, callback FocusCallback)
	register_release(item_id u64, scope u64, callback ReleaseObserver) u64
	detach_subscription(subscription Entity)
	defer_callback(scope u64, callback DeferredCallback)
	spawn(scope u64, job Job) u64
	detach_task(task Task)
	poll_task(id u64) !TaskPoll
	background_spawn(task Task) Task
	timer(milliseconds u64) Task
	nav_history_for_item(pane_id u64, item_id u64) Entity
	registry_followable(type_id u64) bool
	registry_serializable(type_id u64) bool
	enqueue_serialization(workspace_id u64, item SerializableItemHandle) !
	workspace_project(workspace_id u64) Entity
	client_peer_id(workspace_id u64) ?u64
	leader_for_pane(workspace_id u64, pane_id u64) ?CollaboratorId
	unfollow(workspace_id u64, leader CollaboratorId, window &Window)
	update_followers(workspace_id u64, is_project_item bool, update FollowerUpdate, window &Window)
	update_item_dirty_state(workspace_id u64, item &ItemHandle, window &Window)
	close_item(pane_id u64, item_id u64, window &Window) Task
	remove_item_history(pane_id u64, item_id u64)
	emit_change_item_title(pane_id u64)
	notify_pane(pane_id u64)
	active_pane_id(workspace_id u64) ?u64
	active_item_id(pane_id u64) ?u64
	active_item_path_changed(workspace_id u64, changed bool, window &Window)
	handle_item_edit(pane_id u64, item_id u64)
	autosave_item(item &ItemHandle, project Entity, window &Window) Task
	contains_focused(focus_id u64, window &Window) bool
	has_active_modal(workspace_id u64, window &Window) bool
	flush_deferred_saves(workspace &Workspace, window &Window, cx &App)
	serialize_workspace(workspace_id u64, window &Window)
	buffer_capability(buffer_id u64) Capability
	set_buffer_capability(buffer_id u64, capability Capability)
	refresh_window(window &Window)
	focus(focus_id u64, window &Window)
	dispatch_action(action Action, window &Window)
	log_error(message &string)
}

pub struct Runtime implements Drop {
mut:
	apis []Host
}

pub fn runtime(api Host) arc.Arc[Runtime] { return arc.new(Runtime{ apis: [api] }) }

pub fn (runtime &'a Runtime) host['a]() &'a Host { return &runtime.apis[0] }

@[markused]
pub fn (mut runtime Runtime) drop() {
	for runtime.apis.len > 0 {
		api := runtime.apis.pop()
		api.release_host()
		drop_owned(api)
	}
	runtime.apis = []Host{}
}

struct EntityLease implements Drop {
	id      u64
	kind    EntityKind
	type_id u64
mut:
	runtime  arc.Arc[Runtime] @[required]
	released bool
}

@[markused]
fn (mut lease EntityLease) drop() {
	if lease.released { return }
	lease.released = true
	lease.runtime.get().host().release_entity(lease.kind, lease.id)
	lease.runtime.drop()
}

pub struct Entity implements IClone, Drop {
mut:
	owner arc.Arc[EntityLease] @[required]
}

pub fn own_entity(runtime &arc.Arc[Runtime], kind EntityKind, id u64, type_id u64) Entity {
	return Entity{ owner: arc.new(EntityLease{ runtime: runtime.clone(), kind: kind, id: id, type_id: type_id }) }
}

pub fn (entity &Entity) clone() Entity { return Entity{ owner: entity.owner.clone() } }

pub fn (entity &Entity) id() u64 { return entity.owner.get().id }

pub fn (entity &Entity) kind() EntityKind { return entity.owner.get().kind }

pub fn (entity &Entity) type_id() u64 { return entity.owner.get().type_id }

pub fn (entity &'a Entity) host['a]() &'a Host { return entity.owner.get().runtime.get().host() }

pub fn (entity &Entity) strong_count() u64 { return entity.owner.strong_count() }

@[markused]
pub fn (mut entity Entity) drop() { entity.owner.drop() }

pub struct WeakEntity implements IClone, Drop {
	id_value u64
mut:
	owner arc.Weak[EntityLease] @[required]
}

pub fn (entity &Entity) downgrade() WeakEntity {
	return WeakEntity{ id_value: entity.id(), owner: entity.owner.downgrade() }
}

pub fn (weak &WeakEntity) clone() WeakEntity {
	return WeakEntity{ id_value: weak.id_value, owner: weak.owner.clone() }
}

pub fn (weak &WeakEntity) id() u64 { return weak.id_value }

pub fn (weak &WeakEntity) upgrade() ?Entity {
	if owner := weak.owner.upgrade() { return Entity{ owner: owner } }
	return none
}

@[markused]
pub fn (mut weak WeakEntity) drop() { weak.owner.drop() }

struct ItemBox implements Drop {
mut:
	values []Item
}

@[markused]
fn (mut boxed ItemBox) drop() {
	for boxed.values.len > 0 {
		value := boxed.values.pop()
		drop_owned(value)
	}
	boxed.values = []Item{}
}

struct ItemCore implements Drop {
mut:
	entity        Entity @[required]
	event_type_id u64
	value         SharedCell[ItemBox]
}

@[markused]
fn (mut core ItemCore) drop() {
	core.value.drop()
	core.entity.drop()
}

pub struct ItemHandle implements IClone, Drop {
mut:
	owner arc.Arc[ItemCore] @[required]
}

pub fn own_item(entity Entity, event_type_id u64, item Item) ItemHandle {
	return ItemHandle{ owner: arc.new(ItemCore{ entity: entity, event_type_id: event_type_id, value: shared_cell(ItemBox{ values: [item] }) }) }
}

pub fn (handle &ItemHandle) clone() ItemHandle { return ItemHandle{ owner: handle.owner.clone() } }

pub fn (handle &ItemHandle) boxed_clone() ItemHandle { return handle.clone() }

pub fn (handle &ItemHandle) item_id() u64 { return handle.owner.get().entity.id() }

pub fn (handle &ItemHandle) type_id() u64 { return handle.owner.get().entity.type_id() }

pub fn (handle &ItemHandle) event_type_id() u64 { return handle.owner.get().event_type_id }

pub fn (handle &ItemHandle) strong_count() u64 { return handle.owner.strong_count() }

@[markused]
pub fn (mut handle ItemHandle) drop() { handle.owner.drop() }

pub struct WeakItemHandle implements IClone, Drop {
	id_value u64
mut:
	owner arc.Weak[ItemCore] @[required]
}

pub fn (handle &ItemHandle) downgrade_item() WeakItemHandle {
	return WeakItemHandle{ id_value: handle.item_id(), owner: handle.owner.downgrade() }
}

pub fn (weak &WeakItemHandle) id() u64 { return weak.id_value }

pub fn (weak &WeakItemHandle) clone() WeakItemHandle {
	return WeakItemHandle{ id_value: weak.id_value, owner: weak.owner.clone() }
}

pub fn (weak &WeakItemHandle) boxed_clone() WeakItemHandle { return weak.clone() }

pub fn (weak &WeakItemHandle) upgrade() ?ItemHandle {
	if owner := weak.owner.upgrade() { return ItemHandle{ owner: owner } }
	return none
}

@[markused]
pub fn (mut weak WeakItemHandle) drop() { weak.owner.drop() }

pub struct AnyView implements IClone {
pub:
	item ItemHandle @[required]
}

pub struct AnyEntity implements IClone {
pub:
	entity Entity @[required]
	item   []ItemHandle
}

pub fn (handle &ItemHandle) to_any_view() AnyView { return AnyView{ item: handle.clone() } }

pub fn (handle &ItemHandle) to_any_entity() AnyEntity {
	return AnyEntity{ entity: handle.owner.get().entity.clone(), item: [handle.clone()] }
}

pub fn (view &AnyView) downcast(type_id u64) ?ItemHandle {
	if view.item.type_id() == type_id { return view.item.clone() }
	return none
}

pub fn (entity &AnyEntity) downcast(type_id u64) ?AnyEntity {
	if entity.entity.type_id() == type_id { return entity.clone() }
	return none
}

pub fn item_into_any_view(value ItemHandle) AnyView {
	mut holders := [value]
	view := holders[0].to_any_view()
	holders = []ItemHandle{}
	return view
}

pub fn item_ref_to_any_view(value &ItemHandle) AnyView { return value.to_any_view() }

fn log_error(error_value IError, cx &App) {
	message := error_value.msg().clone()
	cx.host().log_error(&message)
	drop_owned(error_value)
}
