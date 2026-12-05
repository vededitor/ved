module zetaprediction

import sync.arc

struct PurePromptHost {
mut:
	diagnostics      []DiagnosticEntry
	expanded         PointRange
	excerpt          CursorExcerpt
	syntax           SyntaxRanges
	legacy           ExcerptRanges
	search_ranges    []PointRange
	inclusive_values []bool
	context_tokens   []int
	clamp_tokens     []int
	clamp_limit      int = 100000
	syntax_cursor    int
	syntax_offsets   ByteRange
	legacy_text      string
	legacy_cursor    int
	legacy_syntax    string
}

fn (mut h PurePromptHost) diagnostics_in_range(_ &Snapshot, range PointRange, inclusive bool) []DiagnosticEntry {
	h.search_ranges << range.copy()
	h.inclusive_values << inclusive
	mut entries := []DiagnosticEntry{}
	for entry in h.diagnostics {
		entries << DiagnosticEntry{ range: entry.range.copy(), severity: entry.severity, message: entry.message.clone() }
	}
	return entries
}

fn (mut h PurePromptHost) expand_context(_ &Snapshot, _ PointRange, additional_tokens int) PointRange {
	h.context_tokens << additional_tokens
	return h.expanded.copy()
}

fn (mut h PurePromptHost) clamp_text(text &string, max_tokens int) string {
	h.clamp_tokens << max_tokens
	mut limit := min(text.len, h.clamp_limit)
	for limit > 0 && limit < text.len && (*text)[limit] & 0xc0 == 0x80 { limit-- }
	return (*text)[..limit].clone()
}

fn (mut h PurePromptHost) compute_cursor_excerpt(_ &Snapshot, _ int) CursorExcerpt {
	return CursorExcerpt{ points: h.excerpt.points.copy(), offsets: h.excerpt.offsets.copy(), cursor_offset: h.excerpt.cursor_offset }
}

fn (mut h PurePromptHost) compute_syntax_ranges(_ &Snapshot, cursor_offset int, range ByteRange) SyntaxRanges {
	h.syntax_cursor = cursor_offset
	h.syntax_offsets = range.copy()
	return SyntaxRanges{ encoded: h.syntax.encoded.clone() }
}

fn (mut h PurePromptHost) compute_legacy_excerpt_ranges(text &string, cursor_offset int, syntax &SyntaxRanges) ExcerptRanges {
	h.legacy_text = text.clone()
	h.legacy_cursor = cursor_offset
	h.legacy_syntax = syntax.encoded.clone()
	return ExcerptRanges{ editable_350: h.legacy.editable_350.copy(), editable_350_context_150: h.legacy.editable_350_context_150.copy(), encoded_fields: h.legacy.encoded_fields.clone() }
}

struct PureDiffHost {
mut:
	diffs    []RawEdit
	old_seen string
	new_seen string
}

fn (mut h PureDiffHost) text_diff(old_text &string, new_text &string) []RawEdit {
	h.old_seen = old_text.clone()
	h.new_seen = new_text.clone()
	mut result := []RawEdit{}
	for edit in h.diffs { result << RawEdit{ range: edit.range.copy(), text: edit.text.clone() } }
	return result
}

fn pure_point(row u32, column u32) Point { return Point{ row: row, column: column } }

fn pure_range(start_row u32, start_column u32, end_row u32, end_column u32) PointRange {
	return PointRange{ start: pure_point(start_row, start_column), end: pure_point(end_row, end_column) }
}

fn test_diagnostic_sort_is_stable_and_stops_after_twenty() {
	snapshot := Snapshot{ id: 1, text: 'line\n'.repeat(25) }
	mut entries := []DiagnosticEntry{}
	for row in 0 .. 25 {
		entries << DiagnosticEntry{ range: pure_range(u32(row), 0, u32(row), 4), severity: 1, message: 'diagnostic-${row}' }
	}
	mut host := PurePromptHost{ diagnostics: entries, expanded: pure_range(0, 0, 1, 0) }
	search := pure_range(0, 0, 25, 0)
	result := active_buffer_diagnostics(&snapshot, search.copy(), 12, 123, mut host)
	assert result.len == 20
	assert result[0].message == 'diagnostic-12'
	assert result[1].message == 'diagnostic-11' && result[2].message == 'diagnostic-13'
	assert result[19].message == 'diagnostic-2'
	assert host.search_ranges == [search.copy()] && host.inclusive_values == [false]
	assert host.context_tokens.len == 20 && host.context_tokens.all(it == 123)
	assert host.clamp_tokens.len == 40 && host.clamp_tokens.all(it == 512)
}

