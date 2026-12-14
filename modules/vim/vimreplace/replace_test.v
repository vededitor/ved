// vtest vflags: -ownership
module vimreplace

import sync.arc

struct Applied {
	start  int
	end    int
	length int
}

struct History {
	revision u64
	edits    []Applied
}

struct Change {
	start int
	end   int
	text  string
}

struct TestHost {
mut:
	newest_index  int = -1
	text          string
	selections    []Selection
	revision      u64
	history       []History
	highlights    []AnchorRange
	clipboard     []ClipboardEntry
	clip          bool = true
	begins        int
	ends          int
	block_indent  bool
	collapses     int
	expanded      Selection
	object_around bool
	motion_count  ?int
	motion_forced bool
	normal_text   string
	normal_calls  int
}

fn (mut host TestHost) begin_transaction() { host.begins++ }

fn (mut host TestHost) end_transaction() { host.ends++ }

fn (mut host TestHost) set_clip_at_line_ends(enabled bool) { host.clip = enabled }

fn (mut host TestHost) snapshot() !Snapshot {
	return Snapshot{ revision: host.revision, text: host.text.clone(), selections: host.selections.clone(), newest_index: host.newest_index }
}

fn map_offset(offset int, after bool, edits &[]Applied) int {
	mut shift := 0
	for edit in *edits {
		if edit.end < offset || (edit.end == offset && (edit.start != edit.end || after)) {
			shift += edit.length - edit.end + edit.start
		} else if edit.start < offset || (edit.start == offset && after) {
			return edit.start + shift + if after { edit.length } else { 0 }
		}
	}
	return offset + shift
}

fn (mut host TestHost) resolve(anchor Anchor, snapshot &Snapshot) int {
	mut offset := anchor.offset
	for i in 0 .. host.history.len {
		if host.history[i].revision >= anchor.revision && host.history[i].revision < snapshot.revision {
			offset = map_offset(offset, anchor.after, &host.history[i].edits)
		}
	}
	return offset
}

fn (mut host TestHost) next_column(snapshot &Snapshot, offset int) int {
	if offset >= snapshot.text.len || snapshot.text[offset] == `\n` { return offset }
	mut next := offset + 1
	for next < snapshot.text.len && (snapshot.text[next] & 0xc0) == 0x80 { next++ }
	return next
}

fn (mut host TestHost) wrapping_left(snapshot &Snapshot, offset int, count int) int {
	mut result := offset
	for _ in 0 .. count {
		if result == 0 { break }
		result--
		for result > 0 && (snapshot.text[result] & 0xc0) == 0x80 { result-- }
	}
	return result
}

fn (mut host TestHost) edit(edits []Edit, block_indent bool) ! {
	host.block_indent = block_indent
	snapshot := host.snapshot()!
	mut changes := []Change{}
	for i in 0 .. edits.len {
		changes << Change{host.resolve(edits[i].range.start, &snapshot), host.resolve(edits[i].range.end, &snapshot), edits[i].text_value()}
	}
	changes.sort_with_compare(fn (a &Change, b &Change) int { return a.start - b.start })
	mut out := ''.to_owned()
	mut previous := 0
	mut applied := []Applied{}
	for i in 0 .. changes.len {
		assert changes[i].start >= previous
		out += snapshot.text[previous..changes[i].start]
		out += changes[i].text
		previous = changes[i].end
		applied << Applied{changes[i].start, changes[i].end, changes[i].text.len}
	}
	out += snapshot.text[previous..]
	host.text = out
	host.history << History{host.revision, applied}
	host.revision++
	drop_owned(edits)
}

fn (mut host TestHost) select_anchor_ranges(ranges []AnchorRange) {
	snapshot := host.snapshot() or { panic(err) }
	mut selections := []Selection{}
	for range in ranges {
		start := host.resolve(range.start, &snapshot)
		end := host.resolve(range.end, &snapshot)
		selections << Selection{start, end, false}
	}
	host.selections = selections
}

fn (mut host TestHost) expand_object(snapshot &Snapshot, selection Selection, object Object, around bool) Selection {
	host.object_around = around
	return host.expanded
}

fn (mut host TestHost) expand_motion(snapshot &Snapshot, selection Selection, motion Motion, times ?int, forced bool) Selection {
	host.motion_count = times
	host.motion_forced = forced
	return host.expanded
}

