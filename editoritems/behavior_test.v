// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module editoritems

struct WeakRecord implements Copy {
	kind       EntityKind
	id         u64
	generation int
}

struct Fixture {
mut:
	snapshot               Snapshot
	settings               Settings
	refs                   map[string]int
	generation             map[string]int
	weak                   map[u64]WeakRecord
	tasks                  map[u64]Request
	commands               []Command
	next_id                u64 = 1000
	retains                int
	releases               int
	weak_releases          int
	host_releases          int
	started                int
	waited                 int
	cancelled              int
	task_releases          int
	search_starts          int
	expected_search_starts int
	search_failure         int = -1
	search_waits           int
	search_order           []int
	query_counts           []u64
	opened                 []OpenedItem
	fail_snapshot          bool
	workspace_ref_at_wait  int = -1
	serialized             []SerializedEditor
	adjusted               []OffsetRange
	newest_adjusted        OffsetRange
	word                   WordRange
	word_context           CharScopeContext
	text_wait_counts       []int
	fail_commands          []CommandKind
}

__global (
	fixture = &Fixture{}
)

fn reset_fixture(mut state Fixture, data Fixture) {
	state.snapshot = data.snapshot.clone()
	state.settings = data.settings.clone()
	state.refs = data.refs.clone()
	state.generation = data.generation.clone()
	state.weak = data.weak.clone()
	state.tasks = data.tasks.clone()
	state.commands = data.commands.clone()
	state.next_id = data.next_id
	state.retains = data.retains
	state.releases = data.releases
	state.weak_releases = data.weak_releases
	state.host_releases = data.host_releases
	state.started = data.started
	state.waited = data.waited
	state.cancelled = data.cancelled
	state.task_releases = data.task_releases
	state.search_starts = data.search_starts
	state.expected_search_starts = data.expected_search_starts
	state.search_failure = data.search_failure
	state.search_waits = data.search_waits
	state.search_order = data.search_order.clone()
	state.query_counts = data.query_counts.clone()
	state.opened = data.opened.clone()
	state.fail_snapshot = data.fail_snapshot
	state.workspace_ref_at_wait = data.workspace_ref_at_wait
	state.serialized = data.serialized.clone()
	state.adjusted = data.adjusted.clone()
	state.newest_adjusted = data.newest_adjusted
	state.word = data.word
	state.word_context = data.word_context
	state.text_wait_counts = data.text_wait_counts.clone()
	state.fail_commands = data.fail_commands.clone()
}

fn fixture_retain(_ u64, kind EntityKind, id u64) ! {
	key := '${kind}:${id}'
	if fixture.refs[key] == 0 { fixture.generation[key]++ }
	fixture.refs[key]++
	fixture.retains++
}

fn fixture_release(_ u64, kind EntityKind, id u64) {
	key := '${kind}:${id}'
	assert fixture.refs[key] > 0, key
	fixture.refs[key]--
	fixture.releases++
}

fn fixture_downgrade(_ u64, kind EntityKind, id u64) !u64 {
	fixture.next_id++
	key := '${kind}:${id}'
	fixture.weak[fixture.next_id] = WeakRecord{ kind: kind, id: id, generation: fixture.generation[key] }
	return fixture.next_id
}

fn fixture_upgrade(_ u64, kind EntityKind, token u64) ?u64 {
	value := fixture.weak[token] or { return none }
	key := '${kind}:${value.id}'
	if value.kind != kind || fixture.refs[key] == 0 || fixture.generation[key] != value.generation {
		return none
	}
	fixture_retain(0, kind, value.id) or { panic(err) }
	return value.id
}

fn fixture_release_weak(_ u64, token u64) {
	fixture.weak.delete(token)
	fixture.weak_releases++
}

fn fixture_release_host(_ u64) { fixture.host_releases++ }

