// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepane

pub fn (mut pane Pane) close_active_item(action CloseActiveItem, mut window Window, mut cx Context) Task {
	if pane.item_list.len == 0 {
		if cx.settings.close_empty_window {
			cx.effect(Effect{ kind: .dispatch_action, action: Action{ name: 'workspace::CloseWindow' }, window_id: window.id })
		}
		return cx.ready(true)
	}
	if pane.is_tab_pinned(pane.active_index) && !action.close_pinned {
		for index in 0 .. pane.item_list.len {
			if !pane.is_tab_pinned(index) {
				pane.activate_item(index, false, false, mut window, mut cx)
				return cx.ready(true)
			}
		}
		// A pinned-only pane defers the search for an unpinned tab in other panes.
		cx.deferred << Deferred{ window_id: window.id, kind: .activate_other_unpinned, pane: WeakHandle{ id: pane.id }, workspace: pane.workspace, retained: [pane.handle.clone()] }
		return cx.ready(true)
	}
	return pane.close_item_by_id(pane.active_item_id(), action.save_intent or { SaveIntent.close }, window, mut cx)
}

pub fn (pane &Pane) close_item_by_id(id u64, intent SaveIntent, window &Window, mut cx Context) Task {
	return pane.close_items(intent, [id], window, mut cx)
}

pub fn (pane &Pane) close_items_for_project_path(path &ProjectPath, intent SaveIntent, close_pinned bool, window &Window, mut cx Context) Task {
	pinned := pane.pinned_item_ids()
	mut ids := []u64{}
	for item in pane.item_list {
		if item.single_file_project_path == ?ProjectPath(path.clone()) && (close_pinned || item.id !in pinned) {
			ids << item.id
		}
	}
	return pane.close_items(intent, ids, window, mut cx)
}

pub fn (mut pane Pane) close_other_items(action CloseOtherItems, target ?u64, window &Window, mut cx Context) Task {
	if pane.item_list.len == 0 { return cx.ready(true) }
	active := target or { pane.active_item_id() }
	pane.unpreview_item_if_preview(active, mut cx)
	pinned := pane.pinned_item_ids()
	ids := pane.item_list.filter(it.id != active && (action.close_pinned || it.id !in pinned)).map(it.id)
	return pane.close_items(action.save_intent or { SaveIntent.close }, ids, window, mut cx)
}

pub fn (pane &Pane) close_multibuffer_items(action CloseMultibufferItems, window &Window, mut cx Context) Task {
	if pane.item_list.len == 0 { return cx.ready(true) }
	pinned := pane.pinned_item_ids()
	ids := pane.multibuffer_item_ids().filter(action.close_pinned || it !in pinned)
	return pane.close_items(action.save_intent or { SaveIntent.close }, ids, window, mut cx)
}

pub fn (pane &Pane) close_clean_items(action CloseCleanItems, window &Window, mut cx Context) Task {
	if pane.item_list.len == 0 { return cx.ready(true) }
	pinned := pane.pinned_item_ids()
	ids := pane.clean_item_ids().filter(action.close_pinned || it !in pinned)
	return pane.close_items(.close, ids, window, mut cx)
}

pub fn (pane &Pane) close_items_to_the_left_by_id(id ?u64, action CloseItemsToTheLeft, window &Window, mut cx Context) Task {
	return pane.close_items_to_the_side_by_id(id, .left, action.close_pinned, window, mut cx)
}

pub fn (pane &Pane) close_items_to_the_right_by_id(id ?u64, action CloseItemsToTheRight, window &Window, mut cx Context) Task {
	return pane.close_items_to_the_side_by_id(id, .right, action.close_pinned, window, mut cx)
}

pub fn (pane &Pane) close_items_to_the_side_by_id(id ?u64, side Side, close_pinned bool, window &Window, mut cx Context) Task {
	if pane.item_list.len == 0 { return cx.ready(true) }
	item_id := id or { pane.active_item_id() }
	pinned := pane.pinned_item_ids()
	return pane.close_items(.close, pane.to_the_side_item_ids(item_id, side).filter(close_pinned || it !in pinned), window, mut cx)
}

pub fn (pane &Pane) close_all_items(action CloseAllItems, window &Window, mut cx Context) Task {
	if pane.item_list.len == 0 { return cx.ready(true) }
	pinned := pane.pinned_item_ids()
	return pane.close_items(action.save_intent or { SaveIntent.close }, pane.item_list.filter(action.close_pinned || it.id !in pinned).map(it.id), window, mut cx)
}

