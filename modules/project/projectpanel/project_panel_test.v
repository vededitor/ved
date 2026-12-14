// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

fn fixture_compare(a &Entry, b &Entry, _mode SortMode, order SortOrder) !int {
	value := if a.path == b.path {
		0
	} else if a.path < b.path {
		-1
	} else {
		1
	}
	return if order == .ascending { value } else { -value }
}

fn fixture_icon(path string, _is_dir bool, _expanded bool) !string { return 'icon:' + path }

fn fixture_folder(path string, indicator FolderIndicator, expanded bool) !EntryIcons {
	return EntryIcons{
		chevron: if indicator in [.chevron, .both] {
			?string(if expanded { 'down' } else { 'right' })
		} else {
			none
		}
		icon:    if indicator in [.icon, .both] { ?string('folder:' + path) } else { none }
	}
}

fn fixture_mark(severity DiagnosticSeverity, standalone bool) !DiagnosticMark {
	return DiagnosticMark{
		kind:  if standalone { .standalone } else { .on_icon }
		glyph: if severity == .error {
			'error'
		} else {
			'warning'
		}
		color: severity.str()
	}
}

fn fixture_color(_status GitSummary, ignored bool, _marked bool) !string {
	return if ignored { 'ignored' } else { 'text' }
}

fn fixture_markdown(path string) !bool { return path.ends_with('.md') }

fn fixture_svg(path string) !bool { return path.ends_with('.svg') }

fn fixture_reveal(_remote bool) !string { return 'Reveal in File Manager' }

fn fixture_render_error_icon(path string, _is_dir bool, _expanded bool) !string {
	if path == 'tail.txt' { return error('fixture icon unavailable') }
	return 'icon:' + path
}

fn fixture_context() PanelContext {
	mut cx := PanelContext{ next_id: 1000, host: NativeHost{ compare_paths: fixture_compare, file_icon: fixture_icon, folder_indicators: fixture_folder, diagnostic_mark: fixture_mark, git_label_color: fixture_color, markdown_path: fixture_markdown, svg_path: fixture_svg, reveal_label: fixture_reveal } }
	cx.projects[100] = ProjectSnapshot{
		id:        100
		fs_id:     300
		worktrees: [WorktreeSnapshot{
			id:        10
			root_id:   u64(1)
			root_name: 'root'
			abs_path:  '/root'
			entries:   [
				Entry{ id: 1, kind: .dir, path: '' },
				Entry{ id: 2, kind: .dir, path: 'a' },
				Entry{ id: 3, kind: .dir, path: 'a/b' },
				Entry{ id: 4, kind: .file, path: 'a/b/item.txt' },
				Entry{ id: 5, kind: .file, path: 'next.txt' },
				Entry{ id: 6, kind: .file, path: 'tail.txt' },
			]
		}]
	}
	cx.workspaces[200] = WorkspaceSnapshot{ id: 200 }
	return cx
}

__global (
	ownership_retains int
	ownership_releases int
	ownership_subscriptions int
	ownership_unsubscribes int
	ownership_cancellations int
	ownership_watched_request u64
	ownership_watched_capture u64
	ownership_request_cancelled bool
	ownership_capture_released_early bool
)

fn fixture_lifecycle(effect NativeEffect) {
	if effect.kind == .cancel_request && effect.id == ownership_watched_request {
		ownership_request_cancelled = true
	}
	if effect.kind == .release && effect.id == ownership_watched_capture
		&& ownership_watched_capture != 0 && !ownership_request_cancelled {
		ownership_capture_released_early = true
	}
	match effect.kind {
		.retain { ownership_retains++ }
		.release { ownership_releases++ }
		.subscribe { ownership_subscriptions++ }
		.unsubscribe { ownership_unsubscribes++ }
		.cancel_request { ownership_cancellations++ }
		else {}
	}
}

fn reset_lifecycle_counts() {
	ownership_retains = 0
	ownership_releases = 0
	ownership_subscriptions = 0
	ownership_unsubscribes = 0
	ownership_cancellations = 0
	ownership_watched_request = 0
	ownership_watched_capture = 0
	ownership_request_cancelled = false
	ownership_capture_released_early = false
}

