// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module markdownpreview

__global fixture_releases = 0
__global fixture_acquisitions = 0
__global fixture_live_ids = map[u64]int{}
__global fixture_next_id = u64(10000)
__global fixture_edits = 0
__global fixture_db_writes = 0
__global fixture_editor_creates = 0
__global fixture_last_selected_editor = u64(0)

fn fixture_release(_ NativeKind, id u64) {
	fixture_releases++
	fixture_live_ids[id] = fixture_live_ids[id] - 1
}

fn fixture_handle(id u64, kind NativeKind) NativeHandle {
	fixture_acquisitions++
	fixture_live_ids[id] = fixture_live_ids[id] + 1
	return new_native_handle(id, kind, fixture_release)
}

fn fixture_effect(effect &Effect) ! {
	if effect.kind == .select_source { fixture_last_selected_editor = effect.target }
}

fn fixture_subscribe(editor &NativeHandle, _ &WeakHandle) !NativeHandle {
	return fixture_handle(editor.id + 5000, .subscription)
}

fn fixture_language(path &string) !u64 {
	return if path.ends_with('.md') { u64(7) } else { u64(8) }
}

fn fixture_adjacent(_ u64) !u64 { return 20 }

fn fixture_exists(path &string) bool {
	return *path in ['/workspace/images/a.png', '/workspace/docs/b.png', '/workspace/README.md']
}

fn fixture_position(_ &EditorSnapshot, row u32, column u32) !int { return int(row * 10 + column) }

fn fixture_edit(_ &NativeHandle, range SourceRange, text &string) ! {
	assert range == SourceRange{ start: 0, end: 3 }
	assert *text == '[x]'
	fixture_edits++
}

fn fixture_open(_ &string) ! {}

fn fixture_open_file(_ &WeakHandle, _ &string, _ &string) ! {}

fn fixture_parse_path(path &string) !PathPosition {
	if *path == 'main.rs:2' { return PathPosition{ path: 'main.rs', row: u32(2) } }
	if *path == 'note.md:4:3' {
		return PathPosition{ path: 'note.md', row: u32(4), column: u32(3) }
	}
	return PathPosition{ path: path.clone() }
}

fn fixture_db_write(statement &string, row &PreviewRow) ! {
	assert *statement == save_preview_sql
	assert row.workspace_id == 42 && row.item_id == 5 && row.abs_path == '/workspace/docs/note.md'
	fixture_db_writes++
}

fn fixture_db_read(statement &string, item u64, workspace u64) ![]PreviewRecord {
	assert *statement == get_preview_sql
	if item == 5 && workspace == 42 {
		return [PreviewRecord{ abs_path: '/workspace/docs/note.md', mode: 1 }]
	}
	return []PreviewRecord{}
}

fn fixture_resources() CreateResources {
	id := fixture_next_id
	fixture_next_id += 10
	return CreateResources{ identity: fixture_handle(id, .preview), focus: fixture_handle(id + 1, .focus), markdown: fixture_handle(id + 2, .markdown), image_cache: fixture_handle(id + 3, .image_cache), markdown_subscription: fixture_handle(id + 4, .subscription) }
}

fn fixture_create(spec &CreateSpec) !CreateResources {
	assert spec.parse_html && spec.render_mermaid_diagrams && spec.parse_heading_slugs && spec.render_metadata_blocks
	return fixture_resources()
}

fn fixture_create_editor(buffer &OpenedBuffer, _ &ProjectSnapshot) !EditorSnapshot {
	fixture_editor_creates++
	id := fixture_next_id
	fixture_next_id += 10
	return EditorSnapshot{ handle: fixture_handle(id, .editor), buffer: buffer.buffer.clone(), language_name: buffer.language_name.clone(), text: buffer.text.clone(), selection_start: 0, selection_buffer_id: buffer.remote_id, buffer_remote_id: buffer.remote_id, file_exists: buffer.project_path.len > 0, file_path: buffer.project_path.clone(), absolute_path: buffer.absolute_path.clone() }
}

