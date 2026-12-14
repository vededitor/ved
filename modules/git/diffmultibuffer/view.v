// SPDX-License-Identifier: GPL-3.0-or-later
module diffmultibuffer

import modules.project.lsplogstore as native

pub fn new_view(branch native.Entity, capability Capability, empty_label string, configure native.Entity, project native.Entity, workspace native.Entity, identity &native.Entity, mut host Host) DiffMultibuffer {
	mut owned_workspace := workspace
	defer { owned_workspace.release() }
	focus := host.create_focus()
	buffer := host.create_multibuffer(capability)
	host.expand_all_hunks(&buffer)
	editor := host.create_editor(host.editor_style(), buffer.clone(), project, owned_workspace.clone())
	host.configure(&editor, configure)
	host.show_review_button(&editor, true)
	editor_subscription := host.bind(Binding{ kind: .editor, target: [editor.clone()], view: identity.downgrade() })
	primary := host.primary_editor(&editor)
	review_subscription := host.bind(Binding{ kind: .review, target: [primary], view: identity.downgrade() })
	branch_subscription := host.bind(Binding{ kind: .branch, target: [branch.clone()], view: identity.downgrade() })
	settings := host.settings()
	host.detach(host.bind(Binding{ kind: .settings, view: identity.downgrade() }))
	task := host.spawn(refresh(identity.downgrade()))
	joined_editor := host.join_subscriptions([editor_subscription, review_subscription])
	return DiffMultibuffer{
		identity:          identity.downgrade()
		workspace:         owned_workspace.downgrade()
		focus:             focus
		buffer:            buffer
		diff_list:         branch
		split_editor:      editor
		empty_label:       empty_label
		task:              [task]
		subscription:      host.join_subscriptions([
			branch_subscription,
			joined_editor,
		])
		previous_settings: settings
	}
}

pub fn (mut view DiffMultibuffer) review_comments_changed(event &EditorEvent, mut host Host) {
	if event.kind == .review_comments_changed {
		view.review_comment_count = event.total_count
		host.notify()
	}
}

pub fn (mut view DiffMultibuffer) branch_changed(event BranchEvent, mut host Host) {
	if event == .diff_base_changed { view.pending_scroll = none }
	view.task = [host.spawn(refresh(view.identity.clone()))]
}

pub fn (mut view DiffMultibuffer) settings_changed(mut host Host) {
	settings := host.settings()
	if settings.sort_by != view.previous_settings.sort_by || settings.group_by != view.previous_settings.group_by || settings.tree_view != view.previous_settings.tree_view || settings.collapse_untracked_diff != view.previous_settings.collapse_untracked_diff {
		view.task = [host.spawn(refresh(view.identity.clone()))]
	}
	view.previous_settings = settings
}

pub fn (view &DiffMultibuffer) diff_base(mut host Host) DiffBaseView {
	return host.diff_base(&view.diff_list)
}

pub fn (view &'a DiffMultibuffer) branch_diff['a]() &'a native.Entity { return &view.diff_list }

pub fn (view &DiffMultibuffer) repo(mut host Host) ?native.Entity {
	return host.repository(&view.diff_list)
}

pub fn (mut view DiffMultibuffer) set_repo(repo []native.Entity, mut host Host) {
	assert repo.len <= 1
	host.set_repository(&view.diff_list, repo)
}

pub fn (view &DiffMultibuffer) is_dirty(mut host Host) bool {
	return host.buffer_state(&view.buffer).dirty
}

pub fn (view &DiffMultibuffer) has_conflict(mut host Host) bool {
	return host.buffer_state(&view.buffer).has_conflict
}

pub fn (view &'a DiffMultibuffer) multibuffer['a]() &'a native.Entity { return &view.buffer }

pub fn (mut view DiffMultibuffer) move_to_entry(entry StatusEntry, mut host Host) {
	mut repo := host.repository(&view.diff_list) or { return }
	defer { repo.release() }
	key := project_diff_path_key(&repo, &entry.repo_path, entry.status, mut host)
	view.move_to_path(key, mut host)
}

pub fn (mut view DiffMultibuffer) move_to_project_path(path &ProjectPath, mut host Host) {
	mut repo := host.repository(&view.diff_list) or { return }
	defer { repo.release() }
	repo_path := host.project_to_repo(&repo, path) or { return }
	status := host.status_for_path(&repo, &repo_path) or { FileStatus{ kind: .untracked } }
	key := project_diff_path_key(&repo, &repo_path, status, mut host)
	view.move_to_path(key, mut host)
}

pub fn (mut view DiffMultibuffer) move_to_beginning(mut host Host) {
	anchor := MultiAnchor{ kind: .minimum }
	host.select(&view.split_editor, [MultiRange{ start: anchor, end: anchor }], .default_effect)
}