fn (mut host TestHost) clear_background_highlights() ?[]AnchorRange {
	if host.highlights.len == 0 { return none }
	ranges := host.highlights.clone()
	host.highlights = []AnchorRange{}
	return ranges
}

fn (mut host TestHost) highlight_background(ranges []AnchorRange) { host.highlights = ranges }

fn (mut host TestHost) display_point(snapshot &Snapshot, offset int) DisplayPoint {
	mut row := 0
	mut start := 0
	for i in 0 .. offset {
		if snapshot.text[i] == `\n` {
			row++
			start = i + 1
		}
	}
	return DisplayPoint{row, offset - start}
}

fn (mut host TestHost) collapse_selections(position DisplayPoint) {
	host.collapses++
	mut row := 0
	mut start := 0
	for i, b in host.text {
		if row == position.row { break }
		if b == `\n` {
			row++
			start = i + 1
		}
	}
	mut end := start
	for end < host.text.len && host.text[end] != `\n` { end++ }
	offset := if start + position.column <= end { start + position.column } else { end }
	for i in 0 .. host.selections.len { host.selections[i] = Selection{offset, offset, false} }
}

fn (mut host TestHost) read_clipboard() []ClipboardEntry {
	mut entries := []ClipboardEntry{}
	for i in 0 .. host.clipboard.len {
		entries << ClipboardEntry{host.clipboard[i].kind, host.clipboard[i].text.clone()}
	}
	return entries
}

fn (mut host TestHost) normal_replace(text arc.Arc[string]) ! {
	mut owner := text
	host.normal_text = owner.get().clone()
	host.normal_calls++
	owner.drop()
}

fn range(snapshot &Snapshot, start int, end int) AnchorRange {
	return AnchorRange{before(snapshot, start), before(snapshot, end)}
}

fn test_register_dispatch_and_undo_guard() {
	assert register() == [Action.toggle_replace, .undo_replace]
	mut vim := Vim{ count: 3, forced_motion: true }
	mut host := TestHost{ text: 'abc'.to_owned(), selections: [Selection{0, 0, false}] }
	vim.dispatch(.undo_replace, mut host) or { panic(err) }
	assert vim.count == ?int(3) && vim.forced_motion
	vim.dispatch(.toggle_replace, mut host) or { panic(err) }
	assert vim.mode == .replace && vim.recording
}

fn test_unicode_replace_and_undo_retain_and_release_arc_payload() {
	mut vim := Vim{}
	mut host := TestHost{ text: 'αb'.to_owned(), selections: [Selection{0, 0, false}] }
	text := arc.new('X'.to_owned())
	weak := text.downgrade()
	vim.multi_replace(text, mut host) or { panic(err) }
	assert host.text == 'Xb' && host.selections == [Selection{1, 1, false}]
	assert vim.replacements[0].inverse == 'α' && host.block_indent
	assert weak.upgrade() == none
	vim.undo_replace(none, mut host) or { panic(err) }
	assert host.text == 'αb' && host.selections == [Selection{0, 0, false}]
	assert vim.replacements.len == 0 && host.clip
}

fn test_newline_inserts_instead_of_replacing_character() {
	mut vim := Vim{}
	mut host := TestHost{ text: 'ab'.to_owned(), selections: [Selection{0, 0, false}] }
	vim.multi_replace(arc.new('\n'.to_owned()), mut host) or { panic(err) }
	assert host.text == '\nab' && vim.replacements[0].inverse == ''
	vim.undo_replace(none, mut host) or { panic(err) }
	assert host.text == 'ab'
}

fn test_undo_without_matching_inverse_still_moves_selection() {
	mut vim := Vim{}
	mut host := TestHost{ text: 'abc'.to_owned(), selections: [Selection{3, 3, false}] }
	vim.undo_replace(2, mut host) or { panic(err) }
	assert host.text == 'abc' && host.selections == [Selection{1, 1, false}]
}

fn test_disjoint_exchange_swaps_and_collapses_at_new_range() {
	vim := Vim{}
	mut host := TestHost{ text: 'one two'.to_owned(), selections: [Selection{0, 0, false}] }
	snapshot := host.snapshot() or { panic(err) }
	vim.exchange_impl(range(&snapshot, 0, 3), &snapshot, mut host) or { panic(err) }
	assert host.highlights.len == 1
	vim.exchange_impl(range(&snapshot, 4, 7), &snapshot, mut host) or { panic(err) }
	assert host.text == 'two one' && host.selections == [Selection{4, 4, false}]
	assert host.highlights.len == 0
}