fn fixture_editor_snapshot(editor &NativeHandle) !EditorSnapshot {
	return EditorSnapshot{ handle: editor.clone(), buffer: fixture_handle(60, .buffer), text: '[ ] abc\nxy' }
}

fn fixture_theme(name &string) !ThemeSnapshot {
	id := fixture_next_id
	fixture_next_id += 10
	return ThemeSnapshot{ name: name.clone(), background: 'preview-background', syntax: fixture_handle(id, .theme_syntax) }
}

fn fixture_host() Host {
	return Host{ apply_effect: fixture_effect, resolve_theme: fixture_theme, create_view: fixture_create, create_editor: fixture_create_editor, editor_snapshot: fixture_editor_snapshot, subscribe_editor: fixture_subscribe, language_for_path: fixture_language, adjacent_pane: fixture_adjacent, path_exists: fixture_exists, source_index_from_position: fixture_position, edit: fixture_edit, open_url: fixture_open, open_url_or_file: fixture_open_file, parse_path_position: fixture_parse_path, database_write: fixture_db_write, database_read: fixture_db_read }
}

fn fixture_editor(id u64, buffer_id u64) EditorSnapshot {
	return EditorSnapshot{ handle: fixture_handle(id, .editor), buffer: fixture_handle(buffer_id, .buffer), language_name: 'Markdown', text: '[ ] abc\nxy', selection_start: 4, selection_buffer_id: buffer_id, buffer_remote_id: buffer_id, file_exists: true, file_path: [ProjectPath{ worktree_id: 1, path: 'docs/note.md' }], absolute_path: '/workspace/docs/note.md', title: 'note.md', tab_text: '/workspace/docs/note.md', description: 'docs', suggested_name: 'note.md', tooltip: '/workspace/docs/note.md', has_tooltip: true, can_save: true, can_save_as: true }
}

fn fixture_project() ProjectSnapshot {
	return ProjectSnapshot{ handle: fixture_handle(30, .project), language_registry: fixture_handle(31, .language_registry), worktrees: [Worktree{ id: 1, root: '/workspace' }], markdown_language_id: u64(7) }
}

fn fixture_view(workspace &NativeHandle) MarkdownPreviewView {
	return new_preview(fixture_resources(), .independent, fixture_editor(50, 60), workspace.downgrade(), Settings{}, fixture_host())
}

fn fixture_workspace() WorkspaceState {
	return WorkspaceState{
		handle:      fixture_handle(1, .workspace)
		project:     fixture_project()
		host:        fixture_host()
		panes:       [
			PaneState{ handle: fixture_handle(10, .pane) },
			PaneState{ handle: fixture_handle(20, .pane) },
		]
		settings:    Settings{ open_markdown_files_in_preview: true }
		database_id: u64(42)
	}
}

fn clone_scope(owner &NativeHandle) {
	other := owner.clone()
	assert owner.strong_count() == 2
	assert other.id == owner.id
}

fn expired_weak() WeakHandle {
	owner := fixture_handle(900, .editor)
	clone_scope(&owner)
	assert owner.strong_count() == 1
	return owner.downgrade()
}

fn scenario_native_arc_scope_release_and_weak_expiry() {
	before := fixture_releases
	weak := expired_weak()
	assert fixture_releases == before + 1
	assert !weak.is_alive()
}

fn abandoned_update(workspace &NativeHandle) CompletionReceiver {
	mut view := fixture_view(workspace)
	return schedule_markdown_update(mut view, true, false, view.active_editor[0].handle.clone())
}

