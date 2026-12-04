// vtest vflags: -ownership
module commitview

import sync.arc

struct SharedReleaseCount {
mut:
	released int
}

struct SharedReleaseProbe implements Owned, IClone, Drop {
mut:
	count arc.Arc[SharedReleaseCount]
}

fn (mut probe SharedReleaseProbe) drop() {
	mut count := unsafe { probe.count.get() }
	count.released++
	probe.count.drop()
}

fn shared_payload_scope(count &arc.Arc[SharedReleaseCount]) {
	mut first := share(SharedReleaseProbe{ count: count.clone() })
	mut retained := first.clone()
	assert first.inner.strong_count() == 2
	first.drop()
	assert count.get().released == 0
	assert retained.inner.strong_count() == 1
	retained.drop()
}

fn test_shared_payload_releases_once_after_last_owner() {
	count := arc.new(SharedReleaseCount{})
	shared_payload_scope(&count)
	assert count.get().released == 1
	assert count.strong_count() == 1
	mut original := share(Repository{ id: 2 })
	mut retained := original.clone()
	original.replace(Repository{ id: 3 })
	assert retained.snapshot().id == 3
	original.drop()
	assert retained.snapshot().id == 3
	retained.drop()
}

fn fixture_project() Project {
	return Project{
		id:                  1
		worktrees:           [Worktree{ id: 3, absolute_path: '/project'.to_owned() }]
		directory_worktrees: {
			'/project/repo': u64(3)
		}
		entries:             [ProjectPath{ worktree_id: 3, path: 'live/a.rs'.to_owned() }]
		language_registry:   'languages'.to_owned()
	}
}

fn fixture_repository() Shared[Repository] {
	return share(Repository{
		id:                      4
		work_directory_abs_path: '/project/repo'.to_owned()
		path_mappings:           {
			'a.rs': ProjectPath{ worktree_id: 3, path: 'live/a.rs'.to_owned() }
		}
		remote_origin_url:       'git@example.test:owner/repository.git'.to_owned()
		stash_entries:           [StashEntry{ oid: 'abcdef0123456789'.to_owned() }]
	})
}

fn fixture_commit() CommitDetails {
	return CommitDetails{ sha: 'abcdef0123456789'.to_owned(), author_name: 'Author'.to_owned(), author_email: 'author@example.test'.to_owned(), commit_timestamp: 1234, message: 'Commit title\n\nDetailed body'.to_owned() }
}

fn fixture_files() []CommitFile {
	return [
		CommitFile{ path: 'a.rs'.to_owned(), old_text: 'old\r\n'.to_owned(), new_text: 'new\r\n'.to_owned() },
		CommitFile{ path: 'z.rs'.to_owned(), old_text: 'before\n'.to_owned(), new_text: 'line\n'.repeat(30) },
		CommitFile{ path: 'binary.dat'.to_owned(), old_text: 'opaque'.to_owned(), new_text: 'bytes'.to_owned(), is_binary: true },
		CommitFile{ path: 'deleted.rs'.to_owned(), old_text: 'old\n'.to_owned() },
	]
}

fn fixture_load(request LoadRequest) !CommitDiff {
	assert request.repository.snapshot().id == 4
	return CommitDiff{ files: fixture_files(), is_shallow_boundary: !request.ignore_shallow_boundary }
}

fn fixture_show(request LoadRequest) !CommitDetails {
	return CommitDetails{ sha: request.sha.clone(), author_name: 'Author'.to_owned(), author_email: 'author@example.test'.to_owned(), commit_timestamp: 1234, message: 'Commit title\n\nDetailed body'.to_owned() }
}

fn fixture_find_language(request LanguageRequest) ![]string {
	assert request.registry == 'languages'
	assert !request.text.contains('\r')
	return if request.path.ends_with('.rs') { ['Rust'.to_owned()] } else { []string{} }
}

fn fixture_language(request LoadLanguageRequest) ![]string { return [request.language.clone()] }

fn fixture_diff(request DiffRequest) !DiffData {
	assert normalized_base(&request)
	if *request.buffer.get().blob.get().path() == 'z.rs' {
		mut hunks := []ByteRange{}
		for index in 0 .. 21 { hunks << ByteRange{ start: index * 5, end: index * 5 + 4 } }
		return DiffData{ hunks: hunks, additions: 21, deletions: 3 }
	}
	return DiffData{
		hunks:     [ByteRange{ end: request.buffer.get().text.len }]
		additions: if request.buffer.get().text.len > 0 {
			u32(1)
		} else {
			u32(0)
		}
		deletions: 1
	}
}

