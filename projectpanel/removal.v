// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

pub fn markdown_inline_code(text string) string {
	mut max_run := 0
	mut run := 0
	for ch in text {
		if ch == `\x60` {
			run++
			if run > max_run { max_run = run }
		} else {
			run = 0
		}
	}
	fence := '`'.repeat(max_run + 1)
	needs_padding := text.starts_with('`') || text.ends_with('`') || (text.starts_with(' ') && text.ends_with(' ') && text.trim_space() != '')
	return fence + if needs_padding { ' ' + text + ' ' + fence } else { text + fence }
}

pub fn build_removal_prompt(kind RemovalKind, names []string, dirty_buffers int) RemovalPrompt {
	message_start := if kind == .trash {
		'Do you want to trash'
	} else {
		'Are you sure you want to permanently delete'
	}
	mut message := ''
	if names.len == 1 {
		message = '${message_start} ${markdown_inline_code(names[0])}?'
	} else {
		mut listed := []string{}
		for name in names[..int_min(10, names.len)] { listed << markdown_inline_code(name) }
		omitted := int_max(0, names.len - 10)
		if omitted == 1 {
			listed << '.. 1 file not shown'
		} else if omitted > 1 {
			listed << '.. ${omitted} files not shown'
		}
		message = '${message_start} the following ${names.len} files?\n' + listed.join('\n')
	}
	if dirty_buffers == 1 && names.len == 1 {
		message += '\n\nIt has unsaved changes, which will be lost.'
	} else if dirty_buffers == 1 {
		message += '\n\n1 of these has unsaved changes, which will be lost.'
	} else if dirty_buffers > 1 {
		message += '\n\n${dirty_buffers} of these have unsaved changes, which will be lost.'
	}
	return RemovalPrompt{
		message:            message
		detail:             if kind == .delete {
			?string('This cannot be undone.')
		} else {
			none
		}
		confirmation_label: if kind == .trash { 'Trash' } else { 'Delete' }
	}
}

pub fn (mut panel ProjectPanel) trash(skip_prompt bool, mut cx PanelContext) {
	panel.remove(true, skip_prompt, mut cx)
}

pub fn (mut panel ProjectPanel) delete(skip_prompt bool, mut cx PanelContext) {
	panel.remove(false, skip_prompt, mut cx)
}

pub fn (mut panel ProjectPanel) remove(trash bool, skip_prompt bool, mut cx PanelContext) {
	items := panel.disjoint_effective_entries_excluding_roots(&cx)
	if items.len == 0 { return }
	project := panel.project_snapshot(&cx) or { return }
	mut selections := []SelectedEntry{}
	mut names := []string{}
	mut dirty_count := 0
	for selection in items {
		path := project.path_for_entry(selection.entry_id) or { continue }
		if path in project.dirty_paths { dirty_count++ }
		name := filename(path.path)
		if name == '' { continue }
		selections << selection
		names << name
	}
	if selections.len == 0 { return }
	id := cx.allocate_id()
	mut operation := Operation{ id: id, kind: 'remove', stage: 'remove', selections: selections, next_selection: panel.find_next_selection_after_deletion(items, &cx), flag: trash, index: names.len }
	if !skip_prompt {
		prompt := build_removal_prompt(if trash { .trash } else { .delete }, names, dirty_count)
		operation.stage = 'prompt'
		panel.continue_native(mut operation, NativeRequest{
			kind:    .prompt
			message: prompt.message
			detail:  prompt.detail
			buttons: [
				prompt.confirmation_label,
				'Cancel',
			]
		}, mut cx)
	} else {
		panel.launch_removal(mut operation, mut cx)
	}
}

fn (mut panel ProjectPanel) launch_removal(mut operation Operation, mut cx PanelContext) {
	operation.stage = 'remove'
	operation.results.clear()
	operation.waiting.clear()
	for selection in operation.selections {
		operation.waiting << cx.request(NativeRequest{
			kind:         if operation.flag {
				.trash_entry
			} else {
				.delete_entry
			}
			panel_id:     panel.id
			project_id:   panel.project
			workspace_id: panel.workspace
			worktree_id:  selection.worktree_id
			entry_id:     selection.entry_id
			retained_ids: [panel.project]
		})
	}
	panel.operations[operation.id] = operation.clone()
}

pub fn resolve_delete_entry(reply ?NativeReply, trash bool, worktree_id u64, mut cx PanelContext) DeleteEntryOutcome {
	value := reply or { return DeleteEntryOutcome{ kind: .deleted } }
	if value.missing { return DeleteEntryOutcome{ kind: .deleted } }
	mut outcome := DeleteEntryOutcome{ kind: .deleted }
	if failure := value.failure {
		cx.log('Failed to ${if trash { 'trash' } else { 'delete' }} an entry: ${failure}')
		outcome = DeleteEntryOutcome{ kind: .failed }
	} else if value.cancelled {
		outcome = DeleteEntryOutcome{ kind: .failed }
	} else if trash {
		if id := value.trash_id {
			outcome = DeleteEntryOutcome{ kind: .trashed, change: Change{ kind: 'trashed', to: ProjectPath{ worktree_id: worktree_id }, trash_id: id } }
		} else {
			cx.log('native trash completion omitted TrashId')
			outcome = DeleteEntryOutcome{ kind: .failed }
		}
	}
	return outcome
}