fn test_whole_buffer_diagnostics_suppress_snippet_and_map_severity() {
	snapshot := Snapshot{ id: 2, text: 'one\ntwo' }
	mut host := PurePromptHost{
		expanded:    PointRange{ end: snapshot.max_point() }
		diagnostics: [
			DiagnosticEntry{ range: pure_range(0, 0, 0, 3), severity: 1, message: 'error' },
			DiagnosticEntry{ range: pure_range(0, 0, 0, 3), severity: 2, message: 'warning' },
			DiagnosticEntry{ range: pure_range(0, 0, 0, 3), severity: 3, message: 'info' },
			DiagnosticEntry{ range: pure_range(0, 0, 0, 3), severity: 4, message: 'hint' },
			DiagnosticEntry{ range: pure_range(0, 0, 0, 3), severity: 99, message: 'other' },
		]
	}
	result := active_buffer_diagnostics(&snapshot, PointRange{ end: snapshot.max_point() }, 0, 100, mut host)
	for i in 0 .. 4 {
		value := result[i].severity or { panic('missing severity') }
		assert value == i + 1
	}
	assert result[4].severity == none
	for entry in result {
		assert entry.snippet == '' && entry.diagnostic_range_in_snippet.start == 0 && entry.diagnostic_range_in_snippet.end == 0
	}
	assert host.clamp_tokens.len == 5
}

fn test_diagnostic_truncation_saturates_offsets_and_keeps_original_rows() {
	snapshot := Snapshot{ id: 3, text: 'prefix\nabcdefghijklmnop\ntail\n' }
	mut host := PurePromptHost{
		expanded:    pure_range(1, 0, 1, 16)
		clamp_limit: 8
		diagnostics: [
			DiagnosticEntry{ range: pure_range(1, 6, 1, 14), severity: 2, message: 'long diagnostic message' },
			DiagnosticEntry{ range: pure_range(0, 0, 0, 6), severity: 0, message: 'before' },
		]
	}
	result := active_buffer_diagnostics(&snapshot, PointRange{ end: snapshot.max_point() }, 1, 7, mut host)
	assert result[0].message == 'long dia' && result[0].snippet == 'abcdefgh'
	assert result[0].diagnostic_range_in_snippet.start == 6 && result[0].diagnostic_range_in_snippet.end == 8
	assert result[0].snippet_buffer_row_range.start == 1 && result[0].snippet_buffer_row_range.end == 1
	assert result[1].diagnostic_range_in_snippet.start == 0 && result[1].diagnostic_range_in_snippet.end == 0
}

fn test_snapshot_byte_columns_utf8_clipping_and_anchor_biases() {
	snapshot := Snapshot{ id: 55, text: 'é🙂\nx' }
	assert snapshot.offset_to_point(6) == pure_point(0, 6)
	assert snapshot.offset_to_point(7) == pure_point(1, 0)
	assert snapshot.point_to_offset(pure_point(0, 2)) == 2
	assert snapshot.point_to_offset(pure_point(1, 1)) == 8
	assert snapshot.clip_offset(3, .left) == 2 && snapshot.clip_offset(3, .right) == 6
	assert snapshot.clip_offset(-1, .right) == 0 && snapshot.clip_offset(99, .left) == 8
	assert snapshot.text_for_points(pure_range(0, 2, 1, 1)) == '🙂\nx'
	range := snapshot.anchor_range_inside(ByteRange{ start: 2, end: 6 })
	assert range.start.snapshot_id == 55 && range.start.bias == .right && range.end.bias == .left
}