pub fn (mut pane Pane) close_items_on_item_open(mut window Window, mut cx Context) {
	pane.close_items_to_target_count(pane.max_tabs, false, mut window, mut cx)
}

pub fn (mut pane Pane) close_items_on_settings_change(mut window Window, mut cx Context) {
	mut target := ?int(none)
	if count := pane.max_tabs { target = count + 1 }
	// The active settings.json file stays open when the setting itself changes.
	pane.close_items_to_target_count(target, true, mut window, mut cx)
}

pub fn (mut pane Pane) close_items_to_target_count(target ?int, protect_active bool, mut window Window, mut cx Context) {
	count := target or { return }
	mut indexes := map[u64]int{}
	for index, item in pane.item_list { indexes[item.id] = index }
	mut length := pane.item_list.len
	mut closing := []int{}
	// Least-recently used clean, unpinned entries are removed first. Protection
	// may leave the pane above its nominal limit.
	for entry in pane.activation_entries {
		if length < count { break }
		index := indexes[entry.entity_id] or { continue }
		if protect_active && index == pane.active_index { continue }
		if pane.item_list[index].dirty || pane.is_tab_pinned(index) { continue }
		closing << index
		length--
	}
	closing.sort()
	closing.reverse_in_place()
	for index in closing { pane.remove_item_at(index, false, false, none, mut window, mut cx) }
}

pub fn skip_save_on_close(item &Item, workspace_items []Item) bool {
	mut dirty := item.project_items.filter(it.dirty).map(it.id)
	if dirty.len == 0 { return !(item.buffer_kind == .singleton && item.dirty) }
	for open in workspace_items {
		if open.id == item.id || open.buffer_kind != .singleton { continue }
		dirty = dirty.filter(it !in open.project_item_model_ids)
	}
	return dirty.len == 0
}

pub fn file_names_for_prompt(items []Item) string {
	mut names := []string{}
	for item in items {
		for project_item in item.project_items {
			if !project_item.dirty { continue }
			mut name := 'untitled'
			if path := project_item.path {
				if filename := file_name(path.path) { name = filename.clone() }
			}
			if name !in names { names << name.clone() }
		}
	}
	names.sort()
	if names.len > 6 { return names[..5].join('\n') + '\n.. and ${names.len - 5} more' }
	return names.join('\n')
}

pub enum ClosePhase {
	start
	bulk_prompt
	next_item
	saving
	save_error_prompt
}

pub struct CloseJob implements IClone {
pub mut:
	task        Task
	pane        WeakHandle
	workspace   WeakHandle
	project     Project
	items       []Item
	index       int
	save_intent SaveIntent
	phase       ClosePhase
	request_id  u64
	child       Task
	window_id   u64
}

fn close_item_before(left &Item, right &Item, active ?u64) bool {
	left_active := active == ?u64(left.id)
	right_active := active == ?u64(right.id)
	if left_active != right_active { return !left_active }
	if left.project_path == none { return false }
	if right.project_path == none { return true }
	l := left.project_path or { return false }
	r := right.project_path or { return true }
	if l.worktree_id != r.worktree_id { return l.worktree_id < r.worktree_id }
	return l.path < r.path
}

pub fn (pane &Pane) close_items(intent SaveIntent, close_ids []u64, window &Window, mut cx Context) Task {
	mut items := pane.item_list.filter(it.id in close_ids)
	mut active := ?u64(none)
	if item := pane.active_item() { active = item.id }
	// Stable insertion order implements the Rust (active, path.is_none(), path)
	// key, retaining deterministic order among untitled/multibuffer ties.
	for i in 1 .. items.len {
		mut index := i
		for index > 0 && close_item_before(items[index], items[index - 1], active) {
			item := items[index].clone()
			items[index] = items[index - 1].clone()
			items[index - 1] = item.clone()
			index--
		}
	}
	project := cx.project(pane.project.id) or { return cx.ready(true) }
	task := cx.new_task()
	cx.close_jobs[task.id] = CloseJob{ task: task, pane: WeakHandle{ id: pane.id }, workspace: pane.workspace, project: project.clone(), items: items.clone(), save_intent: intent, window_id: window.id }
	return task
}

fn (mut cx Context) finish_close(job &CloseJob) {
	cx.finish(job.task, true)
	cx.close_jobs.delete(job.task.id)
}

fn (mut cx Context) fail_close(job &CloseJob, message string) {
	cx.fail(job.task, message)
	cx.close_jobs.delete(job.task.id)
}

