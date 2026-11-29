module outlinepanel

import json2

fn actions_fixture() (OutlinePanel, Window, OutlineContext) {
	a := Anchor{ id: 101, buffer_id: 501 }
	b := Anchor{ id: 102, buffer_id: 501 }
	ma := Anchor{ id: 201, buffer_id: 501, excerpt_id: 1 }
	mb := Anchor{ id: 202, buffer_id: 501, excerpt_id: 1 }
	excerpt := ExcerptRange{ context: AnchorRange{ start: a, end: b }, primary: AnchorRange{ start: a, end: b } }
	buffer := BufferSnapshot{
		id:               501
		text:             'alpha\nbeta'
		file:             BufferFile{ worktree_id: 7, path: 'src/main.v', full_path: '/project/src/main.v', name: 'main.v', disk_state: DiskStateData{ kind: .present } }
		anchor_positions: {
			a.key(): AnchorPosition{ offset: 0, order: 0 }
			b.key(): AnchorPosition{ offset: 10, point: TextPoint{ row: 1, column: 4 }, order: 10 }
		}
	}
	multi := MultiBufferSnapshot{
		id:                         8
		snapshot_id:                9
		text:                       'alpha\nbeta'
		excerpts:                   [excerpt]
		buffers:                    {
			u64(501): buffer
		}
		anchor_positions:           {
			ma.key(): AnchorPosition{}
			mb.key(): AnchorPosition{ offset: 10, point: TextPoint{ row: 1, column: 4 }, order: 10 }
		}
		excerpt_anchor_projections: {
			a.key(): ma
			b.key(): mb
		}
		multi_anchor_projections:   {
			a.key(): ma
			b.key(): mb
		}
		buffer_anchor_projections:  {
			ma.key(): a
			mb.key(): b
		}
	}
	root := FsEntry{ kind: .directory, directory: FsEntryDirectory{ worktree_id: 7, first_buffer_id: 501, entry: FsEntryPath{ path: '' } } }
	directory := FsEntry{ kind: .directory, directory: FsEntryDirectory{ worktree_id: 7, first_buffer_id: 501, entry: FsEntryPath{ path: 'src' } } }
	file := FsEntry{ kind: .file, file: FsEntryFile{ worktree_id: 7, buffer_id: 501, entry: FsEntryPath{ path: 'src/main.v' }, excerpts: [excerpt] } }
	mut cx := OutlineContext{
		next_id:   1000
		panel_id:  20
		workspace: WorkspaceSnapshot{ id: 99, project_id: 9, fs_id: 4, active_item_id: 1 }
		project:   ProjectSnapshot{ id: 9 }
		settings:  OutlinePanelSettings{ auto_reveal_entries: true, auto_fold_dirs: true }
		items:     {
			u64(1): ItemSnapshot{ id: 1, editor_id: 2 }
		}
		editors:   {
			u64(2):  EditorSnapshot{ id: 2, focus_handle: 3, file_header_size: 3, buffer: multi }
			u64(10): EditorSnapshot{ id: 10, focus_handle: 11, full_mode: false }
		}
		worktrees: {
			u64(7): WorktreeSnapshot{ id: 7, root_name: 'project', abs_path: '/project' }
		}
	}
	panel := OutlinePanel{
		id:                20
		workspace_id:      99
		project_id:        9
		fs_id:             4
		active:            true
		filter_editor:     10
		focus_handle:      21
		scroll_handle:     ScrollHandle{ id: 22 }
		active_item_state: ActiveItem{ item_id: 1, editor_id: 2 }
		fs_entries:        [
			root.clone(),
			directory.clone(),
			file.clone(),
		]
		cached_entries:    [CachedEntry{ entry: PanelEntry{ kind: .fs, fs: root } },
			CachedEntry{ depth: 1, entry: PanelEntry{ kind: .fs, fs: directory } },
			CachedEntry{ depth: 2, entry: PanelEntry{ kind: .fs, fs: file } }]
	}
	return panel, Window{ id: 40 }, cx
}

fn actions_last_request(cx &OutlineContext, kind string) HostRequest {
	for i := cx.requests.len - 1; i >= 0; i-- {
		if cx.requests[i].kind == kind { return cx.requests[i].clone() }
	}
	panic('missing native request: ' + kind)
}

