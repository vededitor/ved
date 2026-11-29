// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from git_panel.rs:3140-3707.
module gitpanel

pub fn (mut p GitPanel) revert_selected(skip_prompt bool, mut cx PanelContext) {
	p.revert_entries(p.discard_targets(), skip_prompt, mut cx)
}

// A partially staged file has two displayed rows. Discarding its Unstaged row
// keeps the index, while a mark in both sections discards its complete diff.
pub fn (p &GitPanel) discard_targets() []DiscardTarget {
	mut targets := []DiscardTarget{}
	if p.use_selected_entry() {
		mut scope := DiscardScope.all
		if index := p.selected_entry {
			if section := p.section_for_entry_index(index) {
				if section == .unstaged { scope = .unstaged }
			}
		}
		for entry in p.effective_status_entries() {
			targets << DiscardTarget.new(entry.clone(), scope)
		}
		return targets
	}
	mut indices := map[string]int{}
	mut coverage := MarkedDirectoryCoverage{}
	mut scope := DiscardScope.all
	for index, entry in p.entries {
		if entry.kind == .header {
			scope = if entry.header.header == .unstaged { .unstaged } else { .all }
		}
		covered := coverage.observe(&entry, p.marked_directories)
		status := entry.status_entry() or { continue }
		if !covered && !p.row_is_marked(index) { continue }
		if existing := indices[status.repo_path] {
			// Selecting a file in both sections loses its whole diff.
			if scope == .all { targets[existing].scope = .all }
		} else {
			indices[status.repo_path.clone()] = targets.len
			targets << DiscardTarget.new(status.clone(), scope)
		}
	}
	return targets
}

// A directory is eligible only if every descendant is newly created.
pub fn (p &GitPanel) selected_ignorable_path() ?IgnorablePath {
	index := p.selected_entry or { return none }
	if index < 0 || index >= p.entries.len { return none }
	entry := &p.entries[index]
	if directory := entry.directory_entry() {
		descendants := p.directory_descendants(index) or { return none }
		for child in descendants { if !child.status.is_created() { return none } }
		return IgnorablePath{ path: directory.key.path.clone(), is_directory: true }
	}
	status := entry.status_entry() or { return none }
	if status.status.is_created() { return IgnorablePath{ path: status.repo_path.clone() } }
	return none
}

pub fn (p &GitPanel) selected_ignorable_paths() []IgnorablePath {
	mut result := []IgnorablePath{}
	if kind := p.selection_target_kind() {
		if kind == .multiple {
			entries := p.effective_status_entries()
			for entry in entries { if !entry.status.is_created() { return []IgnorablePath{} } }
			for entry in entries { result << IgnorablePath{ path: entry.repo_path.clone() } }
			return result
		}
	}
	if selected := p.selected_ignorable_path() { result << selected.clone() }
	return result
}

pub fn (mut p GitPanel) add_to_gitignore(mut cx PanelContext) {
	p.add_ignorable_paths(false, mut cx)
}

pub fn (mut p GitPanel) add_to_git_info_exclude(mut cx PanelContext) {
	p.add_ignorable_paths(true, mut cx)
}

fn (mut p GitPanel) add_ignorable_paths(info_exclude bool, mut cx PanelContext) {
	paths := p.selected_ignorable_paths()
	if paths.len == 0 { return }
	repo := p.active_repository or { return }
	for path in paths {
		p.queue_operation(OperationContinuation{
			kind:    'ignore'
			repo_id: repo.id
			message: if info_exclude {
				'add to .git/info/exclude'
			} else {
				'add to .gitignore'
			}
		}, HostEffect{
			kind:    if info_exclude {
				'repository.add_path_to_git_info_exclude'
			} else {
				'repository.add_path_to_gitignore'
			}
			repo_id: repo.id
			paths:   [path.path.clone()]
			flag:    path.is_directory
		}, mut cx)
	}
}