fn (mut cx Context) remove_closed_item(mut job CloseJob, should_close bool, mut window Window) {
	if should_close && window.alive {
		if mut pane := cx.pane(job.pane.id) {
			pane.remove_item(job.items[job.index].id, false, true, mut window, mut cx)
			cx.install_pane(pane)
		}
	}
	job.index++
	job.phase = .next_item
	job.child = Task{}
}

pub fn (mut cx Context) advance_closes(mut window Window) bool {
	mut progressed := false
	for id in cx.close_jobs.keys() {
		mut job := (cx.close_jobs[id] or { continue }).clone()
		if job.window_id != window.id { continue }
		match job.phase {
			.start {
				progressed = true
				_ := cx.workspace(job.workspace.id) or {
					cx.fail_close(job, 'Workspace was released')
					continue
				}
				workspace_items := cx.workspace_items(job.workspace.id)
				mut dirty := []Item{}
				for original in job.items {
					item := cx.upgrade_item(WeakHandle{ id: original.id }) or { original.clone() }
					if item.dirty && !skip_save_on_close(item, workspace_items) {
						dirty << item.clone()
					}
				}
				if job.save_intent == .close && dirty.len > 1 {
					_ := cx.pane(job.pane.id) or {
						cx.fail_close(job, 'Pane was released')
						continue
					}
					if !window.alive {
						cx.fail_close(job, 'Window was released')
						continue
					}
					job.request_id = cx.request(NativeRequest{
						operation: .prompt
						pane_id:   job.pane.id
						window_id: job.window_id
						message:   'Do you want to save changes to the following files?'
						detail:    file_names_for_prompt(dirty)
						choices:   [
							'Save all',
							'Discard all',
							'Cancel',
						]
					})
					job.phase = .bulk_prompt
				} else {
					job.phase = .next_item
				}
			}
			.bulk_prompt {
				reply := cx.take_reply(job.request_id) or { continue }
				progressed = true
				if answer := reply_choice(reply) {
					if answer == 0 {
						job.save_intent = .save_all
					} else if answer == 1 {
						job.save_intent = .skip
					} else if answer == 2 {
						cx.finish_close(job)
						continue
					}
				}
				job.phase = .next_item
			}
			.next_item {
				progressed = true
				if job.index >= job.items.len {
					if job.pane.id in cx.panes { cx.notify(job.pane.id) }
					cx.finish_close(job)
					continue
				}
				item := cx.upgrade_item(WeakHandle{ id: job.items[job.index].id }) or { job.items[job.index].clone() }
				mut should_save := true
				if job.save_intent == .close {
					_ := cx.workspace(job.workspace.id) or {
						cx.fail_close(job, 'Workspace was released')
						continue
					}
					should_save = !skip_save_on_close(item, cx.workspace_items(job.workspace.id))
				}
				if should_save {
					pane := cx.pane(job.pane.id) or {
						cx.finish_close(job)
						continue
					}
					job.child = save_item(job.project, pane.handle, item, job.save_intent, window, mut cx)
					job.phase = .saving
				} else {
					cx.remove_closed_item(mut job, true, mut window)
				}
			}
			.saving {
				result := cx.task_result(job.child) or { continue }
				progressed = true
				if result.ok {
					cx.remove_closed_item(mut job, result.value, mut window)
				} else {
					_ := cx.pane(job.pane.id) or {
						cx.fail_close(job, 'Pane was released')
						continue
					}
					if !window.alive {
						cx.fail_close(job, 'Window was released')
						continue
					}
					job.request_id = cx.request(NativeRequest{
						operation: .prompt
						pane_id:   job.pane.id
						window_id: job.window_id
						message:   'Unable to save file: ${result.error}'
						detail:    file_names_for_prompt([job.items[job.index]])
						choices:   [
							'Close Without Saving',
							'Cancel',
						]
					})
					job.phase = .save_error_prompt
				}
			}
			.save_error_prompt {
				reply := cx.take_reply(job.request_id) or { continue }
				progressed = true
				cx.remove_closed_item(mut job, reply_choice(reply) == ?int(0), mut window)
			}
		}
		cx.close_jobs[id] = job.clone()
	}
	return progressed
}

pub fn (mut pane Pane) take_active_item(mut window Window, mut cx Context) ?Item {
	item := pane.active_item() or { return none }
	pane.remove_item(item.id, false, false, mut window, mut cx)
	return item
}