fn scenario_update_debounce_replacement_completion_and_scope_cancellation() {
	workspace := fixture_handle(1, .workspace)
	mut view := fixture_view(&workspace)
	first := view.pending_update[0].id
	ignored := update_markdown_from_active_editor(mut view, true, false)
	assert ignored.len == 0 && view.pending_update[0].id == first
	receiver := schedule_markdown_update(mut view, false, true, view.active_editor[0].handle.clone())
	id := view.pending_update[0].id
	editor := fixture_editor(50, 60)
	assert !complete_markdown_update(mut view, first, &editor, false)
	assert complete_markdown_update(mut view, id, &editor, true)
	assert receiver.status() == .ready
	assert view.parsed.source == '[ ] abc\nxy'
	assert view.markdown_parse_pending && view.active_source_index == ?int(4)
	markdown_observed(mut view, MarkdownSnapshot{ source: editor.text.clone() })
	assert !view.markdown_parse_pending
	cancelled := abandoned_update(&workspace)
	assert cancelled.status() == .cancelled
}

fn scenario_canonical_rebinding_and_follow_selection_projection() {
	mut workspace := fixture_workspace()
	mut view := fixture_view(&workspace.handle)
	workspace.editors << fixture_editor(51, 60)
	on_workspace_event(mut view, &workspace, .other)
	assert view.active_editor[0].handle.id == 50
	on_workspace_event(mut view, &workspace, .item_added)
	assert view.active_editor[0].handle.id == 51
	assert selected_source_index(&view.active_editor[0]) == ?int(4)
	other := fixture_editor(70, 80)
	workspace_updated(mut view, 70, EditorInput{ items: [other] })
	assert view.active_editor[0].handle.id == 70
	assert is_previewing(&view, 80)
}

fn scenario_search_exclusions_boundaries_and_direction_wrap() {
	exclusions := [SourceRange{ start: 5, end: 10 }, SourceRange{ start: 20, end: 30 }]
	matches := [SourceRange{ start: 30, end: 33 }, SourceRange{ start: 8, end: 12 },
		SourceRange{ start: 3, end: 5 }, SourceRange{ start: 5, end: 5 },
		SourceRange{ start: 10, end: 20 }]
	filtered := filter_non_rendered_matches(matches, &exclusions)
	assert filtered == [SourceRange{ start: 30, end: 33 }, SourceRange{ start: 3, end: 5 },
		SourceRange{ start: 5, end: 5 }, SourceRange{ start: 10, end: 20 }]
	workspace := fixture_handle(1, .workspace)
	mut view := fixture_view(&workspace)
	view.active_source_index = 15
	ordered := [SourceRange{ start: 3, end: 5 }, SourceRange{ start: 30, end: 33 }]
	assert active_match_index(&view, .next, &ordered) == ?int(1)
	assert active_match_index(&view, .prev, &ordered) == ?int(0)
	update_matches(mut view, &ordered, 1)
	activate_match(mut view, 0, &ordered)
	assert view.parsed.active_search_highlight == ?int(0)
	clear_matches(mut view)
	assert view.parsed.search_highlights.len == 0
}

