// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepane

pub enum DropPhase {
	clone_item
	load_entry
	check_files
	translate_paths
	open_paths
}

pub struct DropJob implements IClone {
pub mut:
	task             Task
	phase            DropPhase
	workspace        WeakHandle
	to_pane          StrongHandle
	weak_target      WeakHandle
	project          Project
	split_direction  ?SplitDirection
	target           ?int
	project_path     ?ProjectPath
	paths            []string
	translated_paths []string
	path_index       int
	needs_wsl        bool
	file_requests    []u64
	request_id       u64
	window_id        u64
}

pub fn (mut pane Pane) handle_drag_move(event &DragMove, mut window Window, mut cx Context) {
	predicate := pane.can_split_predicate
	pane.can_split_predicate = none
	mut can_split := false
	if callback := predicate {
		can_split = callback(mut pane, event.payload.clone(), mut window, mut cx)
	}
	pane.can_split_predicate = predicate
	if !can_split { return }
	size := f64_min(event.bounds.width, event.bounds.height) * cx.settings.drop_target_size
	x := event.position.x - event.bounds.origin.x
	y := event.position.y - event.bounds.origin.y
	mut direction := ?SplitDirection(none)
	if x < size || x > event.bounds.width - size || y < size || y > event.bounds.height - size {
		directions := [SplitDirection.up, .right, .down, .left]
		distances := [y, event.bounds.width - x, event.bounds.height - y, x]
		mut closest := 0
		for index in 1 .. 4 { if distances[index] < distances[closest] { closest = index } }
		direction = directions[closest]
	}
	pane.drag_direction = direction
}

fn (mut pane Pane) item_handles_drop(payload DragPayload, mut window Window, mut cx Context) bool {
	if item := pane.active_item() {
		if callback := cx.item_drop {
			return callback(item, mut pane, payload.clone(), mut window, mut cx)
		}
	}
	return false
}

pub fn (mut pane Pane) handle_tab_drop(tab &DraggedTab, index int, pane_target bool, mut window Window, mut cx Context) {
	if pane_target && index == pane.active_index && pane.item_handles_drop(tab.clone(), mut window, mut cx) {
		return
	}
	item_id := tab.item.id
	pane.unpreview_item_if_preview(item_id, mut cx)
	is_clone := if window.platform == 'macos' { window.alt } else { window.control }
	workspace := cx.workspace(pane.workspace.id) or {
		cx.log_error('Workspace was released')
		return
	}
	cx.deferred << Deferred{
		window_id:       window.id
		kind:            .tab_drop
		pane:            WeakHandle{ id: pane.id }
		workspace:       pane.workspace
		retained:        [pane.handle.clone(), tab.pane.clone(), workspace.handle.clone()]
		dragged_tab:     tab.clone()
		from_pane:       tab.pane.id
		to_pane:         pane.id
		item_id:         item_id
		index:           index
		split_direction: pane.drag_direction
		is_clone:        is_clone
	}
}

pub fn (mut pane Pane) handle_pinned_tab_bar_drop(tab &DraggedTab, mut window Window, mut cx Context) {
	count := pane.pinned_tab_count
	pane.handle_tab_drop(tab, count, false, mut window, mut cx)
	workspace := cx.workspace(pane.workspace.id) or {
		cx.log_error('Workspace was released')
		return
	}
	cx.deferred << Deferred{
		window_id: window.id
		kind:      .pin_after_drop
		pane:      WeakHandle{ id: pane.id }
		workspace: pane.workspace
		retained:  [
			pane.handle.clone(),
			workspace.handle.clone(),
		]
		item_id:   tab.item.id
	}
}

pub fn (mut pane Pane) handle_dragged_selection_drop(selection &DraggedSelection, target ?int, mut window Window, mut cx Context) {
	if pane.item_handles_drop(selection.clone(), mut window, mut cx) { return }
	pane.handle_project_entry_drop(selection.active_selection.entry_id, target, mut window, mut cx)
}