fn test_prompt_assembly_preserves_context_and_transfers_shared_event_owners() {
	snapshot := Snapshot{ id: 77, text: 'head\né🙂tail\nend' }
	mut host := PurePromptHost{ expanded: PointRange{ end: snapshot.max_point() }, excerpt: CursorExcerpt{ points: pure_range(1, 0, 2, 0), offsets: ByteRange{ start: 5, end: 16 }, cursor_offset: 2 }, syntax: SyntaxRanges{ encoded: 'syntax' }, legacy: ExcerptRanges{ editable_350: ByteRange{ start: 1, end: 4 }, editable_350_context_150: ByteRange{ start: 0, end: 11 }, encoded_fields: 'legacy' } }
	event := arc.new(Event{ encoded: 'event' })
	event_weak := event.downgrade()
	excerpt_path := arc.new('src/main.rs'.to_owned())
	path_weak := excerpt_path.downgrade()
	related := [RelatedFile{ path: 'dep.v', encoded_fields: 'file metadata', excerpts: [RelatedExcerpt{ text: 'context', encoded_fields: 'excerpt metadata', context_source: .imported }] }]
	range, prompt := zeta2_prompt_input(&snapshot, related, [event], PointRange{ end: snapshot.max_point() }, excerpt_path, 7, true, false, 'https://example.com/repo', mut host)
	assert range.start == 5 && range.end == 16
	assert *prompt.cursor_path.get() == 'src/main.rs' && *prompt.cursor_excerpt.get() == 'é🙂tail\n'
	assert prompt.cursor_offset_in_excerpt == 2
	row := prompt.excerpt_start_row or { panic('missing row') }
	assert row == 1
	assembly_files := prompt.related_files or { panic('missing files') }
	assert assembly_files.len == 1 && assembly_files[0].path == 'dep.v' && assembly_files[0].encoded_fields == 'file metadata'
	assert assembly_files[0].excerpts[0].context_source == .lsp && assembly_files[0].excerpts[0].text == 'context' && assembly_files[0].excerpts[0].encoded_fields == 'excerpt metadata'
	assert prompt.events.len == 1 && prompt.events[0].get().encoded == 'event'
	assert prompt.events[0].strong_count() == 1 && prompt.cursor_path.strong_count() == 1
	assert prompt.in_open_source_repo && !prompt.can_collect_data
	repo := prompt.repo_url or { panic('missing repo') }
	assert repo == 'https://example.com/repo'
	syntax := prompt.syntax_ranges or { panic('missing syntax') }
	assert syntax.encoded == 'syntax'
	assert prompt.excerpt_ranges.encoded_fields == 'legacy'
	assert host.syntax_cursor == 7 && host.syntax_offsets.start == 5 && host.syntax_offsets.end == 16
	assert host.legacy_text == 'é🙂tail\n' && host.legacy_cursor == 2 && host.legacy_syntax == 'syntax'
	mut retained_event := event_weak.upgrade() or { panic('event dropped') }
	retained_event.drop()
	mut retained_path := path_weak.upgrade() or { panic('path dropped') }
	retained_path.drop()
}

fn test_prompt_empty_related_files_remains_some_and_collects_hundred_token_context() {
	snapshot := Snapshot{ id: 78, text: 'x' }
	mut host := PurePromptHost{ expanded: PointRange{ end: snapshot.max_point() }, excerpt: CursorExcerpt{ points: PointRange{ end: snapshot.max_point() }, offsets: ByteRange{ end: 1 } }, diagnostics: [DiagnosticEntry{ range: pure_range(0, 0, 0, 1), severity: 1, message: 'message' }] }
	_, prompt := zeta2_prompt_input(&snapshot, []RelatedFile{}, []arc.Arc[Event]{}, PointRange{ end: snapshot.max_point() }, arc.new('f'.to_owned()), 0, false, true, none, mut host)
	empty_files := prompt.related_files or { panic('Some(empty) lost') }
	assert empty_files.len == 0
	assert prompt.repo_url == none && host.context_tokens == [100] && prompt.can_collect_data
}

fn test_unicode_trim_counts_bytes_and_preserves_replacement_anchors() {
	old := 'aé🙂z'.to_owned()
	new_text := 'aê🙂z'
	snapshot := Snapshot{ id: 99, text: old.clone() }
	mut host := PureDiffHost{ diffs: [RawEdit{ range: ByteRange{ start: 0, end: old.len }, text: new_text }] }
	edits := compute_edits(old, &new_text, 0, &snapshot, mut host)
	assert edits.len == 1 && edits[0].range.start.offset == 1 && edits[0].range.end.offset == 3
	assert edits[0].range.start.bias == .right && edits[0].range.end.bias == .left && *edits[0].text.get() == 'ê'
	assert host.old_seen == 'aé🙂z' && host.new_seen == 'aê🙂z'
	assert common_prefix('🙂éa'.runes(), '🙂éb'.runes()) == 6
	assert common_prefix('a'.runes(), 'b'.runes()) == 0
}