fn scenario_scroll_geometry_font_reset_and_render_callbacks() {
	workspace := fixture_handle(1, .workspace)
	mut view := fixture_view(&workspace)
	view.scroll.item_heights[0] = 100
	view.scroll.rem_size = 10
	scroll_down(mut view)
	assert view.scroll.y == -20
	scroll_up_by_item(mut view)
	assert view.scroll.y == 80
	view.scroll.viewport_height = 50
	scroll_page_down(mut view)
	assert view.scroll.y == 30
	increase_font_size(mut view, true)
	assert view.settings.persisted_font_size == ?f32(17)
	reset_font_size(mut view, true)
	assert view.settings.persisted_font_size == none && view.settings.font_size == 16
	view.parsed.has_selected_text = true
	view.parsed.selected_text = 'abc'
	view.parsed.has_context_link = true
	view.parsed.context_link = 'https://example.com'
	view.settings.preview_theme_light = 'Preview'
	projects := [fixture_project()]
	model := render(&view, &projects)
	assert model.background == 'preview-background'
	assert model.actions.len == 12 && model.menu.len == 2
	assert model.markdown.copy_button_on_hover && model.markdown.wrap_button_hidden
	assert model.markdown.workspace_directory == '/workspace'
	url := 'https://example.com'
	url_hovered(mut view, &url, true)
	view_hovered(mut view, false)
	assert !view.has_hovered_url
	before := fixture_edits
	checkbox_toggled(mut view, SourceRange{ start: 0, end: 3 }, true, true) or { panic(err) }
	assert fixture_edits == before + 1
	// An already rendered element still targets its captured Editor after
	// the following view has rebound to a different editor.
	workspace_updated(mut view, 70, EditorInput{ items: [fixture_editor(70, 80)] })
	clicked := source_clicked_from_render(&model.markdown, 4, 1, &view.host) or { panic(err) }
	assert !clicked && fixture_last_selected_editor == 50
	refresh_targets := checkbox_toggled_from_render(&model.markdown, SourceRange{ start: 0, end: 3 }, true, &view.host) or { panic(err) }
	assert refresh_targets.len == 1 && fixture_edits == before + 2
	focused := [view.focus.clone()]
	menu := context_menu(&view, &focused)
	assert menu.present && menu.focus.len == 1
}

fn scenario_fragment_decode_and_local_link_routing() {
	url := 'note.md#heading'
	path, slug := split_local_url_fragment(&url)
	assert path == 'note.md' && slug == 'heading'
	absolute := 'https://example.com/note.md#heading'
	full, fragment := split_local_url_fragment(&absolute)
	assert full == absolute && fragment.len == 0
	encoded := 'caf%C3%A9+file.md'
	assert decode_url_path(&encoded) == 'café+file.md'
	invalid := '%FF.md'
	assert decode_url_path(&invalid) == invalid
	line := 'L12C3-L14'
	assert source_position_from_fragment(&line) == ?SourcePosition(SourcePosition{ row: 11, column: 2 })
	workspace := fixture_handle(1, .workspace)
	weak := workspace.downgrade()
	projects := [fixture_project()]
	host := fixture_host()
	base := '/workspace/docs'
	views := []WeakHandle{}
	positioned := 'note.md:4:3'
	empty := ''
	requests := open_preview_url(&positioned, &empty, &base, &views, &weak, &projects, &host, false) or { panic(err) }
	assert requests.len == 1 && requests[0].kind == .markdown_link
	assert requests[0].target.row == 3 && requests[0].target.column == 2
	assert requests[0].path == 'note.md'
	plain := 'main.rs'
	line_fragment := 'L4C2'
	position_request := open_preview_url(&plain, &line_fragment, &base, &views, &weak, &projects, &host, false) or { panic(err) }
	assert position_request[0].kind == .path_with_position
	assert position_request[0].path == 'main.rs:4:2'
	alt_request := open_preview_url(&positioned, &empty, &base, &views, &weak, &projects, &host, true) or { panic(err) }
	assert alt_request[0].kind == .path_with_position
}

fn scenario_image_local_remote_roots_and_separator_rejection() {
	host := fixture_host()
	projects := [fixture_project()]
	source := [ProjectPath{ worktree_id: 1, path: 'docs/note.md' }]
	base := '/workspace/docs'
	root := '/workspace'
	local := '../images/a.png'
	images := resolve_preview_image(&local, &base, &root, &projects, &source, .posix, &host)
	assert images.len == 1 && images[0].path == '/workspace/images/a.png'
	rooted := '/images/a.png'
	root_images := resolve_preview_image(&rooted, &base, &root, &projects, &source, .posix, &host)
	assert root_images.len == 1 && root_images[0].path == '/workspace/images/a.png'
	double := '//images/a.png'
	assert resolve_preview_image(&double, &base, &root, &projects, &source, .posix, &host).len == 0
	data := 'data:image/png;base64,AA=='
	assert resolve_preview_image(&data, &base, &root, &projects, &source, .posix, &host).len == 0
	remote_projects := [ProjectSnapshot{ handle: fixture_handle(40, .project), language_registry: fixture_handle(41, .language_registry), worktrees: [Worktree{ id: 1, root: '/server', is_local: false }], is_remote: true }]
	remote := resolve_preview_image(&local, &base, &root, &remote_projects, &source, .posix, &host)
	assert remote.len == 1 && remote[0].kind == .project
	assert remote[0].project_path[0].path == 'images/a.png'
}

