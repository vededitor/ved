// SPDX-License-Identifier: GPL-3.0-or-later
module worktreepicker

pub fn new(project Entity, workspace WeakEntity, host Host) !WorktreePicker {
	mut focused := DockPosition.none
	if mut source := workspace.upgrade() {
		focused = host.environment_for(source.id()).focused_dock
		source.drop()
	}
	return new_inner(project, workspace, focused, false, host)
}

pub fn new_modal(project Entity, workspace WeakEntity, focused DockPosition, host Host) !WorktreePicker {
	return new_inner(project, workspace, focused, true, host)
}

fn new_inner(project Entity, workspace WeakEntity, focused DockPosition, footer bool, host Host) !WorktreePicker {
	mut workspace_id := u64(0)
	if mut source := workspace.upgrade() {
		workspace_id = source.id()
		source.drop()
	}
	env := host.query(&Query{ kind: .initial, entity_id: project.id(), workspace_id: workspace_id }).environment
	identity := if env.has_repository {
		text(host.identity_path(&env.repository.common_dir, env.path_style))
	} else {
		Text{}
	}
	mut delta := Text{}
	if env.has_repository {
		for checkout in env.delta_clones {
			if checkout.path == env.repository.common_dir {
				delta = text(checkout.path.clone())
				break
			}
		}
	}
	mut source_common := Text{}
	if env.has_repository && env.local {
		if delta.present {
			if value := env.source_common_dirs[env.repository.common_dir] {
				source_common = text(value.clone())
			}
		} else {
			source_common = text(env.repository.common_dir.clone())
		}
	}
	mut worktrees := []GitWorktree{}
	mut has_snapshot := false
	if env.has_repository {
		if mut values := snapshot_worktrees(&env.repository) {
			worktrees = values.clone()
			has_snapshot = true
		}
	}
	mut initial := []TaskLease{}
	if env.has_repository {
		initial << host.start_detached(&Request{ operation: .worktrees, entity_id: env.repository.id })!
		initial << host.start_detached(&Request{ operation: .default_branch, entity_id: env.repository.id, force: true })!
	}
	mut groups := []GroupLoad{}
	if source_common.present {
		groups << load_delta_checkouts(&host, &source_common.value, &env.repository.common_dir, delta.present, env.repository.id)!
	}
	mut subscription_ids := []u64{}
	if env.multi_workspace { subscription_ids << workspace_id }
	if env.has_repository { subscription_ids << env.repository.id }
	owned_subscriptions := subscriptions(&host, &Query{ kind: .subscribe, entity_id: project.id(), workspace_id: workspace_id, project_ids: subscription_ids })
	focus := host.query(&Query{ kind: .focus, entity_id: project.id(), workspace_id: workspace_id }).id
	mut delegate := WorktreePickerDelegate{
		host:                      host
		project:                   project
		workspace:                 workspace
		entries:                   [WorktreeEntry{ kind: .create_current }]
		all_worktrees:             worktrees
		repository_identity_path:  identity
		delta_clone_path:          delta
		project_worktree_paths:    env.active_paths.clone()
		active_worktree_paths:     env.active_paths.clone()
		focused_dock:              focused
		current_branch_name:       env.repository.branch.clone()
		default_branch:            parse_remote_branch(&env.repository.remote_default_branch)
		has_multiple_repositories: env.repository_count > 1
		focus_id:                  focus
		show_footer:               footer
		path_style:                env.path_style
	}
	delegate.update_matches('')!
	mut picker := WorktreePicker{ delegate: delegate, subscriptions: owned_subscriptions, initial: initial, group_load: groups }
	if has_snapshot { mark_worktrees_loaded(mut picker) }
	return picker
}

pub fn (mut p WorktreePicker) handle_modifiers_changed(alt bool) {
	p.delegate.alt = alt
	p.delegate.notify()
}

pub fn (p &WorktreePicker) focus_handle() u64 { return p.delegate.focus_id }

pub fn (p &WorktreePicker) match_count() int { return p.delegate.match_count() }

