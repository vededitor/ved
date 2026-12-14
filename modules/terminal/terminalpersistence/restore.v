// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpersistence

// Moving the task transfers its serialized tree and all async captures. run()
// consumes it exactly once; dropping an unrun task releases every capture.
pub struct PanelRestore implements Owned {
	runtime      Runtime    @[required]
	workspace    WeakNative @[required]
	project      Native     @[required]
	panel        WeakNative @[required]
	workspace_id i64
	serialized   SerializedTerminalPanel
}

pub fn deserialize_terminal_panel(workspace WeakNative, project Native, database_id i64,
	serialized_panel SerializedTerminalPanel, terminal_panel WeakNative, runtime Runtime) PanelRestore {
	return PanelRestore{
		runtime:      runtime
		workspace:    workspace
		project:      project
		workspace_id: database_id
		serialized:   serialized_panel
		panel:        terminal_panel
	}
}

pub fn (task PanelRestore) run() !uint {
	defer { drop_owned(task) }
	if task.serialized.items.kind == .no_splits {
		items := deserialize_terminal_views(task.workspace_id, &task.project, &task.workspace,
			&task.serialized.items.item_ids, &task.runtime)
		restored := uint(items.len)
		panel := task.panel.upgrade() or {
			drop_owned(items)
			return error('terminal panel was released')
		}
		defer { drop_owned(panel) }
		task.runtime.api().begin_panel_update(panel.id()) or {
			drop_owned(items)
			return err
		}
		defer { task.runtime.api().end_panel_update(panel.id()) }
		pane := adopt(&task.runtime, .pane, task.runtime.api().panel_active_pane(panel.id()))
		defer { drop_owned(pane) }
		task.runtime.api().begin_pane_update(pane.id()) or {
			drop_owned(items)
			return err
		}
		defer { task.runtime.api().end_pane_update(pane.id()) }
		populate_pane_items(&pane, items, task.serialized.active_item_id, &task.runtime)
		return restored
	}
	restored := RestoredBatch{
		values: deserialize_pane_group(&task.workspace, &task.project,
			&task.panel, task.workspace_id, &task.serialized.items.group, &task.runtime)
	}
	defer { drop_owned(restored) }
	return finish_panel_restore(&task, &restored.values)
}

// Keep the recursive owner in the calling scope while this helper borrows it.
// The caller releases it on both successful and failed panel updates.
fn finish_panel_restore(task &PanelRestore, restored &[]RestoredGroup) !uint {
	if restored.len == 0 { return 0 }
	panel := task.panel.upgrade() or { return error('terminal panel was released') }
	defer { drop_owned(panel) }
	task.runtime.api().begin_panel_update(panel.id())!
	defer { task.runtime.api().end_panel_update(panel.id()) }
	mut interim := []Native{}
	mut focused := []Native{}
	for id in task.runtime.api().panel_panes(panel.id()) {
		pane := adopt(&task.runtime, .pane, id)
		snapshot := task.runtime.api().pane_snapshot(pane.id())
		if snapshot.items.len == 0 {
			drop_owned(pane)
			continue
		}
		if focused.len == 0 && snapshot.focused { focused << pane.clone() }
		interim << pane
	}
	mut panes := []Native{}
	restored[0].member.collect_panes(mut panes)
	assert panes.len > 0
	active := if restored[0].active.len > 0 {
		restored[0].active[0].clone()
	} else {
		panes[0].clone()
	}
	task.runtime.api().replace_center(panel.id(), &restored[0].member, active.id())
	mut count := uint(0)
	for i in 0 .. panes.len {
		count += uint(task.runtime.api().pane_snapshot(panes[i].id()).items.len)
	}
	for i in 0 .. interim.len {
		task.runtime.api().split_right(panel.id(), active.id(), interim[i].id())
	}
	if focused.len > 0 { task.runtime.api().set_active_pane(panel.id(), focused[0].id()) }
	drop_owned(active)
	drop_owned(panes)
	drop_owned(interim)
	drop_owned(focused)
	return count
}

fn populate_pane_items(pane &Native, items []Native, active_item ?u64, runtime &Runtime) {
	snapshot := runtime.api().pane_snapshot(pane.id())
	interim_active := if snapshot.items.len > 0 { snapshot.active_item } else { ?u64(none) }
	mut active_index := ?uint(none)
	mut input := NativeOwners{ values: items }
	input.values.reverse_in_place()
	mut index := uint(snapshot.items.len)
	for input.values.len > 0 {
		item := input.values.pop()
		id := runtime.api().item_id(item.id())
		if selected := active_item {
			if id == selected { active_index = index }
		}
		runtime.api().add_item(pane.id(), item.id(), false, false)
		index++
	}
	drop_owned(input)
	if id := interim_active {
		if selected := runtime.api().index_for_item(pane.id(), id) {
			runtime.api().activate_item(pane.id(), selected, false, false)
		}
	} else if selected := active_index {
		runtime.api().activate_item(pane.id(), selected, false, false)
	}
}

struct RestoredGroup implements Owned {
	member Member
	active []Native
}

struct NativeOwners implements Owned, Drop {
mut:
	values []Native
}

fn (mut owners NativeOwners) drop() {
	for owners.values.len > 0 {
		value := owners.values.pop()
		drop_owned(value)
	}
	unsafe { owners.values.free() }
}