fn fixture_parse(request RemoteRequest) ![]GitRemote {
	assert request.url == 'git@example.test:owner/repository.git'
	return [GitRemote{ provider: 'Example'.to_owned(), owner: 'owner'.to_owned(), repo: 'repository'.to_owned() }]
}

fn fixture_permalink(request PermalinkRequest) !Permalink {
	return Permalink{ provider: request.remote.provider.clone(), url: 'https://example.test/owner/repository/commit/' + request.sha, icon: 'provider-icon'.to_owned() }
}

fn fixture_avatar(request AvatarRequest) !UiNode {
	return UiNode{
		kind:       'avatar'
		metadata:   request.email.clone()
		properties: {
			'size': request.size.str()
		}
	}
}

fn fixture_timestamp(request TimestampRequest) !string {
	assert request.format == 'medium_absolute'
	return request.unix_seconds.str()
}

fn fixture_gutter(_ GutterRequest) !f64 { return 20 }

fn fixture_display(request DisplayRequest) !DisplaySnapshot {
	assert request.snapshot.files.len == 1
	return DisplaySnapshot{ header_height: 3, blocks: [DisplayBlock{ row: 0, kind: 'buffer_header', buffer_id: request.buffer_id, anchor: Anchor{ buffer_id: request.buffer_id, offset: 0 }, anchor_row: 3 }] }
}

fn fixture_yield() ! {}

fn fixture_open(request OpenPathRequest) ! {
	assert request.position == none && !request.focus && !request.permanent && request.allow_preview
}

fn fixture_prompt(request PromptRequest) !int {
	assert request.level == 'info'
	assert request.buttons.last() == 'Cancel'
	return 0
}

fn fixture_stash(request StashRequest) ! {
	assert request.index == 0 && request.repository.snapshot().id == 4 && request.sha == 'abcdef0123456789'
}

fn reject_stash(_ StashRequest) ! { return error('stash conflict') }

fn fixture_close(request CloseRequest) ! {
	assert request.save_intent == 'skip'
}

fn fixture_unshallow(repository Shared[Repository]) ! {
	current := repository.snapshot()
	repository.replace(Repository{ id: current.id, unshallow_state: .unshallowed })
}

fn fixture_editor(request EditorRequest) !EditorResponse {
	return EditorResponse{ handled: request.data == 'target', events: [request.operation.clone()] }
}

fn fixture_backend() arc.Arc[Backend] {
	return backend(Backend{ load_diff: fixture_load, show_commit: fixture_show, find_language: fixture_find_language, load_language: fixture_language, calculate_diff: fixture_diff, parse_remote: fixture_parse, permalink: fixture_permalink, avatar: fixture_avatar, timestamp: fixture_timestamp, gutter: fixture_gutter, display: fixture_display, yield_now: fixture_yield, open_path: fixture_open, prompt: fixture_prompt, stash: fixture_stash, close_view: fixture_close, fetch_unshallow: fixture_unshallow, editor: fixture_editor })
}

fn fixture_view(options CommitViewOptions, mut context Runtime) CommitView {
	return new_view(fixture_commit(), CommitDiff{ files: fixture_files() }, fixture_repository(), context.project.clone(), options, fixture_backend(), mut context)
}

fn test_reveal_first_file_batches_sorting_and_binary_status() {
	mut context := runtime(fixture_project())
	context.expand_files = false
	context.diff_style = .split
	mut view := fixture_view(CommitViewOptions{ reveal_file: 'z.rs'.to_owned() }, mut context)
	assert view.load_error == none
	assert context.batches[0].path == 'z.rs' && context.batches[0].count == 10
	assert context.batches[1].count == 20 && context.batches[2].count == 21
	assert !context.batches[0].fold && context.batches[0].split && !context.batches[1].split
	assert context.yields == 2
	snapshot := view.core.get().multibuffer.snapshot()
	assert snapshot.files.map(it.path) == ['a.rs', 'binary.dat', 'deleted.rs', 'z.rs']
	assert snapshot.read_only && snapshot.all_hunks_expanded
	target_id := snapshot.files[3].buffer.get().id
	assert view.editor.selection?.buffer_id == target_id
	assert view.editor.scroll?.offset_y == -3 && !view.editor.navigation_history_enabled && !view.editor.selection_autoscroll
	assert target_id !in view.editor.folded
	assert view.editor.folded.len == 3 && view.editor.split_count == 4
	binary := snapshot.files[1].buffer.get()
	assert binary.text == '(binary file not shown)' && !binary.blob.get().can_open()
	assert snapshot.files[1].diff.unchanged && snapshot.files[1].diff.hunks.len == 0
	assert view.addons[0].override_status_for_buffer_id(binary.id)?.index_status == .modified
	deleted := snapshot.files[2].buffer.get()
	assert deleted.blob.get().disk_state().was_deleted
	assert view.addons[0].override_status_for_buffer_id(deleted.id)?.index_status == .deleted
	assert snapshot.files[0].buffer.get().line_ending == .windows && snapshot.files[0].buffer.get().text == 'new\n'
	additions, deletions := view.calculate_changed_lines()
	assert additions == 22 && deletions == 5
	view.open_file_at_head_action(mut context)
	assert context.opened_paths[0].path.path == 'z.rs'
}