pub fn (mut pane Pane) handle_project_entry_drop(entry_id u64, target ?int, mut window Window, mut cx Context) {
	if pane.item_handles_drop(EntryDrop{ id: entry_id }, mut window, mut cx) { return }
	workspace := cx.workspace(pane.workspace.id) or {
		cx.log_error('Workspace was released')
		return
	}
	cx.deferred << Deferred{
		window_id:       window.id
		kind:            .project_drop
		pane:            WeakHandle{ id: pane.id }
		workspace:       pane.workspace
		retained:        [
			pane.handle.clone(),
			workspace.handle.clone(),
		]
		to_pane:         pane.id
		entry_id:        entry_id
		target:          target
		split_direction: pane.drag_direction
	}
}

pub fn (mut pane Pane) handle_external_paths_drop(paths &ExternalPaths, mut window Window, mut cx Context) {
	if pane.item_handles_drop(paths.clone(), mut window, mut cx) { return }
	workspace := cx.workspace(pane.workspace.id) or { return }
	project := cx.project(workspace.project_id) or { return }
	if project.is_via_collab {
		cx.effect(Effect{ kind: .show_error, workspace_id: workspace.id, text: 'Cannot drop files on a remote project' })
		return
	}
	mut needs_wsl := false
	if project.is_via_remote_server {
		if !project.is_via_wsl {
			cx.effect(Effect{ kind: .show_error, workspace_id: workspace.id, text: 'Cannot drop local files on a remote SSH/Docker project' })
			return
		}
		needs_wsl = true
	}
	task := cx.new_task()
	mut job := DropJob{ task: task, phase: .check_files, workspace: pane.workspace, to_pane: pane.handle.clone(), project: project.clone(), paths: paths.paths.clone(), needs_wsl: needs_wsl, split_direction: pane.drag_direction, window_id: window.id }
	// Probe original host paths concurrently, before WSL translation. Each
	// filesystem future owns both its filesystem lease and its path string.
	for path in paths.paths {
		job.file_requests << cx.request(NativeRequest{ operation: .is_file, retained: [project.fs.clone()], path: path.clone() })
	}
	cx.drop_jobs[task.id] = job.clone()
}

fn (mut cx Context) split_target(workspace &Workspace, pane_id u64, direction ?SplitDirection, mut window Window) !Pane {
	mut pane := cx.pane(pane_id) or { return error('Destination pane was released') }
	if side := direction {
		callback := cx.workspace_split or { return error('workspace.split_pane requires the sibling/native adapter') }
		pane = callback(workspace.handle.clone(), pane.handle.clone(), side, mut window, mut cx)!
		cx.install_pane(pane)
	}
	return pane
}

fn (mut cx Context) move_item_external(from_id u64, to_id u64, item_id u64, index int, activate bool, mut window Window) ! {
	from := cx.pane(from_id) or { return error('Source pane was released') }
	to := cx.pane(to_id) or { return error('Destination pane was released') }
	callback := cx.workspace_move or { return error('workspace.move_item requires the sibling/native adapter') }
	callback(from.handle.clone(), to.handle.clone(), item_id, index, activate, mut window, mut cx)!
}

fn (mut cx Context) perform_tab_drop(deferred &Deferred, mut window Window) ! {
	workspace := cx.workspace(deferred.workspace.id) or { return error('Workspace was released') }
	mut target := cx.split_target(workspace, deferred.to_pane, deferred.split_direction, mut window)!
	from := cx.pane(deferred.from_pane) or { return error('Source pane was released') }
	mut was_pinned := false
	if index := from.index_for_item_id(deferred.item_id) { was_pinned = from.is_tab_pinned(index) }
	old_length := target.item_list.len
	if deferred.is_clone {
		index := from.index_for_item_id(deferred.item_id) or { return }
		item := from.item_list[index].clone()
		if item.can_split {
			task := cx.new_task()
			request := cx.request(NativeRequest{ operation: .clone_on_split, retained: [item.handle.clone()], item: item.clone(), database_id: workspace.database_id, window_id: window.id })
			// The clone continuation holds only a weak destination, just as source.
			cx.drop_jobs[task.id] = DropJob{ task: task, phase: .clone_item, weak_target: WeakHandle{ id: target.id }, request_id: request, window_id: window.id }
		} else {
			cx.move_item_external(from.id, target.id, item.id, deferred.index, true, mut window)!
		}
	} else {
		cx.move_item_external(from.id, target.id, deferred.item_id, deferred.index, true, mut window)!
	}
	target = cx.pane(target.id) or { return error('Destination pane was released') }
	// This adjustment occurs immediately after starting a clone future; the
	// source does not await the clone before computing the destination count.
	if target.id == from.id {
		actual := target.index_for_item_id(deferred.item_id) or { 0 }
		pinned := target.is_tab_pinned(actual)
		if !was_pinned && pinned {
			target.pinned_tab_count++
		} else if was_pinned && !pinned {
			target.pinned_tab_count--
		}
	} else if target.item_list.len >= old_length {
		pinned := target.is_tab_pinned(deferred.index)
		at_beginning := old_length == 0 || deferred.index == 0
		if pinned || (was_pinned && at_beginning) { target.pinned_tab_count++ }
	}
	cx.install_pane(target)
}

