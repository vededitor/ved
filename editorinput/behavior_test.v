// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module editorinput

import encoding.utf8

struct Fixture {
mut:
	notices           []Notice
	modes             []Autoindent
	non_coalesced     bool
	backspaces        int
	formats           int
	started           int
	ended             int
	host_releases     int
	cancelled         int
	task_releases     int
	detach_fails      bool
	format_ticket     bool
	no_project        bool
	next_selection_id u64 = 100
}

__global (
	fixture  Fixture
	detached = map[u64]DetachedFormat{}
	history  = map[u64][]Edit{}
)

fn mock_release(_ u64) { fixture.host_releases++ }

fn mock_begin(_ u64) !OptionalTicket {
	fixture.started++
	return OptionalTicket{ value: u64(fixture.started) }
}

fn mock_end(_ u64) { fixture.ended++ }

fn mock_notice(_ u64, n &Notice) ! { fixture.notices << n.clone() }

fn mock_select(_ u64, selections &[]Selection, _ bool, _ bool, allocate_ids bool) ![]Selection {
	mut result := selections.clone()
	if allocate_ids {
		for mut selection in result {
			fixture.next_selection_id++
			selection.id = fixture.next_selection_id
		}
	}
	return result
}

fn mock_adjusted(_ u64, _ &Snapshot, selections &[]Selection) ![]Selection {
	return selections.clone()
}

fn mock_versions(_ u64, _ &[]Edit) ![]BufferVersion { return []BufferVersion{} }

fn mock_jsx(_ u64, _ []BufferVersion) ! {}

fn mock_word(_ u64, _ u64, c rune, _ bool) bool {
	return utf8.is_letter(c) || c == `_` || (c >= `0` && c <= `9`)
}

fn mock_emoji(_ u64, shortcode &string) ?string {
	if *shortcode == 'smile' { return '😄' }
	return none
}

fn mock_word_emojis(_ u64, value &string) bool {
	return value.len > 0 && value.replace('😄', '').len == 0
}

fn mock_format(_ u64, _ &string) !OptionalTicket {
	fixture.formats++
	return OptionalTicket{ value: if fixture.format_ticket { ?u64(u64(7)) } else { none } }
}

fn mock_cancel(_ u64, _ u64) { fixture.cancelled++ }

fn mock_task_release(_ u64, _ u64) { fixture.task_releases++ }

fn mock_detach(_ u64, ticket u64, captures DetachedFormat) ! {
	if fixture.detach_fails { return error('executor unavailable') }
	detached[ticket] = captures
}

fn mock_ordered(_ u64, config &OrderedList, candidate &string) ?OrderedCapture {
	if config.pattern == 'invalid' { return none }
	mut end := 0
	for end < candidate.len && (*candidate)[end] >= `0` && (*candidate)[end] <= `9` { end++ }
	if end == 0 || end + 2 > candidate.len || candidate[end..end + 2] != '. ' { return none }
	return OrderedCapture{ full_match_len: end + 2, number: candidate[..end].u32() }
}

fn mock_layout(_ u64) !Layout {
	return Layout{ em_width: 8, em_advance: 7, line_height: 20, gutter_width: 30, scroll_x: 2, scroll_y: 1 }
}

fn mock_display(_ u64, _ int) !DisplayPosition { return DisplayPosition{ row: 3, x: 50 } }

fn mock_hit(_ u64, x f64, _ f64) ?HitTest {
	if x < 0 { return none }
	return HitTest{ snapshot: Snapshot{ text: 'a😀z' }, offset: 5 }
}

fn mock_boundary(_ u64, snapshot &Snapshot, row int) !int { return snapshot.line_start(row) }

fn mock_horizontal(_ u64, cursor int) !f64 { return f64(cursor) * 8 }

fn mock_line_target(_ u64, s &Snapshot, row int) ?BufferLineTarget {
	return BufferLineTarget{ buffer_id: 1, next_row_offset: s.line_end(row) + 1, buffer_len: s.text.len }
}