// An explicit owner keeps recursive result storage intact while the panel
// update borrows it, then drains every retained native lease on all exits.
struct RestoredBatch implements Owned, Drop {
mut:
	values []RestoredGroup
}

fn (mut batch RestoredBatch) drop() {
	for batch.values.len > 0 {
		value := batch.values.pop()
		drop_owned(value)
	}
	unsafe { batch.values.free() }
}

fn deserialize_pane_group(workspace &WeakNative, project &Native, panel &WeakNative, workspace_id i64,
	serialized &SerializedPaneGroup, runtime &Runtime) []RestoredGroup {
	if serialized.kind == .group {
		mut active := []Native{}
		mut members := []Member{}
		for i in 0 .. serialized.children.len {
			restored := deserialize_pane_group(workspace, project, panel, workspace_id, &serialized.children[i], runtime)
			if restored.len == 0 { continue }
			if active.len == 0 && restored[0].active.len > 0 {
				active << restored[0].active[0].clone()
			}
			members << restored[0].member.clone()
			defer { drop_owned(restored) }
		}
		if members.len == 0 { return []RestoredGroup{} }
		if members.len == 1 { return [RestoredGroup{ member: members.pop(), active: active }] }
		return [RestoredGroup{ member: member_axis(serialized.axis.axis, members, copy_flexes(serialized)), active: active }]
	}
	pane := create_terminal_pane(workspace, project, panel, runtime) or {
		message := err.msg()
		runtime.api().log_error(&message)
		return []RestoredGroup{}
	}
	new_items := deserialize_terminal_views(workspace_id, project, workspace, &serialized.pane.children, runtime)
	items := populate_restored(&pane, new_items, &serialized.pane, runtime) or { -1 }
	// Avoid blank panes in splits
	if items == 0 { fill_blank_pane(&pane, workspace, project, workspace_id, runtime) }
	mut active := []Native{}
	if serialized.pane.active { active << pane.clone() }
	return [RestoredGroup{ member: member_pane(pane), active: active }]
}

fn create_terminal_pane(workspace &WeakNative, project &Native, weak_panel &WeakNative, runtime &Runtime) !Native {
	panel := weak_panel.upgrade() or { return error('terminal panel was released') }
	defer { drop_owned(panel) }
	runtime.api().begin_panel_update(panel.id())!
	defer { runtime.api().end_panel_update(panel.id()) }
	active := adopt(runtime, .pane, runtime.api().panel_active_pane(panel.id()))
	zoomed := runtime.api().pane_snapshot(active.id()).zoomed
	return adopt(runtime, .pane, runtime.api().new_terminal_pane(workspace.id(), project.id(), zoomed))
}

fn populate_restored(pane &Native, items []Native, serialized &SerializedPane, runtime &Runtime) !int {
	runtime.api().begin_pane_update(pane.id()) or {
		drop_owned(items)
		return err
	}
	defer { runtime.api().end_pane_update(pane.id()) }
	populate_pane_items(pane, items, serialized.active_item, runtime)
	count := runtime.api().pane_snapshot(pane.id()).items.len
	runtime.api().set_pinned_count(pane.id(), if serialized.pinned_count < uint(count) {
		serialized.pinned_count
	} else {
		uint(count)
	})
	return count
}

fn fill_blank_pane(pane &Native, workspace &WeakNative, project &Native, workspace_id i64, runtime &Runtime) {
	cwd := runtime.api().default_working_directory(workspace.id()) or { Paths{} }
	job := adopt(runtime, .job, runtime.api().start_shell(project.id(), &cwd))
	id := runtime.api().await_shell(job.id()) or {
		message := err.msg()
		runtime.api().log_error(&message)
		return
	}
	terminal := adopt(runtime, .terminal, id)
	runtime.api().begin_pane_update(pane.id()) or { return }
	defer { runtime.api().end_pane_update(pane.id()) }
	weak_project := project.downgrade()
	item := adopt(runtime, .item, runtime.api().new_terminal_view(terminal.id(), workspace.id(), workspace_id, weak_project.id()))
	runtime.api().add_item(pane.id(), item.id(), true, false)
}

struct TerminalOutcome implements Owned {
	items      []Native
	failed     bool
	error_text string
}

fn deserialize_terminal_views(workspace_id i64, project &Native, workspace &WeakNative, item_ids &[]u64, runtime &Runtime) []Native {
	mut jobs := NativeOwners{}
	// Start the whole batch before awaiting any result: join_all preserves input
	// order while the native executor runs all these jobs concurrently.
	for item_id in item_ids {
		id := runtime.api().start_terminal(project.id(), workspace.id(), workspace_id, item_id) or { continue }
		jobs.values << adopt(runtime, .job, id)
	}
	jobs.values.reverse_in_place()
	mut outcomes := []TerminalOutcome{}
	for jobs.values.len > 0 {
		job := jobs.values.pop()
		id := runtime.api().await_terminal(job.id()) or {
			outcomes << TerminalOutcome{ failed: true, error_text: err.msg() }
			continue
		}
		outcomes << TerminalOutcome{ items: [adopt(runtime, .item, id)] }
	}
	drop_owned(jobs)
	mut items := []Native{}
	// join_all resolves before filter_map logs failed results.
	settled := outcomes
	defer { drop_owned(settled) }
	for i in 0 .. settled.len {
		outcome := &settled[i]
		if outcome.failed {
			runtime.api().log_error(&outcome.error_text)
		} else {
			items << outcome.items[0].clone()
		}
	}
	return items
}
