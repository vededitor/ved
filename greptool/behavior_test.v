// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module greptool

import sync.arc

#include <unistd.h>
#include <fcntl.h>
fn C.open(&char, int, ...) int
fn C.close(int) int
fn C.fcntl(int, int, ...) int

struct NativeCapture implements Drop {
	value int
	fd int
	payload string
}

@[markused]
fn (mut capture NativeCapture) drop() {
	assert C.close(capture.fd) == 0
	unsafe { capture.payload.free() }
}

__global (
	calls             []string
	texts             map[u64]string
	ancestors         map[u64]OffsetRange
	queued            []SearchResult
	posted            []Content
	posted_locations  []Location
	capture_weaks     []arc.Weak[NativeCapture]
	capture_fds       []int
	parse_remaining   int
	parse_failure     bool
	fileless_id       u64
	excluded_id       u64
	private_id        u64
	project_releases  int
	buffer_releases   int
	input_releases    int
	search_releases   int
	event_releases    int
	watch_releases    int
	snapshot_releases int
)

struct FixtureInput implements Drop, InputSource {
mut:
	values  []Input
	capture arc.Arc[NativeCapture]
	fail    bool
}

fn (mut source FixtureInput) recv() !Input {
	assert source.capture.get().value == 41
	assert C.fcntl(source.capture.get().fd, 1) >= 0
	if source.fail { return error('input channel closed') }
	return source.values.pop()
}

fn (mut source FixtureInput) drop() {
	input_releases++
	source.capture.drop()
	for source.values.len > 0 { drop_owned(source.values.pop()) }
	unsafe { source.values.free() }
}

struct FixtureSearch implements Drop, SearchSource {
mut:
	items   []SearchResult
	capture arc.Arc[NativeCapture]
}

fn (mut source FixtureSearch) select_next(events &EventStream) !SearchResult {
	assert events.id == 7
	assert source.capture.get().value == 42
	assert C.fcntl(source.capture.get().fd, 1) >= 0
	calls << 'select'
	if source.items.len == 0 { return EndOfStream{} }
	return source.items.pop_left()
}

@[markused]
fn (mut source FixtureSearch) drop() {
	search_releases++
	source.capture.drop()
	for source.items.len > 0 { drop_owned(source.items.pop()) }
	unsafe { source.items.free() }
}

fn reset_fixture() {
	calls = []string{}
	texts = map[u64]string{}
	ancestors = map[u64]OffsetRange{}
	for queued.len > 0 { drop_owned(queued.pop()) }
	queued.clear()
	posted = []Content{}
	posted_locations = []Location{}
	for capture_weaks.len > 0 { drop_owned(capture_weaks.pop()) }
	capture_weaks.clear()
	capture_fds = []int{}
	parse_remaining = 0
	parse_failure = false
	fileless_id = 0
	excluded_id = 0
	private_id = 0
	project_releases = 0
	buffer_releases = 0
	input_releases = 0
	search_releases = 0
	event_releases = 0
	watch_releases = 0
	snapshot_releases = 0
}

fn style_fixture(_ u64) PathStyle { return .posix }

fn excludes_fixture(_ u64) ExcludePatterns {
	return ExcludePatterns{ file_scan_exclusions: ['build/**'.to_owned()], private_files: ['secret/**'.to_owned()] }
}

fn globs_fixture(patterns &[]string, style PathStyle) ! {
	assert style == .posix
	calls << 'globs:' + patterns.join(',')
	for pattern in *patterns { if pattern == 'badglob' { return error('bad glob') } }
}

fn regex_fixture(pattern &string, sensitive bool) ! {
	calls << 'regex:${*pattern}:${sensitive}'
	if *pattern == '[bad' { return error('invalid regex') }
}

fn search_fixture(id u64, query SearchQuery) !SearchSource {
	assert id == 9
	assert input_releases == 1
	assert !query.whole_word && !query.include_ignored && !query.one_match_per_line
	assert query.match_full_paths && !query.restrict_buffers
	assert query.files_to_exclude.patterns == ['build/**', 'secret/**']
	mut items := []SearchResult{}
	for queued.len > 0 { items << queued.pop_left() }
	capture := capture_fixture(42)
	capture_weaks << capture.downgrade()
	return FixtureSearch{ items: items, capture: capture }
}