pub fn (p &WorktreePicker) selected_index() int { return p.delegate.selected_index() }

pub fn (p &WorktreePicker) rows() []WorktreeEntry { return p.delegate.rows() }

pub fn (p &WorktreePicker) worktree_row_index(path &string) ?int {
	return p.delegate.worktree_row_index(path)
}

pub fn (p &WorktreePicker) placeholder_text() string { return p.delegate.placeholder_text() }

pub fn (p &WorktreePicker) editor_position() string { return p.delegate.editor_position() }

pub fn (p &WorktreePicker) can_select(index int) bool { return p.delegate.can_select(index) }

pub fn (p &WorktreePicker) render_match(index int, selected bool) ?Ui {
	return p.delegate.render_match(index, selected)
}

pub fn (p &WorktreePicker) render_footer() ?Ui { return p.delegate.render_footer() }

pub fn (p &WorktreePicker) searchbar_trailer() ?Ui { return p.delegate.searchbar_trailer() }

pub fn (mut p WorktreePicker) search(query string) ! { p.delegate.update_matches(query)! }

pub fn (mut p WorktreePicker) select(index int) { p.delegate.set_selected_index(index) }

pub fn (mut p WorktreePicker) confirm(secondary bool) { p.delegate.confirm(secondary) }

pub fn (mut p WorktreePicker) delete_selected(force bool) {
	p.delegate.delete_worktree(p.delegate.selection, force)
}

pub fn (mut p WorktreePicker) hover_delete(index int, hovered bool) {
	p.delegate.hover_delete(index, hovered)
}

pub fn (mut p WorktreePicker) click_delete(path &string) { p.delegate.click_delete(path) }

pub fn (mut p WorktreePicker) click_open_new_window(path &string) {
	p.delegate.click_open_new_window(path)
}

pub fn (mut p WorktreePicker) remove_from_window(path &string) {
	p.delegate.remove_worktree_from_window(path)
}

pub fn (p &WorktreePicker) mouse_down_out() { p.delegate.dismiss() }

pub fn (p &WorktreePicker) open_setup_tasks() {
	p.delegate.dismiss()
	p.delegate.host.action(&Action{ kind: .propagate })
}

pub fn (p &WorktreePicker) dispatch_button(button ButtonKind) {
	kind := match button {
		.setup { ActionKind.setup_tasks }
		.create, .open { ActionKind.confirm }
		.new_window { ActionKind.secondary_confirm }
		.delete { ActionKind.delete_worktree }
		.remove_from_window { return }
	}
	p.delegate.host.action(&Action{ kind: kind })
}

pub fn (mut p WorktreePicker) event(kind EventKind) {
	match kind {
		.worktree_list_changed {
			env := p.delegate.environment()
			if !env.has_repository { return }
			if task := p.delegate.host.start_detached(&Request{ operation: .worktrees, entity_id: env.repository.id }) {
				p.refreshes << task
			} else {
				p.delegate.host.log(err.msg())
			}
		}
		.picker_dismissed { p.delegate.dismiss() }
		else { refresh_keeping_selection(mut p) }
	}
}

// Called on the foreground executor after a native task wakeup or timer tick.
// Every pending continuation owns its task and payload; destruction cancels it.
pub fn (mut p WorktreePicker) poll(now_ms u64) {
	p.poll_initial()
	mut refreshes := []TaskLease{}
	for p.refreshes.len > 0 {
		mut task := p.refreshes.pop_left()
		r := task.poll()
		if !r.ready {
			refreshes << task
			continue
		}
		task.drop()
		if r.failed || r.cancelled {
			p.delegate.host.log(&r.error)
			continue
		}
		p.delegate.all_worktrees = non_bare(&r.worktrees)
		p.delegate.worktrees_loaded = true
		query := p.delegate.matches_query.clone()
		p.delegate.update_matches(query) or { p.delegate.host.log(err.msg()) }
	}
	p.refreshes = refreshes
	p.poll_group(now_ms)
	p.delegate.poll_matches()
	p.delegate.poll_delete()
	p.delegate.poll_open()
	p.delegate.poll_remote()
	p.delegate.poll_remove()
}