fn fixture_snapshot(_ u64, id u64) !Snapshot {
	if fixture.fail_snapshot { return error('snapshot unavailable') }
	for buffer in fixture.snapshot.buffers {
		if buffer.id == id {
			return Snapshot{ singleton: true, text: buffer.text.clone(), buffers: [buffer.clone()] }
		}
	}
	return fixture.snapshot.clone()
}

fn fixture_settings(_ u64) !Settings { return fixture.settings.clone() }

fn fixture_command(_ u64, command &Command) ! {
	if command.kind in fixture.fail_commands { return error('injected preparation failure') }
	fixture.commands << command.clone()
}

fn fixture_start(_ u64, request &Request) !u64 {
	fixture.next_id++
	fixture.started++
	fixture.tasks[fixture.next_id] = request.clone()
	if request.kind == .search {
		fixture.search_starts++
		fixture.query_counts << request.search_query[0].core.strong_count()
	}
	return fixture.next_id
}

fn fixture_wait(_ u64, ticket u64) !Reply {
	fixture.waited++
	request := fixture.tasks[ticket].clone()
	match request.kind {
		.search {
			assert fixture.search_starts == fixture.expected_search_starts
			fixture.search_order << request.search_range.start
			index := fixture.search_waits
			fixture.search_waits++
			if index == fixture.search_failure { return error('oneshot sender dropped') }
			assert request.search_query[0].copy_query().text == 'a'
			return Reply{ ranges: [OffsetRange{ end: 1 }] }
		}
		.open_paths {
			fixture.workspace_ref_at_wait = fixture.refs['workspace:77']
			for item in fixture.opened {
				if item.present && item.id != 0 { fixture_retain(0, item.entity_kind, item.id)! }
			}
			return Reply{ items: fixture.opened.clone() }
		}
		.query_serialized { return Reply{ serialized: fixture.serialized.clone() } }
		.wait_text_anchors {
			fixture.text_wait_counts << request.anchors.len
			return Reply{}
		}
		.open_buffer_ids {
			for id in request.ids { fixture_retain(0, .buffer, id)! }
			return Reply{ ids: request.ids.clone() }
		}
		.create_buffer {
			fixture_retain(0, .buffer, 55)!
			return Reply{ ids: [u64(55)] }
		}
		.create_multibuffer {
			fixture_retain(0, .multibuffer, 88)!
			return Reply{ ids: [u64(88)] }
		}
		.create_editor {
			fixture_retain(0, .editor, 99)!
			return Reply{ ids: [u64(99)] }
		}
		else { return Reply{} }
	}
}

fn fixture_cancel(_ u64, _ u64) { fixture.cancelled++ }

fn fixture_release_task(_ u64, ticket u64) {
	fixture.tasks.delete(ticket)
	fixture.task_releases++
}

fn fixture_resolve(_ u64, snapshot &Snapshot, text TextAnchor) ?Anchor {
	if text.timestamp == 999 || text.offset > u64(snapshot.text.len) { return none }
	return Anchor{ kind: .excerpt, text: text, display_offset: int(text.offset) }
}

fn fixture_anchor_at(_ u64, _ &Snapshot, offset int, bias Bias) !Anchor {
	return Anchor{ kind: .excerpt, text: TextAnchor{ buffer_id: 1, offset: u64(offset), bias: bias }, display_offset: offset }
}

fn fixture_anchor_offset(_ u64, _ &Snapshot, anchor Anchor) ?int {
	if anchor.text.timestamp == 999 { return none }
	return anchor.display_offset
}

fn fixture_text_anchor(_ u64, buffer &BufferSnapshot, offset int, bias Bias) !TextAnchor {
	return TextAnchor{ buffer_id: buffer.id, offset: u64(offset), bias: bias }
}

fn fixture_visible(_ u64, _ &Snapshot, anchors &[]TextAnchor) ![]ProtoEditorAnchor {
	mut result := []ProtoEditorAnchor{}
	for anchor in anchors {
		result << ProtoEditorAnchor{ present: true, anchor: serialize_text_anchor(*anchor) }
	}
	return result
}