fn test_native_cancellation_keeps_captured_resources_alive_until_cancel_returns() {
	reset_lifecycle_counts()
	mut cx := fixture_context()
	cx.host.lifecycle = fixture_lifecycle
	id := cx.request(NativeRequest{ kind: .open_path, retained_ids: [u64(900001)] })
	ownership_watched_request = id
	ownership_watched_capture = 900001
	cx.cancel_request(id)
	assert ownership_request_cancelled
	assert !ownership_capture_released_early
	assert ownership_retains == 1 && ownership_releases == 1
	assert cx.live_requests.len == 0 && cx.refs.len == 0
	cx.cancel_request(id)
	assert ownership_cancellations == 1 && ownership_releases == 1
}

fn fixture_drop_panel(mut cx PanelContext, explicit_release bool) WeakPanel {
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	weak := panel.downgrade()
	panel.start_native('detached', NativeRequest{ kind: .open_path, path: 'pending.txt' }, mut cx)
	if explicit_release { panel.release(mut cx) }
	return weak
}

fn fixture_drop_context_and_panel() WeakPanel {
	mut cx := fixture_context()
	cx.host.lifecycle = fixture_lifecycle
	return fixture_drop_panel(mut cx, false)
}

fn fixture_panel_outliving_context() ProjectPanel {
	mut cx := fixture_context()
	cx.host.lifecycle = fixture_lifecycle
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	panel.start_native('detached', NativeRequest{ kind: .open_path, path: 'pending.txt' }, mut cx)
	return panel
}

fn fixture_drop_panel_after_context() WeakPanel {
	panel := fixture_panel_outliving_context()
	return panel.downgrade()
}

fn test_scope_drop_runs_native_cleanup_and_expires_weak_callbacks_without_release() {
	reset_lifecycle_counts()
	mut cx := fixture_context()
	cx.host.lifecycle = fixture_lifecycle
	weak := fixture_drop_panel(mut cx, false)
	assert !weak.is_alive()
	assert ownership_retains == ownership_releases
	assert ownership_subscriptions == ownership_unsubscribes
	assert ownership_cancellations > 0
	releases := ownership_releases
	cancellations := ownership_cancellations
	assert cx.drain_effects().any(it.kind == .cancel_request)
	assert cx.refs.len == 0 && cx.live_requests.len == 0
	assert ownership_releases == releases && ownership_cancellations == cancellations
	assert cx.drain_effects().len == 0
}

fn test_native_cleanup_survives_context_scope_exit_without_a_drain() {
	reset_lifecycle_counts()
	weak := fixture_drop_context_and_panel()
	assert !weak.is_alive()
	assert ownership_retains == ownership_releases
	assert ownership_subscriptions == ownership_unsubscribes
	assert ownership_cancellations > 0
}

fn test_native_cleanup_owns_its_bridge_after_context_is_already_destroyed() {
	reset_lifecycle_counts()
	weak := fixture_drop_panel_after_context()
	assert !weak.is_alive()
	assert ownership_retains == ownership_releases
	assert ownership_subscriptions == ownership_unsubscribes
	assert ownership_cancellations > 0
}

fn test_explicit_release_and_scope_drop_release_each_resource_once() {
	reset_lifecycle_counts()
	mut cx := fixture_context()
	cx.host.lifecycle = fixture_lifecycle
	weak := fixture_drop_panel(mut cx, true)
	assert !weak.is_alive()
	assert ownership_retains == ownership_releases
	assert ownership_subscriptions == ownership_unsubscribes
	assert cx.live_requests.len == 0 && cx.refs.len == 0
	releases := ownership_releases
	cx.collect_cleanup()
	assert ownership_releases == releases
}

fn test_frame_scope_drop_releases_its_strong_panel_capture() {
	reset_lifecycle_counts()
	mut cx := fixture_context()
	cx.host.lifecycle = fixture_lifecycle
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	weak := panel.downgrade()
	{
		frame := panel.render(mut cx) or { panic(err) }
		assert frame.retained_ids.len > 0
		panel.release(mut cx)
		assert weak.is_alive()
		assert ownership_releases < ownership_retains
	}
	assert !weak.is_alive()
	assert ownership_retains == ownership_releases
	panel.collect_released(mut cx)
	assert !panel.alive && cx.refs.len == 0
}