fn test_action_registration_and_persistence_retain_owned_load_results() {
	mut cx := OutlineContext{ next_id: 100 }
	bindings := init(mut cx)
	assert bindings.len == 3 && bindings[2].deferred
	assert outline_actions().len == 18
	workspace := WorkspaceSnapshot{ id: 4, project_id: 5, fs_id: 6, database_id: 12, session_id: 'unused' }
	assert OutlinePanel.serialization_key(&workspace) == ?string('OutlinePanel-"12"')
	assert OutlinePanel.serialization_key(&WorkspaceSnapshot{ session_id: 'a"b' }) == ?string('OutlinePanel-"a\\"b"')
	mut window := Window{ id: 7 }
	pending := OutlinePanel.load(workspace, mut window, mut cx) or { panic(err) }
	assert pending.value == none
	read := actions_last_request(&cx, 'kvp.read')
	cx.complete(read.id, HostReply{ payload: json2.encode(KeyValueRead{ value: '{"active":true}' }) })
	ready := OutlinePanel.finish_load(pending.request_id, mut window, mut cx) or { panic(err) }
	loaded := ready.value or { panic('load did not complete') }
	assert loaded.active
	again := OutlinePanel.finish_load(pending.request_id, mut window, mut cx) or { panic(err) }
	assert (again.value or { panic('load result was consumed') }).filter_editor == loaded.filter_editor
	assert cx.editor(loaded.filter_editor) != none
	assert cx.editor(loaded.filter_editor) != none
}

fn test_serialization_cancels_previous_write_and_preserves_null_inactive_state() {
	mut panel, mut window, mut cx := actions_fixture()
	cx.workspace.session_id = 'session'
	panel.serialize(mut cx)
	first := actions_last_request(&cx, 'kvp.write')
	active := json2.decode[KeyValueWrite](first.payload) or { panic(err) }
	assert active.value == '{"active":true}'
	panel.active = false
	panel.serialize(mut cx)
	second := actions_last_request(&cx, 'kvp.write')
	inactive := json2.decode[KeyValueWrite](second.payload) or { panic(err) }
	assert inactive.value == '{"active":null}'
	assert first.id in cx.cancelled_requests
	panel.complete_request(first.id, HostReply{ failure: 'late cancelled write' }, mut window, mut cx)
	assert cx.reply(first.id) == none
	panel.complete_request(second.id, HostReply{}, mut window, mut cx)
	assert panel.pending_serialization == none
	assert panel.root_operations.len == 0
}

fn test_selection_wrap_parent_lookup_and_filter_action_propagation() {
	mut panel, mut window, mut cx := actions_fixture()
	panel.select_last(mut window, mut cx)
	assert (panel.selected_entry() or { panic('selection missing') }).fs.file.buffer_id == 501
	panel.select_parent(mut window, mut cx)
	assert (panel.selected_entry() or { panic('selection missing') }).fs.directory.entry.path == 'src'
	panel.select_last(mut window, mut cx)
	panel.select_next(mut window, mut cx)
	assert (panel.selected_entry() or { panic('selection missing') }).fs.directory.entry.path == ''
	panel.select_previous(mut window, mut cx)
	assert (panel.selected_entry() or { panic('selection missing') }).fs.file.buffer_id == 501
	before := cx.requests.len
	window.focus_handle = 11
	panel.open_selected_entry(mut window, mut cx)
	assert cx.requests.len == before
	assert cx.effects.last().kind == 'propagate'
	panel.cancel(mut window, mut cx)
	assert window.focus_handle == panel.focus_handle
	panel.cancel(mut window, mut cx)
	assert window.focus_handle == 11
}

fn test_scroll_waits_for_activation_and_preserves_directory_focus_and_header_offset() {
	mut panel, mut window, mut cx := actions_fixture()
	directory := (&panel).cached_entries[1].entry.clone()
	panel.scroll_editor_to_entry(&directory, true, true, mut window, mut cx)
	assert panel.selected_entry() == none
	request := actions_last_request(&cx, 'workspace.activate_item')
	input := json2.decode[ActivateItemInput](request.payload) or { panic(err) }
	assert input.item_id == 1 && input.force && !input.focus
	assert request.synchronous && request.retained_editor_ids == [u64(2)]
	// Activation can change the live editor's header while the pre-activation
	// multi-buffer snapshot still determines whether headers are applicable.
	mut activated := cx.editor(2) or { panic('missing editor') }
	activated.file_header_size = 5
	activated.buffer.singleton = true
	cx.editors[2] = activated.clone()
	panel.complete_request(request.id, HostReply{}, mut window, mut cx)
	assert (panel.selected_entry() or { panic('not selected after activation') }).equals(&directory)
	mut scroll := ?EditorScrollInput(none)
	for effect in cx.effects {
		assert effect.kind != 'editor.change_selections'
		if effect.kind == 'editor.set_scroll_anchor' {
			scroll = json2.decode[EditorScrollInput](effect.payload) or { panic(err) }
		}
	}
	assert (scroll or { panic('missing scroll') }).offset_y == -5
	assert window.focus_handle == panel.focus_handle
}