fn fixture_segments(_ u64, snapshot &Snapshot, range AnchorRange) ![]SearchSegment {
	return [SearchSegment{ buffer: snapshot.buffers[0].clone(), range: OffsetRange{ start: range.start.display_offset, end: range.end.display_offset } }]
}

fn fixture_map_range(_ u64, _ &Snapshot, range TextAnchorRange) ?AnchorRange {
	return AnchorRange{ start: Anchor{ kind: .excerpt, text: range.start, display_offset: int(range.start.offset) }, end: Anchor{ kind: .excerpt, text: range.end, display_offset: int(range.end.offset) } }
}

fn fixture_cpus(_ u64) int { return 3 }

fn fixture_relative_path(_ u64, path &string) ?string {
	if path.starts_with('/') { return none }
	return path.clone()
}

fn fixture_adjusted(_ u64, _ u64) ![]OffsetRange { return fixture.adjusted.clone() }

fn fixture_newest_adjusted(_ u64, _ u64) !OffsetRange { return fixture.newest_adjusted }

fn fixture_word(_ u64, _ &Snapshot, _ int, context CharScopeContext) !WordRange {
	fixture.word_context = context
	return fixture.word
}

fn fixture_match(_ u64, _ u64, range AnchorRange) !AnchorRange { return range }

fn fixture_external_point(_ u64, _ u64, point Point) !Point { return point }

fn fixture_truncate(_ u64, value &string, length int) !string {
	return if value.len <= length { value.clone() } else { (*value)[..length].clone() }
}

fn fixture_compact(_ u64, value &string) !string { return value.clone() }

fn fixture_host() Host {
	return new_host(1, NativeApi{
		retain_entity:             fixture_retain
		release_entity:            fixture_release
		downgrade_entity:          fixture_downgrade
		upgrade_entity:            fixture_upgrade
		release_weak:              fixture_release_weak
		release_host:              fixture_release_host
		snapshot:                  fixture_snapshot
		settings:                  fixture_settings
		command:                   fixture_command
		start_task:                fixture_start
		wait_task:                 fixture_wait
		cancel_task:               fixture_cancel
		release_task:              fixture_release_task
		resolve_anchor:            fixture_resolve
		anchor_at:                 fixture_anchor_at
		anchor_offset:             fixture_anchor_offset
		text_anchor_at:            fixture_text_anchor
		visible_text_anchors:      fixture_visible
		search_segments:           fixture_segments
		map_buffer_range:          fixture_map_range
		num_cpus:                  fixture_cpus
		relative_path:             fixture_relative_path
		adjusted_selections:       fixture_adjusted
		newest_adjusted_selection: fixture_newest_adjusted
		surrounding_word:          fixture_word
		range_for_match:           fixture_match
		external_point:            fixture_external_point
		truncate:                  fixture_truncate
		compact_path:              fixture_compact
	})
}

fn fixture_editor(host &Host) Editor {
	return new_editor(host.clone(), retain_entity(host, .editor, 10) or { panic(err) },
		retain_entity(host, .project, 20) or { panic(err) }, retain_entity(host, .multibuffer, 30) or { panic(err) })
}

fn fixture_anchor(offset int) Anchor {
	return Anchor{ kind: .excerpt, text: TextAnchor{ buffer_id: 1, offset: u64(offset) }, display_offset: offset }
}