fn test_expired_callback_cannot_target_a_new_panel_with_reused_numeric_id() {
	mut cx := fixture_context()
	mut first := project_panel_new(100, 200, mut cx) or { panic(err) }
	id := first.id
	callback := Callback{ kind: .action, weak_panel: first.downgrade(), action: 'ToggleHideHidden' }
	first.release(mut cx)
	cx.next_id = id
	mut second := project_panel_new(100, 200, mut cx) or { panic(err) }
	assert second.id == id
	before := cx.effects.len
	second.invoke_callback(callback, UiEvent{}, mut cx)
	assert cx.effects.len == before
	second.release(mut cx)
}

fn test_marked_selection_captures_share_storage_and_return_independent_drag_values() {
	selections := shared_selections([SelectedEntry{10, 1}, SelectedEntry{10, 2}])
	other := selections.clone()
	assert selections.shares_storage(&other)
	mut drag_values := selections.snapshot()
	drag_values.delete(0)
	assert drag_values == [SelectedEntry{10, 2}]
	assert other.snapshot() == [SelectedEntry{10, 1}, SelectedEntry{10, 2}]
}

fn flush(mut panel ProjectPanel, mut cx PanelContext) {
	assert panel.flush_visible_entries(mut cx)
}

fn test_visibility_keeps_canonical_edit_and_expansion_snapshots_and_rejects_stale_generation() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	assert panel.iter_visible_entries().map(it.entry.id) == [u64(1), 3, 5, 6]
	assert panel.resolve_entry(3) == 3
	panel.selection = SelectedEntry{10, 3}
	panel.collapse_selected_entry(mut cx)
	assert panel.resolve_entry(3) == 2
	panel.add_entry(false, mut cx)
	edit_before := panel.edit_snapshot() or { panic('edit missing') }
	assert edit_before.temporarily_unfolded == ?u64(2)
	old_task := panel.update_visible_entries_task.task_id
	panel.update_visible_entries(none, false, false, mut cx)
	assert !panel.finish_visible_entries(old_task, mut cx)
	flush(mut panel, mut cx)
	assert panel.edit_snapshot() != none
	assert panel.edit_snapshot() != none
	assert panel.last_root_id() == ?u64(1)
	assert panel.update_visible_entries_task.focus_filename_editor == false
	assert cx.window.focused_id == panel.filename_editor
	mut snapshot := panel.state_snapshot()
	snapshot.unfolded_dir_ids[999] = true
	assert 999 !in panel.state.unfolded_dir_ids
	panel.discard_edit_state(mut cx)
	flush(mut panel, mut cx)
	assert panel.edit_snapshot() == none
	assert panel.selection_snapshot() == ?SelectedEntry(SelectedEntry{10, 3})
	// The source has no folded ancestor record for the temporary singleton.
	assert panel.resolve_entry(3) == 3
	panel.release(mut cx)
	assert !panel.alive && cx.live_requests.len == 0
}