fn make_test_host() Host {
	return new_host(1, NativeApi{
		has_project:                 mock_has_project
		snippets_for:                mock_snippets
		parse_snippet:               mock_parse_snippet
		insert_snippet:              mock_insert_snippet
		release_host:                mock_release
		apply:                       mock_apply
		begin_transaction:           mock_begin
		end_transaction:             mock_end
		notice:                      mock_notice
		select:                      mock_select
		adjusted_selections:         mock_adjusted
		resolve_wrapping_selections: mock_adjusted
		jsx_versions:                mock_versions
		jsx_finish:                  mock_jsx
		is_word:                     mock_word
		emoji:                       mock_emoji
		word_is_emojis:              mock_word_emojis
		ordered_capture:             mock_ordered
		format:                      mock_format
		command:                     mock_command
		layout:                      mock_layout
		display_position:            mock_display
		hit_test:                    mock_hit
		next_line_boundary:          mock_boundary
		horizontal_position:         mock_horizontal
		buffer_line_target:          mock_line_target
		cancel_task:                 mock_cancel
		release_task:                mock_task_release
		detach_task:                 mock_detach
	})
}

fn fixture_snapshot(value string, language Language) Snapshot {
	len := value.len
	return Snapshot{
		text:      value
		spans:     [BufferSpan{ range: Range{0, len}, buffer_id: 1, buffer_len: len }]
		languages: [LanguageRegion{ range: Range{0, len}, language: language }]
	}
}

fn editor(value string, cursors []int, language Language) Editor {
	mut selections := []Selection{}
	for i, cursor in cursors {
		selections << Selection{ id: u64(i + 1), start: cursor, end: cursor }
	}
	return new_editor(fixture_snapshot(value, language), selections, make_test_host())
}

fn map_anchor(anchor Anchor, edits &[]Edit) int {
	mut delta := 0
	for edit in edits {
		if anchor.offset < edit.range.start { break }
		if anchor.offset > edit.range.end || (anchor.offset == edit.range.end && !edit.range.is_empty()) {
			delta += edit.text.len() - edit.range.end + edit.range.start
			continue
		}
		if anchor.offset == edit.range.start && anchor.bias == .left {
			return edit.range.start + delta
		}
		if anchor.offset < edit.range.end {
			return edit.range.start + delta + if anchor.bias == .right {
				edit.text.len()
			} else {
				0
			}
		}
		delta += edit.text.len() - edit.range.end + edit.range.start
	}
	return anchor.offset + delta
}

fn mock_apply(_ u64, snapshot &Snapshot, request EditRequest) !EditResult {
	fixture.modes << request.autoindent
	fixture.non_coalesced = fixture.non_coalesced || request.non_coalesce
	mut edits := []Edit{}
	for original in request.edits {
		mut range := original.range
		if version := original.source_version {
			for revision in version .. snapshot.version {
				prior := history[revision] or { []Edit{} }
				range = Range{map_anchor(Anchor{range.start, .right}, &prior), map_anchor(Anchor{range.end, .right}, &prior)}
			}
		}
		edits << Edit{ range: range, text: original.text.clone(), buffer_id: original.buffer_id }
	}
	// Stable insertion sort keeps distinct insertions at the same offset ordered.
	for i in 1 .. edits.len {
		mut j := i
		for j > 0 && edits[j - 1].range.start > edits[j].range.start {
			left := edits[j - 1].clone()
			right := edits[j].clone()
			edits[j - 1] = right
			edits[j] = left
			j--
		}
	}
	mut output := ''
	mut cursor := 0
	for edit in edits {
		if edit.buffer_id !in [u64(0), 1] { return error('fixture only owns buffer 1') }
		if edit.range.start < cursor || edit.range.end > snapshot.text.len {
			return error('overlapping or out-of-bounds fixture edit')
		}
		output += snapshot.text[cursor..edit.range.start] + edit.text.copy_string()
		cursor = edit.range.end
	}
	output += snapshot.text[cursor..]
	mut resolved := []int{}
	for anchor in request.anchors { resolved << map_anchor(anchor, &edits) }
	mut languages := []LanguageRegion{}
	for region in snapshot.languages {
		languages << LanguageRegion{ range: Range{map_anchor(Anchor{region.range.start, .left}, &edits), map_anchor(Anchor{region.range.end, .right}, &edits)}, language: region.language.clone() }
	}
	mut linked := []LinkedRangeSet{}
	for set in request.linked_ranges {
		mut ranges := []Range{}
		for range in set.linked {
			ranges << Range{map_anchor(Anchor{range.start, .left}, &edits), map_anchor(Anchor{range.end, .right}, &edits)}
		}
		linked << LinkedRangeSet{ buffer_id: set.buffer_id, base: Range{map_anchor(Anchor{set.base.start, .left}, &edits), map_anchor(Anchor{set.base.end, .right}, &edits)}, linked: ranges }
	}
	history[snapshot.version] = edits.clone()
	len := output.len
	return EditResult{
		linked_ranges: linked
		snapshot:      Snapshot{
			text:              output
			version:           snapshot.version + 1
			spans:             [BufferSpan{ range: Range{0, len}, buffer_id: 1, buffer_len: len }]
			languages:         languages
			syntax_pairs:      snapshot.syntax_pairs.clone()
			syntax_ancestors:  snapshot.syntax_ancestors.clone()
			suggested_indents: snapshot.suggested_indents.clone()
		}
		resolved:      resolved
	}
}