pub fn (mut panel ProjectPanel) finish_remove(mut operation Operation, mut cx PanelContext) {
	if operation.stage == 'prompt' {
		reply := operation.results[0].clone()
		if reply.failure != none || reply.cancelled || reply.answer != ?int(0) { return }
		panel.launch_removal(mut operation, mut cx)
		return
	}
	mut changes := []Change{}
	mut failed := 0
	for index, reply in operation.results {
		outcome := resolve_delete_entry(reply, operation.flag, operation.selections[index].worktree_id, mut cx)
		match outcome.kind {
			.failed { failed++ }
			.trashed {
				if change := outcome.change { changes << change.clone() }
			}
			.deleted {}
		}
	}
	if operation.flag { panel.record_changes(changes, mut cx) }
	if failed > 0 {
		panel.show_remove_failure_toast(operation.flag, operation.index, failed, mut cx)
	}
	if selection := operation.next_selection {
		panel.update_visible_entries(selection, false, true, mut cx)
	} else {
		panel.select_last(mut cx)
	}
}

pub fn (panel &ProjectPanel) show_remove_failure_toast(trash bool, total_count int, failed_count int, mut cx PanelContext) {
	word := if trash { 'trash' } else { 'delete' }
	noun := if total_count == 1 { 'file' } else { 'files' }
	panel.notify_error('Failed to ${word} ${failed_count} of ${total_count} ${noun}.', mut cx)
}

pub fn (panel &ProjectPanel) notify_error(message string, mut cx PanelContext) {
	if panel.workspace_alive(&cx) {
		cx.emit(NativeEffect{ kind: .toast, id: panel.workspace, message: message, text: 'XCircle:error:small:dismiss' })
	}
}

pub fn (panel &ProjectPanel) find_next_selection_after_deletion(sanitized_entries []SelectedEntry, cx &PanelContext) ?SelectedEntry {
	if sanitized_entries.len == 0 { return none }
	project := panel.project_snapshot(cx) or { return none }
	mut selected_tree := ?WorktreeSnapshot(none)
	for selection in sanitized_entries {
		tree := project.worktree_for_id(selection.worktree_id) or { continue }
		if current := borrow_tree(&selected_tree) {
			if tree.root_name <= current.root_name { continue }
		}
		selected_tree = tree.clone()
	}
	tree := selected_tree or { return none }
	mut selected := []SelectedEntry{}
	mut latest := ?Entry(none)
	for selection in sanitized_entries {
		if selection.worktree_id != tree.id { continue }
		selected << selection
		entry := tree.entry_for_id(selection.entry_id) or { continue }
		if current := borrow_entry(&latest) {
			order := cx.host.compare_paths(&current, &entry, .directories_first, .ascending) or { return none }
			if order >= 0 { continue }
		}
		latest = entry.clone()
	}
	entry := latest or { return none }
	parent := parent_path(entry.path) or { return none }
	parent_entry := tree.entry_for_path(parent.clone()) or { return none }
	mut siblings := []Entry{}
	for sibling in tree.child_entries(parent) {
		if sibling.id == entry.id || (SelectedEntry{tree.id, sibling.id} !in selected && (!cx.settings.hide_gitignore || !sibling.is_ignored)) {
			siblings << sibling.clone()
		}
	}
	sort_worktree_entries(mut siblings, cx.settings.sort_mode, cx.settings.sort_order, &cx.host) or { return none }
	for index, sibling in siblings {
		if sibling.id == entry.id {
			if index + 1 < siblings.len { return SelectedEntry{tree.id, siblings[index + 1].id} }
			if index > 0 { return SelectedEntry{tree.id, siblings[index - 1].id} }
			return SelectedEntry{tree.id, parent_entry.id}
		}
	}
	return none
}

pub fn (mut panel ProjectPanel) restore_file(skip_prompt bool, mut cx PanelContext) {
	selection := panel.selection_snapshot() or { return }
	located := panel.selected_sub_entry(&cx) or { return }
	if located.entry.is_dir() { return }
	project := panel.project_snapshot(&cx) or { return }
	path := project.path_for_entry(selection.entry_id) or { return }
	repository := project.repository_path(path.clone()) or { return }
	status := repository.status
	if status.index.modified + status.worktree.modified + status.index.deleted + status.worktree.deleted == 0 {
		return
	}
	name := filename(located.entry.path)
	if name == '' { return }
	id := cx.allocate_id()
	mut operation := Operation{
		id:            id
		kind:          'restore'
		filename:      name.clone()
		old_path:      path.clone()
		new_path:      ProjectPath{path.worktree_id, repository.repo_path}
		repository_id: repository.repository_id
		stage:         if skip_prompt {
			'checkout'
		} else {
			'prompt'
		}
	}
	request := if skip_prompt {
		NativeRequest{ kind: .checkout_files, repository_id: repository.repository_id, path: repository.repo_path, message: 'HEAD' }
	} else {
		NativeRequest{
			kind:    .prompt
			message: 'Discard changes to ${markdown_inline_code(name)}?'
			buttons: [
				'Restore',
				'Cancel',
			]
		}
	}
	panel.continue_native(mut operation, request, mut cx)
}

