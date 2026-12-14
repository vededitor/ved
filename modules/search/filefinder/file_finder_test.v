// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module filefinder

import sync.arc
import modules.foundation.utilpaths

__global (
	fixture_settings         Settings
	fixture_project          ProjectSnapshot
	fixture_search           []PathMatch
	fixture_history          []PathMatch
	fixture_resolved         map[string]ResolvedPath
	fixture_pending          map[u64]string
	fixture_excluded         map[string]bool
	fixture_events           []string
	fixture_next_id          u64
	fixture_context_releases int
	fixture_target_count     int
	fixture_pending_count    int
	fixture_open_requests    []OpenRequest
)

struct FixtureApi {}

fn reset_fixture() {
	fixture_settings = Settings{}
	fixture_project = ProjectSnapshot{ worktrees: [Worktree{ id: 1, root_name: 'root', absolute: '/root' }] }
	fixture_search = []PathMatch{}
	fixture_history = []PathMatch{}
	fixture_resolved = map[string]ResolvedPath{}
	fixture_pending = map[u64]string{}
	fixture_excluded = map[string]bool{}
	fixture_events = []string{}
	fixture_next_id = 0
	fixture_context_releases = 0
	fixture_target_count = 0
	fixture_pending_count = 0
	fixture_open_requests = []OpenRequest{}
}

fn (a &FixtureApi) release_context() { fixture_context_releases++ }

fn (a &FixtureApi) release_target(kind TargetKind, id u64) {
	fixture_target_count--
	fixture_events << 'release:${kind}:${id}'
}

fn (a &FixtureApi) create_target(_ TargetKind) !u64 {
	fixture_next_id++
	fixture_target_count++
	return fixture_next_id
}

fn (a &FixtureApi) snapshot() !ProjectSnapshot { return fixture_project.clone() }

fn (a &FixtureApi) settings() Settings { return fixture_settings.clone() }

fn (a &FixtureApi) parse_position(raw &string) !PathPosition {
	p := utilpaths.parse_position(raw, .unix, utilpaths.UnicodeHooks{})
	mut row := OptionalInt{}
	mut column := OptionalInt{}
	if n := p.row { row = OptionalInt{true, n} }
	if n := p.column { column = OptionalInt{true, n} }
	return PathPosition{p.path.raw.clone(), row, column}
}

fn (a &FixtureApi) unicode_lowercase(raw &string) !string { return raw.to_lower() }

fn (a &FixtureApi) fixed_matches(_ &[]FixedCandidate, worktree u64, _ &string, _ &string, _ PathStyle) ![]PathMatch {
	mut matches := []PathMatch{}
	for m in fixture_history { if m.worktree_id == worktree { matches << m.clone() } }
	return matches
}

fn (a &FixtureApi) search(request &SearchRequest, _ &arc.Atomic[bool]) ![]PathMatch {
	fixture_events << 'search:${request.query}'
	return fixture_search.clone()
}

fn (a &FixtureApi) is_local_file(path &string) !bool {
	r := fixture_resolved[*path] or { ResolvedPath{} }
	return r.present && r.is_file
}

fn (a &FixtureApi) resolve_abs(path &string, _ bool) !ResolvedPath {
	if *path in fixture_resolved { return fixture_resolved[*path].clone() }
	return ResolvedPath{}
}

fn (a &FixtureApi) resolve_project_path(path &string) !ProjectPath {
	if p := fixture_project.project_path_for_absolute(path) { return p }
	return ProjectPath{99, path.clone()}
}

fn (a &FixtureApi) is_path_excluded(path &ProjectPath) bool {
	key := path.key()
	return fixture_excluded[key] or { false }
}

fn (a &FixtureApi) wait_ms(ms u64) ! { fixture_events << 'wait:${ms}' }

fn (a &FixtureApi) open_path(request &OpenRequest) !OpenResult {
	fixture_open_requests << request.clone()
	fixture_events << 'open:${request.path.path}'
	return OpenResult{ item_id: 10, is_editor: true, singleton: true, buffer: BufferSnapshot{[
		'first',
		'second',
		'third',
	]} }
}

fn (a &FixtureApi) schedule_open(task OpenTask) ! { task.run()! }

fn (a &FixtureApi) split_pane(direction SplitDirection) !u64 {
	fixture_events << 'split:${direction}'
	return 77
}

fn (a &FixtureApi) go_to_range(item u64, range TextRange) ! {
	fixture_events << 'range:${item}:${range.start.row}:${range.end.row}'
}

