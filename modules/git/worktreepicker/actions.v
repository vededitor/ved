// SPDX-License-Identifier: GPL-3.0-or-later
module worktreepicker

pub fn remove_worktree_command(path &string, force bool) string {
	return if force { 'worktree remove --force ${*path}' } else { 'worktree remove ${*path}' }
}

pub fn (p &WorktreeRemoveForceDeletePrompt) matches(normalized &string) bool {
	for part in p.required_error_substrings { if !normalized.contains(part) { return false } }
	return true
}

pub fn dirty_worktree_force_delete_prompt(name &string) string {
	return 'Worktree "${*name}" contains modified or untracked files. Force delete it?'
}

pub fn force_delete_prompt_for_worktree_remove_error(message &string, name &string) Text {
	normalized := message.to_lower()
	prompt := WorktreeRemoveForceDeletePrompt{
		required_error_substrings: [
			'contains modified or untracked files',
			'use --force to delete it',
		]
	}
	if prompt.matches(&normalized) { return text(dirty_worktree_force_delete_prompt(name)) }
	return Text{}
}

// worktree_picker.rs adapted L55-L57
// DeleteWorktree deletes the selected Git worktree; ForceDeleteWorktree uses
// the same path with force enabled. Both retain the active-worktree guards.
pub fn (mut d WorktreePickerDelegate) delete_worktree(index int, force bool) {
	if index < 0 || index >= d.entries.len || d.entries[index].kind != .worktree { return }
	w := d.entries[index].worktree.clone()
	if !d.can_delete_worktree(&w) || present_path(&d.deleting_worktree_paths, &w.path) { return }
	env := d.environment()
	if !env.has_repository { return }
	repository := d.host.retain_entity(env.repository.id) or {
		d.host.log(err.msg())
		return
	}
	name := d.worktree_name(&w)
	d.deleting_worktree_paths << w.path.clone()
	if d.hovered_delete_index == index { d.hovered_delete_index = -1 }
	d.notify()
	if task := d.host.start_detached(&Request{ operation: .remove_worktree, entity_id: env.repository.id, path: w.path.clone(), force: force }) {
		d.delete_tasks << DeleteTask{ path: w.path.clone(), display_name: name, repository: repository, force: force, task: task }
	} else {
		d.clear_deleting(&w.path)
		d.host.log(err.msg())
	}
}

fn (mut d WorktreePickerDelegate) clear_deleting(path &string) {
	if present_path(&d.deleting_worktree_paths, path) {
		d.deleting_worktree_paths = without_path(&d.deleting_worktree_paths, path)
		d.notify()
	}
}

fn (mut d WorktreePickerDelegate) poll_delete() {
	mut remaining := []DeleteTask{}
	for d.delete_tasks.len > 0 {
		mut job := d.delete_tasks.pop_left()
		r := job.task.poll()
		if !r.ready {
			remaining << job
			continue
		}
		job.task.drop()
		if r.cancelled {
			d.clear_deleting(&job.path)
			d.host.log(&r.error)
			job.close()
			continue
		}
		if job.phase == 1 {
			if r.failed || r.index != 0 {
				job.close()
				continue
			}
			mut exists := false
			for w in d.all_worktrees {
				if w.path == job.path {
					exists = true
					break
				}
			}
			if !exists || present_path(&d.deleting_worktree_paths, &job.path) {
				job.close()
				continue
			}
			d.deleting_worktree_paths << job.path.clone()
			d.notify()
			if task := d.host.start_detached(&Request{ operation: .remove_worktree, entity_id: job.repository.id(), path: job.path.clone(), force: true }) {
				job.task = task
				job.force = true
				job.phase = 2
				remaining << job
			} else {
				d.clear_deleting(&job.path)
				d.host.log(err.msg())
				job.close()
			}
			continue
		}
		if r.failed {
			d.host.log(&r.error)
			prompt := if !job.force {
				force_delete_prompt_for_worktree_remove_error(&r.error, &job.display_name)
			} else {
				Text{}
			}
			d.clear_deleting(&job.path)
			if prompt.present {
				if task := d.host.start_detached(&Request{
					operation: .warning_prompt
					message:   prompt.value.clone()
					arguments: [
						'Force Delete',
						'Cancel',
					]
				}) {
					job.task = task
					job.phase = 1
					remaining << job
				} else {
					d.host.log(err.msg())
					job.close()
				}
			} else {
				if d.workspace_id() != 0 {
					d.host.action(&Action{ kind: .show_error, workspace_id: d.workspace_id(), command: remove_worktree_command(&job.path, job.force), message: r.error.clone() })
				}
				job.close()
			}
			continue
		}
		d.deleting_worktree_paths = without_path(&d.deleting_worktree_paths, &job.path)
		mut entries := []WorktreeEntry{}
		for e in d.entries {
			if e.kind != .worktree || e.worktree.path != job.path { entries << e.clone() }
		}
		mut worktrees := []GitWorktree{}
		for w in d.all_worktrees { if w.path != job.path { worktrees << w.clone() } }
		d.entries = entries
		d.all_worktrees = worktrees
		if d.entries.len == 0 {
			d.selection = 0
		} else if d.selection >= d.entries.len {
			d.selection = d.entries.len - 1
		}
		d.hovered_delete_index = -1
		d.notify()
		job.close()
	}
	d.delete_tasks = remaining
}