fn (mut pane Pane) pin_after_drop(id u64, mut cx Context) {
	actual := pane.index_for_item_id(id) or { return }
	if actual < pane.pinned_tab_count { return }
	was_active := pane.active_index == actual
	destination := pane.pinned_tab_count
	if actual != destination {
		item := pane.item_list[actual].clone()
		pane.item_list.delete(actual)
		pane.item_list.insert(destination, item.clone())
		if was_active {
			pane.active_index = destination
		} else if pane.active_index > actual && pane.active_index <= destination {
			pane.active_index--
		} else if pane.active_index >= destination && pane.active_index < actual {
			pane.active_index++
		}
	}
	pane.pinned_tab_count++
	cx.notify(pane.id)
}

pub fn (mut cx Context) run_deferred(mut window Window) {
	work := cx.deferred.clone()
	cx.deferred.clear()
	for deferred in work {
		if deferred.window_id != 0 && deferred.window_id != window.id {
			cx.deferred << deferred.clone()
			continue
		}
		if deferred.window_id != 0 && !window.alive { continue }
		match deferred.kind {
			.notify {
				if deferred.pane.id in cx.panes { cx.notify(deferred.pane.id) }
			}
			.history_updated {
				if pane := cx.pane(deferred.pane.id) { pane.history_updated(mut cx) }
			}
			.navigate_back, .navigate_forward, .older_tag, .newer_tag {
				if workspace := cx.workspace(deferred.workspace.id) {
					if callback := cx.workspace_navigation {
						callback(deferred.kind, workspace.handle.clone(), deferred.pane, mut window, mut cx)
					} else {
						cx.log_error('workspace navigation requires the sibling/native adapter')
					}
				}
			}
			.focus_item {
				if item := deferred.item {
					if deferred.pane.id in cx.panes {
						cx.focus(item.focus, deferred.pane.id, mut window)
					}
				}
			}
			.status_bar {
				if workspace := cx.workspace(deferred.workspace.id) {
					cx.effect(Effect{ kind: .status_active_pane, pane_id: deferred.pane.id, workspace_id: workspace.id, handle: workspace.status_bar.clone() })
				}
			}
			.activate_other_unpinned {
				workspace := cx.workspace(deferred.workspace.id) or { continue }
				for pane_id in workspace.panes {
					if pane_id == deferred.pane.id { continue }
					if mut pane := cx.pane(pane_id) {
						if pane.has_unpinned_tabs() {
							pane.activate_unpinned_tab(mut window, mut cx)
							cx.install_pane(pane)
							break
						}
					}
				}
			}
			.move_item {
				cx.move_item_external(deferred.from_pane, deferred.to_pane, deferred.item_id, deferred.index, deferred.should_activate, mut window) or { cx.log_error(err.msg()) }
			}
			.tab_drop { cx.perform_tab_drop(deferred, mut window) or { cx.log_error(err.msg()) } }
			.pin_after_drop {
				if mut pane := cx.pane(deferred.pane.id) {
					pane.pin_after_drop(deferred.item_id, mut cx)
					cx.install_pane(pane)
				}
			}
			.project_drop {
				workspace := cx.workspace(deferred.workspace.id) or { continue }
				project := cx.project(workspace.project_id) or { continue }
				path := project.path_for_entry(deferred.entry_id) or { continue }
				pane := cx.pane(deferred.to_pane) or { continue }
				task := cx.new_task()
				request := cx.request(NativeRequest{ operation: .load_path, retained: [project.handle.clone()], project_path: path.clone(), workspace_id: workspace.id, window_id: window.id })
				cx.drop_jobs[task.id] = DropJob{ task: task, phase: .load_entry, workspace: deferred.workspace, to_pane: pane.handle.clone(), split_direction: deferred.split_direction, target: deferred.target, project_path: path.clone(), request_id: request, window_id: window.id }
			}
		}
	}
}