fn settings_fixture(path &ProjectPath) SettingsFlags {
	return SettingsFlags{ excluded: path.worktree_id == excluded_id, private_path: path.worktree_id == private_id }
}

fn absolute_fixture(_ u64, path &ProjectPath) ?string { return '/absolute/' + path.path }

fn uri_fixture(path &string, start u32, end u32) string {
	return 'fixture://${*path}?rows=${start}-${end}'
}

fn project_release_fixture(_ u64) { project_releases++ }

fn buffer_release_fixture(_ u64) { buffer_releases++ }

fn update_fixture(id u64, content []Content, locations []Location) {
	assert id == 7
	for item in content {
		match item {
			ResourceLink {
				posted << Content(ResourceLink{ name: item.name.clone(), uri: item.uri.clone() })
			}
			TextContent { posted << Content(TextContent{ text: item.text.clone() }) }
		}
	}
	for location in locations {
		posted_locations << Location{ abs_path: location.abs_path.clone(), line: location.line }
	}
}

fn event_release_fixture(_ u64) { event_releases++ }

fn watch_release_fixture(_ u64) { watch_releases++ }

fn snapshot_release_fixture(_ u64) { snapshot_releases++ }

fn idle_fixture(_ u64) bool { return parse_remaining == 0 }

fn changed_fixture(_ u64) ! {
	calls << 'parse changed'
	if parse_failure { return error('parse channel closed') }
	parse_remaining--
}

fn metadata_fixture(id u64) Metadata {
	calls << 'metadata:${id}'
	file := if id == fileless_id {
		?File(none)
	} else {
		?File(File{ full_path: 'root/file${id}.rs', project_path: ProjectPath{ worktree_id: id, path: 'file${id}.rs' } })
	}
	return Metadata{ file: file, parse_status: ParseWatch{ id: id, is_idle: idle_fixture, changed: changed_fixture, release: watch_release_fixture } }
}

fn ancestor_fixture(id u64, range PointRange) ?OffsetRange {
	calls << 'ancestor:${id}:${range.start.row}'
	if ancestor := ancestors[id] { return ancestor }
	return none
}

fn symbols_fixture(id u64, point Point) []Symbol {
	calls << 'symbols:${id}:${point.row}'
	if id == 1 { return [Symbol{ text: 'outer'.to_owned() }, Symbol{ text: 'inner'.to_owned() }] }
	return []Symbol{}
}

fn snapshot_fixture(id u64) Snapshot {
	assert parse_remaining == 0
	calls << 'snapshot:${id}'
	return Snapshot{ id: id, text: texts[id].clone(), syntax_ancestor: ancestor_fixture, symbols_containing: symbols_fixture, release: snapshot_release_fixture }
}

fn project_fixture() arc.Arc[Project] {
	return arc.new(Project{
		id:       9
		services: ProjectServices{
			path_style:        style_fixture
			global_excludes:   excludes_fixture
			validate_globs:    globs_fixture
			validate_regex:    regex_fixture
			start_search:      search_fixture
			worktree_settings: settings_fixture
			absolute_path:     absolute_fixture
			selection_uri:     uri_fixture
			release:           project_release_fixture
		}
	})
}

fn buffer_fixture(id u64, ranges []OffsetRange) SearchResult {
	return BufferMatches{ buffer: arc.new(Buffer{ id: id, services: BufferServices{ metadata: metadata_fixture, snapshot: snapshot_fixture, release: buffer_release_fixture } }), ranges: ranges }
}

fn hit_fixture(id u64) SearchResult {
	text := texts[id].clone()
	start := text.index('hit') or { panic('missing hit') }
	return buffer_fixture(id, [OffsetRange{ start: start, end: start + 3 }])
}

fn input_fixture(input Input) InputSource {
	capture := capture_fixture(41)
	capture_weaks << capture.downgrade()
	return FixtureInput{ values: [input], capture: capture }
}

fn capture_fixture(value int) arc.Arc[NativeCapture] {
	fd := C.open(c'/dev/null', 0)
	assert fd >= 0
	capture_fds << fd
	return arc.new(NativeCapture{ value: value, fd: fd, payload: 'native callback payload'.clone() })
}

fn events_fixture() EventStream {
	return EventStream{ id: 7, update_fields: update_fixture, release: event_release_fixture }
}