fn (a &FixtureApi) dispatch(action Action, channel u64) ! {
	fixture_events << 'dispatch:${action}:${channel}'
}

fn (a &FixtureApi) notify(event Notification) ! { fixture_events << 'notify:${event}' }

fn (a &FixtureApi) register(event Registration) ! { fixture_events << 'register:${event}' }

fn (a &FixtureApi) file_icon(_ &string) ?string { return 'File' }

fn (a &FixtureApi) begin_resolution(path &string, _ ResolutionKind) !u64 {
	fixture_next_id++
	fixture_pending_count++
	fixture_pending[fixture_next_id] = path.clone()
	fixture_events << 'begin:${path}'
	return fixture_next_id
}

fn (a &FixtureApi) wait_resolution(id u64) !ResolvedPath {
	path := fixture_pending[id].clone()
	fixture_events << 'resolve:${path}'
	if path in fixture_resolved { return fixture_resolved[path].clone() }
	return ResolvedPath{}
}

fn (a &FixtureApi) release_resolution(id u64) {
	fixture_pending_count--
	fixture_pending.delete(id)
}

fn fixture_delegate() !(Host, Target, Target, FileFinderDelegate) {
	host := new_host(FixtureApi{})
	finder := new_target(&host, .finder)!
	workspace := new_target(&host, .workspace)!
	delegate := new_delegate(host.clone(), &finder, &workspace, &OpenInput{})!
	return host, finder, workspace, delegate
}

fn make_found(path string) FoundPath {
	return new_found_path(ProjectPath{1, path.clone()}, '/root/' + path)
}

fn test_unicode_seed_flattens_and_caps_scalar_values() {
	println('test_unicode_seed_flattens_and_caps_scalar_values')
	selection := '  src\n\tαβ.rs\u00a0 next  '
	assert sanitize_file_query(&selection)? == 'src αβ.rs next'
	empty := '\u2003\u0085'
	assert sanitize_file_query(&empty) == none
	long := '界'.repeat(120)
	assert sanitize_file_query(&long)?.runes().len == 100
	focused := SelectionItem{1, true, ' focused.rs '}
	active := SelectionItem{2, true, 'active.rs'}
	assert seed_query(true, &focused, &active)? == 'focused.rs'
	assert seed_query(false, &focused, &active) == none
}

fn test_line_range_parser_preserves_invalid_ending_semantics() {
	println('test_line_range_parser_preserves_invalid_ending_semantics')
	raw := 'foo.rs:8-12'
	r := parse_line_range_query(&raw)?
	assert r.path == 'foo.rs'
	assert r.start == 8
	assert r.end == OptionalInt{true, 12}
	invalid := 'foo.rs:8-3'
	bad := parse_line_range_query(&invalid)?
	assert bad.start == 8 && !bad.end.present
	zero := 'foo.rs:0-3'
	assert parse_line_range_query(&zero) == none
	empty := ':1-2'
	assert parse_line_range_query(&empty) == none
	overflow := 'foo:4294967296-8'
	assert parse_line_range_query(&overflow) == none
}

fn test_query_suffix_and_clamped_selection() ! {
	println('test_query_suffix_and_clamped_selection')
	reset_fixture()
	host := new_host(FixtureApi{})
	raw := '  foo.rs:2:3::  '
	q := parse_file_search_query(&raw, &host)!
	assert q.path_query() == 'foo.rs'
	assert q.row.value == 2 && q.column.value == 3
	range_raw := 'foo.rs:2-20'
	range := parse_file_search_query(&range_raw, &host)!
	buffer := BufferSnapshot{['abc', '界x', 'last']}
	selection := range.selection_range(&buffer)?
	assert selection.start == Point{1, 0}
	assert selection.end == Point{2, 4}
	clipped := q.selection_range(&buffer)?
	assert clipped.start == Point{1, 0}
}

fn test_project_ranking_ties_and_selected_identity() {
	println('test_project_ranking_ties_and_selected_identity')
	a := PathMatch{ score: 0.5, worktree_id: 1, path: 'a' }
	b := PathMatch{ score: 0.5, worktree_id: 1, path: 'b' }
	assert project_panel_cmp(&a, &b) > 0
	near := PathMatch{ score: 0.5, worktree_id: 1, path: 'z', distance_to_relative_ancestor: 1 }
	assert project_panel_cmp(&near, &a) > 0
	h := history_match(make_found('a'), none)
	s := search_match(a.clone())
	selected := new_selected_match(h.clone())?
	assert selected.equals_match(&s)
	channel := Match{ kind: .channel, channel_name: 'a' }
	assert new_selected_match(channel) == none
	absolute := Match{ kind: .absolute, absolute: '/root/a' }
	assert !selected.equals_match(&absolute)
}