pub fn (mut d WorktreePickerDelegate) remove_worktree_from_window(path &string) {
	if present_path(&d.deleting_worktree_paths, path) { return }
	workspace := d.workspace_for_open_worktree(path) or { return }
	if task := d.host.start_detached(&Request{ operation: .remove_workspace, workspace_id: workspace }) {
		d.remove_tasks << task
	} else {
		d.host.log(err.msg())
	}
}

fn (mut d WorktreePickerDelegate) poll_remove() {
	mut remaining := []TaskLease{}
	mut refresh := false
	for d.remove_tasks.len > 0 {
		mut task := d.remove_tasks.pop_left()
		r := task.poll()
		if !r.ready {
			remaining << task
		} else {
			task.drop()
			if r.failed || r.cancelled {
				d.host.log(&r.error)
			} else if r.boolean {
				refresh = true
			}
		}
	}
	d.remove_tasks = remaining
	if refresh {
		d.refresh_project_worktree_paths()
		query := d.matches_query.clone()
		d.update_matches(query) or { d.host.log(err.msg()) }
	}
}

pub fn (mut d WorktreePickerDelegate) confirm(secondary bool) {
	if d.selection < 0 || d.selection >= d.entries.len { return }
	e := d.entries[d.selection].clone()
	workspace := d.workspace_id()
	match e.kind {
		.separator, .section { return }
		.create_current, .create_default {
			if d.creation_blocked_reason().present { return }
			if workspace != 0 {
				d.host.action(&Action{
					kind:         .create_worktree
					workspace_id: workspace
					branch:       if e.kind == .create_default {
						Branch{ present: true, value: e.default_branch.clone() }
					} else {
						Branch{}
					}
					focused_dock: d.focused_dock
				})
			}
		}
		.worktree {
			if present_path(&d.deleting_worktree_paths, &e.worktree.path) { return }
			if !present_path(&d.active_worktree_paths, &e.worktree.path) {
				if secondary {
					d.host.action(&Action{ kind: .open_new_window, path: e.worktree.path.clone() })
				} else if workspace != 0 {
					d.host.action(&Action{ kind: .switch_worktree, workspace_id: workspace, path: e.worktree.path.clone(), name: text(d.worktree_name(&e.worktree)), focused_dock: d.focused_dock })
				}
			}
		}
		.open_workspace {
			env := d.environment()
			for w in env.workspaces {
				if w.id != e.open_workspace.workspace_id { continue }
				if secondary {
					if workspace != 0 {
						open_worktree_paths_in_new_window(mut d, w.root_paths.clone())
					}
				} else if env.multi_workspace {
					d.host.action(&Action{ kind: .activate_workspace, workspace_id: w.id, deferred: true, require_membership: true })
				}
				break
			}
		}
		.closed_checkout {
			env := d.environment()
			if secondary {
				d.begin_open_checkout(&e.checkout, true, []WeakEntity{})
			} else if env.multi_workspace && env.workspace_alive && !env.creation_active {
				core := d.host.core.get()
				if target := core.api.multi_workspace(core.id, workspace) {
					d.host.action(&Action{ kind: .set_creation, workspace_id: workspace, name: text(e.checkout.name.clone()), active: true })
					d.begin_open_checkout(&e.checkout, false, [target])
				}
			}
		}
		.create_named {
			if e.disabled_reason.present { return }
			if workspace != 0 {
				d.host.action(&Action{ kind: .create_worktree, workspace_id: workspace, name: text(e.name.clone()), branch: e.from_branch.clone(), focused_dock: d.focused_dock })
			}
		}
	}
	d.dismiss()
}