fn execute_fixture(input Input) !string {
	mut project := project_fixture()
	defer { project.drop() }
	return run(arc.new(new(project.clone())), input_fixture(input), events_fixture())
}

fn assert_captures_released() {
	for weak in capture_weaks {
		assert weak.upgrade() == none
	}
	for fd in capture_fds { assert C.fcntl(fd, 1) == -1 }
}

fn test_defaults_titles_and_unknown_scoping_fields() {
	reset_fixture()
	encoded := '{"regex":"hit"}'
	input := decode_input(&encoded) or { panic(err) }
	assert input.max_ancestor_lines == 10 && input.context_lines == 2
	assert input.page() == 1 && !input.case_sensitive && input.offset == 0
	assert default_max_ancestor_lines() == 10 && default_context_lines() == 2
	assert kind() == .search && name == 'grep'
	tool := new(project_fixture())
	assert tool.initial_title(none) == 'Search with regex'
	assert tool.initial_title(Input{ regex: 'a`b'.to_owned(), offset: 40, case_sensitive: true }) == 'Get page 3 of search results for regex ``a`b`` (case-sensitive)'
	assert tool.initial_title(Input{ regex: 'hit'.to_owned() }) == 'Search files for regex `hit`'
	unknown := '{"regex":"hit","path":"root"}'
	decode_input(&unknown) or {
		assert err.msg().contains('unknown field `path`')
		return
	}
	assert false
}

fn test_query_defaults_validation_and_exclusion_order() {
	reset_fixture()
	result := execute_fixture(Input{ regex: 'hit'.to_owned(), include_pattern: 'root/**/*.rs'.to_owned(), case_sensitive: true }) or { panic(err) }
	assert result == 'No matches found'
	assert calls[..3] == ['globs:root/**/*.rs', 'globs:build/**,secret/**', 'regex:hit:true']
	assert posted.len == 0 && posted_locations.len == 0
	assert input_releases == 1 && search_releases == 1 && event_releases == 1
	assert project_releases == 1
	assert_captures_released()
}

fn test_parse_wait_ancestor_cap_symbols_and_remaining_lines() {
	reset_fixture()
	text := 'fn f() {\n  hit\n  tail\n}\n'.to_owned()
	texts[1] = text.clone()
	ancestors[1] = OffsetRange{ end: text.len - 1 }
	queued << hit_fixture(1)
	parse_remaining = 2
	result := execute_fixture(Input{ regex: 'hit'.to_owned(), max_ancestor_lines: 1 }) or { panic(err) }
	assert result.contains('### outer › inner › L1-2\n')
	assert result.contains('2 lines remaining in ancestor node.')
	assert calls.filter(it == 'parse changed').len == 2
	assert posted_locations.len == 1 && posted_locations[0].line == 1
	assert buffer_releases == 1
	assert watch_releases == 1 && snapshot_releases == 1
	assert_captures_released()
}

fn test_ancestor_prefix_must_contain_all_match_lines_and_context_saturates() {
	reset_fixture()
	texts[2] = 'top\nhit\nlast'.to_owned()
	ancestors[2] = OffsetRange{ end: 12 }
	queued << hit_fixture(2)
	result := execute_fixture(Input{ regex: 'hit'.to_owned(), max_ancestor_lines: 0, context_lines: 0 }) or { panic(err) }
	assert result.contains('### L2\n```\nhit\n```')
	assert !result.contains('remaining in ancestor')
	reset_fixture()
	texts[2] = 'top\nhit\nlast'.to_owned()
	queued << hit_fixture(2)
	wide := execute_fixture(Input{ regex: 'hit'.to_owned(), context_lines: u32(0xffffffff) }) or { panic(err) }
	assert wide.contains('### L1-3\n```\ntop\nhit\nlast\n```')
}