pub fn (mut cx Context) begin_next_frame(mut window Window) {
	mut remaining := []Deferred{}
	for deferred in cx.next_frame {
		if deferred.window_id == 0 || deferred.window_id == window.id {
			cx.deferred << deferred.clone()
		} else {
			remaining << deferred.clone()
		}
	}
	cx.next_frame = remaining.clone()
	cx.run_deferred(mut window)
}

fn (mut cx Context) finish_drop(job &DropJob) {
	cx.finish(job.task, true)
	cx.drop_jobs.delete(job.task.id)
}

fn (mut cx Context) fail_drop(job &DropJob, message string) {
	cx.log_error(message)
	cx.fail(job.task, message)
	cx.drop_jobs.delete(job.task.id)
}

fn (mut cx Context) begin_external_open(mut job DropJob, mut window Window) ! {
	workspace := cx.workspace(job.workspace.id) or { return error('Workspace was released') }
	if !window.alive { return error('Window was released') }
	target := cx.split_target(workspace, job.to_pane.id, job.split_direction, mut window)!
	job.to_pane = target.handle.clone()
	paths := if job.needs_wsl { job.translated_paths.clone() } else { job.paths.clone() }
	job.request_id = cx.request(NativeRequest{
		operation:                .open_paths
		retained:                 [
			job.project.handle.clone(),
			target.handle.clone(),
		]
		workspace_id:             workspace.id
		pane_id:                  target.id
		window_id:                window.id
		paths:                    paths.clone()
		visible_only_directories: true
	})
	job.phase = .open_paths
}

fn (mut cx Context) begin_translation(mut job DropJob, mut window Window) ! {
	if job.path_index >= job.paths.len {
		if job.translated_paths.len == 0 && job.paths.len > 0 {
			if job.workspace.id in cx.workspaces {
				cx.effect(Effect{ kind: .show_error, workspace_id: job.workspace.id, text: 'Could not translate the dropped paths into WSL paths' })
			}
			cx.finish_drop(job)
			return
		}
		cx.begin_external_open(mut job, mut window)!
		return
	}
	path := job.paths[job.path_index].clone()
	cx.effect(Effect{ kind: .log_debug, text: 'dropped Windows path ${path}' })
	job.request_id = cx.request(NativeRequest{ operation: .translate_windows_path, retained: [job.project.handle.clone()], project_id: job.project.id, path: path.clone() })
	job.phase = .translate_paths
}

