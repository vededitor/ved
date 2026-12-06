// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

import sync.arc

struct PaneBinding {
	item_id u64
mut:
	pane WeakEntity @[required]
}

struct WorkspaceData implements Drop {
mut:
	bindings            []PaneBinding
	deferred_save_items []WeakItemHandle
}

@[markused]
fn (mut data WorkspaceData) drop() {
	for data.bindings.len > 0 {
		mut binding := data.bindings.pop()
		binding.pane.drop()
	}
	data.bindings = []PaneBinding{}
	for data.deferred_save_items.len > 0 {
		mut item := data.deferred_save_items.pop()
		item.drop()
	}
	data.deferred_save_items = []WeakItemHandle{}
}

struct WorkspaceCore implements Drop {
mut:
	entity Entity @[required]
	data   SharedCell[WorkspaceData]
}

@[markused]
fn (mut core WorkspaceCore) drop() {
	core.data.drop()
	core.entity.drop()
}

pub struct Workspace implements IClone, Drop {
mut:
	owner arc.Arc[WorkspaceCore] @[required]
}

pub fn own_workspace(entity Entity) Workspace {
	return Workspace{ owner: arc.new(WorkspaceCore{ entity: entity, data: shared_cell(WorkspaceData{}) }) }
}

pub fn (workspace &Workspace) id() u64 { return workspace.owner.get().entity.id() }

pub fn (workspace &Workspace) clone() Workspace {
	return Workspace{ owner: workspace.owner.clone() }
}

@[markused]
pub fn (mut workspace Workspace) drop() { workspace.owner.drop() }

pub struct WeakWorkspace implements IClone, Drop {
mut:
	owner arc.Weak[WorkspaceCore] @[required]
}

pub fn (workspace &Workspace) downgrade() WeakWorkspace {
	return WeakWorkspace{ owner: workspace.owner.downgrade() }
}

pub fn (weak &WeakWorkspace) clone() WeakWorkspace {
	return WeakWorkspace{ owner: weak.owner.clone() }
}

pub fn (weak &WeakWorkspace) upgrade() ?Workspace {
	if owner := weak.owner.upgrade() { return Workspace{ owner: owner } }
	return none
}

@[markused]
pub fn (mut weak WeakWorkspace) drop() { weak.owner.drop() }

fn (workspace &Workspace) insert_pane(item_id u64, pane &Entity) []WeakEntity {
	mut guard := write_recover(&workspace.owner.get().data)
	defer { guard.drop() }
	mut data := unsafe { guard.get() }
	for i in 0 .. data.bindings.len {
		if data.bindings[i].item_id == item_id {
			old := data.bindings[i].pane.clone()
			data.bindings[i].pane.drop()
			data.bindings[i].pane = pane.downgrade()
			return [old]
		}
	}
	data.bindings << PaneBinding{ item_id: item_id, pane: pane.downgrade() }
	return []WeakEntity{}
}

pub fn (workspace &Workspace) pane_for_item(item_id u64) ?Entity {
	mut guard := read_recover(&workspace.owner.get().data)
	defer { guard.drop() }
	for binding in guard.get().bindings {
		if binding.item_id == item_id { return binding.pane.upgrade() }
	}
	return none
}

fn (workspace &Workspace) remove_item(item_id u64) {
	mut guard := write_recover(&workspace.owner.get().data)
	defer { guard.drop() }
	mut data := unsafe { guard.get() }
	for i in 0 .. data.bindings.len {
		if data.bindings[i].item_id == item_id {
			data.bindings[i].pane.drop()
			data.bindings.delete(i)
			return
		}
	}
}

fn (workspace &Workspace) defer_save(item &ItemHandle) {
	mut guard := write_recover(&workspace.owner.get().data)
	defer { guard.drop() }
	mut data := unsafe { guard.get() }
	data.deferred_save_items << item.downgrade_item()
}

pub fn (workspace &Workspace) take_deferred_saves() []WeakItemHandle {
	mut guard := write_recover(&workspace.owner.get().data)
	defer { guard.drop() }
	mut data := unsafe { guard.get() }
	mut items := []WeakItemHandle{}
	for data.deferred_save_items.len > 0 { items << data.deferred_save_items.pop() }
	data.deferred_save_items = []WeakItemHandle{}
	items.reverse_in_place()
	return items
}

pub fn (workspace &Workspace) deferred_save_count() int {
	mut guard := read_recover(&workspace.owner.get().data)
	defer { guard.drop() }
	return guard.get().deferred_save_items.len
}

pub fn (handle &ItemHandle) added_to_pane(workspace &Workspace, pane &Entity, window &Window, cx &App) {
	history := cx.host().nav_history_for_item(pane.id(), handle.item_id())
	{
		mut guard := write_recover(&handle.owner.get().value)
		mut context := cx.for_item(handle)
		mut boxed := unsafe { guard.get() }
		boxed.values[0].set_nav_history(history, window, &context)
		boxed.values[0].added_to_workspace(workspace, window, &context)
		context.drop()
		guard.drop()
	}
	mut serializable := handle.to_serializable_item_handle(cx)
	if serializable.len > 0 {
		value := serializable[0].clone()
		cx.host().enqueue_serialization(workspace.id(), value) or { log_error(err, cx) }
	}
	serializable = []SerializableItemHandle{}
	mut old := workspace.insert_pane(handle.item_id(), pane)
	is_first := old.len == 0
	mut changed := is_first
	if old.len > 0 {
		if live := old[0].upgrade() {
			mut previous := live
			changed = previous.id() != pane.id()
			previous.drop()
		}
	}
	old = []WeakEntity{}
	if changed {
		mut guard := write_recover(&handle.owner.get().value)
		mut context := cx.for_item(handle)
		mut boxed := unsafe { guard.get() }
		boxed.values[0].pane_changed(pane.id(), &context)
		context.drop()
		guard.drop()
	}
	if is_first {
		mut pending := shared_cell(PendingUpdate{})
		mut worker := []Entity{}
		mut followable := handle.to_followable_item_handle(cx)
		if followable.len > 0 {
			project_item := followable[0].is_project_item(window, cx)
			id := cx.host().spawn(workspace.id(), FollowerJob{ workspace: workspace.downgrade(), item: followable[0].downgrade(), pending: pending.clone(), is_project_item: project_item })
			worker << own_entity(&cx.runtime, .task, id, 0)
		}
		followable = []FollowableItemHandle{}
		events := cx.host().register_item_events(handle.item_id(), workspace.id(), PaneEventCallback{ workspace: workspace.downgrade(), item: handle.downgrade_item(), state: shared_cell(EventState{ pending: pending.clone() }) })
		pending.drop()
		mut focus := handle.item_focus_handle(cx)
		cx.host().register_focus_out(focus.id(), workspace.id(), PaneFocusCallback{ workspace: workspace.downgrade(), item: handle.downgrade_item() })
		focus.drop()
		cx.host().update_item_dirty_state(workspace.id(), handle, window)
		release := cx.host().register_release(handle.item_id(), workspace.id(), PaneReleaseObserver{ workspace: workspace.downgrade(), item_id: handle.item_id(), subscriptions: [own_entity(&cx.runtime, .subscription, events, 0)], workers: worker })
		cx.host().detach_subscription(own_entity(&cx.runtime, .subscription, release, 0))
	}
	cx.host().defer_callback(workspace.id(), SerializeWorkspaceCallback{ workspace: workspace.downgrade() })
}