fn test_context_merge_and_offset_are_applied_in_source_order() {
	reset_fixture()
	texts[2] = 'one hit\nmiddle\nlast hit\nfar\nx\nother hit'.to_owned()
	queued << buffer_fixture(2, [OffsetRange{ start: 4, end: 7 }, OffsetRange{ start: 20, end: 23 },
		OffsetRange{ start: 36, end: 39 }])
	result := execute_fixture(Input{ regex: 'hit'.to_owned(), context_lines: 1 }) or { panic(err) }
	assert result.starts_with('Found 2 matches:')
	assert result.contains('### L1-4') && result.contains('### L5-6')
	reset_fixture()
	texts[2] = 'one hit\nmiddle\nlast hit\nfar\nx\nother hit'.to_owned()
	queued << buffer_fixture(2, [OffsetRange{ start: 4, end: 7 }, OffsetRange{ start: 20, end: 23 },
		OffsetRange{ start: 36, end: 39 }])
	page := execute_fixture(Input{ regex: 'hit'.to_owned(), offset: 1, context_lines: 1 }) or { panic(err) }
	assert page.starts_with('Found 2 matches:') && page.contains('### L2-4')
	assert !page.contains('one hit')
}

fn test_pagination_stops_after_one_extra_match_and_drops_unread_buffers() {
	reset_fixture()
	for id in u64(1) .. 23 {
		texts[id] = 'hit'.to_owned()
		queued << hit_fixture(id)
	}
	result := execute_fixture(Input{ regex: 'hit'.to_owned(), context_lines: 0 }) or { panic(err) }
	assert result.starts_with('Showing matches 1-20 (there were more matches found; use offset: 20 to see next page):')
	assert posted_locations.len == 20
	assert 'metadata:21' in calls && 'metadata:22' !in calls
	assert buffer_releases == 22
	assert search_releases == 1
	assert_captures_released()
}

fn test_same_buffer_pagination_maps_only_consumed_and_one_peeked_range() {
	for offset in [u32(0), 3] {
		reset_fixture()
		mut text := ''.to_owned()
		mut ranges := []OffsetRange{}
		for _ in 0 .. 30 {
			ranges << OffsetRange{ start: text.len, end: text.len + 3 }
			text += 'hit\nspacer\n'
		}
		texts[2] = text
		queued << buffer_fixture(2, ranges)
		result := execute_fixture(Input{ regex: 'hit'.to_owned(), offset: offset, context_lines: 0 }) or { panic(err) }
		assert result.starts_with('Showing matches ${offset + 1}-${offset + 20}')
		mapped := int(offset) + 21
		assert calls.filter(it.starts_with('symbols:2:')).len == mapped
		assert calls.filter(it.starts_with('ancestor:2:')).len == mapped
		queries := calls.filter(it.starts_with('symbols:2:') || it.starts_with('ancestor:2:'))
		for index in 0 .. mapped {
			assert queries[index * 2] == 'symbols:2:${index * 2}'
			assert queries[index * 2 + 1] == 'ancestor:2:${index * 2}'
		}
		assert posted_locations.len == 20
		assert watch_releases == 1 && snapshot_releases == 1 && buffer_releases == 1
		assert_captures_released()
	}
}

fn test_merged_context_peek_is_cached_and_pagination_drops_unread_ranges() {
	reset_fixture()
	mut text := ''.to_owned()
	mut ranges := []OffsetRange{}
	for _ in 0 .. 30 {
		ranges << OffsetRange{ start: text.len, end: text.len + 3 }
		ranges << OffsetRange{ start: text.len + 4, end: text.len + 7 }
		text += 'hit\nhit\nx\nx\nx\n'
	}
	texts[2] = text
	queued << buffer_fixture(2, ranges)
	result := execute_fixture(Input{ regex: 'hit'.to_owned(), context_lines: 1 }) or { panic(err) }
	assert result.starts_with('Showing matches 1-20')
	assert result.contains('### L1-3') && result.contains('### L95-98')
	// Twenty merged pairs plus the first item of pair 21. The already-peeked
	// item is consumed once before the page check; its partner is never mapped.
	assert calls.filter(it.starts_with('symbols:2:')).len == 41
	assert calls.filter(it.starts_with('ancestor:2:')).len == 41
	assert calls.filter(it == 'symbols:2:100').len == 1
	assert 'symbols:2:101' !in calls && 'ancestor:2:101' !in calls
	assert posted_locations.len == 20
	assert watch_releases == 1 && snapshot_releases == 1 && buffer_releases == 1
	assert_captures_released()
}

