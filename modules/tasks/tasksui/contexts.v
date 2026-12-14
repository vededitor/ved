// SPDX-License-Identifier: GPL-3.0-or-later
module tasksui

import sync.arc
import modules.tasks.taskmodal as modal

pub struct ContextsTask implements Drop {
pub mut:
	ready bool
mut:
	editor_wait []arc.Arc[modal.NativeHandle]
	active_item_worktree ?u64
	active_worktree ?u64
	paths map[u64]modal.Path
	location []modal.Location
	lsp_sources []arc.Arc[modal.NativeHandle]
	selection []arc.Arc[modal.NativeHandle]
	result []arc.Arc[modal.TaskContexts]
	dropped bool
}
pub fn is_visible_directory(worktree &WorktreeInfo) bool {
	return worktree.visible && worktree.root_entry_present && worktree.root_is_directory
}
pub fn task_contexts(workspace &modal.NativeHandle, mut host Host) ContextsTask {
	snapshot := host.workspace_snapshot(workspace)
	mut worktree_indices := map[u64]int{}
	for index, worktree in snapshot.worktrees { worktree_indices[worktree.id] = index }
	mut item_id := u64(0)
	mut has_item_worktree := false
	has_project_path := snapshot.active_item_worktree != none
	if id := snapshot.active_item_worktree {
		if index := worktree_indices[id] { if is_visible_directory(&snapshot.worktrees[index]) { item_id = id; has_item_worktree = true } }
	}
	mut active_id := item_id
	mut has_active_worktree := has_item_worktree
	if !has_active_worktree {
		for id in snapshot.visible_worktree_order {
			if index := worktree_indices[id] { if is_visible_directory(&snapshot.worktrees[index]) { active_id = id; has_active_worktree = true; break } }
		}
	}
	mut work := ContextsTask{active_item_worktree: if has_item_worktree { ?u64(item_id) } else { ?u64(none) }, active_worktree: if has_active_worktree { ?u64(active_id) } else { ?u64(none) }}
	// A single-file/invisible worktree contributes no directory context, but its
	// editor must still provide file variables such as ZED_FILE.
	if has_project_path && snapshot.active_editor.len > 0 {
		editor := &snapshot.active_editor[0]
		work.editor_wait << host.begin_editor_context(editor.clone())
		if location := editor_location(editor.get().id, mut host) { work.location << location }
		work.lsp_sources = host.editor_lsp_sources(editor.get().id, false, false)
		latest := host.editor_snapshot(editor.get().id)
		if anchor := host.anchor_to_buffer_anchor(latest.snapshot.get().id, latest.selection_head.get()) { work.selection << anchor }
	}
	for worktree in snapshot.worktrees { if is_visible_directory(&worktree) { work.paths[worktree.id] = worktree.abs_path.clone() } }
	return work
}
fn editor_location(editor_id u64, mut host Host) ?modal.Location {
	snapshot := host.editor_snapshot(editor_id)
	if position := host.point_to_buffer_offset(snapshot.snapshot.get().id, snapshot.selection_head.get()) {
		anchor := host.anchor_before(position.snapshot.get().id, position.offset)
		if buffer := host.buffer_for_remote_id(snapshot.multi_buffer.get().id, position.remote_id) {
			return modal.Location{buffer: buffer, start: anchor.clone(), end: anchor}
		}
	}
	return none
}
pub fn (mut work ContextsTask) poll(mut host Host) bool {
	if work.ready { return true }
	mut editor_contexts := []modal.TaskContext{}
	if work.editor_wait.len > 0 {
		result := host.poll_editor_context(work.editor_wait[0].get().id)
		if !result.ready { return false }
		modal.release_handles(mut work.editor_wait)
		editor_contexts = result.contexts
	}
	mut contexts := modal.TaskContexts{lsp_sources: work.lsp_sources, latest_selection: work.selection}
	work.lsp_sources = []arc.Arc[modal.NativeHandle]{}; work.selection = []arc.Arc[modal.NativeHandle]{}
	if editor_contexts.len > 0 {
		mut context := editor_contexts.pop()
		if work.active_item_worktree == none {
			if id := work.active_worktree { if id in work.paths { use_project_root_for_external_item(mut context, unsafe { &work.paths[id] }, mut host) } }
		}
		contexts.active_item << modal.ItemContext{worktree_id: work.active_item_worktree, location: work.location, context: context}
		work.location = []modal.Location{}
	}
	if id := work.active_worktree {
		if id in work.paths { contexts.active_worktree << modal.WorktreeContext{id: id, context: worktree_context(unsafe { &work.paths[id] }, mut host)}; work.paths.delete(id) }
	} else if work.paths.len == 1 {
		for id, path in work.paths { contexts.active_worktree << modal.WorktreeContext{id: id, context: worktree_context(&path, mut host)} }
		work.paths.clear()
	}
	for id, path in work.paths { contexts.other_worktrees << modal.WorktreeContext{id: id, context: worktree_context(&path, mut host)} }
	work.paths.clear()
	work.result << arc.new(contexts)
	work.ready = true
	return true
}
pub fn (mut work ContextsTask) take_result() ?arc.Arc[modal.TaskContexts] {
	if !work.ready || work.result.len == 0 { return none }
	return work.result.pop()
}

// Outside visible directory worktrees, preserve exactly the file-derived
// variables. Relative paths, repository/language-derived values and the old
// project environment belong to another cwd and must be discarded.
pub fn use_project_root_for_external_item(mut context modal.TaskContext, project_root &modal.Path, mut host Host) {
	keys := context.task_variables.keys()
	for key in keys {
		if key !in ['ZED_FILE', 'ZED_FILENAME', 'ZED_STEM', 'ZED_DIRNAME', 'ZED_ROW', 'ZED_COLUMN', 'ZED_SELECTED_TEXT', 'ZED_SYMBOL', 'ZED_RUNNABLE_SYMBOL', 'ZED_LANGUAGE'] { context.task_variables.delete(key) }
	}
	context.task_variables['ZED_WORKTREE_ROOT'] = host.path_to_string_lossy(project_root)
	context.cwd = [project_root.clone()]
	context.project_env.clear()
}
pub fn worktree_context(path &modal.Path, mut host Host) modal.TaskContext {
	return modal.TaskContext{cwd: [path.clone()], task_variables: {'ZED_WORKTREE_ROOT': host.path_to_string_lossy(path)}}
}
@[markused]
fn (mut work ContextsTask) drop() {
	if work.dropped { return }; work.dropped = true
	modal.release_handles(mut work.editor_wait); modal.release_handles(mut work.lsp_sources); modal.release_handles(mut work.selection)
	for work.location.len > 0 { value := work.location.pop(); drop_owned(value) }
	for work.result.len > 0 { value := work.result.pop(); drop_owned(value) }
	unsafe { work.paths.free(); work.editor_wait.free(); work.location.free(); work.lsp_sources.free(); work.selection.free(); work.result.free() }
}