fn test_history_match_filter_and_single_file_deduplication() ! {
	println('test_history_match_filter_and_single_file_deduplication')
	reset_fixture()
	host := new_host(FixtureApi{})
	fixture_project = ProjectSnapshot{ worktrees: [Worktree{ id: 1, root_name: 'file.rs', absolute: '/file.rs', single_file: true }] }
	fixture_history = [PathMatch{ score: 1, worktree_id: 1, path: 'file.rs', positions: [0] }]
	current := CurrentPath{}
	history := [new_found_path(ProjectPath{1, ''}, '/file.rs')]
	raw := 'file'
	query := parse_file_search_query(&raw, &host)!
	matched := matching_history_items(&history, &current, &fixture_project, &fixture_settings, &query, &host)!
	assert matched.len == 1
	assert matched[0].found.project.path == ''
	mut matches := Matches{}
	current_query := CurrentQuery{true, query.clone()}
	matches.push_new_matches(&fixture_project, &fixture_settings, &history, &current, &current_query, &fixture_history, false, &host)!
	assert matches.len() == 1 && matches.items[0].kind == .history
	fixture_history = [PathMatch{ score: 1, worktree_id: 1, path: 'directory/file.rs', positions: [0] }]
	history2 := [make_found('directory/file.rs')]
	filtered := matching_history_items(&history2, &current, &fixture_project, &fixture_settings, &query, &host)!
	assert filtered.len == 0
}

fn test_out_of_order_search_and_row_intent() ! {
	println('test_out_of_order_search_and_row_intent')
	reset_fixture()
	fixture_settings = Settings{ skip_focus_for_active_in_search: true }
	_, _, _, mut d := fixture_delegate()!
	d.currently_opened_path = CurrentPath{true, make_found('a.rs')}
	d.history_items = [make_found('a.rs')]
	fixture_history = [PathMatch{ score: 1, worktree_id: 1, path: 'a.rs', positions: [0] }]
	matches := [PathMatch{ score: 0.8, worktree_id: 1, path: 'b.rs', positions: [0] }]
	raw := 'a'
	query := parse_file_search_query(&raw, &d.host)!
	d.set_search_matches(10, false, query.clone(), &matches)!
	assert d.selected == 1
	before := d.matches.len()
	d.set_search_matches(9, false, query.clone(), &[]PathMatch{})!
	assert d.matches.len() == before
	rowraw := 'a:2'
	row := parse_file_search_query(&rowraw, &d.host)!
	d.set_search_matches(11, false, row, &matches)!
	assert d.selected == 0
}

fn test_search_cancellation_and_exact_resolution_order() ! {
	println('test_search_cancellation_and_exact_resolution_order')
	reset_fixture()
	host, _, _, mut d := fixture_delegate()!
	fixture_excluded['1:hidden.rs'] = true
	fixture_resolved['/root/hidden.rs'] = ResolvedPath{true, '/root/hidden.rs', true, false}
	raw := 'hidden.rs'
	q := parse_file_search_query(&raw, &host)!
	task := d.spawn_search(q.clone())!
	second := d.spawn_search(q.clone())!
	first_result := task.run()!
	assert first_result.did_cancel
	second_result := second.run()!
	assert !second_result.did_cancel
	assert second_result.matches.len == 1
	assert fixture_events.index('begin:/root/hidden.rs') < fixture_events.index('search:hidden.rs')
	assert fixture_events.index('search:hidden.rs') < fixture_events.index('resolve:/root/hidden.rs')
}

fn test_empty_query_and_worktree_debounce() ! {
	println('test_empty_query_and_worktree_debounce')
	reset_fixture()
	_, _, _, mut d := fixture_delegate()!
	d.history_items = [make_found('a.rs')]
	ready := d.update_matches('')!
	ready.run(mut d)!
	assert d.matches.len() == 1 && !d.first_update
	d.debounce_next_refresh = true
	task := d.update_matches('b')!
	task.run(mut d)!
	assert 'wait:200' in fixture_events
}

fn test_history_invalidation_preserves_selection_index() ! {
	println('test_history_invalidation_preserves_selection_index')
	reset_fixture()
	_, _, _, mut d := fixture_delegate()!
	d.history_items = [make_found('a'), make_found('b'), make_found('c')]
	d.matches = Matches{ items: [history_match(make_found('a'), none),
		history_match(make_found('b'), none), history_match(make_found('c'), none)] }
	d.selected = 2
	removed := [ProjectPath{1, 'a'}]
	d.remove_invalid_paths(&removed)!
	assert d.selected == 1
	assert d.history_items.len == 2
	assert d.matches.items[0].found.project.path == 'b'
}