pub fn (mut view DiffMultibuffer) move_to_path(path PathKey, mut host Host) {
	if position := host.location(&view.buffer, &path) {
		host.select(&view.split_editor, [MultiRange{ start: position, end: position }], .focused)
	} else {
		view.pending_scroll = path
	}
}

pub fn (view &DiffMultibuffer) autoscroll(mut host Host) { host.autoscroll_fit(&view.split_editor) }

pub fn (view &DiffMultibuffer) calculate_changed_lines(mut host Host) (u32, u32) {
	state := host.buffer_state(&view.buffer)
	return state.added_lines, state.deleted_lines
}

/// Returns the total count of review comments across all hunks/files.
pub fn (view &DiffMultibuffer) total_review_comment_count() u64 { return view.review_comment_count }

/// Returns a reference to the splittable editor.
pub fn (view &'a DiffMultibuffer) editor['a]() &'a native.Entity { return &view.split_editor }

pub fn (view &DiffMultibuffer) selected_ranges(mut host Host) SelectedRanges {
	selection := host.selections(&view.split_editor, .primary)
	mut has_selection := false
	for range in selection.ranges {
		if range.start != range.end {
			has_selection = true
			break
		}
	}
	if has_selection {
		return SelectedRanges{ has_selection: true, ranges: selection.ranges.clone() }
	}
	snapshot := host.snapshot(&view.buffer)
	if excerpt := host.excerpt_containing(&snapshot, MultiRange{ start: selection.head, end: selection.head }) {
		if start := host.anchor_in_buffer(&snapshot, excerpt.start) {
			if end := host.anchor_in_buffer(&snapshot, excerpt.end) {
				return SelectedRanges{ ranges: [MultiRange{ start: start, end: end }] }
			}
		}
	}
	return SelectedRanges{}
}

/// Ranges for a toolbar stage/unstage action: the selection, or the cursor
/// (a zero-width range that resolves to the single hunk under it) when
/// there is no selection. Unlike [`Self::selected_ranges`], this never
/// widens to the whole excerpt, so actions affect one hunk at a time.
pub fn (view &DiffMultibuffer) hunk_action_ranges(mut host Host) []MultiRange {
	return host.selections(&view.split_editor, .primary).ranges.clone()
}

pub fn (mut view DiffMultibuffer) stage_or_unstage_selected_hunks(stage bool, move_to_next bool, mut host Host) {
	ranges := view.hunk_action_ranges(mut host)
	// Route through the editor's delegated stage path, the same path taken
	// by the hunk buttons (on either side of a split) and the keyboard.
	// For staging, dirty buffers are saved first, exactly as they are when
	// staging from the uncommitted diff or a normal editor.
	host.stage_hunks(&view.split_editor, stage, ranges)
	if move_to_next { host.go_to_hunk(&view.split_editor) }
}

pub fn (mut view DiffMultibuffer) restore_selected_hunks(move_to_next bool, mut host Host) {
	ranges := view.hunk_action_ranges(mut host)
	hunks := host.restore_hunks(&view.split_editor, ranges)
	if hunks.len > 0 { host.apply_restore(&view.split_editor, hunks) }
	if move_to_next { host.go_to_hunk(&view.split_editor) }
}

pub fn (mut view DiffMultibuffer) handle_editor_event(event &EditorEvent, mut host Host) {
	if event.kind == .selections_changed && event.local {
		// Only follow the git panel selection from the view the user is
		// actually interacting with. Background (non-active) diff views
		// refresh on their own and must not hijack the panel selection.
		if !host.focus_state(&view.split_editor, &view.focus).editor_contains_focused { return }
		host.emit(event.clone())
		path := view.active_project_path(mut host) or { return }
		if workspace := view.workspace.upgrade() {
			mut owner := workspace
			defer { owner.release() }
			host.select_git_panel_entry(&owner, path)
		}
	} else if event.kind == .saved {
		view.task = [host.spawn(refresh(view.identity.clone()))]
	}
	if host.focus_state(&view.split_editor, &view.focus).editor_contains_focused && host.buffer_state(&view.buffer).empty {
		host.focus_handle(&view.focus)
	}
}

pub fn (view &DiffMultibuffer) active_project_path(mut host Host) ?ProjectPath {
	position := host.selections(&view.split_editor, .focused).head
	mut focused_buffer := host.editor_buffer(&view.split_editor, .focused)
	defer { focused_buffer.release() }
	focused_snapshot := host.snapshot(&focused_buffer)
	focused_anchor := host.anchor_to_buffer(&focused_snapshot, position) or { return none }
	path := host.path_for_buffer(&focused_snapshot, focused_anchor.buffer_id) or { return none }
	main_position := host.location(&view.buffer, &path) or { return none }
	snapshot := host.snapshot(&view.buffer)
	anchor := host.anchor_to_buffer(&snapshot, main_position) or { return none }
	mut buffer := host.buffer_for_id(&view.buffer, anchor.buffer_id) or { return none }
	defer { buffer.release() }
	return host.file_path(&buffer)
}