fn test_navigation_drops_superseded_and_replaced_editor_continuations() {
	mut panel, mut window, mut cx := actions_fixture()
	directory := (&panel).cached_entries[1].entry.clone()
	file := (&panel).cached_entries[2].entry.clone()
	panel.scroll_editor_to_entry(&directory, true, true, mut window, mut cx)
	first := actions_last_request(&cx, 'workspace.activate_item')
	panel.scroll_editor_to_entry(&file, true, true, mut window, mut cx)
	second := actions_last_request(&cx, 'workspace.activate_item')
	assert first.id in cx.cancelled_requests
	panel.complete_request(second.id, HostReply{}, mut window, mut cx)
	panel.complete_request(first.id, HostReply{}, mut window, mut cx)
	assert (panel.selected_entry() or { panic('missing selected file') }).equals(&file)
	assert panel.root_operations.len == 0
	panel.scroll_editor_to_entry(&directory, true, true, mut window, mut cx)
	third := actions_last_request(&cx, 'workspace.activate_item')
	panel.clear_previous(mut window, mut cx)
	assert third.id in cx.cancelled_requests
	panel.complete_request(third.id, HostReply{}, mut window, mut cx)
	assert panel.selected_entry() == none
	assert panel.root_operations.len == 0
}

fn test_open_excerpts_retains_action_after_failed_activation() {
	mut panel, mut window, mut cx := actions_fixture()
	panel.select_last(mut window, mut cx)
	panel.open_excerpts_with_action('{"direction":"right"}', true, mut window, mut cx)
	assert cx.effects.filter(it.kind == 'editor.open_excerpts_in_split').len == 0
	request := actions_last_request(&cx, 'workspace.activate_item')
	panel.complete_request(request.id, HostReply{ failure: 'workspace released' }, mut window, mut cx)
	effects := cx.effects.filter(it.kind == 'editor.open_excerpts_in_split')
	assert effects.len == 1 && effects[0].payload == '{"direction":"right"}'
	assert cx.effects.filter(it.kind == 'editor.set_scroll_anchor').len == 0
}

fn test_folded_directory_first_and_last_keys_keep_their_distinct_action_rules() {
	mut panel, mut window, mut cx := actions_fixture()
	folded := PanelEntry{
		kind:   .folded_dirs
		folded: FoldedDirsEntry{
			worktree_id:     7
			first_buffer_id: 501
			entries:         [
				FsEntryPath{ path: '' },
				FsEntryPath{ path: 'src' },
			]
		}
	}
	panel.select_entry(folded.clone(), true, mut window, mut cx)
	panel.collapse_selected_entry(mut window, mut cx)
	assert panel.is_collapsed(CollapsedEntry{ kind: .dir, worktree_id: 7, path: 'src' })
	assert !panel.is_collapsed(CollapsedEntry{ kind: .dir, worktree_id: 7, path: '' })
	assert 501 !in panel.preserve_selection_on_buffer_fold_toggles
	waiting := actions_last_request(&cx, 'window.defer')
	panel.complete_request(waiting.id, HostReply{}, mut window, mut cx)
	assert 501 in panel.preserve_selection_on_buffer_fold_toggles
	assert (cx.editor(2) or { panic('editor lost') }).is_buffer_folded(501)
	panel.toggle_expanded(&folded, mut window, mut cx)
	assert panel.is_collapsed(CollapsedEntry{ kind: .dir, worktree_id: 7, path: '' })
	assert panel.is_collapsed(CollapsedEntry{ kind: .dir, worktree_id: 7, path: 'src' })
}

fn test_expand_all_releases_invalidated_outlines_and_preserves_unrelated_collapses() {
	mut panel, mut window, mut cx := actions_fixture()
	range := AnchorRange{ start: Anchor{ id: 101, buffer_id: 501 }, end: Anchor{ id: 102, buffer_id: 501 } }
	panel.buffers[501] = BufferOutlines{ outlines: OutlineState{ kind: .invalidated, items: [Outline{ range: range, text: 'fn alpha' }] } }
	panel.insert_collapsed(CollapsedEntry{ kind: .outline, range: range })
	panel.insert_collapsed(CollapsedEntry{ kind: .dir, worktree_id: 77, path: 'unrelated' })
	panel.expand_all_entries(mut window, mut cx)
	assert !panel.is_collapsed(CollapsedEntry{ kind: .outline, range: range })
	assert panel.is_collapsed(CollapsedEntry{ kind: .dir, worktree_id: 77, path: 'unrelated' })
}