fn test_contained_exchange_replaces_outer_range_with_inner() {
	vim := Vim{}
	mut host := TestHost{ text: 'abcdef'.to_owned(), selections: [Selection{0, 0, false}] }
	snapshot := host.snapshot() or { panic(err) }
	vim.exchange_impl(range(&snapshot, 1, 3), &snapshot, mut host) or { panic(err) }
	vim.exchange_impl(range(&snapshot, 0, 6), &snapshot, mut host) or { panic(err) }
	assert host.text == 'bc' && host.collapses == 1
}

fn test_partial_overlap_and_touching_ranges_only_clear_highlight() {
	vim := Vim{}
	mut host := TestHost{ text: 'abcdef'.to_owned(), selections: [Selection{0, 0, false}] }
	snapshot := host.snapshot() or { panic(err) }
	vim.exchange_impl(range(&snapshot, 0, 3), &snapshot, mut host) or { panic(err) }
	vim.exchange_impl(range(&snapshot, 2, 5), &snapshot, mut host) or { panic(err) }
	assert host.text == 'abcdef' && host.collapses == 0 && host.highlights.len == 0
	vim.exchange_impl(range(&snapshot, 0, 1), &snapshot, mut host) or { panic(err) }
	vim.exchange_impl(range(&snapshot, 1, 2), &snapshot, mut host) or { panic(err) }
	assert host.text == 'abcdef' && host.collapses == 0
}

fn test_exchange_wrappers_forward_object_motion_and_visual_mode() {
	mut vim := Vim{ mode: .visual, recording: true }
	mut host := TestHost{ text: 'one two'.to_owned(), selections: [Selection{0, 3, false}], expanded: Selection{4, 7, false} }
	vim.exchange_visual(mut host) or { panic(err) }
	assert vim.mode == .normal
	vim.exchange_object(Object{ name: 'word' }, true, mut host) or { panic(err) }
	assert host.text == 'two one' && host.object_around && host.clip
	vim.exchange_motion(Motion{ name: 'right' }, 3, true, mut host) or { panic(err) }
	assert host.motion_count == ?int(3) && host.motion_forced
}

fn test_clipboard_uses_first_string_and_clear_exchange_clears_operator() {
	mut vim := Vim{}
	mut host := TestHost{
		text:       'abc'.to_owned()
		selections: [Selection{0, 0, false}]
		clipboard:  [
			ClipboardEntry{.other, ''.to_owned()},
			ClipboardEntry{.text, 'first'.to_owned()},
			ClipboardEntry{.text, 'second'.to_owned()},
		]
	}
	vim.paste_replace(mut host) or { panic(err) }
	assert host.normal_text == 'first' && host.normal_calls == 1 && vim.operator_pushes == 1
	assert vim.operator == .replace
	vim.clear_exchange(mut host)
	assert vim.operator == .none && !vim.recording
}

fn test_visual_exchange_uses_newest_selection_index() {
	mut vim := Vim{ mode: .visual }
	mut host := TestHost{ text: 'one two'.to_owned(), selections: [
		Selection{0, 3, false},
		Selection{4, 7, false},
	], newest_index: 0 }
	vim.exchange_visual(mut host) or { panic(err) }
	assert host.highlights[0].start.offset == 0
	assert host.highlights[0].end.offset == 3
}

fn test_exchange_preserves_pre_edit_display_position_after_line_changes() {
	vim := Vim{}
	mut host := TestHost{ text: 'a\nb X'.to_owned(), selections: [Selection{0, 0, false}] }
	snapshot := host.snapshot() or { panic(err) }
	vim.exchange_impl(range(&snapshot, 0, 3), &snapshot, mut host) or { panic(err) }
	vim.exchange_impl(range(&snapshot, 4, 5), &snapshot, mut host) or { panic(err) }
	assert host.text == 'X a\nb'
	// The old new-range start was row 1 column 2, clipped to the new row end.
	assert host.selections[0] == Selection{5, 5, false}
}
