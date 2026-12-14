// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from git_panel.rs:3709-4185,9888-9931.
module gitpanel

// Ownership of the request and closure captures transfers into the pending map.
// The host invokes a completion only after the external operation settles.
fn (mut p GitPanel) queue_operation(request OperationContinuation, effect HostEffect, mut cx PanelContext) u64 {
	id := cx.emit(effect)
	p.ops.requests[id] = request
	return id
}

pub fn GitPanel.stage_status_for_entry(entry &GitStatusEntry, repo &Repository) StageStatus {
	// Check pending operations first, then the repository's fresh disk status,
	// and finally the row snapshot. Reading the stale row first makes staging
	// checkboxes briefly uncheck/check while a repository refresh arrives.
	if ops := repo.pending_ops[entry.repo_path] {
		// An errored last operation cannot predict stage state. Discarding only
		// unstaged changes also leaves the index alone and says nothing about it.
		if ops.ops.len > 0 && !ops.last_op_errored() && !last_op_keeps_staged_changes(&ops) {
			return if ops.staging() || ops.staged() { .staged } else { .unstaged }
		}
	}
	if status := repo.status_for_path(entry.repo_path) { return status.status.staging() }
	return entry.staging
}

pub fn (p &GitPanel) stage_status_for_directory(entry &GitTreeDirEntry, repo &Repository) StageStatus {
	if !p.view_mode.is_tree { return .unstaged }
	descendants := p.view_mode.state.directory_descendants[entry.key.id()] or { return .unstaged }
	show_placeholders := p.show_placeholders && !p.has_staged_changes()
	mut fully := 0
	mut any_staged := false
	for descendant in descendants {
		if show_placeholders && !descendant.status.is_created() {
			fully++
			any_staged = true
		} else {
			match GitPanel.stage_status_for_entry(&descendant, repo) {
				.staged {
					fully++
					any_staged = true
				}
				.partially_staged { any_staged = true }
				.unstaged {}
			}
		}
	}
	if descendants.len == 0 { return .unstaged }
	if fully == descendants.len { return .staged }
	return if any_staged { .partially_staged } else { .unstaged }
}

pub fn (mut p GitPanel) change_all_files_stage(stage bool, mut cx PanelContext) {
	repo := p.active_repository or { return }
	p.queue_operation(OperationContinuation{ kind: 'stage_all', repo_id: repo.id, stage: stage }, HostEffect{
		kind:    if stage { 'repository.stage_all' } else { 'repository.unstage_all' }
		repo_id: repo.id
	}, mut cx)
}

pub fn (mut p GitPanel) stage_all(mut cx PanelContext) { p.change_all_files_stage(true, mut cx) }

pub fn (mut p GitPanel) unstage_all(mut cx PanelContext) { p.change_all_files_stage(false, mut cx) }

pub fn (mut p GitPanel) toggle_staged_for_entry(entry &GitListEntry, intent StageIntent, mut cx PanelContext) {
	repo := p.active_repository or { return }
	mut stage := false
	mut entries := []GitStatusEntry{}
	match entry.kind {
		.status, .tree_status {
			entries << entry.entry.clone()
			stage = intent.resolve_with(GitPanel.stage_status_for_entry(&entry.entry, &repo))
			if stage {
				p.set_bulk_staging_anchor(entry.entry.repo_path.clone(), mut cx)
			} else if op := operation_bulk_staging_snapshot(&p) {
				if op.anchor == entry.entry.repo_path { p.bulk_staging = none }
			}
		}
		.header {
			stage = match intent {
				.stage { true }
				.unstage { false }
				.toggle { p.header_state(entry.header.header) != .selected }
			}
			for status in p.change_entries {
				current := GitPanel.stage_status_for_entry(&status, &repo)
				if entry.header.contains(&status, &repo)
					&& (current == .partially_staged || (current == .staged) != stage) {
					entries << status.clone()
				}
			}
		}
		.directory {
			stage = intent.resolve_with(p.stage_status_for_directory(&entry.directory, &repo))
			goal := if stage { StageStatus.staged } else { StageStatus.unstaged }
			if descendants := p.view_mode.state.directory_descendants[entry.directory.key.id()] {
				for status in descendants {
					if GitPanel.stage_status_for_entry(&status, &repo) != goal {
						entries << status.clone()
					}
				}
			}
		}
		.empty_section { return }
	}
	p.change_file_stage(stage, entries, mut cx)
}

pub fn (mut p GitPanel) change_file_stage(stage bool, entries []GitStatusEntry, mut cx PanelContext) {
	repo := p.active_repository or { return }
	mut paths := []string{}
	mut seen := map[string]bool{}
	for entry in entries {
		if entry.repo_path !in seen {
			paths << entry.repo_path.clone()
			seen[entry.repo_path.clone()] = true
		}
	}
	p.queue_operation(OperationContinuation{ kind: 'stage', repo_id: repo.id, stage: stage }, HostEffect{
		kind:    if stage { 'repository.stage_entries' } else { 'repository.unstage_entries' }
		repo_id: repo.id
		paths:   paths
	}, mut cx)
	// The host snapshot may contain queued pending operations. Refresh counts
	// immediately, then refresh again on an error, exactly like the Rust task.
	p.update_counts(&repo)
	cx.notify()
}