struct CursorCase {
	cursor           int
	anchor_offset    int
	insertion_offset int
	bias             Bias
}

fn test_cursor_mapping_before_inside_between_and_after_multiple_edits() {
	snapshot := Snapshot{ id: 10, text: '012345678901234567890123456789' }
	cases := [CursorCase{ cursor: 0, anchor_offset: 10, bias: .right },
		CursorCase{ cursor: 3, anchor_offset: 12, insertion_offset: 1, bias: .left },
		CursorCase{ cursor: 6, anchor_offset: 14, bias: .right },
		CursorCase{ cursor: 9, anchor_offset: 17, bias: .left },
		CursorCase{ cursor: 10, anchor_offset: 19, bias: .right },
		CursorCase{ cursor: 11, anchor_offset: 20, bias: .right }]
	for case in cases {
		mut host := PureDiffHost{
			diffs: [
				RawEdit{ range: ByteRange{ start: 2, end: 4 }, text: 'ABCD' },
				RawEdit{ range: ByteRange{ start: 7, end: 9 }, text: 'Q' },
			]
		}
		new_text := '01ABCD456Q9'
		edits, result := compute_edits_and_cursor_position('0123456789'.to_owned(), &new_text, 10, case.cursor, &snapshot, mut host)
		cursor := result or { panic('missing cursor') }
		assert edits.len == 2 && cursor.anchor.offset == case.anchor_offset && cursor.anchor.bias == case.bias && cursor.offset_within_insertion == case.insertion_offset
	}
}

fn test_insertion_deletion_and_cursor_at_replacement_end() {
	snapshot := Snapshot{ id: 11, text: 'abcd' }
	mut inserted := PureDiffHost{ diffs: [RawEdit{ range: ByteRange{ start: 1, end: 1 }, text: 'XY' }] }
	insertion := 'aXYbcd'
	edits, result := compute_edits_and_cursor_position('abcd'.to_owned(), &insertion, 0, 1, &snapshot, mut inserted)
	assert edits[0].range.start == edits[0].range.end && edits[0].range.start.bias == .right
	position := result or { panic('missing position') }
	assert position.anchor.offset == 1 && position.anchor.bias == .left && position.offset_within_insertion == 0
	mut deleted := PureDiffHost{ diffs: [RawEdit{ range: ByteRange{ start: 1, end: 3 }, text: '' }] }
	deletion := 'ad'
	removed, after := compute_edits_and_cursor_position('abcd'.to_owned(), &deletion, 0, 1, &snapshot, mut deleted)
	assert *removed[0].text.get() == '' && removed[0].range.start.offset == 1 && removed[0].range.end.offset == 3
	after_cursor := after or { panic('missing cursor') }
	assert after_cursor.anchor.offset == 3 && after_cursor.anchor.bias == .right
}

fn test_cursor_tail_clips_right_to_utf8_and_edit_offsets_clamp_to_buffer() {
	snapshot := Snapshot{ id: 12, text: 'éx' }
	mut empty := PureDiffHost{}
	same := 'éx'
	edits, position := compute_edits_and_cursor_position('éx'.to_owned(), &same, 0, 1, &snapshot, mut empty)
	assert edits.len == 0
	cursor := position or { panic('missing cursor') }
	assert cursor.anchor.offset == 2 && cursor.anchor.bias == .right
	mut host := PureDiffHost{ diffs: [RawEdit{ range: ByteRange{ end: 3 }, text: 'X' }] }
	changed := 'X'
	clamped := compute_edits('abc'.to_owned(), &changed, 100, &snapshot, mut host)
	assert clamped[0].range.start.offset == 3 && clamped[0].range.end.offset == 3 && clamped[0].range.end.bias == .right
}

fn test_equal_raw_diff_preserves_source_empty_edit_and_absent_cursor() {
	snapshot := Snapshot{ id: 13, text: 'é🙂' }
	same := 'é🙂'
	mut host := PureDiffHost{ diffs: [RawEdit{ range: ByteRange{ end: 6 }, text: same }] }
	edits, cursor := compute_edits_and_cursor_position('é🙂'.to_owned(), &same, 0, none, &snapshot, mut host)
	assert cursor == none && edits.len == 1 && *edits[0].text.get() == '' && edits[0].range.start.offset == 6 && edits[0].range.start == edits[0].range.end
}