fn mock_command(_ u64, e &Editor, command EditorCommand, _ bool) !CommandResult {
	if command != .backspace { return error('unimplemented fixture command') }
	fixture.backspaces++
	mut edits := []Edit{}
	mut anchors := []Anchor{}
	for selection in e.selections {
		range := if selection.is_empty() {
			Range{e.snapshot.clip(selection.start - 1, .left), selection.end}
		} else {
			selection.range()
		}
		edits << Edit{ range: range, text: text('') }
		anchors << Anchor{range.start, .left}
	}
	for region in e.autoclose_regions {
		anchors << Anchor{region.range.start, .left}
		anchors << Anchor{region.range.end, .right}
	}
	if ranges := e.copy_highlights(false) {
		for range in ranges {
			anchors << Anchor{range.start, .left}
			anchors << Anchor{range.end, .right}
		}
	}
	if ranges := e.copy_highlights(true) {
		for range in ranges {
			anchors << Anchor{range.start, .right}
			anchors << Anchor{range.end, .left}
		}
	}
	result := mock_apply(0, &e.snapshot, EditRequest{ edits: edits, anchors: anchors, linked_ranges: e.linked_edit_ranges.clone() })!
	mut updated := []Selection{}
	for i, selection in e.selections {
		updated << Selection{ id: selection.id, start: result.resolved[i], end: result.resolved[i] }
	}
	mut cursor := e.selections.len
	mut regions := []AutocloseRegion{}
	for region in e.autoclose_regions {
		regions << AutocloseRegion{ selection_id: region.selection_id, pair: region.pair.clone(), valid: region.valid, range: Range{result.resolved[cursor], result.resolved[cursor + 1]} }
		cursor += 2
	}
	mut marked := ?[]Range(none)
	if ranges := e.copy_highlights(false) {
		mut mapped := []Range{}
		for _ in ranges {
			mapped << Range{result.resolved[cursor], result.resolved[cursor + 1]}
			cursor += 2
		}
		marked = mapped
	}
	mut pending := ?[]Range(none)
	if ranges := e.copy_highlights(true) {
		mut mapped := []Range{}
		for _ in ranges {
			mapped << Range{result.resolved[cursor], result.resolved[cursor + 1]}
			cursor += 2
		}
		pending = mapped
	}
	return CommandResult{
		snapshot:            result.snapshot.clone()
		selections:          updated
		newest_selection_id: e.newest_selection_id
		autoclose_regions:   regions
		linked_edit_ranges:  result.linked_ranges.clone()
		marked_ranges:       marked
		pending_ranges:      pending
		ime_transaction:     e.ime_transaction
		temporary_ranges:    e.captured_ranges()
	}
}