fn test_diagnostics_aggregate_ancestors_but_badges_stay_on_files() {
	filter := DiagnosticSeverityFilter{ min: .warning, max: .error }
	assert filter.matches(.error) && filter.matches(.warning) && !filter.matches(.information)
	only := DiagnosticSeverityFilter{ only: .warning }
	assert only.matches(.warning) && !only.matches(.error)
	mut cx := fixture_context()
	old := cx.project_snapshot(100) or { panic('project') }
	cx.projects[100] = ProjectSnapshot{
		...old
		diagnostics: [
			DiagnosticSummary{ path: ProjectPath{10, 'a/b/item.txt'}, error_count: 2, warning_count: 3 },
			DiagnosticSummary{ path: ProjectPath{10, 'a/b/item.txt'}, warning_count: 4 },
			DiagnosticSummary{ path: ProjectPath{10, 'next.txt'}, warning_count: 100 },
		]
	}
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	panel.update_diagnostics(mut cx)
	assert panel.diagnostics[diagnostic_key(10, '')] == .error
	assert panel.diagnostics[diagnostic_key(10, 'a')] == .error
	assert diagnostic_key(10, 'a') !in panel.diagnostic_counts
	assert panel.diagnostic_counts[diagnostic_key(10, 'a/b/item.txt')].warning_count == 7
	assert panel.diagnostic_counts[diagnostic_key(10, 'next.txt')].capped_warning_count() == '99+'
	cx.settings = ProjectPanelSettings{ show_diagnostics: .errors }
	panel.update_diagnostics(mut cx)
	assert diagnostic_key(10, 'next.txt') !in panel.diagnostics
	assert panel.diagnostic_counts[diagnostic_key(10, 'a/b/item.txt')].warning_count == 0
	panel.release(mut cx)
}

fn test_effective_disjoint_selection_respects_folded_ancestor_and_path_components() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	panel.selection = SelectedEntry{10, 5}
	panel.marked_entries = [SelectedEntry{10, 4}]
	assert panel.effective_entries() == [SelectedEntry{10, 5}]
	panel.selection = SelectedEntry{10, 3}
	panel.select_outermost_folded_ancestor(3)
	panel.marked_entries = [SelectedEntry{10, 3}, SelectedEntry{10, 4}, SelectedEntry{10, 5}]
	assert panel.disjoint_effective_entries_excluding_roots(&cx) == [
		SelectedEntry{10, 2},
		SelectedEntry{10, 5},
	]
	assert !path_starts_with('ab/file', 'a')
	assert path_starts_with('a/b/file', 'a')
	panel.release(mut cx)
}

fn test_transfer_awaits_original_task_order_and_releases_captures_on_partial_failure() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	panel.selection = SelectedEntry{10, 1}
	assert panel.transfer_entries([SelectedEntry{10, 5}, SelectedEntry{10, 6}], .copy, mut cx)
	requests := cx.drain_requests().filter(it.kind == .copy_entry)
	assert requests.len == 2
	assert panel.complete_request(requests[1].id, NativeReply{ created: Entry{ id: 66, kind: .file, path: 'tail copy.txt' } }, mut cx)
	assert panel.selection_snapshot() == ?SelectedEntry(SelectedEntry{10, 1})
	assert panel.complete_request(requests[0].id, NativeReply{ failure: 'disk full' }, mut cx)
	assert panel.selection_snapshot() == ?SelectedEntry(SelectedEntry{10, 66})
	assert !panel.complete_request(requests[0].id, NativeReply{}, mut cx)
	records := cx.drain_requests().filter(it.kind == .record_changes)
	assert records.len == 1 && records[0].changes.len == 1
	assert records[0].changes[0].to.path == 'tail copy.txt'
	assert panel.clipboard_snapshot() == none
	panel.release(mut cx)
	assert cx.live_requests.len == 0
}

fn test_partial_trash_records_only_successes_and_preserves_prompt_identity() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	panel.selection = SelectedEntry{10, 5}
	panel.marked_entries = [SelectedEntry{10, 5}, SelectedEntry{10, 6}]
	panel.remove(true, false, mut cx)
	prompts := cx.drain_requests().filter(it.kind == .prompt)
	assert prompts.len == 1
	assert cx.live_requests.len == 1
	panel.complete_request(prompts[0].id, NativeReply{ answer: 0 }, mut cx)
	requests := cx.drain_requests().filter(it.kind == .trash_entry)
	assert requests.len == 2
	panel.complete_request(requests[0].id, NativeReply{ trash_id: 'trash-token' }, mut cx)
	panel.complete_request(requests[1].id, NativeReply{ failure: 'permission denied' }, mut cx)
	records := cx.drain_requests().filter(it.kind == .record_changes)
	assert records.len == 1 && records[0].changes.len == 1
	assert records[0].changes[0].trash_id == 'trash-token'
	assert cx.effects.any(it.kind == .toast && it.message == 'Failed to trash 1 of 2 files.')
	assert panel.state_snapshot().last_worktree_root_id == ?u64(1)
	panel.release(mut cx)
}