fn (mut d WorktreePickerDelegate) begin_open_checkout(checkout &GroupCheckout, secondary bool, multi_workspaces []WeakEntity) {
	env := d.environment()
	paths := if secondary {
		[checkout.path.clone()]
	} else {
		switch_worktree_paths(&d.host, &checkout.path, &env.non_git_paths)
	}
	if task := ensure_checkout_available(&d.host, &checkout.path) {
		d.open_tasks << OpenTask{ path: checkout.path.clone(), paths: paths, secondary: secondary, multi_workspaces: multi_workspaces, task: task }
	} else {
		d.finish_creation(secondary)
		report_checkout_open_error(&d, err.msg())
	}
}

fn (d &WorktreePickerDelegate) finish_creation(secondary bool) {
	if !secondary && d.workspace_id() != 0 {
		d.host.action(&Action{ kind: .set_creation, workspace_id: d.workspace_id() })
	}
}

fn (mut d WorktreePickerDelegate) poll_open() {
	mut remaining := []OpenTask{}
	for d.open_tasks.len > 0 {
		mut job := d.open_tasks.pop_left()
		r := job.task.poll()
		if !r.ready {
			remaining << job
			continue
		}
		job.task.drop()
		if r.failed || r.cancelled {
			d.finish_creation(job.secondary)
			report_checkout_open_error(&d, &r.error)
			job.close()
			continue
		}
		if job.phase == 0 {
			if !r.text.present || r.text.value != job.path {
				d.finish_creation(job.secondary)
				message := '${job.path} is no longer available'
				report_checkout_open_error(&d, &message)
				job.close()
				continue
			}
			if task := d.host.start_detached(&Request{ operation: .is_dir, path: job.path.clone() }) {
				job.task = task
				job.phase = 1
				remaining << job
			} else {
				d.finish_creation(job.secondary)
				report_checkout_open_error(&d, err.msg())
				job.close()
			}
			continue
		}
		if job.phase == 1 {
			if !r.boolean {
				d.finish_creation(job.secondary)
				message := '${job.path} is no longer available'
				report_checkout_open_error(&d, &message)
				job.close()
				continue
			}
			if job.secondary {
				if d.workspace_id() != 0 {
					open_worktree_paths_in_new_window(mut d, job.paths.clone())
				}
				job.close()
				continue
			}
			// The window root has its own weak identity. Losing the source
			// workspace only prevents clearing its progress/error UI.
			mut target := job.multi_workspaces[0].upgrade() or {
				job.close()
				continue
			}
			if task := d.host.start_detached(&Request{ operation: .open_local, paths: job.paths.clone(), entity_id: target.id() }) {
				job.task = task
				job.phase = 2
				remaining << job
			} else {
				d.finish_creation(false)
				report_checkout_open_error(&d, err.msg())
				job.close()
			}
			target.drop()
			continue
		}
		d.finish_creation(job.secondary)
		if !job.secondary {
			mut opened := new_entity(&d.host, r.entity_id)
			if mut target := job.multi_workspaces[0].upgrade() {
				d.host.action(&Action{ kind: .activate_workspace, entity_id: target.id(), workspace_id: opened.id() })
				target.drop()
			}
			opened.drop()
		}
		job.close()
	}
	d.open_tasks = remaining
}

fn (mut job OpenTask) close() {
	job.task.drop()
	job.multi_workspaces.clear()
}

pub fn open_worktree_paths_in_new_window(mut d WorktreePickerDelegate, paths []string) {
	env := d.environment()
	if !env.local {
		if env.remote_options.present {
			open_remote_worktree(mut d, env.remote_options.clone(), paths) or { d.host.log(err.msg()) }
		}
	} else {
		if task := d.host.start_detached(&Request{ operation: .open_local, paths: paths, workspace_id: d.workspace_id(), open_mode: .new_window }) {
			d.open_tasks << OpenTask{ path: '', paths: [], secondary: true, phase: 2, task: task }
		} else {
			d.host.log(err.msg())
		}
	}
}

