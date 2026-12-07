// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistencemodel

pub struct Member implements Owned {
pub:
	kind GroupKind
	axis Axis
	flexes ?[]f32
	panes []Native
	members []Member
}
fn (value &Member) clone() Member {
	mut panes := []Native{}; for index in 0 .. value.panes.len { panes << value.panes[index].clone() }
	mut members := []Member{}; for index in 0 .. value.members.len { members << value.members[index].clone() }
	mut flexes := ?[]f32(none); if values := value.flexes { flexes = values.clone() }
	return Member{kind: value.kind, axis: value.axis, flexes: flexes, panes: panes, members: members}
}
pub struct RestoredItem implements Owned {
pub:
	// Zero owners represent the source's None; one owner represents Some(item).
	values []Native
}
fn (item &RestoredItem) clone() RestoredItem {
	mut values := []Native{}; for index in 0 .. item.values.len { values << item.values[index].clone() }
	return RestoredItem{values: values}
}
pub struct RestoredGroup implements Owned {
pub:
	member Member
	active []Native
	items []RestoredItem
}

pub struct GroupRestore implements Owned {
	serialized SerializedPaneGroup
	project Native @[required]
	workspace WeakNative @[required]
	runtime Runtime @[required]
	workspace_id i64
}
pub fn (serialized SerializedPaneGroup) deserialize(project &Native, workspace_id i64,
	workspace WeakNative, context Runtime) GroupRestore {
	return GroupRestore{serialized: serialized, project: project.clone(), workspace_id: workspace_id,
		workspace: workspace, runtime: context}
}
pub fn (task GroupRestore) run() []RestoredGroup {
	defer { drop_owned(task) }
	return restore_group(&task.serialized, &task.project, task.workspace_id, &task.workspace, &task.runtime)
}

// The pane future borrows its source record for exactly the source lifetime.
// Native entity captures are independent Arc owners and may outlive the caller.
pub struct PaneRestore['a] implements Owned {
	serialized &'a SerializedPane @[required]
	project Native @[required]
	pane WeakNative @[required]
	workspace WeakNative @[required]
	runtime Runtime @[required]
	workspace_id i64
}
pub fn (serialized &'a SerializedPane) deserialize_to['a](project &Native, pane &WeakNative,
	workspace_id i64, workspace WeakNative, context Runtime) PaneRestore['a] {
	return PaneRestore['a]{serialized: serialized, project: project.clone(), pane: pane.clone(),
		workspace_id: workspace_id, workspace: workspace, runtime: context}
}
pub fn (task PaneRestore) run() ![]RestoredItem {
	defer { drop_owned(task) }
	return restore_pane(task.serialized, &task.project, &task.pane, task.workspace_id, &task.workspace, &task.runtime)
}

fn restore_group(serialized &SerializedPaneGroup, project &Native, workspace_id i64,
	workspace &WeakNative, context &Runtime) []RestoredGroup {
	if serialized.kind == .group {
		mut members := []Member{}
		mut items := []RestoredItem{}
		mut active := []Native{}
		for child_index in 0 .. serialized.children.len {
			result := restore_group(&serialized.children[child_index], project, workspace_id, workspace, context)
			if result.len == 0 { continue }
			members << result[0].member.clone()
			for index in 0 .. result[0].items.len { items << result[0].items[index].clone() }
			if active.len == 0 && result[0].active.len > 0 { active << result[0].active[0].clone() }
			defer { drop_owned(result) }
		}
		if members.len == 0 { return []RestoredGroup{} }
		if members.len == 1 { return [RestoredGroup{member: members.pop(), active: active, items: items}] }
		return [RestoredGroup{member: Member{kind: .group, axis: serialized.axis.axis,
			flexes: copy_flexes(serialized), members: members}, active: active, items: items}]
	}
	pane := create_pane(workspace, context) or { log_error(context, err.msg()); return []RestoredGroup{} }
	items := restore_pane(&serialized.pane, project, &pane, workspace_id, workspace, context) or {
		log_error(context, 'Could not deserialize pane): ${err.msg()}')
		return []RestoredGroup{}
	}
	count := read_pane_len(&pane, context) or { log_error(context, err.msg()); return []RestoredGroup{} }
	strong := pane.upgrade() or { return []RestoredGroup{} }
	if count != 0 {
		mut active := []Native{}
		if serialized.pane.active { active << strong.clone() }
		return [RestoredGroup{member: Member{kind: .pane, panes: [strong]}, active: active, items: items}]
	}
	remove_pane(workspace, &strong, context) or { log_error(context, err.msg()) }
	return []RestoredGroup{}
}