fn test_path_actions_keep_remote_display_and_terminal_parent_rules() {
	mut panel, mut window, mut cx := actions_fixture()
	panel.select_last(mut window, mut cx)
	panel.copy_path(mut window, mut cx)
	assert cx.effects.last().text == '/project/src/main.v'
	cx.project.path_style = .windows
	panel.copy_relative_path(mut window, mut cx)
	assert cx.effects.last().text == 'src\\main.v'
	panel.open_in_terminal(mut window, mut cx)
	terminal := json2.decode[OpenTerminalInput](cx.effects.last().payload) or { panic(err) }
	assert terminal.working_directory == '/project/src' && !terminal.local
	panel.reveal_in_finder(mut window, mut cx)
	assert cx.effects.last().path == '/project/src/main.v'
}

fn test_context_menu_gates_root_folding_and_ignores_stale_dismissals() {
	mut panel, mut window, mut cx := actions_fixture()
	root := (&panel).cached_entries[0].entry.clone()
	panel.deploy_context_menu(UiPoint{ x: 10, y: 20 }, root, mut window, mut cx)
	first := panel.context_menu_snapshot() or { panic('missing menu') }
	assert first.items.filter(it.action in ['FoldDirectory', 'UnfoldDirectory']).len == 0
	panel.unfolded_dirs[7] = ['src']
	panel.fs_children_count[7] = {
		'src': FsChildren{ dirs: 1 }
	}
	directory := (&panel).cached_entries[1].entry.clone()
	panel.deploy_context_menu(UiPoint{}, directory, mut window, mut cx)
	second := panel.context_menu_snapshot() or { panic('missing replacement menu') }
	assert second.items.filter(it.action == 'FoldDirectory').len == 1
	assert first.subscription in cx.effects.filter(it.kind == 'subscription.cancel').map(it.id)
	panel.on_context_menu_dismiss(first.menu_id, mut cx)
	assert (panel.context_menu_snapshot() or { panic('stale dismissal cleared new menu') }).menu_id == second.menu_id
	panel.on_context_menu_dismiss(second.menu_id, mut cx)
	assert panel.context_menu == none
	assert second.menu_id in cx.effects.filter(it.kind == 'context_menu.release').map(it.id)
	panel.deploy_context_menu(UiPoint{}, (&panel).cached_entries[1].entry.clone(), mut window, mut cx)
	third := panel.context_menu_snapshot() or { panic('missing third menu') }
	panel.cancel(mut window, mut cx)
	assert panel.context_menu == none
	assert third.menu_id in cx.effects.filter(it.kind == 'context_menu.release').map(it.id)
}

fn test_workspace_toggle_waits_for_real_boolean_and_release_cancels_pending_tasks() {
	mut panel, mut window, mut cx := actions_fixture()
	assert panel.dispatch_workspace_action('Toggle', mut window, mut cx)
	request := actions_last_request(&cx, 'workspace.toggle_panel_focus')
	assert cx.effects.filter(it.kind == 'workspace.close_panel').len == 0
	panel.complete_request(request.id, HostReply{ payload: json2.encode(NativeBool{ value: false }) }, mut window, mut cx)
	assert cx.effects.filter(it.kind == 'workspace.close_panel').len == 1
	panel.dispatch_workspace_action('ToggleSymbols', mut window, mut cx)
	deferred := actions_last_request(&cx, 'window.defer')
	panel.deploy_context_menu(UiPoint{}, (&panel).cached_entries[1].entry.clone(), mut window, mut cx)
	menu := panel.context_menu_snapshot() or { panic('missing menu') }
	panel.release(mut cx)
	assert !panel.alive && deferred.id in cx.cancelled_requests
	assert menu.menu_id in cx.effects.filter(it.kind == 'context_menu.release').map(it.id)
	assert menu.subscription in cx.effects.filter(it.kind == 'subscription.cancel').map(it.id)
	assert cx.editor(panel.filter_editor) == none
	before := cx.effects.len
	panel.release(mut cx)
	assert cx.effects.len == before
	panel.complete_request(deferred.id, HostReply{}, mut window, mut cx)
	assert cx.reply(deferred.id) == none
}