pub fn (mut view DiffMultibuffer) added_to_workspace(workspace &native.Entity, mut host Host) {
	host.added_to_workspace(&view.split_editor, workspace)
}

pub fn (mut view DiffMultibuffer) deactivated(mut host Host) { host.deactivate(&view.split_editor) }

pub fn (mut view DiffMultibuffer) navigate(data native.Entity, mut host Host) bool {
	return host.navigate(&view.split_editor, data)
}

pub fn (mut view DiffMultibuffer) set_nav_history(history native.Entity, mut host Host) {
	host.set_nav_history(&view.split_editor, history)
}

pub fn (view &DiffMultibuffer) for_each_project_item(mut visitor ItemVisitor, mut host Host) {
	items := host.project_items(&view.split_editor)
	for item in items { visitor.visit(item.id, &item.value) }
}

pub fn (mut view DiffMultibuffer) save(options SaveOptions, project native.Entity, mut host Host) native.Entity {
	return host.save(&view.split_editor, options, project)
}

pub fn (mut view DiffMultibuffer) reload(project native.Entity, mut host Host) native.Entity {
	return host.reload(&view.split_editor, project)
}

pub fn (view &DiffMultibuffer) excerpt_paths(mut host Host) []string {
	mut buffer := host.editor_buffer(&view.split_editor, .primary)
	defer { buffer.release() }
	snapshot := host.snapshot(&buffer)
	mut paths := []string{}
	for excerpt in snapshot.excerpts {
		path := host.path_for_buffer(&snapshot, excerpt.start.buffer_id) or { panic('excerpt buffer has no path') }
		paths << path.path.clone()
	}
	return paths
}

/// Returns the real (worktree-relative) path of each excerpted buffer, in
/// the order the excerpts appear in the multibuffer. Unlike
/// [`Self::excerpt_paths`], this resolves the buffer's actual `File` rather
/// than the (possibly synthetic) `PathKey` path used for sorting.
pub fn (view &DiffMultibuffer) excerpt_file_paths(mut host Host) []string {
	mut buffer := host.editor_buffer(&view.split_editor, .primary)
	defer { buffer.release() }
	snapshot := host.snapshot(&buffer)
	mut paths := []string{}
	mut last := ?u64(none)
	for excerpt in snapshot.excerpts {
		id := excerpt.start.buffer_id
		if last == ?u64(id) { continue }
		last = id
		if actual := host.buffer_for_id(&buffer, id) {
			mut owned := actual
			defer { owned.release() }
			if path := host.file_path(&owned) { paths << path.path.clone() }
		}
	}
	return paths
}

pub fn (view &DiffMultibuffer) focus_handle(mut host Host) native.Entity {
	return if host.buffer_state(&view.buffer).empty {
		view.focus.clone()
	} else {
		host.editor_focus(&view.split_editor)
	}
}

pub fn (mut view DiffMultibuffer) render(mut host Host) RenderPlan {
	empty := host.buffer_state(&view.buffer).empty
	loading := host.base_loading(&view.diff_list) || (view.task.len > 0 && !host.task_ready(&view.task[0]))
	mut children := []RenderPlan{}
	if empty && loading {
		children << RenderPlan{ kind: 'icon', text: 'LoadCircle', size: 'TextSize.Large.rems', color: 'accent', rotation_seconds: 3 }
	} else if empty {
		mut remote := []RenderPlan{}
		if workspace := view.workspace.upgrade() {
			mut owned := workspace
			defer { owned.release() }
			if button := host.remote_button(&owned) { remote << button }
		}
		if remote.len == 0 { remote << RenderPlan{ kind: 'label', text: 'Remote up to date' } }
		key_focus := view.focus_handle(mut host)
		close := RenderPlan{ kind: 'button', id: 'project-diff-close-button', text: 'Close', key_binding: host.close_keybinding(&key_focus), close_focus: [key_focus] }
		children << RenderPlan{
			kind:     'v_flex'
			gap:      1
			children: [
				RenderPlan{ kind: 'h_flex', justify_around: true, children: [RenderPlan{ kind: 'label', text: view.empty_label.clone() }] },
				RenderPlan{ kind: 'h_flex', justify_around: true, children: remote },
				RenderPlan{ kind: 'h_flex', justify_around: true, margin_top: 1, children: [close] },
			]
		}
	} else {
		children << RenderPlan{ kind: 'editor', owners: [view.split_editor.clone()] }
	}
	return RenderPlan{ kind: 'div', key_context: if empty { 'EmptyPane' } else { 'GitDiff' }, background: 'editor_background', flex: true, items_center: true, justify_center: true, size_full: true, owners: [view.focus.clone()], children: children }
}

pub fn (plan &RenderPlan) close_clicked(mut host Host) {
	assert plan.close_focus.len == 1
	host.focus_handle(&plan.close_focus[0])
	host.dispatch_close()
}