fn test_chunks_preserve_utf8_lines_and_query_modes() {
	buffer := BufferSnapshot{ text: 'éé\naaa\nbbb\nccc\nddd\n' }
	query := SearchQuery{ text: 'a' }
	chunks := chunk_search_range(&buffer, &query, 3, OffsetRange{ start: 2, end: buffer.text.len - 2 })
	assert chunks.len > 1 && chunks.first().start == 2 && chunks.last().end == buffer.text.len - 2
	for i, chunk in chunks {
		assert chunk.start < chunk.end
		if i > 0 {
			assert chunks[i - 1].end == chunk.start
		}
		if i + 1 < chunks.len {
			assert buffer.text[chunk.end - 1] == `\n`
		}
	}
	regex := SearchQuery{ text: 'a', regex: true }
	newline := SearchQuery{ text: 'a\nb' }
	assert chunk_search_range(&buffer, &regex, 8, OffsetRange{ end: buffer.text.len }).len == 1
	assert chunk_search_range(&buffer, &newline, 8, OffsetRange{ end: buffer.text.len }).len == 1
	assert chunk_search_range(&buffer, &query, 0, OffsetRange{ end: buffer.text.len }).len == 1
	assert chunk_search_range(&buffer, &query, 8, OffsetRange{ start: 2, end: 2 }).len == 0
}

fn test_modified_ranges_skip_deletions_expand_and_merge() {
	reset_fixture(mut *fixture, Fixture{})
	host := fixture_host()
	buffer := BufferSnapshot{
		id:         1
		text:       'aaaa\nbbbb\ncccc\ndddd\neeee'
		diff_hunks: [
			PointRange{ start: Point{ row: 0, column: 1 }, end: Point{ row: 1 } },
			PointRange{ start: Point{ row: 1, column: 2 }, end: Point{ row: 1, column: 3 } },
			PointRange{ start: Point{ row: 2 }, end: Point{ row: 2 } },
			PointRange{ start: Point{ row: 4, column: 1 }, end: Point{ row: 4, column: 2 } },
		]
	}
	ranges := compute_modified_ranges(&host, &buffer) or { panic(err) }
	assert ranges.len == 2
	assert ranges[0].start.offset == 0 && ranges[0].end.offset == 9
	assert ranges[1].start.offset == 20 && ranges[1].end.offset == 24
}

fn test_format_targets_distinguish_absent_and_empty_diffs() {
	reset_fixture(mut *fixture, Fixture{})
	host := fixture_host()
	snapshot := Snapshot{ text: 'abcd' }
	for mode in [FormatOnSave.on, .off] {
		buffers := [BufferSnapshot{ id: 1, format_on_save: mode }]
		targets := compute_format_target(&host, &buffers, .save, &snapshot) or { panic(err) }
		assert targets.len == 1 && targets[0].kind == .buffers && targets[0].buffer_ids == [u64(1)]
	}
	skip := [BufferSnapshot{ id: 2, format_on_save: .modifications }]
	assert (compute_format_target(&host, &skip, .save, &snapshot) or { panic(err) }).len == 0
	fallback := [BufferSnapshot{ id: 3, format_on_save: .modifications_if_available }]
	assert (compute_format_target(&host, &fallback, .save, &snapshot) or { panic(err) })[0].kind == .buffers
	empty_diff := [BufferSnapshot{ id: 4, format_on_save: .modifications_if_available, has_diff: true }]
	assert (compute_format_target(&host, &empty_diff, .save, &snapshot) or { panic(err) }).len == 0
	assert (compute_format_target(&host, &skip, .manual, &snapshot) or { panic(err) })[0].kind == .buffers
}

fn test_match_indices_include_endpoints_and_clamp() {
	reset_fixture(mut *fixture, Fixture{})
	host := fixture_host()
	snapshot := Snapshot{ text: '0123456789' }
	ranges := [AnchorRange{ start: fixture_anchor(2), end: fixture_anchor(4) },
		AnchorRange{ start: fixture_anchor(6), end: fixture_anchor(8) }]
	for direction in [Direction.next, .prev] {
		assert active_match_index(&host, direction, &ranges, fixture_anchor(4), &snapshot) or { panic(err) } == [0]
		assert active_match_index(&host, direction, &ranges, fixture_anchor(0), &snapshot) or { panic(err) } == [0]
		assert active_match_index(&host, direction, &ranges, fixture_anchor(9), &snapshot) or { panic(err) } == [1]
	}
	assert active_match_index(&host, .next, &ranges, fixture_anchor(5), &snapshot) or { panic(err) } == [1]
	assert active_match_index(&host, .prev, &ranges, fixture_anchor(5), &snapshot) or { panic(err) } == [0]
}