pub fn (mut panel ProjectPanel) add_to_gitignore(mut cx PanelContext) {
	panel.add_git_exclude(false, mut cx)
}

pub fn (mut panel ProjectPanel) add_to_git_info_exclude(mut cx PanelContext) {
	panel.add_git_exclude(true, mut cx)
}

fn (mut panel ProjectPanel) add_git_exclude(info bool, mut cx PanelContext) {
	selection := panel.selection_snapshot() or { return }
	located := panel.selected_sub_entry(&cx) or { return }
	project := panel.project_snapshot(&cx) or { return }
	path := project.path_for_entry(selection.entry_id) or { return }
	repo := project.repository_path(path.clone()) or { return }
	id := panel.start_native('git_exclude', NativeRequest{
		kind:          if info {
			.add_git_info_exclude
		} else {
			.add_gitignore
		}
		repository_id: repo.repository_id
		path:          repo.repo_path
		is_dir:        located.entry.is_dir()
	}, mut cx)
	mut operation := panel.operation_snapshot(id) or { return }
	operation.flag = info
	panel.operations[id] = operation
}

pub fn (mut panel ProjectPanel) finish_operation(mut operation Operation, mut cx PanelContext) {
	if operation.results.len == 0 { return }
	reply := operation.results.last().clone()
	match operation.kind {
		'preload' {
			if reply.failure == none && !reply.cancelled {
				panel.preload_initial_entry_icons(mut cx)
			}
		}
		'rename_after_transfer' {
			if reply.failure == none && !reply.cancelled {
				panel.rename_impl(operation.selection_range, mut cx)
			}
		}
		'sticky_scroll' {
			if reply.failure != none || reply.cancelled { return }
			if operation.stage == 'first' {
				operation.stage = 'second'
				operation.results.clear()
				panel.continue_native(mut operation, NativeRequest{ kind: .next_frame }, mut cx)
			} else {
				panel.scroll_handle.offset.y += 1
				cx.emit(NativeEffect{ kind: .set_scroll_offset, id: panel.scroll_handle.id, point: panel.scroll_handle.offset })
				cx.notify(panel.id)
			}
		}
		'edit' { panel.finish_edit(mut operation, reply, mut cx) }
		'transfer' { panel.finish_transfer(operation, mut cx) }
		'remove' { panel.finish_remove(mut operation, mut cx) }
		'external_drop' { panel.finish_external_drop(mut operation, reply, mut cx) }
		'download' { panel.finish_download(mut operation, reply, mut cx) }
		'drag_copy', 'drag_move' { panel.finish_drag_transfer(mut operation, mut cx) }
		'restore' {
			if operation.stage == 'prompt' {
				if reply.failure == none && !reply.cancelled && reply.answer == ?int(0) {
					operation.stage = 'checkout'
					operation.results.clear()
					panel.continue_native(mut operation, NativeRequest{ kind: .checkout_files, repository_id: operation.repository_id, path: operation.new_path.path.clone(), message: 'HEAD' }, mut cx)
				}
			} else {
				if failure := reply.failure {
					panel.notify_error('Failed to restore ${operation.filename}: ${failure}', mut cx)
				}
				cx.emit(NativeEffect{ kind: .reload_buffer, id: panel.project, worktree_id: operation.old_path.worktree_id, message: operation.old_path.path })
			}
		}
		'git_exclude' {
			if failure := reply.failure {
				panel.notify_error('Failed to add to ${if operation.flag {
					'.git/info/exclude'
				} else {
					'.gitignore'
				}}: ${failure}', mut cx)
			}
		}
		'open' {
			if failure := reply.failure {
				custom := reply.error_code in ['disconnected', 'unshared_item'] || (reply.error_code == 'internal' && failure.contains('File is too large to load'))
				message := match reply.error_code {
					'disconnected' {
						if operation.flag {
							'Disconnected from SSH host'
						} else {
							'Disconnected from remote project'
						}
					}
					'unshared_item' {
						'${operation.filename} is not shared by the host. This could be because it has been marked as `private`'
					}
					else { failure }
				}
				cx.emit(NativeEffect{ kind: .prompt_error, id: panel.workspace, message: 'Failed to open file', text: message, flag: custom })
			}
		}
		'move' {
			if failure := reply.failure {
				panel.notify_error(explain_move_error(failure, reply.already_exists, MoveNames{operation.old_path.path, operation.new_path.path}), mut cx)
			}
		}
		else {
			if failure := reply.failure { cx.log(failure) }
		}
	}
}

fn borrow_tree(value ?&WorktreeSnapshot) ?WorktreeSnapshot {
	if tree := value { return tree.clone() }
	return none
}

fn borrow_entry(value ?&Entry) ?Entry {
	if entry := value { return entry.clone() }
	return none
}