pub fn (mut cx Context) advance_drops(mut window Window) bool {
	mut progressed := false
	for id in cx.drop_jobs.keys() {
		mut job := (cx.drop_jobs[id] or { continue }).clone()
		if job.window_id != window.id { continue }
		if job.phase == .check_files {
			mut ready_ids := job.file_requests.filter(it in cx.replies)
			// FuturesUnordered observes completed probes in their completion order.
			for i in 1 .. ready_ids.len {
				mut j := i
				for j > 0 && cx.replies[ready_ids[j]].order < cx.replies[ready_ids[j - 1]].order {
					a := ready_ids[j]
					ready_ids[j] = ready_ids[j - 1]
					ready_ids[j - 1] = a
					j--
				}
			}
			mut has_file := false
			for request_id in ready_ids {
				reply := cx.take_reply(request_id) or { continue }
				progressed = true
				job.file_requests = job.file_requests.filter(it != request_id)
				if !reply.ok {
					cx.fail_drop(job, reply.error)
					break
				}
				if reply.value !is NativeBool {
					cx.fail_drop(job, 'Filesystem is_file returned an incompatible result')
					break
				}
				if (reply.value as NativeBool).value {
					has_file = true
					break
				}
			}
			if id !in cx.drop_jobs {
				for request_id in job.file_requests { cx.cancel_request(request_id) }
				continue
			}
			if !has_file && job.file_requests.len > 0 {
				cx.drop_jobs[id] = job.clone()
				continue
			}
			progressed = true
			for request_id in job.file_requests { cx.cancel_request(request_id) }
			job.file_requests.clear()
			if !has_file { job.split_direction = none }
			if job.needs_wsl {
				cx.begin_translation(mut job, mut window) or {
					cx.fail_drop(job, err.msg())
					continue
				}
			} else {
				cx.begin_external_open(mut job, mut window) or {
					cx.fail_drop(job, err.msg())
					continue
				}
			}
			if id in cx.drop_jobs { cx.drop_jobs[id] = job.clone() }
			continue
		}
		reply := cx.take_reply(job.request_id) or { continue }
		progressed = true
		match job.phase {
			.check_files {}
			.clone_item {
				if !reply.ok {
					cx.fail_drop(job, reply.error)
					continue
				}
				if reply.value !is NativeItem {
					cx.fail_drop(job, 'clone_on_split returned an incompatible result')
					continue
				}
				if item := (reply.value as NativeItem).item {
					if mut pane := cx.pane(job.weak_target.id) {
						if window.alive {
							pane.add_item(item, true, true, none, mut window, mut cx)
							cx.install_pane(pane)
						}
					}
				}
				cx.finish_drop(job)
				continue
			}
			.load_entry {
				if !reply.ok {
					if job.workspace.id in cx.workspaces {
						cx.effect(Effect{ kind: .show_error, workspace_id: job.workspace.id, text: reply.error.clone() })
					}
					cx.finish_drop(job)
					continue
				}
				if reply.value !is NativeBuilder {
					cx.fail_drop(job, 'load_path returned an incompatible result')
					continue
				}
				workspace := cx.workspace(job.workspace.id) or {
					cx.fail_drop(job, 'Workspace was released')
					continue
				}
				if !window.alive {
					cx.fail_drop(job, 'Window was released')
					continue
				}
				mut pane := cx.split_target(workspace, job.to_pane.id, job.split_direction, mut window) or {
					cx.fail_drop(job, err.msg())
					continue
				}
				path := job.project_path or {
					cx.fail_drop(job, 'Dropped project path is missing')
					continue
				}
				item := pane.open_item((reply.value as NativeBuilder).entry_id, path, true, false, true, job.target, (reply.value as NativeBuilder).builder, mut window, mut cx) or {
					cx.fail_drop(job, err.msg())
					continue
				}
				if index := pane.index_for_item(item) {
					if target := job.target {
						if pane.is_tab_pinned(target) { pane.pin_tab_at(index, mut window, mut cx) }
					}
				}
				cx.install_pane(pane)
				cx.finish_drop(job)
				continue
			}
			.translate_paths {
				if reply.ok && reply.value is NativePath {
					cx.effect(Effect{ kind: .log_debug, text: 'translated to WSL path ${reply.value.path}' })
					job.translated_paths << reply.value.path.clone()
				} else {
					cx.effect(Effect{ kind: .log_warning, text: 'wslpath failed for ${job.paths[job.path_index]}: ${reply.error}, dropping this path' })
				}
				job.path_index++
				cx.begin_translation(mut job, mut window) or {
					cx.fail_drop(job, err.msg())
					continue
				}
			}
			.open_paths {
				if !reply.ok {
					cx.fail_drop(job, reply.error)
					continue
				}
				if reply.value !is NativeOpened {
					cx.fail_drop(job, 'open_paths returned an incompatible result')
					continue
				}
				if window.alive && job.workspace.id in cx.workspaces {
					for message in (reply.value as NativeOpened).errors {
						cx.effect(Effect{ kind: .show_error, workspace_id: job.workspace.id, text: 'Error: ${message}' })
					}
					if pane := cx.pane(job.to_pane.id) {
						if pane.items_len() == 0 {
							cx.effect(Effect{ kind: .remove_workspace_pane, workspace_id: job.workspace.id, pane_id: pane.id, handle: pane.handle.clone() })
						}
					}
				}
				cx.finish_drop(job)
				continue
			}
		}
		if id in cx.drop_jobs { cx.drop_jobs[id] = job.clone() }
	}
	return progressed
}

fn f64_min(a f64, b f64) f64 { return if a < b { a } else { b } }