fn test_follow_protocol_fallbacks_and_event_routes() {
	reset_fixture(mut *fixture, Fixture{})
	host := fixture_host()
	snapshot := Snapshot{ text: 'abcd' }
	assert deserialize_anchor(&host, serialize_anchor(Anchor{ kind: .min }), &snapshot) or { panic('minimum') } == Anchor{ kind: .min }
	assert deserialize_anchor(&host, serialize_anchor(Anchor{ kind: .max }), &snapshot) or { panic('maximum') } == Anchor{ kind: .max }
	range := ExcerptRange{ context: TextAnchorRange{ start: TextAnchor{ buffer_id: 1 }, end: TextAnchor{ buffer_id: 1, offset: 4 } } }
	serialized := serialize_excerpt_range(range)
	restored := deserialize_excerpt_range(ProtoExcerptRange{ context_start: serialized.context_start, context_end: serialized.context_end }) or { panic('range') }
	assert restored.primary == restored.context
	assert deserialize_anchor(&host, ProtoEditorAnchor{ present: true, anchor: ProtoAnchor{ present: true, bias: 9 } }, &snapshot) == none
	assert to_follow_event(&EditorEvent{ kind: .selections_changed, local: false }) == none
	assert to_follow_event(&EditorEvent{ kind: .edited }) or { panic('follow') } == .unfollow
	assert to_item_events(&EditorEvent{ kind: .saved }) == [.update_tab, .update_breadcrumbs]
	assert to_item_events(&EditorEvent{ kind: .buffer_edited }) == [.edit, .update_breadcrumbs]
}

fn test_search_starts_all_chunks_and_collects_receiver_order() {
	reset_fixture(mut *fixture, Fixture{
		snapshot: Snapshot{
			singleton: true
			text:      'aaa\naaa\naaa\naaa\naaa\naaa\n'
			buffers:   [BufferSnapshot{ id: 1, text: 'aaa\naaa\naaa\naaa\naaa\naaa\n' }]
		}
	})
	host := fixture_host()
	editor := fixture_editor(&host)
	query := new_query(SearchQuery{ text: 'a' })
	chunks := chunk_search_range(&fixture.snapshot.buffers[0], query.core.get(), 3, OffsetRange{ end: fixture.snapshot.text.len })
	fixture.expected_search_starts = chunks.len
	fixture.search_failure = 1
	job := editor.find_matches(query.clone()) or { panic(err) }
	matches := job.run() or { panic(err) }
	assert matches.len == chunks.len - 1
	assert matches[0].start.display_offset == chunks[0].start
	assert fixture.search_starts == chunks.len && fixture.search_waits == chunks.len
	for i, start in fixture.search_order {
		assert start == chunks[i].start
	}
	for count in fixture.query_counts {
		assert count >= 3
	}
	assert query.copy_query().text == 'a'
	assert query.core.strong_count() == 1
	assert fixture.task_releases == chunks.len && fixture.cancelled == 0
}

fn test_arc_weak_and_task_resource_lifetimes() {
	reset_fixture(mut *fixture, Fixture{})
	mut host := fixture_host()
	mut entity := retain_entity(&host, .project, 42) or { panic(err) }
	mut copy := entity.clone()
	mut weak := entity.downgrade() or { panic(err) }
	assert fixture.retains == 1 && entity.strong_count() == 2
	entity.drop()
	assert fixture.releases == 0
	copy.drop()
	assert fixture.releases == 1
	assert weak.upgrade() == none
	mut replacement := retain_entity(&host, .project, 42) or { panic(err) }
	assert weak.upgrade() == none
	replacement.drop()
	weak.drop()
	mut pending := start_task(&host, Request{ kind: .save_buffers, text: 'captured'.to_owned() }, []Entity{}) or { panic(err) }
	pending.drop()
	assert fixture.cancelled == 1 && fixture.task_releases == 1
	mut finished := start_task(&host, Request{ kind: .save_buffers }, []Entity{}) or { panic(err) }
	finished.wait() or { panic(err) }
	finished.drop()
	assert fixture.cancelled == 1 && fixture.task_releases == 2
	host.drop()
	assert fixture.host_releases == 1
}