fn test_selected_prepend_deduplicates_absolute_aliases() ! {
	println('test_selected_prepend_deduplicates_absolute_aliases')
	reset_fixture()
	_, _, _, mut d := fixture_delegate()!
	absolute := Match{ kind: .absolute, absolute: '/root/a' }
	d.selected_matches = [new_selected_match(absolute)?]
	d.matches = Matches{ items: [history_match(make_found('a'), none),
		history_match(make_found('b'), none)] }
	d.prepend_selected_matches()!
	assert d.matches.len() == 2
	assert d.matches.items[0].kind == .absolute
	assert d.matches.items[1].found.project.path == 'b'
}

fn test_absolute_match_outside_project_and_query_position() ! {
	println('test_absolute_match_outside_project_and_query_position')
	reset_fixture()
	host, _, _, mut d := fixture_delegate()!
	fixture_resolved['/tmp/a.rs'] = ResolvedPath{true, '/tmp/a.rs', true, false}
	raw := '/tmp/a.rs:2'
	q := parse_file_search_query(&raw, &host)!
	lookup := d.lookup_absolute_path(q)!
	assert lookup.run(mut d)!
	assert d.matches.items[0].kind == .absolute && d.selected == 0
}

fn test_open_without_dismiss_and_batch_preview_flags() ! {
	println('test_open_without_dismiss_and_batch_preview_flags')
	reset_fixture()
	_, _, _, mut d := fixture_delegate()!
	fixture_settings = Settings{ enable_preview_from_file_finder: true }
	d.matches = Matches{ items: [history_match(make_found('a'), none)] }
	d.confirm_without_dismiss()!
	assert fixture_open_requests.len == 1 && !fixture_open_requests[0].focus && fixture_open_requests[0].allow_preview
	assert 'notify:dismiss' !in fixture_events
	d.selected_matches = [new_selected_match(history_match(make_found('a'), none))?,
		new_selected_match(history_match(make_found('b'), none))?]
	d.confirm_multi(false)!
	assert !fixture_open_requests[1].focus && !fixture_open_requests[1].allow_preview
	assert fixture_open_requests[2].focus && !fixture_open_requests[2].allow_preview
	assert 'notify:dismiss' in fixture_events
}

fn test_channel_always_dismisses_and_cannot_be_checked() ! {
	println('test_channel_always_dismisses_and_cannot_be_checked')
	reset_fixture()
	_, _, _, mut d := fixture_delegate()!
	d.matches = Matches{ items: [Match{ kind: .channel, channel_id: 42, channel_name: 'team' }] }
	d.toggle_item_selected(0)!
	assert d.selected_item_count() == 0
	d.confirm_without_dismiss()!
	assert 'dispatch:channel_notes:42' in fixture_events && 'notify:dismiss' in fixture_events
}

fn test_create_render_preview_and_action_menu() ! {
	println('test_create_render_preview_and_action_menu')
	reset_fixture()
	_, _, _, mut d := fixture_delegate()!
	d.matches = Matches{ items: [Match{ kind: .create_new, create_path: ProjectPath{1, 'new.rs'} }] }
	element := new_target(&d.host, .element)!
	row := d.render_match_with_checkbox(0, true, element)!
	assert row.present && row.icon == 'Plus' && row.checkbox == .spacer && row.end_slot == .none
	preview := d.try_get_preview_data_for_match()!
	assert preview.present && preview.text == 'Create file new.rs?' && preview.accent_range == ByteRange{12, 18}
	assert d.actions_menu().len == 7
}

fn test_label_home_shorthand_and_elision_highlights() ! {
	println('test_label_home_shorthand_and_elision_highlights')
	reset_fixture()
	_, _, _, mut d := fixture_delegate()!
	fixture_settings = Settings{ home_dir: '/home/me' }
	item := Match{ kind: .absolute, absolute: '/home/me/src/file.rs' }
	labels := d.labels_for_match(&item)!
	assert labels.file_name == 'file.rs' && labels.full_path == '~/src/'
	path := '/a/bbb/ccc/ddd/file'
	components := new_path_component_slice(&path)
	range := components.elision_range(12, &[]int{})?
	assert range.start > 1 && range.end < path.len
	protected := components.elision_range(12, &[3, 7, 11])
	assert protected == none
}

