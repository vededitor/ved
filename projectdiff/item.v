// SPDX-License-Identifier: GPL-3.0-or-later
module projectdiff

pub fn focus_handle(view &ProjectDiff, host &Host) !NativeHandle {
	return host.diff_resource(&view.diff, .focus)
}

pub fn tab_icon() string { return 'GitBranch:Muted' }

pub fn to_item_events(event &EditorEvent, host &Host) ![]ItemEvent {
	return host.to_item_events(event)
}

pub fn deactivated(view &ProjectDiff, host &Host) ! {
	host.diff_operation(&view.diff, DiffOperation{ kind: .deactivated })!
}

pub fn navigate(view &ProjectDiff, data NativeHandle, host &Host) !bool {
	return host.navigate(&view.diff, data)
}

pub fn tab_tooltip_text() string { return tab_content_text(0) }

pub fn tab_content_text(_ int) string { return 'Uncommitted Changes'.to_owned() }

pub fn telemetry_event_text() string { return 'Project Diff Opened' }

pub fn as_searchable(view &ProjectDiff, host &Host) !NativeHandle {
	return editor(view, host)
}

pub fn for_each_project_item(view &ProjectDiff, host &Host, visit fn (u64, &NativeHandle)) ! {
	items := host.project_items(&view.diff)!
	for item in items {
		visit(item.entity_id, &item.owner)
	}
}

pub fn active_project_path(view &ProjectDiff, host &Host) ![]ProjectPath {
	paths := host.active_project_path(&view.diff)!
	assert paths.len <= 1
	return paths
}

pub fn set_nav_history(view &ProjectDiff, history NativeHandle, host &Host) ! {
	host.diff_operation(&view.diff, DiffOperation{ kind: .set_nav_history, owners: [history] })!
}

pub fn can_split() bool { return true }

// The source returns an already-ready Task<Option<Entity<ProjectDiff>>>.
pub fn clone_on_split(view &ProjectDiff, host &Host) ![]ProjectDiff {
	if workspace := view.workspace.upgrade() {
		copy := new_project_diff(view.project.clone(), workspace, host)!
		return [copy]
	}
	return []ProjectDiff{}
}

pub fn is_dirty(view &ProjectDiff, host &Host) !bool {
	snapshot := host.diff_snapshot(&view.diff)!
	return snapshot.dirty
}

pub fn has_conflict(view &ProjectDiff, host &Host) !bool {
	snapshot := host.diff_snapshot(&view.diff)!
	return snapshot.conflict
}

pub fn can_save() bool { return true }

pub fn save(view &ProjectDiff, options SaveOptions, project NativeHandle, host &Host) !Task {
	return host.save(&view.diff, options, project)
}

pub fn save_as(_ NativeHandle, _ ProjectPath) !Task {
	panic('unreachable: ProjectDiff::save_as')
}

pub fn reload(view &ProjectDiff, project NativeHandle, host &Host) !Task {
	return host.reload(&view.diff, project)
}

pub fn act_as_type(view &ProjectDiff, kind ActAsType, host &Host) ![]NativeHandle {
	match kind {
		.project_diff { return [view.identity.clone()] }
		.editor { return [host.diff_resource(&view.diff, .editor)!] }
		.splittable_editor { return [editor(view, host)!] }
		.diff_buffer_list { return [host.diff_resource(&view.diff, .diff_buffer_list)!] }
		.other { return []NativeHandle{} }
	}
}

pub fn added_to_workspace(view &ProjectDiff, workspace &NativeHandle, host &Host) ! {
	host.diff_operation(&view.diff, DiffOperation{
		kind: .added_to_workspace
		owners: [workspace.clone()]
	})!
}

pub fn render(view &ProjectDiff) ItemRender {
	return ItemRender{ full_size: true, child: view.diff.clone() }
}

pub fn serialized_item_kind() string { return 'ProjectDiff' }

pub fn cleanup(_ u64, _ []u64) Task { return Task{ ready: true } }

pub struct DeserializeTask implements Owned {
	project NativeHandle
	workspace WeakHandle
}

// Moving the captures into a task preserves window.spawn(async move ...).
// The host schedules complete_deserialize on its window executor.
pub fn deserialize(project NativeHandle, workspace WeakHandle) DeserializeTask {
	return DeserializeTask{ project: project, workspace: workspace }
}

pub fn complete_deserialize(task DeserializeTask, host &Host) !ProjectDiff {
	branch_diff := host.create_diff_buffer_list(&task.project, DiffBase{ kind: .head })!
	workspace := task.workspace.upgrade() or { return error('workspace gone') }
	return new_impl(branch_diff, task.project.clone(), workspace, host)
}

pub fn serialize() ?Task { return Task{ ready: true } }

pub fn should_serialize(_ &EditorEvent) bool { return false }
