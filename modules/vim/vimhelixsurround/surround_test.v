// vtest vflags: -ownership
module vimhelixsurround

struct Applied {
	range  Range
	length int
}

struct TestHost {
	read_only     bool
	marker        ?Range
	syntax        ?DelimiterRange
	alias_offsets bool
mut:
	text              string
	selections        []Selection
	result            []Range
	applied           []Applied
	edit_texts        []string
	clip              bool = true
	begins            int
	ends              int
	syntax_calls      int
	anchor_selections int
}

fn (mut host TestHost) begin_transaction() { host.begins++ }

fn (mut host TestHost) end_transaction() { host.ends++ }

fn (mut host TestHost) set_clip_at_line_ends(enabled bool) { host.clip = enabled }

fn (mut host TestHost) snapshot() !Snapshot {
	return Snapshot{
		selections:    host.selections.clone()
		continuous:    !host.alias_offsets
		source_points: if host.alias_offsets {
			{
				0: SourcePoint{7, 0}
				1: SourcePoint{7, 0}
			}
		} else {
			map[int]SourcePoint{}
		}
	}
}

fn (mut host TestHost) edit(edits []Edit) ! {
	host.applied = []Applied{}
	host.edit_texts = []string{}
	if host.read_only { return }
	mut out := ''.to_owned()
	mut previous := 0
	for i in 0 .. edits.len {
		edit := &edits[i]
		assert edit.range.start >= previous
		out += host.text[previous..edit.range.start]
		out += edit.text
		previous = edit.range.end
		host.applied << Applied{edit.range, edit.text.len}
		host.edit_texts << edit.text.clone()
	}
	out += host.text[previous..]
	host.text = out
}

fn (mut host TestHost) resolve(anchor Anchor) int {
	if host.alias_offsets { return if anchor.after { 4 } else { 0 } }
	mut shift := 0
	for edit in host.applied {
		if edit.range.end < anchor.offset || (edit.range.end == anchor.offset && (edit.range.start != edit.range.end || anchor.after)) {
			shift += edit.length - edit.range.end + edit.range.start
		} else if edit.range.start < anchor.offset || (edit.range.start == anchor.offset && anchor.after) {
			return edit.range.start + shift + if anchor.after { edit.length } else { 0 }
		}
	}
	return anchor.offset + shift
}

fn (mut host TestHost) select_ranges(ranges []Range) { host.result = ranges }

fn (mut host TestHost) select_anchor_ranges(ranges []AnchorRange) {
	host.anchor_selections++
	mut result := []Range{}
	for range in ranges { result << Range{host.resolve(range.start), host.resolve(range.end)} }
	host.result = result
}

fn (mut host TestHost) bracket_pair_for_str_helix(text &string) Pair {
	if pair := host.surround_pair_for_char_helix(text.runes()[0]) {
		return Pair{pair.open.str(), pair.close.str()}
	}
	return Pair{text.clone(), text.clone()}
}

fn (mut host TestHost) surround_pair_for_char_helix(character rune) ?CharPair {
	return match character {
		`m` { none }
		`(`, `)` { CharPair{`(`, `)`} }
		`[`, `]` { CharPair{`[`, `]`} }
		else { CharPair{character, character} }
	}
}

fn (mut host TestHost) surrounding_markers(snapshot &Snapshot, cursor int, open rune, close rune) ?Range {
	return host.marker
}

fn (mut host TestHost) innermost_surrounding_pair(snapshot &Snapshot, range Range) ?DelimiterRange {
	host.syntax_calls++
	return host.syntax
}

fn (mut host TestHost) right(snapshot &Snapshot, cursor int) int {
	if cursor >= host.text.len { return host.text.len }
	mut next := cursor + 1
	for next < host.text.len && (host.text[next] & 0xc0) == 0x80 { next++ }
	return next
}

fn (mut host TestHost) left(snapshot &Snapshot, cursor int) int {
	if cursor == 0 { return 0 }
	mut previous := cursor - 1
	for previous > 0 && (host.text[previous] & 0xc0) == 0x80 { previous-- }
	return previous
}