pub fn (mut p GitPanel) complete_stage(request_id u64, repository ?Repository, failure ?string, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind !in ['stage', 'stage_all'] { return }
	p.ops.requests.delete(request_id)
	if snapshot := repository {
		if active := operation_repository_snapshot(&p) {
			if active.id == snapshot.id { p.active_repository = snapshot.clone() }
		}
	}
	if message := failure {
		p.show_error_toast(if request.stage { 'add' } else { 'reset' }, message.clone(), mut cx)
	}
	if request.kind == 'stage_all' || failure != none {
		if repo := operation_repository_snapshot(&p) {
			if repo.id == request.repo_id { p.update_counts(&repo) }
		}
	}
	cx.notify()
}

pub fn (p &GitPanel) total_staged_count() int {
	return p.tracked_staged_count + p.new_staged_count + p.conflicted_staged_count
}

pub fn (mut p GitPanel) toggle_staged_for_selected(mut cx PanelContext) {
	kind := p.selection_target_kind() or { return }
	if kind == .multiple {
		entries := p.effective_status_entries()
		unstage := p.should_unstage(kind, entries.clone())
		p.change_file_stage(!unstage, entries.clone(), mut cx)
		return
	}
	index := p.selected_entry or { return }
	if index < 0 || index >= p.entries.len || p.is_resolved_conflict(index) { return }
	entry := p.entries[index].clone()
	intent := p.stage_intent_for_entry_index(index)
	p.toggle_staged_for_entry(&entry, intent, mut cx)
}

pub fn (mut p GitPanel) stage_range(mut cx PanelContext) {
	index := p.selected_entry or { return }
	p.stage_bulk(index, p.stage_intent_for_entry_index(index) != .unstage, mut cx)
}

pub fn (mut p GitPanel) stage_selected(mut cx PanelContext) {
	mut entries := []GitStatusEntry{}
	for entry in p.effective_status_entries() {
		if entry.staging != .staged { entries << entry.clone() }
	}
	if entries.len > 0 { p.change_file_stage(true, entries, mut cx) }
}

pub fn (mut p GitPanel) unstage_selected(mut cx PanelContext) {
	mut entries := []GitStatusEntry{}
	for entry in p.effective_status_entries() {
		if entry.staging != .unstaged { entries << entry.clone() }
	}
	if entries.len > 0 { p.change_file_stage(false, entries, mut cx) }
}

pub fn (mut p GitPanel) stage_section(mut cx PanelContext) {
	p.change_selected_section_stage(.stage, mut cx)
}

pub fn (mut p GitPanel) unstage_section(mut cx PanelContext) {
	p.change_selected_section_stage(.unstage, mut cx)
}

pub fn (mut p GitPanel) change_selected_section_stage(intent StageIntent, mut cx PanelContext) {
	index := p.selected_entry or { return }
	section := p.section_for_entry_index(index) or { return }
	p.toggle_staged_for_entry(&GitListEntry{ kind: .header, header: GitHeaderEntry{ header: section } }, intent, mut cx)
}

pub fn (mut p GitPanel) stage_bulk(index int, stage bool, mut cx PanelContext) {
	op := p.bulk_staging or { return }
	anchor := p.entry_by_path(op.anchor) or { return }
	// Only a staged anchor survives the next refresh; do not re-anchor on a
	// file that this gesture is about to unstage.
	if stage && index >= 0 && index < p.entries.len {
		if entry := p.entries[index].status_entry() {
			p.set_bulk_staging_anchor(entry.repo_path.clone(), mut cx)
		}
	}
	repo := p.active_repository or { return }
	start := if index < anchor { index } else { anchor }
	end := if index > anchor { index } else { anchor }
	mut entries := []GitStatusEntry{}
	if start >= 0 && end < p.entries.len {
		for entry in p.entries[start..end + 1] {
			if status := entry.status_entry() {
				// A range sweep must neither resolve conflicts nor un-resolve them.
				if !repo.had_conflict_on_last_merge_head_change(status.repo_path) {
					entries << status.clone()
				}
			}
		}
	}
	p.change_file_stage(stage, entries, mut cx)
}

pub fn (mut p GitPanel) set_bulk_staging_anchor(path string, mut cx PanelContext) {
	repo := p.active_repository or { return }
	p.bulk_staging = BulkStaging{ repo_id: repo.id, anchor: path }
}

fn operation_repository_snapshot(p &GitPanel) ?Repository {
	if repository := p.active_repository { return repository.clone() }
	return none
}

fn operation_snapshot(p &GitPanel, request_id u64) ?OperationContinuation {
	if request := p.ops.requests[request_id] { return request.clone() }
	return none
}

fn operation_bulk_staging_snapshot(p &GitPanel) ?BulkStaging {
	if value := p.bulk_staging { return value.clone() }
	return none
}

fn operation_upstream_snapshot(branch &Branch) ?Upstream {
	if value := branch.upstream { return value.clone() }
	return none
}