pub fn open_remote_worktree(mut d WorktreePickerDelegate, options Text, paths []string) ! {
	// connect_remote is the remote connection modal + connect primitive. Its
	// result is optional twice in Rust: failure/cancellation and user dismissal
	// both finish the modal and return successfully without creating a project.
	task := d.host.start_detached(&Request{ operation: .connect_remote, connection_options: options.clone(), workspace_id: d.workspace_id() })!
	d.remote_tasks << RemoteTask{ paths: paths, connection_options: options, task: task }
}

fn (mut d WorktreePickerDelegate) poll_remote() {
	mut remaining := []RemoteTask{}
	for d.remote_tasks.len > 0 {
		mut job := d.remote_tasks.pop_left()
		r := job.task.poll()
		if !r.ready {
			remaining << job
			continue
		}
		job.task.drop()
		if job.phase == 0 {
			if d.workspace_id() != 0 {
				d.host.action(&Action{ kind: .finish_connection, workspace_id: d.workspace_id() })
			}
			if r.failed || r.cancelled || r.entity_id == 0 {
				job.close()
				continue
			}
			job.session_leases << new_entity(&d.host, r.entity_id)
			core := d.host.core.get()
			job.project_id = core.api.create_remote_project(core.id, &job.session_leases[0]) or {
				d.host.log(err.msg())
				job.close()
				continue
			}
			job.project_leases << new_entity(&d.host, job.project_id)
			if task := d.host.start_detached(&Request{ operation: .remote_position, connection_options: job.connection_options.clone(), paths: job.paths.clone() }) {
				job.task = task
				job.phase = 1
				remaining << job
			} else {
				d.host.log(err.msg())
				job.close()
			}
			continue
		}
		if r.failed || r.cancelled {
			message := if job.phase == 1 {
				'fetching workspace position from db: ${r.error}'
			} else {
				r.error.clone()
			}
			d.host.log(&message)
			job.close()
			continue
		}
		if job.phase == 1 {
			job.position = r.position.clone()
			core := d.host.core.get()
			job.window_id = core.api.open_remote_window(core.id, &job.project_leases[0], &job.position) or {
				d.host.log(err.msg())
				job.close()
				continue
			}
			job.window_leases << new_entity(&d.host, job.window_id)
			if task := d.host.start_detached(&Request{ operation: .open_remote_project, connection_options: job.connection_options.clone(), project_id: job.project_id, window_id: job.window_id, paths: job.paths.clone(), position: job.position.clone() }) {
				job.task = task
				job.phase = 2
				remaining << job
			} else {
				d.host.log(err.msg())
				job.close()
			}
		} else {
			job.close()
		}
	}
	d.remote_tasks = remaining
}

// UI callbacks retain paths, then resolve the current row at dispatch time so
// stale indices from an earlier fuzzy search cannot delete a different worktree.
pub fn (mut d WorktreePickerDelegate) click_open_new_window(path &string) {
	if d.worktree_row_index(path) == none || present_path(&d.deleting_worktree_paths, path) {
		return
	}
	d.host.action(&Action{ kind: .open_new_window, path: path.clone() })
	d.dismiss()
}

pub fn (mut d WorktreePickerDelegate) hover_delete(index int, hovered bool) {
	if hovered {
		d.hovered_delete_index = index
	} else if d.hovered_delete_index == index {
		d.hovered_delete_index = -1
	}
	d.notify()
}

pub fn (mut d WorktreePickerDelegate) click_delete(path &string) {
	index := d.worktree_row_index(path) or { return }
	d.delete_worktree(index, d.alt)
}

pub fn (d &WorktreePickerDelegate) setup_tasks() { d.host.action(&Action{ kind: .setup_tasks }) }

fn (mut job RemoteTask) close() {
	job.task.drop()
	job.window_leases.clear()
	job.project_leases.clear()
	job.session_leases.clear()
}

fn (mut job DeleteTask) close() {
	job.task.drop()
	job.repository.drop()
}