fn test_edit_result_waits_for_native_reply_and_canonical_state_survives_validation() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	panel.selection = SelectedEntry{10, 1}
	panel.new_file(mut cx)
	panel.filename_text = ' next.txt '
	panel.populate_validation_error(mut cx)
	assert (panel.edit_snapshot() or { panic('edit') }).validation_state.kind == .warning
	panel.filename_text = 'next.txt'
	panel.populate_validation_error(mut cx)
	assert (panel.edit_snapshot() or { panic('edit') }).validation_state.kind == .error
	panel.filename_text = 'fresh.txt'
	panel.populate_validation_error(mut cx)
	assert (panel.edit_snapshot() or { panic('edit') }).validation_state.kind == .none
	assert panel.confirm_edit(true, mut cx) != none
	assert (panel.edit_snapshot() or { panic('edit') }).processing_filename == ?string('fresh.txt')
	requests := cx.drain_requests().filter(it.kind == .create_entry)
	assert requests.len == 1
	panel.complete_request(requests[0].id, NativeReply{ failure: 'read only' }, mut cx)
	assert panel.edit_snapshot() == none
	assert cx.drain_requests().all(it.kind != .record_changes)
	panel.release(mut cx)
}

fn test_context_menu_anchor_and_sticky_scroll_use_actual_layout() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	panel.selection = SelectedEntry{10, 5}
	panel.scroll_handle = ScrollHandle{ id: panel.scroll_handle.id, viewport: Bounds{ origin: Point{20, 10}, width: 200, height: 50 }, contents_height: f32(80), max_offset: Point{0, 30}, offset: Point{0, -30} }
	panel.sticky_items_count = 1
	bounds := panel.scroll_selection_into_view(mut cx) or { panic('bounds') }
	assert bounds.origin.y == 30
	assert panel.scroll_handle.offset.y == -20
	point, anchor := context_menu_placement_for_entry(Bounds{ origin: Point{800, 600}, width: 200, height: 20 }, 800, .right)
	assert point == Point{1000, 600} && anchor == .bottom_right
	panel.open_context_menu(mut cx)
	assert panel.context_menu_snapshot() != none
	assert panel.contains_focus(&cx)
	assert panel.context_menu_snapshot() != none
	panel.open_context_menu(mut cx)
	assert panel.last_root_id() == ?u64(1)
	panel.release(mut cx)
}

fn test_drag_scroll_source_stops_after_first_adjustment_and_hover_requires_same_target() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	cx.active_drag = true
	panel.handle_drag_move(Point{10, 1}, Bounds{ width: 100, height: 100 }, Modifiers{}, mut cx)
	panel.advance(mut cx)
	assert panel.scroll_handle.offset.y == 8
	cx.now_ms += 1000
	panel.advance(mut cx)
	assert panel.scroll_handle.offset.y == 8
	callback := Callback{ kind: .row_drag_selection, weak_panel: panel.downgrade(), entry_id: 3, selection: SelectedEntry{10, 3}, path: 'a/b' }
	panel.invoke_callback(callback, UiEvent{ position: Point{10, 10}, bounds: Bounds{ width: 100, height: 100 }, selections: DraggedSelection{ active_selection: SelectedEntry{10, 5} } }, mut cx)
	panel.drag_target_entry = DragTarget{ background: true }
	cx.now_ms += 600
	panel.advance(mut cx)
	assert 3 !in panel.expanded_ids(10)
	panel.clear_drag_state(mut cx)
	assert panel.timers.len == 0 && panel.hover_scroll_task == none
	panel.release(mut cx)
}