fn test_unicode_offsets_and_input_contract() {
	reset_fixture()
	mut e := editor('a😀éz', [5], Language{})
	assert e.snapshot.utf16_offset(5) == 3
	assert e.snapshot.from_utf16(2, .left) == 1
	assert e.snapshot.from_utf16(2, .right) == 5
	range := e.text_for_range(Range{2, 3})
	assert range.text == '😀'
	assert range.adjusted_range? == Range{1, 3}
	e.set_input_enabled(false)
	assert e.selected_text_range(false) == none
	assert e.selected_text_range(true)?.range == Range{3, 3}
	e.set_expects_character_input(false)
	assert !e.accepts_text_input()
	assert e.character_index_for_point(1, 1)? == 3
	assert e.character_index_for_point(-1, 1) == none
	bounds := e.bounds_for_range(Range{0, 0}, Bounds{ x: 10, y: 5 })!
	assert bounds == Bounds{ x: 76, y: 45, width: 8, height: 20 }
}

fn test_comment_delimiters_longest_block_overlap_and_repl() {
	host := make_test_host()
	language := Language{ line_comments: ['// ', '/// '], block_comment: BlockComment{ start: '/**', end: '*/' } }
	s := fixture_snapshot('  /// doc', language.clone())
	assert comment_delimiter_for_newline(Point{0, 9}, &s, &language)? == '/// '
	assert comment_delimiter_for_newline(Point{0, 2}, &s, &language) == none
	block_language := Language{ line_comments: ['/'], block_comment: BlockComment{ start: '/*', end: '*/' } }
	b := fixture_snapshot('/* x */', block_language.clone())
	assert comment_delimiter_for_newline(Point{0, 3}, &b, &block_language) == none
	repl_language := Language{ line_comments: ['# '] }
	repl := fixture_snapshot('# %%', repl_language.clone())
	assert comment_delimiter_for_newline(Point{0, 4}, &repl, &repl_language) == none
	more := fixture_snapshot('# %% abc', repl_language.clone())
	assert comment_delimiter_for_newline(Point{0, 4}, &more, &repl_language)? == '# '
	assert !is_list_prefix_row(0, &more, &repl_language, &host)
}

fn test_documentation_delimiter_and_logical_indent() {
	language := Language{ comment_scope: true, documentation_comment: BlockComment{ start: '/**', end: '*/', prefix: '* ', tab_size: 1 } }
	s := fixture_snapshot('/** */', language.clone())
	mut config := NewlineConfig{}
	assert documentation_delimiter_for_newline(Point{0, 4}, &s, &language, mut config)? == '* '
	assert config.additional_indent.len == 1
	assert config.extra_line_additional_indent?.len == 1
	assert config.prevent_auto_indent
	assert documentation_delimiter_for_newline(Point{0, 6}, &s, &language, mut config) == none
	closing := Snapshot{ text: '  */', spans: [BufferSpan{ range: Range{0, 4} }], closing_indents: [ClosingIndent{ position: 4, indent: Indent{ len: 4 } }] }
	assert logical_indent_for_newline(Point{0, 4}, &closing, Indent{ len: 2 }).len == 4
}

fn test_list_precedence_clear_unindent_and_ordered_reset() {
	host := make_test_host()
	language := Language{
		task_lists:      [TaskList{ prefixes: ['- [x] ', '- [ ] '], continuation: '- [ ] ' }]
		unordered_lists: ['- ']
		ordered_lists:   [
			OrderedList{ pattern: 'invalid', format: '' },
			OrderedList{ pattern: 'number', format: '{1}. ' },
		]
	}
	s := fixture_snapshot('- [x] done', language.clone())
	mut config := NewlineConfig{}
	assert list_delimiter_for_newline(Point{0, 10}, &s, &language, &host, mut config)? == '- [ ] '
	assert is_list_prefix_row(0, &s, &language, &host)
	empty := fixture_snapshot('- ', language.clone())
	assert list_delimiter_for_newline(Point{0, 2}, &empty, &language, &host, mut config) == none
	assert config.kind == .clear_current_line
	nested := fixture_snapshot('    9. ', language.clone())
	assert list_delimiter_for_newline(Point{0, 7}, &nested, &language, &host, mut config) == none
	assert config.kind == .unindent_current_line && config.continuation == '1. '
	numbered := fixture_snapshot('9. item', language.clone())
	assert list_delimiter_for_newline(Point{0, 7}, &numbered, &language, &host, mut config)? == '10. '
}