fn scenario_workspace_auto_preview_reuse_and_close_suppression() {
	mut workspace := fixture_workspace()
	editor := fixture_editor(50, 60)
	workspace.editors << editor.clone()
	workspace.panes[0].items << PaneItem{ handle: editor.handle.clone(), kind: .editor }
	workspace.panes[0].active_item = editor.handle.id
	workspace.active_item = editor.handle.id
	opened := on_item_added(mut workspace, editor, 0) or { panic(err) }
	assert opened.len == 1 && workspace.views.len == 1
	assert workspace.panes[0].items.len == 1 && workspace.panes[0].items[0].kind == .preview
	reused := open_preview_in_pane(mut workspace, fixture_editor(51, 60), 0) or { panic(err) }
	assert reused.id == opened[0].id && workspace.views.len == 1
	close_and_return_to_editor(mut workspace.views[0])
	requests := take_requests(mut workspace.views[0])
	mut close := []Request{}
	for i in 0 .. requests.items.len {
		if requests.items[i].kind == .close_source { close << requests.items[i].clone() }
	}
	assert close.len == 1
	request := close.pop()
	assert complete_close_and_return_to_editor(mut workspace, &request)
	assert workspace.views.len == 0
	assert 50 in workspace.suppressed_auto_previews
	assert workspace.active_item == ?u64(50)
	editor_released(mut workspace, 50)
	assert 50 !in workspace.suppressed_auto_previews
	// OpenPreview is routed by item_for_action, not the active pane.
	other_editor := fixture_editor(70, 80)
	workspace.editors << other_editor.clone()
	workspace.panes[1].items << PaneItem{ handle: other_editor.handle.clone(), kind: .editor }
	workspace.action_item = 70
	opened_elsewhere := dispatch_workspace_action(mut workspace, .open_preview) or { panic(err) }
	assert opened_elsewhere.len == 1 && workspace.active_pane == 1
	buffer := OpenedBuffer{ buffer: other_editor.buffer.clone(), text: other_editor.text.clone(), language_name: 'Markdown', remote_id: 80 }
	link_request := Request{ kind: .open_link_buffer, workspace: [workspace.handle.downgrade()], view: [workspace.views[0].identity.downgrade()] }
	before_create := fixture_editor_creates
	existing := complete_open_markdown_buffer(mut workspace, &link_request, buffer.clone()) or { panic(err) }
	assert existing.id == opened_elsewhere[0].id && fixture_editor_creates == before_create
	path_request := Request{ kind: .open_project_path, workspace: [workspace.handle.downgrade()] }
	fresh := complete_open_for_project_path(mut workspace, &path_request, buffer) or { panic(err) }
	assert fresh.id != existing.id && workspace.views.len == 2
	assert fixture_editor_creates == before_create + 1
}