fn test_waiting_limit_fileless_empty_and_private_results() {
	reset_fixture()
	for id in u64(1) .. 6 { texts[id] = 'hit'.to_owned() }
	fileless_id = 1
	excluded_id = 2
	private_id = 3
	queued << SearchResult(WaitingForScan{})
	queued << SearchResult(Searching{})
	queued << hit_fixture(1)
	queued << hit_fixture(2)
	queued << hit_fixture(3)
	queued << buffer_fixture(4, []OffsetRange{})
	queued << hit_fixture(5)
	queued << SearchResult(LimitReached{})
	result := execute_fixture(Input{ regex: 'hit'.to_owned(), context_lines: 0 }) or { panic(err) }
	assert result.starts_with('Showing matches 1-1')
	assert posted_locations.len == 1 && posted_locations[0].abs_path == '/absolute/file5.rs'
	assert 'snapshot:1' !in calls && 'snapshot:2' !in calls && 'snapshot:3' !in calls && 'metadata:4' !in calls
	assert buffer_releases == 5
	assert watch_releases == 4 && snapshot_releases == 1
}

fn test_clickable_links_safe_content_fences_and_utf8_byte_columns() {
	reset_fixture()
	texts[2] = 'é hit ```\n'.to_owned()
	queued << hit_fixture(2)
	result := execute_fixture(Input{ regex: 'hit'.to_owned(), context_lines: 0 }) or { panic(err) }
	assert result.contains('é hit ```')
	assert posted.len == 2
	for item in posted {
		match item {
			ResourceLink {
				assert item.name == 'root/file2.rs#L1'
				assert item.uri == 'fixture:///absolute/file2.rs?rows=0-0'
			}
			TextContent {
				assert item.text == '````\né hit ```\n````\n'
			}
		}
	}
	assert posted_locations[0].line == 1
}

fn test_user_cancellation_drops_task_captures_without_posting_partial_results() {
	reset_fixture()
	texts[2] = 'hit'.to_owned()
	queued << hit_fixture(2)
	queued << SearchResult(Cancelled{})
	queued << hit_fixture(2)
	execute_fixture(Input{ regex: 'hit'.to_owned() }) or {
		assert err.msg() == 'Search cancelled by user'
		assert posted.len == 0 && buffer_releases == 2
		assert input_releases == 1 && search_releases == 1 && event_releases == 1
		assert_captures_released()
		return
	}
	assert false
}

fn test_parse_error_and_invalid_query_release_owners() {
	reset_fixture()
	texts[2] = 'hit'.to_owned()
	queued << hit_fixture(2)
	parse_remaining = 1
	parse_failure = true
	mut failed := false
	execute_fixture(Input{ regex: 'hit'.to_owned() }) or {
		assert err.msg() == 'parse channel closed'
		failed = true
	}
	assert failed && search_releases == 1 && buffer_releases == 1
	assert_captures_released()
	reset_fixture()
	mut bad_glob := false
	execute_fixture(Input{ regex: 'hit'.to_owned(), include_pattern: 'badglob'.to_owned() }) or {
		assert err.msg() == 'invalid include glob pattern: bad glob'
		bad_glob = true
	}
	assert bad_glob && search_releases == 0 && input_releases == 1
	assert_captures_released()
	reset_fixture()
	mut bad_regex := false
	execute_fixture(Input{ regex: '[bad'.to_owned() }) or {
		assert err.msg() == 'invalid regex'
		bad_regex = true
	}
	assert bad_regex && search_releases == 0 && input_releases == 1
	assert_captures_released()
}

fn test_project_downgrade_and_input_transport_failure() {
	reset_fixture()
	texts[2] = 'hit'.to_owned()
	queued << hit_fixture(2)
	project := project_fixture()
	weak := project.downgrade()
	result := run(arc.new(new(project)), input_fixture(Input{ regex: 'hit'.to_owned() }), events_fixture()) or { panic(err) }
	assert result.starts_with('Found 1 matches:')
	assert weak.upgrade() == none
	assert posted.len == 1 && posted_locations.len == 0
	assert_captures_released()
	reset_fixture()
	capture := capture_fixture(41)
	capture_weaks << capture.downgrade()
	mut failed := false
	run(arc.new(new(project_fixture())), FixtureInput{ capture: capture, fail: true }, events_fixture()) or {
		assert err.msg() == 'input channel closed'
		failed = true
	}
	assert failed && input_releases == 1 && event_releases == 1 && project_releases == 1
	assert_captures_released()
}