fn create_pane(workspace &WeakNative, context &Runtime) !WeakNative {
	owner := workspace.upgrade() or { return error('workspace was released') }
	context.api().begin_workspace_update(owner.id())!
	defer { context.api().end_workspace_update(owner.id()) }
	pane := adopt(context, .pane, context.api().add_pane(owner.id()))
	return pane.downgrade()
}
fn read_pane_len(pane &WeakNative, context &Runtime) !int {
	owner := pane.upgrade() or { return error('pane was released') }
	return context.api().pane_items_len(owner.id())
}
fn remove_pane(workspace &WeakNative, pane &Native, context &Runtime) ! {
	owner := workspace.upgrade() or { return error('workspace was released') }
	context.api().begin_workspace_update(owner.id())!
	defer { context.api().end_workspace_update(owner.id()) }
	context.api().force_remove_pane(owner.id(), pane.id())
}
fn log_error(context &Runtime, message string) { context.api().log_error(&message) }

struct ItemOutcome implements Owned { value RestoredItem failed bool message string }

fn restore_pane(serialized &SerializedPane, project &Native, pane &WeakNative, workspace_id i64,
	workspace &WeakNative, context &Runtime) ![]RestoredItem {
	mut jobs := []Native{}
	mut active_index := ?int(none)
	mut preview_index := ?int(none)
	for index in 0 .. serialized.children.len {
		item := &serialized.children[index]
		job := start_item(item, project, pane, workspace_id, workspace, context)!
		jobs << job
		if item.active { active_index = index }
		if item.preview { preview_index = index }
	}
	jobs.reverse_in_place()
	mut outcomes := []ItemOutcome{}
	for jobs.len > 0 {
		job := jobs.pop()
		id := context.api().await_item(job.id()) or {
			outcomes << ItemOutcome{failed: true, message: err.msg()}
			continue
		}
		outcomes << ItemOutcome{value: RestoredItem{values: [adopt(context, .item, id)]}}
	}
	mut items := []RestoredItem{}
	for index in 0 .. outcomes.len {
		if outcomes[index].failed { context.api().log_error(&outcomes[index].message) }
		items << outcomes[index].value.clone()
	}
	drop_owned(outcomes)
	// `items` keeps a `None` for every item that failed to deserialize, and those
	// are never added to the pane. Counting them would leave the pinned count
	// pointing past the pinned tabs and pin unpinned ones in their place. It's set
	// before adding the items so that `max_tabs` can't close the pinned ones.
	mut pinned := uint(0)
	for index in 0 .. items.len {
		if uint(index) >= serialized.pinned_count { break }
		if items[index].values.len > 0 { pinned++ }
	}
	set_pinned(pane, pinned, context)!
	for index in 0 .. items.len { if items[index].values.len > 0 { add_item_to_pane(pane, &items[index].values[0], context)! } }
	if index := active_index {
		if index < items.len && items[index].values.len > 0 { activate_restored_item(pane, &items[index].values[0], context)! }
	}
	if index := preview_index {
		if index < items.len && items[index].values.len > 0 { preview_restored_item(pane, &items[index].values[0], context)! }
	}
	return items
}

fn start_item(item &SerializedItem, project &Native, pane &WeakNative, workspace_id i64,
	workspace &WeakNative, context &Runtime) !Native {
	owner := pane.upgrade() or { return error('pane was released') }
	context.api().begin_pane_update(owner.id())!
	defer { context.api().end_pane_update(owner.id()) }
	return adopt(context, .job, context.api().start_item(item.kind.view(), project.id(), workspace.id(), workspace_id, item.item_id))
}
fn set_pinned(pane &WeakNative, count uint, context &Runtime) ! {
	owner := pane.upgrade() or { return error('pane was released') }
	context.api().begin_pane_update(owner.id())!
	defer { context.api().end_pane_update(owner.id()) }
	context.api().set_pinned_count(owner.id(), count)
}
fn add_item_to_pane(pane &WeakNative, item &Native, context &Runtime) ! {
	owner := pane.upgrade() or { return error('pane was released') }
	context.api().begin_pane_update(owner.id())!
	defer { context.api().end_pane_update(owner.id()) }
	context.api().add_item(owner.id(), item.id(), true, true)
}
fn activate_restored_item(pane &WeakNative, item &Native, context &Runtime) ! {
	owner := pane.upgrade() or { return error('pane was released') }
	context.api().begin_pane_update(owner.id())!
	defer { context.api().end_pane_update(owner.id()) }
	if index := context.api().index_for_item(owner.id(), context.api().item_id(item.id())) {
		context.api().activate_item(owner.id(), index, false, false)
	}
}
fn preview_restored_item(pane &WeakNative, item &Native, context &Runtime) ! {
	owner := pane.upgrade() or { return error('pane was released') }
	context.api().begin_pane_update(owner.id())!
	defer { context.api().end_pane_update(owner.id()) }
	context.api().set_preview_item_id(owner.id(), context.api().item_id(item.id()))
}