fn test_brackets_autoclose_skip_surround_and_borrowed_text() {
	reset_fixture()
	language := Language{ brackets: [BracketPair{ start: '(', end: ')', newline: true }] }
	mut e := editor('', [0], language.clone())
	opening := '('.to_owned()
	e.handle_input(&opening)!
	assert opening == '('
	assert e.snapshot.text == '()' && e.selections[0].start == 1
	assert e.autoclose_regions.len == 1 && fixture.formats == 0
	closing := ')'
	e.handle_input(&closing)!
	assert e.snapshot.text == '()' && e.selections[0].start == 2
	assert fixture.formats == 1
	mut surround := editor('word', [0], language.clone())
	surround.selections[0].end = 4
	surround.handle_input(&opening)!
	assert surround.snapshot.text == '(word)'
	assert surround.selections[0].range() == Range{1, 5}
}

fn test_emoji_candidate_rules_and_readonly_input() {
	reset_fixture()
	mut e := editor(':smile', [6], Language{})
	assert e.find_possible_emoji_shortcode_at_position(6)? == 'smile'
	e.auto_replace_emoji_shortcode = true
	colon := ':'
	e.handle_input(&colon)!
	assert e.snapshot.text == '😄'
	word := editor('abc:smile', [9], Language{})
	assert word.find_possible_emoji_shortcode_at_position(9)? == 'abcsmile'
	readonly := Snapshot{ text: 'text', read_only: true }
	mut blocked := new_editor(readonly, [Selection{}], make_test_host())
	before := fixture.started
	blocked.handle_input(&colon)!
	assert fixture.started == before && blocked.snapshot.text == 'text'
}

fn test_newline_extra_bracket_and_empty_list() {
	reset_fixture()
	language := Language{ brackets: [BracketPair{ start: '{', end: '}', newline: true }] }
	mut e := editor('{}', [1], language)
	e.newline()!
	assert e.snapshot.text == '{\n\n}'
	assert e.selections[0].start == 2
	mut list := editor('- ', [2], Language{ unordered_lists: ['- '] })
	list.newline()!
	assert list.snapshot.text == '' && list.selections[0].start == 0
	mut whitespace := editor('    ', [4], Language{ auto_indent: .keep_indent })
	whitespace.newline()!
	assert whitespace.snapshot.text == '\n    '
}

fn test_toggle_line_comments_ignores_blank_tally() {
	reset_fixture()
	mut e := editor('// a\n\n// b', [0], Language{ line_comments: ['// '] })
	e.selections[0].end = e.snapshot.text.len
	e.toggle_comments(ToggleComments{ comment_empty_lines: true })!
	assert e.snapshot.text == 'a\n\nb'
	mut mixed := editor('  a\n    b', [0], Language{ line_comments: ['// '] })
	mixed.selections[0].end = mixed.snapshot.text.len
	mixed.toggle_comments(ToggleComments{})!
	assert mixed.snapshot.text == '  // a\n  //   b'
}

fn test_block_comment_detection_and_space_removal() {
	reset_fixture()
	mut e := editor('/* word */', [3], Language{ block_comment: BlockComment{ start: '/*', end: '*/' } })
	e.selections[0].end = 7
	e.toggle_block_comments()!
	assert e.snapshot.text == 'word'
	mut insertion := editor('word', [0], Language{ block_comment: BlockComment{ start: '/*', end: '*/' } })
	insertion.selections[0].end = 4
	insertion.toggle_block_comments()!
	assert insertion.snapshot.text == '/* word */'
}

fn test_linked_range_overlap_exclusion_and_relative_offsets() {
	reset_fixture()
	mut e := editor('abc abc abc', [1], Language{})
	e.linked_edit_ranges = [LinkedRangeSet{
		buffer_id: 1
		base:      Range{0, 3}
		linked:    [
			Range{4, 7},
			Range{8, 11},
		]
	}]
	e.selections << Selection{ id: 2, start: 8, end: 11 }
	ranges := e.linked_editing_ranges_for(BufferRange{1, Range{1, 2}})?
	assert ranges == [BufferRange{1, Range{5, 6}}]
	e.selections = [Selection{ id: 1, start: 1, end: 2 }]
	replacement := 'x'
	e.replace_selections(&replacement, .disabled, true)!
	assert e.snapshot.text == 'axc axc axc'
}