fn test_add_touching_selections_stable_order_and_inclusive_ranges() {
	mut host := TestHost{
		text:       'ab'.to_owned()
		selections: [Selection{0, 1, false}, Selection{1, 2, false}]
	}
	mut vim := Vim{}
	text := '('
	vim.helix_surround_add(&text, mut host) or { panic(err) }
	assert host.text == '(a)(b)'
	assert host.edit_texts == ['(', ')', '(', ')']
	assert host.result == [Range{0, 3}, Range{3, 6}]
	assert host.clip && host.begins == 1 && host.ends == 1
	assert !vim.recording && vim.stopped_recordings == 1
}

fn test_add_reversed_and_empty_selections_keep_direction() {
	mut host := TestHost{
		text:       'ab'.to_owned()
		selections: [Selection{0, 1, true}, Selection{2, 2, false}]
	}
	mut vim := Vim{}
	text := '['
	vim.helix_surround_add(&text, mut host) or { panic(err) }
	assert host.text == '[a]b[]'
	assert host.result == [Range{3, 0}, Range{4, 6}]
}

fn test_read_only_edges_do_not_move_over_uninserted_bytes() {
	mut host := TestHost{ text: 'abc'.to_owned(), selections: [Selection{0, 3, false}], read_only: true }
	mut vim := Vim{}
	text := '('
	vim.helix_surround_add(&text, mut host) or { panic(err) }
	assert host.text == 'abc' && host.result == [Range{0, 3}]
}

fn test_source_aliases_share_requested_lengths() {
	mut host := TestHost{
		text:          'x'.to_owned()
		selections:    [Selection{0, 0, false}, Selection{1, 1, false}]
		alias_offsets: true
	}
	mut vim := Vim{}
	text := '('
	vim.helix_surround_add(&text, mut host) or { panic(err) }
	assert host.result == [Range{0, 2}, Range{2, 4}]
}

fn test_replace_preserves_anchor_direction_and_uses_cursor_before_forward_head() {
	mut host := TestHost{ text: '(abc)'.to_owned(), selections: [Selection{1, 4, true}], marker: Range{0, 5} }
	mut vim := Vim{}
	vim.helix_surround_replace(`(`, `[`, mut host) or { panic(err) }
	assert host.text == '[abc]'
	assert host.result == [Range{4, 1}] && host.anchor_selections == 1
	snapshot := Snapshot{}
	assert selection_cursor(&snapshot, Selection{1, 4, false}, mut host) == 3
	assert selection_cursor(&snapshot, Selection{1, 4, true}, mut host) == 1
}

fn test_delete_syntax_pair_and_preserve_selection() {
	mut host := TestHost{ text: '(abc)'.to_owned(), selections: [Selection{1, 4, false}], syntax: DelimiterRange{Range{0, 1}, Range{4, 5}} }
	mut vim := Vim{}
	vim.helix_surround_delete(`m`, mut host) or { panic(err) }
	assert host.text == 'abc'
	assert host.result == [Range{0, 3}] && host.syntax_calls == 1
}

fn test_marker_search_must_contain_cursor_and_counts_utf8_delimiters() {
	snapshot := Snapshot{}
	mut host := TestHost{ text: 'éabé'.to_owned(), marker: Range{0, 6} }
	pair := surrounding_pair_ranges(&snapshot, 2, `é`, mut host) or { panic('pair missing') }
	assert pair == DelimiterRange{Range{0, 2}, Range{4, 6}}
	assert surrounding_markers_containing_cursor(&snapshot, 8, `é`, `é`, mut host) == none
}

fn test_biased_endpoint_offsets_at_excerpt_boundary() {
	snapshot := Snapshot{ left_offsets: {
		5: 4
		6: 5
	}, right_offsets: {
		5: 6
	} }
	mut host := TestHost{ text: '(ab)'.to_owned(), marker: Range{0, 5} }
	pair := surrounding_pair_ranges(&snapshot, 6, `(`, mut host) or { panic('biased endpoint excluded cursor') }
	assert pair == DelimiterRange{Range{0, 1}, Range{3, 4}}
	anchors := preserved_selection_anchors(&snapshot, Selection{5, 6, false})
	assert anchors.start.offset == 4 && anchors.end.offset == 5
}