fn test_read_only_save_does_not_acquire_weak_or_start_native_work() {
	reset_fixture(mut *fixture, Fixture{ snapshot: Snapshot{ read_only: true } })
	host := new_host(0, NativeApi{ snapshot: fixture_snapshot, retain_entity: fixture_retain, release_entity: fixture_release })
	editor := fixture_editor(&host)
	save := editor.save(SaveOptions{ format: true }) or { panic(err) }
	save.run() or { panic(err) }
	assert fixture.started == 0 && fixture.weak.len == 0 && fixture.commands.len == 0
}

fn test_open_target_releases_workspace_before_wait_and_logs_navigation_failure() {
	reset_fixture(mut *fixture, Fixture{ opened: [OpenedItem{ present: true, id: 10, is_editor: true }], fail_snapshot: true })
	host := fixture_host()
	mut workspace := retain_entity(&host, .workspace, 77) or { panic(err) }
	weak := workspace.downgrade() or { panic(err) }
	target := OpenTarget{ path: 'file.v', is_file: true, row: OptionalId{ present: true, value: 2 } }
	assert open_resolved_target(&host, &weak, &target) or { panic(err) }
	assert fixture.workspace_ref_at_wait == 1
	assert fixture.refs['editor:10'] == 0
	assert fixture.commands.last().kind == .log_error
	workspace.drop()
}

fn test_search_highlight_presence_and_previous_range_take() {
	reset_fixture(mut *fixture, Fixture{})
	host := fixture_host()
	mut editor := fixture_editor(&host)
	empty := []AnchorRange{}
	editor.update_matches(&empty, -1) or { panic(err) }
	assert editor.search_matches_present && fixture.commands.last().kind == .emit_search_matches_invalidated
	before := fixture.commands.len
	editor.update_matches(&empty, -1) or { panic(err) }
	assert fixture.commands.len == before + 1
	editor.clear_matches() or { panic(err) }
	assert !editor.search_matches_present
	editor.previous_search_ranges = [AnchorRange{ start: fixture_anchor(1), end: fixture_anchor(3) }]
	editor.previous_search_ranges_present = true
	editor.toggle_filtered_search_ranges(FilteredSearchRange.selection) or { panic(err) }
	assert !editor.previous_search_ranges_present && !editor.search_ranges_present
}

fn test_paths_tabs_and_restored_mtime_order() {
	reset_fixture(mut *fixture, Fixture{})
	host := fixture_host()
	file := FileInfo{ present: true, is_project_file: true, path: 'src/editor/items.rs', full_path: '/repo/src/editor/items.rs' }
	assert path_for_file(&file, 0, true) or { panic('path') } == 'items.rs'
	assert path_for_file(&file, 1, false) or { panic('path') } == 'editor'
	assert path_for_file(&file, 8, false) or { panic('path') } == '/repo/src/editor'
	restore_serialized_buffer_contents(&host, 1, 'recovered'.to_owned(), OptionalId{ present: true, value: 42 }) or { panic(err) }
	assert fixture.commands.len == 3
	assert fixture.commands[0].kind == .did_reload && fixture.commands[0].number == 42
	assert fixture.commands[1].kind == .set_text && fixture.commands[1].text == 'recovered'
	assert fixture.commands[2].kind == .forget_last_transaction
}