fn test_ime_empty_range_inserts_without_backspace_and_composition_groups() {
	reset_fixture()
	mut e := editor('ab cd', [2, 5], Language{ brackets: [BracketPair{ start: '"', end: '"' }] })
	space := ' '
	e.replace_text_in_range(Range{2, 2}, &space)!
	assert e.snapshot.text == 'ab  cd '
	assert fixture.backspaces == 0
	quote := '"'
	e.replace_and_mark_text_in_range(none, &quote, Range{1, 1})!
	assert e.snapshot.text == 'ab " cd "'
	assert e.marked_text_ranges()?.len == 2
	assert e.use_autoclose && e.use_auto_surround
	assert e.ime_transaction != none
	assert e.marked_text_range()? == Range{3, 4}
	value := 'é'
	e.replace_text_in_range(Range{0, 1}, &value)!
	assert e.snapshot.text == 'ab é cd é'
	assert e.marked_ranges == none && e.ime_transaction == none
	assert fixture.backspaces == 1
}

fn test_pending_input_tracks_and_removes_old_ranges() {
	reset_fixture()
	mut e := editor('ab', [1], Language{})
	e.observe_pending_input(&[Keystroke{ key_char: 'x' }])!
	assert e.snapshot.text == 'axb' && e.selections[0].start == 1
	e.observe_pending_input(&[Keystroke{ key_char: 'yz' }])!
	assert e.snapshot.text == 'ayzb' && e.selections[0].start == 1
	e.observe_pending_input(&[]Keystroke{})!
	assert e.snapshot.text == 'ab' && e.pending_ranges == none
}

fn abandoned_format() {
	mut task := FormatTask{ host: make_test_host(), ticket: 7 }
	assert !task.detached
}

fn detached_format() ! {
	mut task := FormatTask{ host: make_test_host(), ticket: 8 }
	task.detach()!
}

fn test_format_task_cancel_detach_and_host_retention() {
	reset_fixture()
	abandoned_format()
	assert fixture.cancelled == 1 && fixture.task_releases == 1 && fixture.host_releases == 1
	detached_format()!
	assert fixture.cancelled == 1 && fixture.task_releases == 1 && fixture.host_releases == 1
	assert 8 in detached
	detached.clear()
	assert fixture.host_releases == 2
	fixture.detach_fails = true
	detached_format() or { assert err.msg() == 'executor unavailable' }
	assert fixture.cancelled == 2 && fixture.task_releases == 2 && fixture.host_releases == 3
}

fn test_arc_payload_clone_is_shared() {
	owner := text('payload'.to_owned())
	clone := owner.clone()
	assert owner.strong_count() == 2
	assert clone.strong_count() == 2
	assert clone.copy_string() == 'payload'
	assert owner.copy_string() == 'payload'
}

fn test_unicode_trimming_and_ascii_only_comment_prefixes() {
	reset_fixture()
	language := Language{ brackets: [BracketPair{ start: '{\u00a0', end: '\u2003}', newline: true }], line_comments: ['#\u00a0'] }
	s := fixture_snapshot('{}', language.clone())
	assert insert_extra_newline_brackets(&s, Range{1, 1}, &language)
	comment := fixture_snapshot('# text', language.clone())
	assert comment_delimiter_for_newline(Point{0, 6}, &comment, &language)? == '#\u00a0'
	mut e := editor('// text', [0], Language{ line_comments: ['//\u00a0 '] })
	e.toggle_comments(ToggleComments{})!
	assert e.snapshot.text == '//\u00a0 // text'
}

fn test_ime_empty_composition_keeps_each_local_anchor() {
	reset_fixture()
	mut e := editor('abcd efgh', [1, 6], Language{})
	e.selections[0].end = 3
	e.selections[1].end = 8
	empty := ''
	e.replace_and_mark_text_in_range(none, &empty, Range{0, 0})!
	assert e.snapshot.text == 'ad eh'
	assert e.selections[0].start == 1
	assert e.selections[1].start == 4
	assert e.marked_ranges == none
}