pub fn (mut p GitPanel) complete_ignore(request_id u64, failure ?string, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'ignore' { return }
	p.ops.requests.delete(request_id)
	if message := failure { p.show_error_toast(request.message.clone(), message.clone(), mut cx) }
}

pub fn (mut p GitPanel) revert_entries(targets []DiscardTarget, skip_prompt bool, mut cx PanelContext) {
	if targets.len == 0 { return }
	repo := p.active_repository or { return }
	mut staged := []GitStatusEntry{}
	mut tracked := []DiscardTarget{}
	mut untracked := []GitStatusEntry{}
	for target in targets {
		if target.scope == .all && target.entry.status.staging().has_staged() {
			staged << target.entry.clone()
		}
		if target.is_trashed() {
			untracked << target.entry.clone()
		} else {
			tracked << target.clone()
		}
	}
	mut all_unstaged := true
	mut keeps_staged := false
	for target in tracked {
		all_unstaged = all_unstaged && target.scope == .unstaged
		keeps_staged = keeps_staged || target.keeps_staged_changes()
	}
	changes := if all_unstaged && keeps_staged { 'unstaged changes' } else { 'changes' }
	mut message := ''
	mut confirm := ''
	if tracked.len + untracked.len == 1 {
		entry := if tracked.len > 0 { tracked[0].entry.clone() } else { untracked[0].clone() }
		if entry.status.is_deleted() {
			message = 'Are you sure you want to restore '
			confirm = 'Restore File'
		} else if untracked.len > 0 {
			message = 'Trash '
			confirm = 'Trash'
		} else {
			message = 'Are you sure you want to discard ${changes} to '
			confirm = 'Discard Changes'
		}
		message += '`${entry.display_name(p.project.path_style)}`?'
	} else if untracked.len == 0 {
		message = 'Discard ${changes} to ${tracked.len} files?'
		confirm = 'Discard'
	} else if tracked.len == 0 {
		message = 'Trash ${untracked.len} files?'
		confirm = 'Trash'
	} else {
		message = 'Discard ${changes} to ${tracked.len} files and trash ${untracked.len} files?'
		confirm = 'Discard and Trash'
	}
	// Resolve paths NOW, before entering the asynchronous continuation.
	mut paths := []ProjectPath{}
	for entry in untracked {
		if path := repo.repo_path_to_project_path(entry.repo_path) { paths << path.clone() }
	}
	request := OperationContinuation{ kind: 'discard', repo_id: repo.id, tracked: tracked, staged: staged, trash_project_paths: paths }
	if skip_prompt {
		p.apply_discard(request, mut cx)
	} else {
		p.queue_operation(request, HostEffect{
			kind:    'window.prompt'
			message: message
			choices: [
				confirm,
				'Cancel',
			]
			detail:  'warning'
		}, mut cx)
	}
}

pub fn (mut p GitPanel) complete_discard_prompt(request_id u64, selection ?int, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind !in ['discard', 'restore_tracked', 'clean_all'] { return }
	p.ops.requests.delete(request_id)
	if selected := selection {
		if selected != 0 { return }
	} else {
		return
	}
	match request.kind {
		'restore_tracked' { p.perform_checkout(request.tracked.clone(), mut cx) }
		'clean_all' {
			p.queue_trash(request.repo_id, request.trash_project_paths.clone(), true, mut cx)
		}
		else { p.apply_discard(request.clone(), mut cx) }
	}
}

fn (mut p GitPanel) apply_discard(request OperationContinuation, mut cx PanelContext) {
	if request.staged.len > 0 { p.change_file_stage(false, request.staged.clone(), mut cx) }
	if request.tracked.len > 0 { p.perform_checkout(request.tracked.clone(), mut cx) }
	if request.trash_project_paths.len > 0 {
		p.queue_trash(request.repo_id, request.trash_project_paths.clone(), false, mut cx)
	}
}