fn test_render_frame_retains_panel_and_two_next_frames_precede_sticky_adjustment() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	mut frame := panel.render(mut cx) or { panic(err) }
	assert frame.root.id == 'project-panel'
	callback := Callback{ kind: .row_click, weak_panel: panel.downgrade(), entry_id: 3, selection: SelectedEntry{10, 3}, is_sticky: true }
	panel.invoke_callback(callback, UiEvent{}, mut cx)
	first := cx.drain_requests().filter(it.kind == .next_frame)
	assert first.len == 1
	panel.complete_request(first[0].id, NativeReply{}, mut cx)
	assert panel.scroll_handle.offset.y == 0
	second := cx.drain_requests().filter(it.kind == .next_frame)
	assert second.len == 1 && second[0].id != first[0].id
	panel.complete_request(second[0].id, NativeReply{}, mut cx)
	assert panel.scroll_handle.offset.y == 1
	panel.release(mut cx)
	assert panel.alive
	frame.release_with_panel(mut panel, mut cx)
	assert !panel.alive && cx.live_requests.len == 0
}

fn test_removal_prompt_preserves_all_path_count_and_unsaved_warning() {
	names := ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l']
	prompt := build_removal_prompt(.delete, names, 2)
	assert prompt.message.contains('following 12 files')
	assert prompt.message.contains('.. 2 files not shown')
	assert prompt.message.ends_with('2 of these have unsaved changes, which will be lost.')
	assert prompt.detail == ?string('This cannot be undone.')
	assert !prompt.message.contains('`k`')
	assert example_summary().contains('1 native task pending before release; 0 pending after cleanup')
}

fn test_edit_normalization_matches_relative_paths_and_keeps_directory_intent_on_collision() {
	assert normalize_relative('a/../b//./c/', .posix) == ?string('b/c')
	assert normalize_relative('../escape', .posix) == none
	assert normalize_relative('./C:/absolute', .windows) == none
	assert normalize_relative('C:relative', .windows) == ?string('C:relative')
	assert normalize_relative('a\\..\\b\\', .windows) == ?string('b')
	assert native_join_path('C:\\work', 'src/main.v', .windows) == 'C:\\work\\src\\main.v'
	assert native_filename('C:\\outside\\name.txt', .windows) == 'name.txt'
	assert relative_from_unix_str('./name/') == ?string('name')
	assert relative_from_unix_str('a/../b') == none
	assert relative_from_unix_str('a//b') == none
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	panel.selection = SelectedEntry{10, 1}
	panel.new_file(mut cx)
	panel.filename_text = 'a/'
	assert panel.confirm_edit(false, mut cx) == none
	assert (panel.edit_snapshot() or { panic('edit') }).is_dir
	assert cx.live_requests.len == 0
	panel.release(mut cx)
}

fn test_rename_captures_missing_parents_before_native_operation_and_records_reverse_undo_order() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	panel.selection = SelectedEntry{10, 5}
	panel.rename(mut cx)
	panel.filename_text = 'deep/nested/new.txt'
	assert panel.confirm_edit(false, mut cx) != none
	requests := cx.drain_requests()
	assert requests.len == 1 && requests[0].kind == .rename_entry
	assert requests[0].path == 'next.txt' && requests[0].to_path == 'deep/nested/new.txt'
	assert !cx.effects.any(it.kind == .toast)
	panel.complete_request(requests[0].id, NativeReply{ created: Entry{ id: 5, kind: .file, path: 'deep/nested/new.txt' } }, mut cx)
	records := cx.drain_requests().filter(it.kind == .record_changes)
	assert records.len == 1
	assert records[0].changes.map(it.kind) == ['dir_created', 'dir_created', 'renamed']
	assert records[0].changes.map(it.to.path) == ['deep', 'deep/nested', 'deep/nested/new.txt']
	assert records[0].changes[2].from.path == 'next.txt'
	panel.release(mut cx)
}

fn test_visible_iteration_survives_disappearing_tree_and_failed_render_does_not_retain_panel() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	refs := cx.refs[panel.id]
	cx.host.file_icon = fixture_render_error_icon
	mut failure := ''
	if _ := panel.render(mut cx) {} else { failure = err.msg() }
	assert failure == 'fixture icon unavailable'
	assert cx.refs[panel.id] == refs
	old := cx.project_snapshot(100) or { panic('project') }
	cx.projects[100] = ProjectSnapshot{ ...old, worktrees: []WorktreeSnapshot{} }
	rows := panel.iter_visible_entries_range(IndexRange{1, 4}, &cx)
	assert rows.map(it.entry.id) == [u64(3), 5, 6]
	assert rows.map(it.index) == [1, 2, 3]
	assert (panel.for_each_visible_entry(IndexRange{0, 4}, &cx) or { panic(err) }).len == 0
	panel.release(mut cx)
}