fn test_format_detach_failure_logs_and_continues_completion() {
	reset_fixture()
	fixture.format_ticket = true
	fixture.detach_fails = true
	mut e := editor('', [0], Language{})
	value := 'x'
	e.handle_input(&value)!
	assert e.snapshot.text == 'x'
	assert fixture.cancelled == 1
	assert fixture.notices.any(it.kind == .log_error)
	assert fixture.notices.any(it.kind == .completion)
	assert fixture.notices.any(it.kind == .refresh_edit_prediction)
}

fn test_consecutive_linked_insertions_rebase_cached_ranges() {
	reset_fixture()
	mut e := editor('foo foo', [3], Language{})
	e.linked_edit_ranges = [LinkedRangeSet{ buffer_id: 1, base: Range{0, 3}, linked: [Range{4, 7}] }]
	first := 'X'
	second := 'Y'
	e.handle_input(&first)!
	assert e.snapshot.text == 'fooX fooX'
	e.handle_input(&second)!
	assert e.snapshot.text == 'fooXY fooXY'
	assert e.linked_edit_ranges[0].base == Range{0, 5}
	assert e.linked_edit_ranges[0].linked == [Range{6, 11}]
}

fn test_newest_cursor_uses_id_not_position_order() {
	reset_fixture()
	snapshot := fixture_snapshot('a😀z', Language{})
	selections := [Selection{ id: 9, start: 0, end: 0 }, Selection{ id: 1, start: 5, end: 5 }]
	mut e := new_editor(snapshot, selections, make_test_host())
	assert e.newest_selection_id == 9
	assert e.selected_text_range(false)?.range == Range{0, 0}
	e.selections = [Selection{ id: 2, start: 0, end: 0 }, Selection{ id: 1, start: 5, end: 5 }]
	assert e.newest().id == 2
	range := 'x'
	e.replay_insert_event(&range, Range{0, 0})!
	assert e.selections[0].id == 101
	assert e.selections[1].id == 102
	assert e.newest_selection_id == 102
}

fn reset_fixture() {
	history.clear()
	fixture = Fixture{}
}

fn mock_has_project(_ u64) bool { return !fixture.no_project }

fn mock_snippets(_ u64, query &SnippetQuery) ![]SnippetCandidate {
	if language := query.language {
		assert language == 'V'
	}
	return [SnippetCandidate{ name: 'first', body: 'wrong' },
		SnippetCandidate{ name: 'chosen', body: 'selected' }]
}

fn mock_parse_snippet(_ u64, body &string) !Snippet { return Snippet{ text: body.clone() } }

fn mock_insert_snippet(_ u64, e &Editor, _ &[]Range, snippet Snippet) !CommandResult {
	return CommandResult{ snapshot: fixture_snapshot(snippet.text.clone(), Language{}), selections: e.selections.clone(), newest_selection_id: e.newest().id }
}

fn test_named_snippets_match_locally_and_keep_error_policy() {
	reset_fixture()
	mut e := editor('', [0], Language{})
	chosen := InsertSnippet{ name: 'chosen', language: 'V' }
	e.try_insert_snippet_at_selections(&chosen)!
	assert e.snapshot.text == 'selected'
	missing := InsertSnippet{ name: 'absent' }
	mut caught := false
	e.try_insert_snippet_at_selections(&missing) or {
		caught = true
		assert err.msg() == 'snippet not found'
	}
	assert caught
	fixture.no_project = true
	caught = false
	e.try_insert_snippet_at_selections(&chosen) or {
		caught = true
		assert err.msg() == 'no project'
	}
	assert caught
	no_name := InsertSnippet{}
	caught = false
	e.try_insert_snippet_at_selections(&no_name) or {
		caught = true
		assert err.msg() == '`name` or `snippet` is required'
	}
	assert caught
	conflict := InsertSnippet{ snippet: 'body', name: 'chosen' }
	caught = false
	e.try_insert_snippet_at_selections(&conflict) or {
		caught = true
		assert err.msg() == '`snippet` is mutually exclusive with `language` and `name`'
	}
	assert caught
}