pub fn (mut p GitPanel) perform_checkout(targets []DiscardTarget, mut cx PanelContext) {
	repo := p.active_repository or { return }
	mut paths := []ProjectPath{}
	for target in targets {
		if path := repo.repo_path_to_project_path(target.entry.repo_path) { paths << path.clone() }
	}
	p.queue_operation(OperationContinuation{ kind: 'checkout', phase: 'open_buffers', repo_id: repo.id, tracked: targets }, HostEffect{
		kind:          'project.open_buffers'
		repo_id:       repo.id
		project_paths: paths
	}, mut cx)
}

// The host supplies all open-buffer results together; failed opens are omitted,
// as in the Rust filter_map over successful buffer results. Only the identities
// are retained here: dirty state must be read again after checkout has settled.
pub fn (mut p GitPanel) complete_checkout_buffers(request_id u64, buffers []BufferReloadSnapshot, mut cx PanelContext) {
	original := operation_snapshot(&p, request_id) or { return }
	if original.kind != 'checkout' || original.phase != 'open_buffers' { return }
	mut request := original.clone()
	request.phase = 'checkout'
	request.buffers = buffers
	mut all := []string{}
	mut unstaged := []string{}
	for target in request.tracked {
		if target.scope == .unstaged {
			unstaged << target.entry.repo_path.clone()
		} else {
			all << target.entry.repo_path.clone()
		}
	}
	for group, paths in [all, unstaged] {
		if paths.len == 0 { continue }
		id := p.queue_operation(OperationContinuation{ kind: 'checkout_part', parent_id: request_id, repo_id: request.repo_id, part_index: group }, HostEffect{
			kind:    'repository.checkout_files'
			repo_id: request.repo_id
			paths:   paths.clone()
			message: if group == 0 { 'HEAD' } else { '' }
			flag:    group == 0
		}, mut cx)
		request.waiting << id
	}
	p.ops.requests[request_id] = request.clone()
	p.update_visible_entries(mut cx)
	if request.waiting.len == 0 { p.finish_checkout(request_id, mut cx) }
}

pub fn (mut p GitPanel) complete_checkout_part(request_id u64, failure ?string, mut cx PanelContext) {
	part := operation_snapshot(&p, request_id) or { return }
	if part.kind != 'checkout_part' { return }
	p.ops.requests.delete(request_id)
	original := operation_snapshot(&p, part.parent_id) or { return }
	mut parent := original.clone()
	parent.waiting = parent.waiting.filter(it != request_id)
	if message := failure { parent.failures[part.part_index] = message.clone() }
	p.ops.requests[part.parent_id] = parent.clone()
	// Dropping a checkout cancels it while leaving its pending op running.
	// Wait for BOTH tasks before reporting the first error.
	if parent.waiting.len == 0 { p.finish_checkout(part.parent_id, mut cx) }
}

fn (mut p GitPanel) finish_checkout(request_id u64, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	p.ops.requests.delete(request_id)
	if request.failures.len > 0 {
		p.update_visible_entries(mut cx)
		// join_all reports the first error in request order, not completion order.
		message := request.failures[0] or { request.failures[1] }
		p.show_error_toast('checkout', message.clone(), mut cx)
		return
	}
	mut ids := []string{}
	for buffer in request.buffers { ids << buffer.id.str() }
	if ids.len == 0 { return }
	// The source retains live Buffer entities while the checkout tasks run.
	// Query their current dirty flags only now, after both checkouts succeeded,
	// so edits made during checkout are included and already-clean buffers are
	// not reloaded using stale open-time snapshots.
	mut continuation := request.clone()
	continuation.phase = 'read_dirty_states'
	p.queue_operation(continuation, HostEffect{
		kind:    'buffer.read_dirty_states'
		paths:   ids
		repo_id: request.repo_id
	}, mut cx)
}