fn abandon_save(host &Host) {
	editor := fixture_editor(host)
	future := editor.save(SaveOptions{}) or { panic(err) }
	assert future.work.len == 1
	assert fixture.refs['buffer:1'] == 1
	// No explicit drop: lexical ownership cleanup must destroy future captures.
}

fn abandon_follow(host &Host) {
	mut slot := StateSlot{ values: [ProtoState{}] }
	workspace := retain_entity(host, .workspace, 77) or { panic(err) }
	project := retain_entity(host, .project, 22) or { panic(err) }
	future := from_state_proto(host, workspace, project, 9, mut slot) or { panic('editor state') }
	assert slot.values.len == 0 && future.remote_id == 9
	assert fixture.refs['workspace:77'] == 0
}

fn abandon_search(host &Host, query &SharedQuery) {
	editor := fixture_editor(host)
	future := editor.find_matches(query.clone()) or { panic(err) }
	assert future.query.copy_query().text == 'a'
	assert query.core.strong_count() == 2
}

fn test_abandoned_composite_futures_release_captures_at_scope_exit() {
	reset_fixture(mut *fixture, Fixture{
		snapshot: Snapshot{
			singleton: true
			buffers:   [BufferSnapshot{ id: 1, file: FileInfo{ present: true }, dirty: true }]
		}
	})
	host := fixture_host()
	abandon_save(&host)
	assert fixture.refs['buffer:1'] == 0
	assert fixture.refs['editor:10'] == 0 && fixture.refs['project:20'] == 0 && fixture.refs['multibuffer:30'] == 0
	assert fixture.weak.len == 0
	abandon_follow(&host)
	assert fixture.refs['project:22'] == 0
	query := new_query(SearchQuery{ text: 'a' })
	abandon_search(&host, &query)
	assert query.core.strong_count() == 1
	assert fixture.refs['editor:10'] == 0
}

fn test_newest_selection_pending_precedence_and_unicode_query_kind() {
	reset_fixture(mut *fixture, Fixture{
		snapshot:        Snapshot{ text: 'one two three' }
		settings:        Settings{ seed_query: .always }
		newest_adjusted: OffsetRange{ start: 4, end: 7 }
	})
	host := fixture_host()
	mut editor := fixture_editor(&host)
	editor.selections = [
		Selection{ id: 2, start: fixture_anchor(0), end: fixture_anchor(3) },
		Selection{ id: 99, start: fixture_anchor(4), end: fixture_anchor(7) },
		Selection{ id: 4, start: fixture_anchor(8), end: fixture_anchor(13) },
	]
	ranges := [AnchorRange{ start: fixture_anchor(0), end: fixture_anchor(3) },
		AnchorRange{ start: fixture_anchor(4), end: fixture_anchor(7) },
		AnchorRange{ start: fixture_anchor(8), end: fixture_anchor(13) }]
	assert editor.active_match_index(.next, &ranges) or { panic(err) } == [1]
	assert editor.query_suggestion(none) or { panic(err) } == 'two'
	editor.pending_selection = [Selection{ id: 1, start: fixture_anchor(0), end: fixture_anchor(3) }]
	assert editor.active_match_index(.next, &ranges) or { panic(err) } == [0]
	fixture.newest_adjusted = OffsetRange{ start: 4, end: 4 }
	fixture.word = WordRange{ kind: .punctuation, range: OffsetRange{ start: 4, end: 7 } }
	assert editor.query_suggestion(none) or { panic(err) } == ''
	fixture.word = WordRange{ kind: .word, range: OffsetRange{ start: 4, end: 7 } }
	assert editor.query_suggestion(none) or { panic(err) } == 'two'
	assert fixture.word_context == .completion
	spaces := '\u0085\u2007\u202f\u3000'
	padded := '\u00a0two\u205f'
	assert trim_unicode(&spaces) == ''
	assert trim_unicode(&padded) == 'two'
}