pub fn (mut pane Pane) remove_item(id u64, activate bool, close_empty bool, mut window Window, mut cx Context) {
	index := pane.index_for_item_id(id) or { return }
	pane.remove_item_at(index, activate, close_empty, none, mut window, mut cx)
}

pub fn (mut pane Pane) remove_item_and_focus_on_pane(index int, activate bool, focus_on &StrongHandle, mut window Window, mut cx Context) {
	pane.remove_item_at(index, activate, true, focus_on.clone(), mut window, mut cx)
}

pub fn (mut pane Pane) remove_item_at(index int, activate bool, close_empty bool, focus_on ?StrongHandle, mut window Window, mut cx Context) {
	id := pane.item_list[index].id
	pane.activation_entries = pane.activation_entries.filter(it.entity_id != id)
	if pane.is_tab_pinned(index) { pane.pinned_tab_count-- }
	if index == pane.active_index {
		mut activate_index := int_max(int_min(index, pane.item_list.len) - 1, 0)
		match cx.settings.activate_on_close {
			.history {
				if pane.activation_entries.len > 0 {
					entry := pane.activation_entries.pop()
					if candidate := pane.index_for_item_id(entry.entity_id) {
						activate_index = candidate
					}
				}
			}
			.neighbour {
				if pane.activation_entries.len > 0 { pane.activation_entries.delete_last() }
				activate_index = if index + 1 < pane.item_list.len {
					index + 1
				} else {
					int_max(index - 1, 0)
				}
			}
			.left_neighbour {
				if pane.activation_entries.len > 0 { pane.activation_entries.delete_last() }
			}
		}
		should_activate := activate || pane.has_focus(window)
		if pane.item_list.len == 1 && should_activate {
			cx.focus(pane.focus, pane.id, mut window)
		} else {
			pane.activate_item(activate_index, should_activate, should_activate, mut window, mut cx)
		}
	}
	item := pane.item_list[index].clone()
	pane.item_list.delete(index)
	cx.emit(pane.id, Event{ kind: .removed_item, item: item.clone() })
	if pane.item_list.len == 0 {
		cx.item_deactivated(item, pane, window)
		if close_empty {
			pane.update_toolbar(mut cx)
			cx.emit(pane.id, Event{ kind: .remove, focus_on_pane: focus_on })
		}
	}
	if index < pane.active_index { pane.active_index-- }
	mode := pane.history.mode(cx)
	pane.history.set_mode(.closing_item, mut cx)
	cx.item_deactivated(item, pane, window)
	cx.effect(Effect{ kind: .item_removed, item_id: item.id, item: item.clone(), pane_id: pane.id })
	pane.history.set_mode(mode, mut cx)
	pane.unpreview_item_if_preview(item.id, mut cx)
	if path := item.project_path {
		mut absolute := ?string(none)
		if old := pane.history.path_for_item(item.id, cx) { absolute = old.absolute_path }
		cx.histories[pane.history.id].paths_by_item[item.id] = NavigationPath{ project_path: path.clone(), absolute_path: absolute }
	} else {
		cx.histories[pane.history.id].paths_by_item.delete(item.id)
	}
	if pane.zoom_out_on_close && pane.item_list.len == 0 && close_empty && pane.zoomed {
		cx.emit(pane.id, Event{ kind: .zoom_out })
	}
	cx.notify(pane.id)
}

pub fn (mut pane Pane) remove_navigation_history_paths(project_paths []ProjectPath, mut cx Context) {
	open_ids := pane.item_list.map(it.id)
	state := cx.histories[pane.history.id].clone()
	mut entries := state.forward_stack.clone()
	entries << state.backward_stack.clone()
	entries << state.closed_stack.clone()
	mut ids := []u64{}
	for entry in entries {
		mut path := ?ProjectPath(none)
		if stored := state.paths_by_item[entry.item.id] {
			path = stored.project_path.clone()
		} else if item := cx.upgrade_item(entry.item) {
			path = item.project_path
		}
		if current := path {
			if current in project_paths && entry.item.id !in open_ids && entry.item.id !in ids {
				ids << entry.item.id
			}
		}
	}
	if ids.len == 0 { return }
	pane.history.remove_items(ids, mut cx)
	pane.history_updated(mut cx)
}

pub fn (mut pane Pane) handle_deleted_project_item(entry_id u64, mut window Window, mut cx Context) ?bool {
	item := pane.item_for_entry(entry_id) or { return none }
	pane.remove_item(item.id, false, true, mut window, mut cx)
	pane.history.remove_item(item.id, mut cx)
	return true
}