pub fn (mut p GitPanel) complete_checkout_dirty_states(request_id u64, buffers []BufferReloadSnapshot, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'checkout' || request.phase != 'read_dirty_states' { return }
	mut current := map[u64]bool{}
	for buffer in buffers { current[buffer.id] = buffer.dirty }
	// The host must supply every retained buffer. An incomplete response stays
	// pending rather than inventing a clean state for an omitted buffer.
	for buffer in request.buffers { if buffer.id !in current { return } }
	p.ops.requests.delete(request_id)
	mut ids := []string{}
	for buffer in request.buffers {
		if current[buffer.id] { ids << buffer.id.str() }
	}
	if ids.len > 0 {
		cx.emit(HostEffect{ kind: 'buffer.reload_all', paths: ids, repo_id: request.repo_id })
	}
}

fn entry_prompt_details(entries []GitStatusEntry) string {
	mut details := []string{}
	for i, entry in entries {
		if i == 5 { break }
		details << entry.repo_path.all_after_last('/')
	}
	mut text := details.join('\n')
	if entries.len > 5 { text += '\nand ${entries.len - 5} more…' }
	return text
}

pub fn (mut p GitPanel) restore_tracked_files(mut cx PanelContext) {
	candidates := p.directory_context_descendants() or { p.change_entries.clone() }
	entries := GitPanel.staged_tracked_entries(candidates)
	if entries.len == 0 { return }
	mut targets := []DiscardTarget{}
	for entry in entries { targets << DiscardTarget.new(entry.clone(), .all) }
	if entries.len == 1 {
		p.revert_entries(targets, false, mut cx)
		return
	}
	p.queue_operation(OperationContinuation{ kind: 'restore_tracked', tracked: targets }, HostEffect{
		kind:    'window.prompt'
		message: 'Discard changes to these files?'
		detail:  entry_prompt_details(entries)
		choices: ['Restore Tracked Files', 'Cancel']
	}, mut cx)
}

pub fn (mut p GitPanel) clean_all(mut cx PanelContext) {
	repo := p.active_repository or { return }
	mut entries := []GitStatusEntry{}
	// Files already added to the index are not untracked. Trashing those would
	// discard their staged contents as well.
	for entry in p.change_entries { if entry.status.is_untracked() { entries << entry.clone() } }
	if entries.len == 0 { return }
	if entries.len == 1 {
		p.revert_entries([DiscardTarget.new(entries[0].clone(), .all)], false, mut cx)
		return
	}
	mut paths := []ProjectPath{}
	for entry in entries {
		if path := repo.repo_path_to_project_path(entry.repo_path) { paths << path.clone() }
	}
	p.queue_operation(OperationContinuation{ kind: 'clean_all', repo_id: repo.id, trash_project_paths: paths }, HostEffect{
		kind:    'window.prompt'
		message: 'Trash these files?'
		detail:  entry_prompt_details(entries)
		choices: ['Trash', 'Cancel']
	}, mut cx)
}

fn (mut p GitPanel) queue_trash(repo_id u64, paths []ProjectPath, parallel bool, mut cx PanelContext) {
	p.queue_operation(OperationContinuation{ kind: 'trash', repo_id: repo_id, project_paths: paths.clone(), stage: parallel }, HostEffect{
		kind:          if parallel {
			'project.trash_files_parallel'
		} else {
			'project.trash_files_sequential'
		}
		repo_id:       repo_id
		project_paths: paths
	}, mut cx)
}

pub fn (mut p GitPanel) complete_trash_files(request_id u64, errors []string, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'trash' { return }
	p.ops.requests.delete(request_id)
	if errors.len == 0 { return }
	message := if request.stage {
		'Failed to trash ${errors.len} of ${request.project_paths.len} files: ${errors[0]}'
	} else {
		errors[0].clone()
	}
	cx.emit(HostEffect{
		kind:    'window.error_prompt'
		message: if request.stage {
			'Failed to trash files'
		} else {
			'Failed to revert changes'
		}
		detail:  message
	})
}