fn scenario_item_save_reload_and_persistence_contracts() {
	workspace := fixture_workspace()
	mut view := fixture_view(&workspace.handle)
	assert tab_content_text(&view, 0) == 'Preview /workspace/docs/note.md'
	assert suggested_filename(&view) == 'note.md'
	params := TabParams{ max_title_len: 3 }
	tab := tab_content(&view, &params)
	assert tab.title == 'Preview not…'
	assert can_save(&view) && can_save_as(&view) && can_split()
	save_task := save(&view, SaveOptions{}, workspace.project.handle.clone())
	assert !save_task.ready && save_task.requests[0].kind == .save
	assert reload().ready
	assert to_item_events(.source_editor_changed) == [.update_tab, .update_breadcrumbs]
	assert from_db(-1) == .independent && from_db(1) == .follow && to_db(.follow) == 1
	requests := serialize(&view, &workspace, 5)
	assert requests.len == 1 && requests[0].path == '/workspace/docs/note.md'
	before := fixture_db_writes
	execute_serialize(requests[0].clone(), &workspace.host) or { panic(err) }
	assert fixture_db_writes == before + 1
	request := deserialize(&workspace.host, workspace.project.handle.clone(), workspace.handle.downgrade(), 42, 5) or { panic(err) }
	assert request.mode == .follow && request.path == '/workspace/docs/note.md'
	cleanup_request := cleanup(42, [u64(5), 7])
	assert cleanup_request.path == 'markdown_previews' && cleanup_request.alive_items == [
		u64(5),
		7,
	]
	assert migration_sql.contains('ON DELETE CASCADE') && migration_sql.contains(') STRICT;')
	set_nav_history(mut view, fixture_handle(90, .navigation))
	deactivated(mut view)
}

fn test_all_scenarios_release_every_native_resource() {
	scenario_native_arc_scope_release_and_weak_expiry()
	assert fixture_acquisitions == fixture_releases, 'scenario_native_arc_scope_release_and_weak_expiry: ${fixture_acquisitions} native acquisitions, ${fixture_releases} native releases; live IDs=${fixture_live_ids}'
	scenario_update_debounce_replacement_completion_and_scope_cancellation()
	assert fixture_acquisitions == fixture_releases, 'scenario_update_debounce_replacement_completion_and_scope_cancellation: ${fixture_acquisitions} native acquisitions, ${fixture_releases} native releases; live IDs=${fixture_live_ids}'
	scenario_canonical_rebinding_and_follow_selection_projection()
	assert fixture_acquisitions == fixture_releases, 'scenario_canonical_rebinding_and_follow_selection_projection: ${fixture_acquisitions} native acquisitions, ${fixture_releases} native releases; live IDs=${fixture_live_ids}'
	scenario_search_exclusions_boundaries_and_direction_wrap()
	assert fixture_acquisitions == fixture_releases, 'scenario_search_exclusions_boundaries_and_direction_wrap: ${fixture_acquisitions} native acquisitions, ${fixture_releases} native releases; live IDs=${fixture_live_ids}'
	scenario_scroll_geometry_font_reset_and_render_callbacks()
	assert fixture_acquisitions == fixture_releases, 'scenario_scroll_geometry_font_reset_and_render_callbacks: ${fixture_acquisitions} native acquisitions, ${fixture_releases} native releases; live IDs=${fixture_live_ids}'
	scenario_fragment_decode_and_local_link_routing()
	assert fixture_acquisitions == fixture_releases, 'scenario_fragment_decode_and_local_link_routing: ${fixture_acquisitions} native acquisitions, ${fixture_releases} native releases; live IDs=${fixture_live_ids}'
	scenario_image_local_remote_roots_and_separator_rejection()
	assert fixture_acquisitions == fixture_releases, 'scenario_image_local_remote_roots_and_separator_rejection: ${fixture_acquisitions} native acquisitions, ${fixture_releases} native releases; live IDs=${fixture_live_ids}'
	scenario_workspace_auto_preview_reuse_and_close_suppression()
	assert fixture_acquisitions == fixture_releases, 'scenario_workspace_auto_preview_reuse_and_close_suppression: ${fixture_acquisitions} native acquisitions, ${fixture_releases} native releases; live IDs=${fixture_live_ids}'
	scenario_item_save_reload_and_persistence_contracts()
	assert fixture_acquisitions == fixture_releases, 'scenario_item_save_reload_and_persistence_contracts: ${fixture_acquisitions} native acquisitions, ${fixture_releases} native releases; live IDs=${fixture_live_ids}'
	println('markdownpreview native resources: acquired=${fixture_acquisitions}, released=${fixture_releases}')
}