fn test_modal_width_uses_upstream_content_conversion() {
	println('test_modal_width_uses_upstream_content_conversion')
	assert modal_max_width(&Settings{ modal_width: .medium, viewport_width: 1800, small_width: 480 }) == 776
	assert modal_max_width(&Settings{ modal_width: .large, viewport_width: 1000, small_width: 480 }) == 480
	assert modal_max_width(&Settings{ modal_width: .xlarge, viewport_width: 1800, small_width: 480 }) == 1288
}

fn lifetime_scope() ! {
	host := new_host(FixtureApi{})
	target := new_target(&host, .finder)!
	weak := target.downgrade()
	clone := host.clone()
	assert clone.strong_count() >= 3
	if strong := weak.upgrade() {
		assert strong.id() > 0
	} else {
		assert false
	}
	path := 'pending'
	pending := begin_resolution(&host, &path, .absolute)!
	assert pending.id > 0
}

fn test_shared_context_and_native_tokens_release() ! {
	println('test_shared_context_and_native_tokens_release')
	reset_fixture()
	lifetime_scope()!
	println('resources: contexts=${fixture_context_releases}, targets=${fixture_target_count}, pending=${fixture_pending_count}')
	assert fixture_context_releases == 1
	assert fixture_target_count == 0
	assert fixture_pending_count == 0
}

fn weak_scope(host &Host) !WeakTarget {
	target := new_target(host, .finder)!
	return target.downgrade()
}

fn test_weak_target_cannot_resurrect_dropped_entity() ! {
	println('test_weak_target_cannot_resurrect_dropped_entity')
	reset_fixture()
	host := new_host(FixtureApi{})
	weak := weak_scope(&host)!
	assert weak.upgrade() == none
	assert fixture_target_count == 0
}

fn full_delegate_scope() ! {
	host, finder, workspace, mut d := fixture_delegate()!
	assert finder.id() != workspace.id()
	raw := 'file.rs'
	query := parse_file_search_query(&raw, &host)!
	task := d.spawn_search(query)!
	result := task.run()!
	d.apply_search(result)!
	d.confirm(false)!
	row := d.render_match(0, true)!
	assert row.present
}

fn test_complete_delegate_workflow_releases_resources() ! {
	println('test_complete_delegate_workflow_releases_resources')
	reset_fixture()
	full_delegate_scope()!
	println('workflow resources: contexts=${fixture_context_releases}, targets=${fixture_target_count}, pending=${fixture_pending_count}')
	assert fixture_context_releases == 1
	assert fixture_target_count == 0
	assert fixture_pending_count == 0
}

fn relative_path_source_scope(search bool) ?string {
	item := if search {
		search_match(PathMatch{path: 'retained/search.rs'.to_owned()})
	} else {
		history_match(new_found_path(ProjectPath{1, 'retained/history.rs'.to_owned()},
			'/retained/history.rs'.to_owned()), none)
	}
	return item.relative_path()
}

fn test_relative_path_snapshots_survive_source_scope() {
	println('test_relative_path_snapshots_survive_source_scope')
	history := relative_path_source_scope(false) or { panic('missing history path') }
	search := relative_path_source_scope(true) or { panic('missing search path') }
	assert history == 'retained/history.rs'
	assert search == 'retained/search.rs'
}

fn matches_source_scope() ?Match {
	item := search_match(PathMatch{path: 'retained/result.rs'.to_owned(),
		path_prefix: '/project/'.to_owned(), positions: [0, 4, 9], score: 0.75})
	matches := Matches{items: [item]}
	return matches.get(0)
}

fn test_indexed_match_snapshot_survives_source_scope() {
	println('test_indexed_match_snapshot_survives_source_scope')
	item := matches_source_scope() or { panic('missing search match') }
	panel := item.panel_match() or { panic('missing search panel') }
	assert panel.path == 'retained/result.rs'
	assert panel.path_prefix == '/project/'
	assert panel.positions == [0, 4, 9]
	assert panel.score == 0.75
}

fn components_source_scope() PathComponentSlice {
	path := '/a/b/c/d/file'.to_owned()
	return new_path_component_slice(&path)
}

fn test_component_snapshot_survives_source_scope() {
	println('test_component_snapshot_survives_source_scope')
	components := components_source_scope()
	assert components.path == '/a/b/c/d/file'
	range := components.elision_range(10, &[]int{}) or { panic('missing elision') }
	assert range.start < range.end
	assert components.path[range.start..range.end].len > 0
	copy := components.clone()
	assert copy.equals(&components)
}