fn non_bare(worktrees &[]GitWorktree) []GitWorktree {
	mut result := []GitWorktree{}
	for w in *worktrees { if !w.is_bare { result << w.clone() } }
	return result
}

fn (mut p WorktreePicker) poll_initial() {
	if p.initial_stage == 2 { return }
	if p.initial.len == 0 {
		p.initial_stage = 2
		if !p.delegate.worktrees_loaded { mark_worktrees_loaded(mut p) }
		return
	}
	mut task := p.initial.pop_left()
	r := task.poll()
	if !r.ready {
		p.initial.prepend(task)
		return
	}
	task.drop()
	if p.initial_stage == 0 {
		if r.failed || r.cancelled {
			message := if r.cancelled {
				'WorktreePicker: worktree request was cancelled'
			} else {
				'WorktreePicker: git worktree list failed: ${r.error}'
			}
			p.delegate.host.log(&message)
			p.initial.clear()
			p.initial_stage = 2
			mark_worktrees_loaded(mut p)
			return
		}
		p.refreshed_worktrees = non_bare(&r.worktrees)
		p.initial_stage = 1
		return
	}
	branch := if r.failed || r.cancelled {
		p.delegate.default_branch.clone()
	} else {
		parse_remote_branch(&r.text)
	}
	changed := branch != p.delegate.default_branch || !same_worktrees(&p.delegate.all_worktrees, &p.refreshed_worktrees)
	p.delegate.all_worktrees = p.refreshed_worktrees.clone()
	p.refreshed_worktrees.clear()
	p.delegate.default_branch = branch
	p.initial_stage = 2
	if !p.delegate.worktrees_loaded {
		mark_worktrees_loaded(mut p)
	} else if changed {
		refresh_keeping_selection(mut p)
	}
}

// Transfer this value to the foreground executor before removing/dropping a
// picker. Consume the removed owner with drop_owned after borrows end; the
// native teardown then establishes deterministic destruction. Its open/remote
// continuations no longer borrow the view. A detached
// delete/remove task waits for the already-started operation, then discards its
// dead-picker update just as WeakEntity::update returns an error in Rust.
pub fn (mut p WorktreePicker) take_detached() DetachedWork {
	mut d := WorktreePickerDelegate{ host: p.delegate.host.clone(), project: p.delegate.project.clone(), workspace: p.delegate.workspace.clone(), focused_dock: p.delegate.focused_dock, path_style: p.delegate.path_style }
	for p.delegate.open_tasks.len > 0 { d.open_tasks << p.delegate.open_tasks.pop_left() }
	for p.delegate.remote_tasks.len > 0 { d.remote_tasks << p.delegate.remote_tasks.pop_left() }
	for p.delegate.delete_tasks.len > 0 { d.delete_tasks << p.delegate.delete_tasks.pop_left() }
	for p.delegate.remove_tasks.len > 0 { d.remove_tasks << p.delegate.remove_tasks.pop_left() }
	return DetachedWork{ delegate: d }
}

pub fn (mut work DetachedWork) poll() {
	work.delegate.poll_open()
	work.delegate.poll_remote()
	mut deletes := []DeleteTask{}
	for work.delegate.delete_tasks.len > 0 {
		mut task := work.delegate.delete_tasks.pop_left()
		reply := task.task.poll()
		if !reply.ready { deletes << task } else { task.close() }
	}
	work.delegate.delete_tasks = deletes
	mut removes := []TaskLease{}
	for work.delegate.remove_tasks.len > 0 {
		mut task := work.delegate.remove_tasks.pop_left()
		reply := task.poll()
		if !reply.ready { removes << task } else { task.drop() }
	}
	work.delegate.remove_tasks = removes
}

pub fn (work &DetachedWork) is_finished() bool {
	return work.delegate.open_tasks.len == 0 && work.delegate.remote_tasks.len == 0 && work.delegate.delete_tasks.len == 0 && work.delegate.remove_tasks.len == 0
}