fn test_open_errors_keep_native_prompt_classification_without_changing_selection() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	panel.open_entry(5, false, true, mut cx)
	requests := cx.drain_requests().filter(it.kind == .open_path)
	assert panel.selection_snapshot() == ?SelectedEntry(SelectedEntry{10, 5})
	panel.complete_request(requests[0].id, NativeReply{ failure: 'transport closed', error_code: 'disconnected' }, mut cx)
	prompts := cx.effects.filter(it.kind == .prompt_error)
	assert prompts.len == 1 && prompts[0].message == 'Failed to open file'
	assert prompts[0].text == 'Disconnected from remote project' && prompts[0].flag
	panel.open_entry(6, true, false, mut cx)
	more := cx.drain_requests().filter(it.kind == .open_path)
	panel.complete_request(more[0].id, NativeReply{ failure: 'permission denied', error_code: 'other' }, mut cx)
	latest := cx.effects.filter(it.kind == .prompt_error)
	assert latest.len == 2 && !latest[1].flag && latest[1].text == 'permission denied'
	assert panel.selection_snapshot() == ?SelectedEntry(SelectedEntry{10, 6})
	panel.release(mut cx)
}

fn test_external_replace_prompts_remove_only_first_duplicate_and_keep_captured_handles_until_terminal_reply() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	panel.drop_external_files(['/external/next.txt', '/external/next.txt'], 1, mut cx)
	first := cx.drain_requests().filter(it.kind == .prompt)
	assert first.len == 1 && cx.refs[10] == 1 && cx.refs[300] == 2
	panel.complete_request(first[0].id, NativeReply{ answer: 1 }, mut cx)
	second := cx.drain_requests().filter(it.kind == .prompt)
	assert second.len == 1 && cx.refs[10] == 1
	panel.complete_request(second[0].id, NativeReply{ answer: 0 }, mut cx)
	copy := cx.drain_requests().filter(it.kind == .copy_external)
	assert copy.len == 1 && copy[0].paths == ['/external/next.txt']
	panel.complete_request(copy[0].id, NativeReply{ failure: 'native copy failed' }, mut cx)
	assert cx.refs[10] == 0 && cx.refs[300] == 1
	panel.set_active(true, mut cx)
	assert cx.live_requests.len == 1
	panel.release(mut cx)
	assert cx.drain_requests().len == 0 && cx.refs.len == 0
}

fn test_file_settings_and_action_renderer_keep_their_distinct_source_state() {
	mut cx := fixture_context()
	mut panel := project_panel_new(100, 200, mut cx) or { panic(err) }
	flush(mut panel, mut cx)
	cx.settings = ProjectPanelSettings{ hide_hidden: true, hide_gitignore: true }
	panel.dispatch_workspace_action('ToggleHideHidden', none, mut cx)
	settings := cx.effects.filter(it.kind == .settings_update)
	assert settings.last().flag
	cx.file_hide_hidden = true
	panel.dispatch_workspace_action('ToggleHideHidden', none, mut cx)
	updated := cx.effects.filter(it.kind == .settings_update)
	assert !updated.last().flag && cx.file_hide_hidden == ?bool(true)
	panel.selection = SelectedEntry{10, 5}
	assert panel.workspace_file_history_callback(&cx) == none
	cx.window.panel_contains_focus = true
	callback := panel.workspace_file_history_callback(&cx) or { panic('capture') }
	cx.window.panel_contains_focus = false
	panel.selection = SelectedEntry{10, 6}
	panel.invoke_callback(callback, UiEvent{}, mut cx)
	history := cx.drain_requests().filter(it.kind == .file_history)
	assert history.len == 1 && history[0].path == 'tail.txt'
	assert cx.effects.last().kind == .stop_propagation
	panel.release(mut cx)
}
