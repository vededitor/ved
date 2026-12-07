// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpersistence

// Moving the task transfers its serialized tree and all async captures. run()
// consumes it exactly once; dropping an unrun task releases every capture.
pub struct PanelRestore implements Owned {
	runtime Runtime @[required]
	workspace WeakNative @[required]
	project Native @[required]
	panel WeakNative @[required]
	workspace_id i64
	serialized SerializedTerminalPanel
}

pub fn deserialize_terminal_panel(workspace WeakNative, project Native, database_id i64,
	serialized_panel SerializedTerminalPanel, terminal_panel WeakNative, runtime Runtime) PanelRestore {
	return PanelRestore{runtime: runtime, workspace: workspace, project: project, workspace_id: database_id,
		serialized: serialized_panel, panel: terminal_panel}
}

pub fn (task PanelRestore) run() !uint {
	if task.serialized.items.kind == .no_splits {
		items := deserialize_terminal_views(task.workspace_id, &task.project, &task.workspace,
			&task.serialized.items.item_ids, &task.runtime)
		restored := uint(items.len)
		panel := task.panel.upgrade() or { return error('terminal panel was released') }
		task.runtime.api().begin_panel_update(panel.id())!
		defer { task.runtime.api().end_panel_update(panel.id()) }
		pane := adopt(&task.runtime, .pane, task.runtime.api().panel_active_pane(panel.id()))
		task.runtime.api().begin_pane_update(pane.id())!
		defer { task.runtime.api().end_pane_update(pane.id()) }
		populate_pane_items(&pane, items, task.serialized.active_item_id, &task.runtime)
		return restored
	}
	restored := deserialize_pane_group(&task.workspace, &task.project, &task.panel, task.workspace_id,
		&task.serialized.items.group, &task.runtime)
	if restored.len == 0 { return 0 }
	result := &restored[0]
	panel := task.panel.upgrade() or { return error('terminal panel was released') }
	task.runtime.api().begin_panel_update(panel.id())!
	defer { task.runtime.api().end_panel_update(panel.id()) }
	mut interim := []Native{}
	mut focused := []Native{}
	for id in task.runtime.api().panel_panes(panel.id()) {
		pane := adopt(&task.runtime, .pane, id)
		snapshot := task.runtime.api().pane_snapshot(pane.id())
		if snapshot.items.len == 0 { continue }
		if focused.len == 0 && snapshot.focused { focused << pane.clone() }
		interim << pane
	}
	mut panes := []Native{}
	result.member.collect_panes(mut panes)
	assert panes.len > 0
	active := if result.active.len > 0 { result.active[0].clone() } else { panes[0].clone() }
	task.runtime.api().replace_center(panel.id(), &result.member, active.id())
	mut count := uint(0)
	for pane in panes { count += uint(task.runtime.api().pane_snapshot(pane.id()).items.len) }
	for pane in interim { task.runtime.api().split_right(panel.id(), active.id(), pane.id()) }
	if focused.len > 0 { task.runtime.api().set_active_pane(panel.id(), focused[0].id()) }
	return count
}