fn test_filter_replacement_worktree_fallback_and_context_menu() {
	mut context := runtime(fixture_project())
	context.expand_files = false
	owner := fixture_backend()
	repository := fixture_repository()
	open('abcdef0123456789'.to_owned(), repository.clone(), CommitViewOptions{ file_filter: 'a.rs'.to_owned() }, owner.clone(), mut context)
	assert context.views.len == 1 && context.views[0].editor.folded.len == 0
	assert context.views[0].core.get().options.file_filter? == 'a.rs'
	assert context.views[0].core.get().multibuffer.snapshot().files.len == 1
	open('abcdef0123456789'.to_owned(), repository, CommitViewOptions{ file_filter: 'a.rs'.to_owned() }, owner, mut context)
	assert context.views.len == 1 && context.pane_replacements == [0]
	view := &context.views[0]
	snapshot := view.core.get().multibuffer.snapshot()
	menu := view.addons[0].extend_buffer_header_context_menu(UiNode{
		kind:       'menu'
		properties: {
			'existing': 'retained'
		}
	}, snapshot.files[0].buffer.get(), &context)
	assert menu.children.len == 1 && menu.properties['existing'] == 'retained'
	assert menu.children[0].action == 'OpenFileAtHead'
	fresh_workspace := runtime(Project{})
	missing_at_head := view.addons[0].extend_buffer_header_context_menu(UiNode{ kind: 'menu' }, snapshot.files[0].buffer.get(), &fresh_workspace)
	assert missing_at_head.children.len == 0
	path := 'x.rs'
	repo := Repository{ work_directory_abs_path: '/project/repo' }
	assert worktree_id_for_repo_path(&repo, context.project.get(), &path)? == 3
	other := Repository{ work_directory_abs_path: '/outside' }
	assert worktree_id_for_repo_path(&other, context.project.get(), &path)? == 3
	assert worktree_id_for_repo_path(&other, &Project{}, &path) == none
}

fn test_split_shares_live_multibuffer_and_weak_toolbar_expires() {
	mut context := runtime(fixture_project())
	mut view := fixture_view(CommitViewOptions{}, mut context)
	mut splits := view.clone_on_split(mut context)
	assert splits.len == 1 && splits[0].message_scroll_id != view.message_scroll_id
	assert splits[0].editor_core.get().id != view.editor_core.get().id
	assert splits[0].editor_core.get().hidden_diff_hunk_renderer && splits[0].editor_core.get().rhs_show_diff_review_button
	view.append_commit_file(CommitFile{ path: 'later.rs'.to_owned(), new_text: 'after\n'.to_owned() }, false, mut context) or { panic(err) }
	assert splits[0].core.get().multibuffer.snapshot().files.len == 5
	assert view.as_searchable().kind == .splittable_editor && view.act_as_type(.other).len == 0
	context.views << splits.pop()
	mut toolbar := new_toolbar()
	assert toolbar.set_active_pane_item(&context.views, 0) == 'primary_right'
	assert toolbar.render_toolbar() or { panic(err) }.children.len == 4
	context.views.clear()
	assert toolbar.render_toolbar() or { panic(err) }.kind == 'div'
}

fn test_stash_recheck_after_prompt_success_cancel_and_failure() {
	mut context := runtime(fixture_project())
	repository := fixture_repository()
	context.active_repositories = [repository.clone()]
	context.views << new_view(fixture_commit(), CommitDiff{}, repository.clone(), context.project.clone(), CommitViewOptions{ stash: 0 }, fixture_backend(), mut context)
	context.active_view = 0
	pending := prepare_stash_action(.apply, &context) or { panic('missing stash') }
	repository.replace(Repository{ id: 4, stash_entries: [StashEntry{ oid: 'different'.to_owned() }] })
	if _ := finish_stash_action(pending, 0, mut context) {
		assert false
	}
	assert context.views.len == 0 && context.closed_views.len == 1
	repository.replace(Repository{ id: 4, stash_entries: [StashEntry{ oid: 'abcdef0123456789'.to_owned() }] })
	context.views << new_view(fixture_commit(), CommitDiff{}, repository.clone(), context.project.clone(), CommitViewOptions{ stash: 0 }, fixture_backend(), mut context)
	context.active_view = 0
	cancelled := prepare_stash_action(.drop, &context) or { panic('missing stash') }
	finish_stash_action(cancelled, 1, mut context) or { panic(err) }
	assert context.views.len == 1
	pop_stash(mut context)
	assert context.views.len == 0 && context.closed_views.len == 2
	context.views << new_view(fixture_commit(), CommitDiff{}, repository.clone(), context.project.clone(), CommitViewOptions{ stash: 0 }, backend(Backend{ prompt: fixture_prompt, stash: reject_stash, close_view: fixture_close }), mut context)
	context.active_view = 0
	remove_stash(mut context)
	assert context.views.len == 1 && context.errors.last() == 'stash conflict'
}