fn test_excerpt_waits_match_remote_buffer_ids_not_native_entities() {
	reset_fixture(mut *fixture, Fixture{
		snapshot: Snapshot{
			buffers: [
				BufferSnapshot{ id: 101, remote_id: 7, text: 'abcd' },
				BufferSnapshot{ id: 202, remote_id: 8, text: 'efgh' },
			]
		}
	})
	host := fixture_host()
	buffers := [retain_entity(&host, .buffer, 101) or { panic(err) },
		retain_entity(&host, .buffer, 202) or { panic(err) }]
	anchor := ProtoAnchor{ present: true, buffer_id: OptionalId{ present: true, value: 7 } }
	paths := [ProtoPathExcerpts{
		has_path:  true
		path_key:  PathKey{ path: 'file.v' }
		buffer_id: 7
		ranges:    [ProtoExcerptRange{ context_start: anchor, context_end: anchor }]
	}]
	result := deserialize_path_excerpts_and_wait_for_anchors(&host, &paths, &buffers) or { panic(err) }
	assert result.len == 1 && result[0].buffer_id == 7
	assert fixture.text_wait_counts == [4, 0]
	assert fixture.started == 2 && fixture.waited == 2 && fixture.task_releases == 2
}

fn complete_follow(host &Host) {
	mut slot := StateSlot{ values: [ProtoState{}] }
	workspace := retain_entity(host, .workspace, 77) or { panic(err) }
	project := retain_entity(host, .project, 22) or { panic(err) }
	future := from_state_proto(host, workspace, project, 9, mut slot) or { panic('editor state') }
	editor := future.run() or { panic(err) }
	assert editor.project.strong_count() == 1
	assert editor.remote_id().value == 9
}

fn complete_save(host &Host) {
	editor := fixture_editor(host)
	future := editor.save(SaveOptions{}) or { panic(err) }
	future.run() or { panic(err) }
	assert fixture.refs['buffer:1'] == 0
}

fn test_completed_futures_release_captures_and_shared_replacements() {
	reset_fixture(mut *fixture, Fixture{
		snapshot: Snapshot{
			singleton: true
			buffers:   [BufferSnapshot{ id: 1, remote_id: 1, text: 'abcdef', file: FileInfo{ present: true }, dirty: true }]
		}
	})
	host := fixture_host()
	complete_save(&host)
	assert fixture.refs['project:20'] == 0
	complete_follow(&host)
	assert fixture.refs['project:22'] == 0
	mut editor := fixture_editor(&host)
	query := SearchQuery{ replacement: some_text('replacement'.to_owned()) }
	ranges := [AnchorRange{ start: fixture_anchor(0), end: fixture_anchor(1) },
		AnchorRange{ start: fixture_anchor(2), end: fixture_anchor(3) }]
	editor.replace_all(&ranges, &query) or { panic(err) }
	command := &fixture.commands[fixture.commands.len - 1]
	assert command.kind == .transact_edits && command.edits.len == 2
	assert command.edits[0].replacement.copy_string() == 'replacement'
	assert command.edits[0].replacement.core.strong_count() == 2
}

fn test_restore_preparation_failure_releases_new_native_buffer() {
	reset_fixture(mut *fixture, Fixture{
		settings:      Settings{ restore_unsaved_buffers: true }
		serialized:    [SerializedEditor{ contents: some_text('restore me'.to_owned()) }]
		fail_commands: [CommandKind.set_text]
	})
	host := fixture_host()
	project := retain_entity(&host, .project, 22) or { panic(err) }
	future := deserialize(&host, project, 1, 2) or { panic(err) }
	if _ := future.run() {
		assert false
	} else {
		assert err.msg().contains('injected preparation failure')
	}
	assert fixture.refs['buffer:55'] == 0
	assert fixture.refs['project:22'] == 0
	assert fixture.commands.len == 2
	assert fixture.commands[0].kind == .enable_language_detection
	assert fixture.commands[1].kind == .set_language_registry
}