fn populate_pane_items(pane &Native, items []Native, active_item ?u64, runtime &Runtime) {
	snapshot := runtime.api().pane_snapshot(pane.id())
	interim_active := if snapshot.items.len > 0 { snapshot.active_item } else { ?u64(none) }
	mut active_index := ?uint(none)
	mut input := items
	input.reverse_in_place()
	mut index := uint(snapshot.items.len)
	for input.len > 0 {
		item := input.pop()
		id := runtime.api().item_id(item.id())
		if selected := active_item {
			if id == selected { active_index = index }
		}
		runtime.api().add_item(pane.id(), item.id(), false, false)
		index++
	}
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

fn deserialize_pane_group(workspace &WeakNative, project &Native, panel &WeakNative, workspace_id i64,
	serialized &SerializedPaneGroup, runtime &Runtime) []RestoredGroup {
	if serialized.kind == .group {
		mut active := []Native{}
		mut members := []Member{}
		for child in serialized.children {
			restored := deserialize_pane_group(workspace, project, panel, workspace_id, &child, runtime)
			if restored.len == 0 { continue }
			result := &restored[0]
			if active.len == 0 && result.active.len > 0 { active << result.active[0].clone() }
			members << result.member.clone()
		}
		if members.len == 0 { return []RestoredGroup{} }
		if members.len == 1 { return [RestoredGroup{member: members.pop(), active: active}] }
		return [RestoredGroup{member: member_axis(serialized.axis.axis, members, copy_flexes(serialized)), active: active}]
	}
	pane := create_terminal_pane(workspace, project, panel, runtime) or {
		message := err.msg(); runtime.api().log_error(&message)
		return []RestoredGroup{}
	}
	new_items := deserialize_terminal_views(workspace_id, project, workspace, &serialized.pane.children, runtime)
	items := populate_restored(&pane, new_items, &serialized.pane, runtime) or { -1 }
	// Avoid blank panes in splits
	if items == 0 { fill_blank_pane(&pane, workspace, project, workspace_id, runtime) }
	mut active := []Native{}
	if serialized.pane.active { active << pane.clone() }
	return [RestoredGroup{member: member_pane(pane), active: active}]
}

fn create_terminal_pane(workspace &WeakNative, project &Native, weak_panel &WeakNative, runtime &Runtime) !Native {
	panel := weak_panel.upgrade() or { return error('terminal panel was released') }
	runtime.api().begin_panel_update(panel.id())!
	defer { runtime.api().end_panel_update(panel.id()) }
	active := adopt(runtime, .pane, runtime.api().panel_active_pane(panel.id()))
	zoomed := runtime.api().pane_snapshot(active.id()).zoomed
	return adopt(runtime, .pane, runtime.api().new_terminal_pane(workspace.id(), project.id(), zoomed))
}

fn populate_restored(pane &Native, items []Native, serialized &SerializedPane, runtime &Runtime) !int {
	runtime.api().begin_pane_update(pane.id())!
	defer { runtime.api().end_pane_update(pane.id()) }
	populate_pane_items(pane, items, serialized.active_item, runtime)
	count := runtime.api().pane_snapshot(pane.id()).items.len
	runtime.api().set_pinned_count(pane.id(), if serialized.pinned_count < uint(count) { serialized.pinned_count } else { uint(count) })
	return count
}

fn fill_blank_pane(pane &Native, workspace &WeakNative, project &Native, workspace_id i64, runtime &Runtime) {
	cwd := runtime.api().default_working_directory(workspace.id()) or { Paths{} }
	job := adopt(runtime, .job, runtime.api().start_shell(project.id(), &cwd))
	id := runtime.api().await_shell(job.id()) or { message := err.msg(); runtime.api().log_error(&message); return }
	terminal := adopt(runtime, .terminal, id)
	runtime.api().begin_pane_update(pane.id()) or { return }
	defer { runtime.api().end_pane_update(pane.id()) }
	weak_project := project.downgrade()
	item := adopt(runtime, .item, runtime.api().new_terminal_view(terminal.id(), workspace.id(), workspace_id, weak_project.id()))
	runtime.api().add_item(pane.id(), item.id(), true, false)
}

struct TerminalOutcome implements Owned {
	items []Native
	failed bool
	error_text string
}

fn deserialize_terminal_views(workspace_id i64, project &Native, workspace &WeakNative, item_ids &[]u64, runtime &Runtime) []Native {
	mut jobs := []Native{}
	// Start the whole batch before awaiting any result: join_all preserves input
	// order while the native executor runs all these jobs concurrently.
	for item_id in item_ids {
		id := runtime.api().start_terminal(project.id(), workspace.id(), workspace_id, item_id) or { continue }
		jobs << adopt(runtime, .job, id)
	}
	jobs.reverse_in_place()
	mut outcomes := []TerminalOutcome{}
	for jobs.len > 0 {
		job := jobs.pop()
		id := runtime.api().await_terminal(job.id()) or {
			outcomes << TerminalOutcome{failed: true, error_text: err.msg()}
			continue
		}
		outcomes << TerminalOutcome{items: [adopt(runtime, .item, id)]}
	}
	mut items := []Native{}
	// join_all resolves before filter_map logs failed results.
	for outcome in outcomes {
		if outcome.failed { runtime.api().log_error(&outcome.error_text) }
		else { items << outcome.items[0].clone() }
	}
	return items
}