fn test_header_message_tab_toolbar_and_shallow_controls() {
	mut context := runtime(fixture_project())
	context.clipboard = '\u2003abcdef0123456789\n'.to_owned()
	mut view := fixture_view(CommitViewOptions{}, mut context)
	header := view.render_header(&context) or { panic(err) }
	copy := header.children[0].children.last()
	assert copy.properties['start_icon'] == 'check'
	assert header.children[0].children[0].children[0].properties['width'] == '46.0'
	assert view.tab_content_text() == 'abcdef0 — Commit title'
	assert view.tab_tooltip_content().children[0].children[1].label == 'abcdef0123456789'
	message := view.render_commit_message(46, &context) or { panic('missing message') }
	assert message.children[1].children[0].properties['overflow'] == 'hidden'
	view.dispatch(UiNode{ action: 'ToggleCommitDescription' }, mut context) or { panic(err) }
	assert view.message_expanded
	expanded := view.render_commit_message(46, &context) or { panic('missing message') }
	assert expanded.children[1].children[0].properties['max_height'] == '240.0'
	view.dispatch(copy, mut context) or { panic(err) }
	assert context.clipboard? == 'abcdef0123456789' && context.stopped_propagation
	notice := view.render_shallow_boundary_notice()
	assert notice.children[2].children.len == 2
	view.repository().replace(Repository{ unshallow_state: .in_progress })
	assert view.render_shallow_boundary_notice().children[2].children[0].disabled
	view.repository().replace(Repository{ unshallow_state: .unshallowed })
	assert view.render_shallow_boundary_notice().children[2].children.len == 1
	assert view.render_view(&context) or { panic(err) }.properties['key_context'] == 'CommitDiff'
}

fn test_file_contracts_forwarding_and_unavailable_adapters() {
	mut context := runtime(fixture_project())
	mut view := fixture_view(CommitViewOptions{}, mut context)
	view.deactivated(mut context)
	view.set_nav_history('history'.to_owned(), mut context)
	assert view.navigate('target'.to_owned(), mut context)
	view.added_to_workspace(mut context)
	assert view.editor.deactivated && view.editor.nav_history == 'history' && view.editor.added_workspace_id == 1
	assert view.for_each_project_item().len == 4 && view.telemetry_event_text() == 'Commit View Opened'
	blob := git_blob('a.rs'.repeat(2), 9, true, false, 'sha - a.rs'.to_owned())
	assert blob.as_local() == none && blob.disk_state().historic && !blob.is_private() && blob.can_open()
	assert blob.worktree_id() == 9 && *blob.file_name() == 'sha - a.rs'
	if _ := blob.to_proto() {
		assert false
	}
	text := 'a\rb\r\nc\n'.to_owned()
	assert normalize_line_endings(&text) == 'a\nb\nc\n'
	boundary_sha := 'abcdefα'
	assert short_sha(&boundary_sha, 7) == boundary_sha
	inside_window := 'x'.repeat(998) + '\r\n'
	assert detect_line_ending(&inside_window) == .windows
	context.now_utc = 8888
	invalid_time_view := new_view(CommitDetails{ sha: 'sha'.to_owned(), commit_timestamp: i64(9223372036854775807) }, CommitDiff{}, fixture_repository(), context.project.clone(), CommitViewOptions{}, fixture_backend(), mut context)
	invalid_time_header := invalid_time_view.render_header(&context) or { panic(err) }
	assert invalid_time_header.children[0].children[0].children[1].children[1].children[0].label == '8888'
	bad := new_view(fixture_commit(), CommitDiff{ files: [CommitFile{ path: 'a.rs', new_text: 'text' }] }, fixture_repository(), context.project.clone(), CommitViewOptions{}, backend(Backend{}), mut context)
	assert bad.load_error?.contains('adapter unavailable')
	assert bad.core.get().multibuffer.snapshot().files.len == 0
	init(mut context)
	assert context.observing_workspaces && context.registrations.len == 3
}

fn normalized_base(request &DiffRequest) bool {
	if base := request.base_text { return !base.contains('\r') }
	return true
}
