// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module vimsurround

import sync.arc

fn C.malloc(usize) voidptr
fn C.free(voidptr)

struct BufferText {
mut:
	text string
}

struct Delta {
	version u64
	start   int
	end     int
	length  int
}

__global (
	buffer_state      BufferText
	selected          []Selection
	object_ranges     map[u64]DisplayRange
	marker_ranges     map[rune]DisplayRange
	snapshot_texts    map[u64]string
	snapshot_versions map[u64]u64
	snapshot_serial   u64
	version           u64
	deltas            []Delta
	last_edits        []Edit
	events            []string
	count_value       ?uint
	forced_value      ?ForcedMotion
	motion_result     ?DisplayRange
	first_point       DisplayPoint
	last_point        DisplayPoint
	right_point       DisplayPoint
	editor_releases   int
	motion_releases   int
	snapshot_releases int
	layout_releases   int
	native_payloads   map[u64]voidptr
)

fn allocate_native(kind u64, id u64) {
	key := (kind << 56) | id
	assert key !in native_payloads
	unsafe {
		mut payload := &u64(C.malloc(usize(2 * sizeof(u64))))
		assert payload != nil
		payload[0] = key
		payload[1] = ~key
		native_payloads[key] = voidptr(payload)
	}
}

fn assert_native_alive(kind u64, id u64) {
	key := (kind << 56) | id
	raw := native_payloads[key] or { panic('native owner was already released: ${key}') }
	unsafe {
		payload := &u64(raw)
		assert payload[0] == key && payload[1] == ~key
	}
}

fn release_native(kind u64, id u64) {
	key := (kind << 56) | id
	assert_native_alive(kind, id)
	raw := native_payloads[key] or { panic('missing native payload') }
	native_payloads.delete(key)
	unsafe { C.free(raw) }
}

fn reset_fixture(text string, selections []Selection) {
	// An expired editor or a completed operation must release real native
	// storage, including captured motions, layouts and snapshot allocations.
	assert native_payloads.len == 0
	buffer_state.text = text.clone()
	selected = selections.clone()
	object_ranges = map[u64]DisplayRange{}
	marker_ranges = map[rune]DisplayRange{}
	snapshot_texts = map[u64]string{}
	snapshot_versions = map[u64]u64{}
	snapshot_serial = 0
	version = 0
	deltas = []Delta{}
	last_edits = []Edit{}
	events = []string{}
	count_value = none
	forced_value = none
	motion_result = none
	first_point = DisplayPoint{}
	last_point = DisplayPoint{}
	right_point = DisplayPoint{}
	editor_releases = 0
	motion_releases = 0
	snapshot_releases = 0
	layout_releases = 0
}

fn replace_text(mut destination BufferText, text &string) { destination.text = text.clone() }

fn point_in(text &string, offset int) DisplayPoint {
	assert offset >= 0 && offset <= text.len
	mut row := u32(0)
	mut column := u32(0)
	for byte in (*text)[..offset] {
		if byte == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return DisplayPoint{ row: row, column: column }
}

fn offset_in(text &string, point DisplayPoint) int {
	mut row := u32(0)
	mut start := 0
	for i, byte in *text {
		if row == point.row { break }
		if byte == `\n` {
			row++
			start = i + 1
		}
	}
	assert row == point.row
	return start + int(point.column)
}

fn selection_at(id u64, start int, end int) Selection {
	return Selection{ id: id, start: point_in(&buffer_state.text, start), end: point_in(&buffer_state.text, end) }
}

fn range_at(start int, end int) DisplayRange {
	return DisplayRange{ start: point_in(&buffer_state.text, start), end: point_in(&buffer_state.text, end) }
}

fn map_offset(offset int, bias Bias, batch &[]Delta) int {
	mut shift := 0
	for delta in *batch {
		if offset < delta.start { break }
		if offset == delta.start && bias == .left { return delta.start + shift }
		if delta.start == delta.end && offset == delta.start {
			shift += delta.length
			continue
		}
		if offset <= delta.end {
			return delta.start + shift + if bias == .right { delta.length } else { 0 }
		}
		shift += delta.length - (delta.end - delta.start)
	}
	return offset + shift
}

fn resolve_anchor(anchor Anchor) int {
	mut offset := anchor.offset
	mut next := anchor.version + 1
	for next <= version {
		batch := deltas.filter(it.version == next)
		offset = map_offset(offset, anchor.bias, &batch)
		next++
	}
	return offset
}

fn begin_fixture(_ u64) { events << 'begin' }

fn end_fixture(_ u64) { events << 'end' }

fn clip_fixture(_ u64, clip bool) { events << 'clip:${clip}' }

fn stop_fixture(_ u64) { events << 'stop' }

fn count_fixture(_ u64) ?uint {
	result := count_value
	count_value = none
	events << 'count'
	return result
}

fn forced_fixture(_ u64) ?ForcedMotion {
	result := forced_value
	forced_value = none
	events << 'forced'
	return result
}

fn mode_fixture(_ u64, mode Mode, preserve bool) {
	assert !preserve
	events << 'mode:${mode}'
}

fn release_editor(id u64) {
	release_native(1, id)
	editor_releases++
}

fn release_motion(id u64) {
	release_native(2, id)
	motion_releases++
}

fn release_layout(id u64) {
	release_native(3, id)
	layout_releases++
}

fn release_snapshot(id u64) {
	release_native(4, id)
	snapshot_releases++
	snapshot_texts.delete(id)
	snapshot_versions.delete(id)
}

fn layout_fixture(_ u64) LayoutDetails {
	events << 'layout'
	allocate_native(3, 77)
	return LayoutDetails{ id: 77, release: release_layout }
}

fn snapshot_fixture(_ u64) DisplaySnapshot {
	snapshot_serial++
	id := snapshot_serial
	allocate_native(4, id)
	snapshot_texts[id] = buffer_state.text.clone()
	snapshot_versions[id] = version
	return DisplaySnapshot{
		id:       id
		text:     buffer_state.text.clone()
		services: SnapshotServices{
			to_offset:            offset_fixture
			anchor_before:        anchor_fixture
			anchor_to_offset:     anchor_offset_fixture
			anchor_bias_left:     bias_fixture
			object_range:         object_fixture
			object_is_multiline:  multiline_fixture
			motion_range:         motion_fixture
			first_non_whitespace: first_fixture
			last_non_whitespace:  last_fixture
			saturating_right:     right_fixture
			surrounding_markers:  markers_fixture
			release:              release_snapshot
		}
	}
}

fn offset_fixture(id u64, point DisplayPoint, _ Bias) int {
	text := snapshot_texts[id].clone()
	return offset_in(&text, point)
}

fn anchor_fixture(id u64, offset int) Anchor {
	return Anchor{ buffer_id: 1, version: snapshot_versions[id], offset: offset, bias: .left }
}

fn anchor_offset_fixture(_ u64, anchor Anchor) int { return resolve_anchor(anchor) }

fn bias_fixture(_ u64, anchor Anchor) Anchor {
	return Anchor{ buffer_id: anchor.buffer_id, version: anchor.version, offset: anchor.offset, bias: .left }
}

fn object_fixture(_ u64, object Object, selection Selection, around bool, count ?uint) ?DisplayRange {
	assert count == none
	events << 'object:${object.kind}:${selection.id}:${around}'
	if range := object_ranges[selection.id] { return range }
	return none
}

fn multiline_fixture(object Object) bool {
	return object.kind !in [.quotes, .back_quotes, .double_quotes, .vertical_bars]
}

fn motion_fixture(_ u64, motion &Motion, _ Selection, count ?uint, layout &LayoutDetails, forced ?ForcedMotion) ?DisplayRange {
	assert motion.native.get().id == 33 && layout.id == 77
	assert_native_alive(2, motion.native.get().id)
	assert_native_alive(3, layout.id)
	assert count == ?uint(3)
	if force := forced {
		assert force.id == 4
	} else {
		assert false
	}
	events << 'motion'
	return motion_result
}

fn first_fixture(_ u64, display_lines bool, _ DisplayPoint) DisplayPoint {
	assert !display_lines
	events << 'first'
	return first_point
}

fn last_fixture(_ u64, _ DisplayPoint, count uint) DisplayPoint {
	assert count == 1
	events << 'last'
	return last_point
}

fn right_fixture(_ u64, _ DisplayPoint) DisplayPoint {
	events << 'right'
	return right_point
}

fn markers_fixture(_ u64, _ DisplayPoint, around bool, next bool, open rune, _ rune) ?DisplayRange {
	assert around && !next
	if range := marker_ranges[open] { return range }
	return none
}

fn selections_fixture(_ u64, _ &DisplaySnapshot, adjusted bool) []Selection {
	events << 'selections:${adjusted}'
	return selected.clone()
}

fn disjoint_fixture(_ u64) []AnchorSelection {
	mut result := []AnchorSelection{}
	for selection in selected {
		result << AnchorSelection{ start: Anchor{ version: version, offset: offset_in(&buffer_state.text, selection.start), bias: .right }, end: Anchor{ version: version, offset: offset_in(&buffer_state.text, selection.end), bias: .right } }
	}
	return result
}

fn install_ranges(ranges &[]OffsetRange) {
	mut output := []Selection{}
	for i, range in *ranges {
		id := if i < selected.len { selected[i].id } else { u64(i + 1) }
		output << Selection{ id: id, start: point_in(&buffer_state.text, range.start), end: point_in(&buffer_state.text, range.end) }
	}
	selected = output.clone()
}

fn select_ranges_fixture(_ u64, ranges []OffsetRange) {
	events << 'select offsets'
	install_ranges(&ranges)
}

fn select_anchors_fixture(_ u64, ranges []AnchorRange) {
	events << 'select anchors'
	mut offsets := []OffsetRange{}
	for range in ranges {
		offsets << OffsetRange{ start: resolve_anchor(range.start), end: resolve_anchor(range.end) }
	}
	install_ranges(&offsets)
}

fn edit_fixture(_ u64, edits []Edit) {
	events << 'edit'
	mut sorted := []Edit{}
	last_edits.clear()
	for edit in edits {
		sorted << Edit{ range: edit.range, text: edit.text.clone(), order: edit.order }
		last_edits << Edit{ range: edit.range, text: edit.text.clone(), order: edit.order }
	}
	sort_edits(mut sorted)
	mut result := ''
	mut at := 0
	mut batch := []Delta{}
	version++
	for edit in sorted {
		assert edit.range.start >= at && edit.range.end <= buffer_state.text.len
		result += buffer_state.text[at..edit.range.start] + edit.text
		at = edit.range.end
		batch << Delta{ version: version, start: edit.range.start, end: edit.range.end, length: edit.text.len }
	}
	result += buffer_state.text[at..]
	mut ranges := []OffsetRange{}
	for selection in selected {
		start := offset_in(&buffer_state.text, selection.start)
		end := offset_in(&buffer_state.text, selection.end)
		ranges << OffsetRange{ start: map_offset(start, .left, &batch), end: map_offset(end, .left, &batch) }
	}
	for delta in batch { deltas << delta }
	buffer_state.text = result.clone()
	install_ranges(&ranges)
}

fn editor_fixture() arc.Arc[Editor] {
	allocate_native(1, 1)
	return arc.new(Editor{
		id:       1
		services: EditorServices{
			begin_transaction:     begin_fixture
			end_transaction:       end_fixture
			set_clip_at_line_ends: clip_fixture
			text_layout_details:   layout_fixture
			display_snapshot:      snapshot_fixture
			selections:            selections_fixture
			disjoint_anchors:      disjoint_fixture
			edit:                  edit_fixture
			select_ranges:         select_ranges_fixture
			select_anchor_ranges:  select_anchors_fixture
			release:               release_editor
		}
	})
}

fn vim_fixture(editor &arc.Arc[Editor], mode Mode) Vim {
	return Vim{ editor: editor.downgrade(), mode: mode, services: VimServices{ stop_recording: stop_fixture, take_count: count_fixture, take_forced_motion: forced_fixture, switch_mode: mode_fixture } }
}

fn test_pairs_aliases_multichar_fallback_and_helix_semantics() {
	for pair in surround_pairs {
		assert literal_surround_pair(pair.open) == ?SurroundPair(pair)
		assert literal_surround_pair(pair.close) == ?SurroundPair(pair)
		object := pair.to_object() or { panic('known pair') }
		assert object_to_surround_pair(object) == ?SurroundPair(pair)
	}
	assert bracket_pairs.len == 4 && quote_pairs.len == 3
	assert surround_pair_for_char_vim(`m`) == none && surround_pair_for_char_vim(`x`) == none
	assert surround_pair_for_char_vim(`b`) == ?SurroundPair(new(`(`, `)`))
	assert surround_pair_for_char_helix(`b`) == ?SurroundPair(new(`b`, `b`))
	assert surround_pair_for_char_helix(`m`) == none
	unknown := '日本'
	empty := ''
	alias := 'b'
	multi := 'bxx'
	vim_pair := bracket_pair_for_str_vim(&unknown)
	helix_pair := bracket_pair_for_str_helix(&unknown)
	assert vim_pair.start == unknown && vim_pair.end == unknown
	assert helix_pair.start == '日' && helix_pair.end == '日'
	assert bracket_pair_for_str_vim(&empty).start == ''
	assert surround_alias(&alias) == ')' && surround_alias(&multi) == 'bxx'
	assert new(`x`, `x`).to_object() == none
}

fn test_add_selection_spacing_alias_and_owned_input_release() {
	reset_fixture('word'.to_owned(), []Selection{})
	selected << selection_at(1, 0, 4)
	mut editor := editor_fixture()
	mut vim := vim_fixture(&editor, .visual)
	text := arc.new('('.to_owned())
	weak := text.downgrade()
	vim.add_surrounds(text, SelectionTarget{})
	assert weak.upgrade() == none
	assert buffer_state.text == '( word )' && selected[0].start.column == 0
	assert vim.mode == .normal && events.last() == 'mode:normal'
	assert events.index('end') < events.index('mode:normal')
	assert layout_releases == 1 && snapshot_releases == 1
	assert editor.strong_count() == 1
	editor.drop()
	assert editor_releases == 1
	reset_fixture('x'.to_owned(), []Selection{})
	selected << selection_at(1, 0, 1)
	mut next_editor := editor_fixture()
	mut next := vim_fixture(&next_editor, .normal)
	next.add_surrounds(arc.new('b'.to_owned()), SelectionTarget{})
	assert buffer_state.text == '(x)'
	next_editor.drop()
}

fn test_add_visual_line_visual_block_and_missing_object_range() {
	reset_fixture('a\nb'.to_owned(), []Selection{})
	selected << selection_at(1, 0, 3)
	mut editor := editor_fixture()
	mut vim := vim_fixture(&editor, .visual_line)
	vim.add_surrounds(arc.new('['.to_owned()), SelectionTarget{})
	assert buffer_state.text == '[\na\nb\n]'
	editor.drop()
	reset_fixture('a b'.to_owned(), []Selection{})
	selected << selection_at(1, 0, 1)
	selected << selection_at(2, 2, 3)
	object_ranges[1] = range_at(0, 1)
	mut block_editor := editor_fixture()
	mut block := vim_fixture(&block_editor, .visual_block)
	block.add_surrounds(arc.new(')'.to_owned()), ObjectTarget{ object: Object{ kind: .word }, around: true })
	assert buffer_state.text == '(a) b' && selected.len == 1
	assert events.contains('object:word:2:true')
	block_editor.drop()
}

fn test_current_line_motion_trims_newline_and_retains_owned_motion() {
	reset_fixture('  abc  \n'.to_owned(), []Selection{})
	selected << selection_at(1, 0, 0)
	motion_result = range_at(0, 8)
	first_point = point_in(&buffer_state.text, 2)
	last_point = point_in(&buffer_state.text, 4)
	right_point = point_in(&buffer_state.text, 5)
	count_value = uint(3)
	forced_value = ForcedMotion{ id: 4 }
	mut editor := editor_fixture()
	mut vim := vim_fixture(&editor, .normal)
	allocate_native(2, 33)
	motion_owner := arc.new(NativeMotion{ id: 33, release: release_motion })
	weak := motion_owner.downgrade()
	vim.add_surrounds(arc.new(')'.to_owned()), MotionTarget{ motion: Motion{ kind: .current_line, native: motion_owner } })
	assert buffer_state.text == '  (abc)  \n'
	assert weak.upgrade() == none && motion_releases == 1
	assert count_value == none && forced_value == none
	assert events.contains('first') && events.contains('last') && events.contains('right')
	editor.drop()
}

fn test_delete_filters_single_line_objects_and_removes_only_one_space() {
	reset_fixture('(  x  )'.to_owned(), []Selection{})
	selected << selection_at(1, 3, 3)
	object_ranges[1] = range_at(0, 7)
	mut editor := editor_fixture()
	mut vim := vim_fixture(&editor, .normal)
	vim.delete_surrounds(arc.new('('.to_owned()))
	assert buffer_state.text == ' x ' && selected[0].start.column == 0
	assert events.index('select offsets') < events.index('edit')
	assert events.contains('selections:false')
	editor.drop()
	reset_fixture('first\n"second"'.to_owned(), []Selection{})
	selected << selection_at(1, 0, 0)
	object_ranges[1] = range_at(6, 14)
	mut other_editor := editor_fixture()
	mut other := vim_fixture(&other_editor, .normal)
	other.delete_surrounds(arc.new('"'.to_owned()))
	assert buffer_state.text == 'first\n"second"' && last_edits.len == 0
	other_editor.drop()
}

fn test_prepare_quote_anchors_survive_cursor_move_and_deduplicate_changes() {
	reset_fixture("I'm 'good'".to_owned(), []Selection{})
	selected << selection_at(1, 7, 7)
	selected << selection_at(2, 8, 8)
	object_ranges[1] = range_at(4, 10)
	object_ranges[2] = range_at(4, 10)
	mut editor := editor_fixture()
	mut vim := vim_fixture(&editor, .normal)
	anchors := vim.prepare_and_move_to_valid_bracket_pair(Object{ kind: .quotes })
	assert anchors.len == 2 && selected[0].start.column == 4 && selected[1].start.column == 4
	// A second search would choose the apostrophe in I'm. Removing the native
	// ranges proves change consumes the previously captured anchors instead.
	object_ranges.clear()
	vim.change_surrounds(arc.new(')'.to_owned()), Object{ kind: .quotes }, true, anchors)
	assert buffer_state.text == "I'm (good)" && last_edits.len == 2
	assert selected.len == 2 && selected[0].start.column == 4
	editor.drop()
}

fn test_change_space_preservation_trimming_and_no_crossing_in_empty_pair() {
	reset_fixture('(  x  )'.to_owned(), []Selection{})
	selected << selection_at(1, 0, 0)
	mut editor := editor_fixture()
	mut vim := vim_fixture(&editor, .normal)
	anchors := [?BracketAnchors(BracketAnchors{ open: Anchor{ offset: 0 }, close: Anchor{ offset: 6 } })]
	vim.change_surrounds(arc.new('['.to_owned()), Object{ kind: .parentheses }, true, anchors)
	assert buffer_state.text == '[ x ]'
	editor.drop()
	reset_fixture('(  x  )'.to_owned(), []Selection{})
	selected << selection_at(1, 0, 0)
	mut preserved_editor := editor_fixture()
	mut preserved := vim_fixture(&preserved_editor, .normal)
	preserved.change_surrounds(arc.new(']'.to_owned()), Object{ kind: .parentheses }, false, [?BracketAnchors(BracketAnchors{ open: Anchor{ offset: 0 }, close: Anchor{ offset: 6 } })])
	assert buffer_state.text == '[  x  ]'
	preserved_editor.drop()
	reset_fixture('(   )'.to_owned(), []Selection{})
	selected << selection_at(1, 0, 0)
	mut empty_editor := editor_fixture()
	mut empty := vim_fixture(&empty_editor, .normal)
	empty.change_surrounds(arc.new(']'.to_owned()), Object{ kind: .parentheses }, true, [?BracketAnchors(BracketAnchors{ open: Anchor{ offset: 0 }, close: Anchor{ offset: 4 } })])
	assert buffer_state.text == '[]'
	assert last_edits[0].range.end <= last_edits[1].range.start
	empty_editor.drop()
}

fn test_any_pair_smallest_containing_primary_selection_and_stable_ties() {
	reset_fixture('({x})'.to_owned(), []Selection{})
	selected << selection_at(1, 2, 2)
	selected << selection_at(2, 0, 0)
	marker_ranges[`(`] = range_at(0, 5)
	marker_ranges[`{`] = range_at(1, 4)
	marker_ranges[`[`] = range_at(1, 4)
	mut editor := editor_fixture()
	vim := vim_fixture(&editor, .normal)
	pair := vim.object_to_bracket_pair(Object{ kind: .any_brackets }) or { panic('pair') }
	assert pair.start == '['
	marker_ranges.clear()
	marker_ranges[`(`] = range_at(3, 5)
	assert vim.any_pair(&bracket_pairs) == none
	editor.drop()
}

fn test_mini_pair_uses_first_literal_character_and_prepare_retains_none_entries() {
	reset_fixture('"ok" x'.to_owned(), []Selection{})
	selected << selection_at(1, 1, 1)
	selected << selection_at(2, 5, 5)
	object_ranges[1] = range_at(0, 4)
	mut editor := editor_fixture()
	mut vim := vim_fixture(&editor, .normal)
	pair := vim.mini_pair(Object{ kind: .mini_quotes }) or { panic('pair') }
	assert pair.start == '"'
	anchors := vim.prepare_and_move_to_valid_bracket_pair(Object{ kind: .double_quotes })
	assert anchors.len == 2 && anchors[0] != none && anchors[1] == none
	assert selected[1].start.column == 5
	object_ranges.clear()
	assert vim.prepare_and_move_to_valid_bracket_pair(Object{ kind: .double_quotes }).len == 0
	editor.drop()
}

fn test_same_offset_insert_order_and_expired_editor_branch() {
	reset_fixture(''.to_owned(), [Selection{ id: 1 }])
	mut editor := editor_fixture()
	mut vim := vim_fixture(&editor, .normal)
	vim.add_surrounds(arc.new(')'.to_owned()), SelectionTarget{})
	assert buffer_state.text == '()' && last_edits.len == 2
	editor.drop()
	assert editor_releases == 1
	events.clear()
	text := arc.new('['.to_owned())
	weak := text.downgrade()
	vim.add_surrounds(text, SelectionTarget{})
	assert weak.upgrade() == none && buffer_state.text == '()'
	assert events == ['stop', 'count', 'forced', 'mode:normal']
	assert vim.any_pair(&bracket_pairs) == none
}

fn test_expired_editor_releases_owned_motion_capture_without_native_calls() {
	reset_fixture('word'.to_owned(), []Selection{})
	mut editor := editor_fixture()
	mut vim := vim_fixture(&editor, .normal)
	editor.drop()
	allocate_native(2, 33)
	motion := arc.new(NativeMotion{ id: 33, release: release_motion })
	weak_motion := motion.downgrade()
	text := arc.new('('.to_owned())
	weak_text := text.downgrade()
	vim.add_surrounds(text, MotionTarget{ motion: Motion{ kind: .current_line, native: motion } })
	assert weak_motion.upgrade() == none && weak_text.upgrade() == none
	assert motion_releases == 1 && editor_releases == 1
	assert layout_releases == 0 && snapshot_releases == 0
	assert native_payloads.len == 0
	assert events == ['stop', 'count', 'forced', 'mode:normal']
}

fn test_missing_motion_range_releases_captures_layout_and_snapshot() {
	reset_fixture('word'.to_owned(), [Selection{ id: 1 }])
	count_value = uint(3)
	forced_value = ForcedMotion{ id: 4 }
	mut editor := editor_fixture()
	mut vim := vim_fixture(&editor, .normal)
	allocate_native(2, 33)
	motion := arc.new(NativeMotion{ id: 33, release: release_motion })
	weak_motion := motion.downgrade()
	vim.add_surrounds(arc.new(')'.to_owned()), MotionTarget{ motion: Motion{ kind: .current_line, native: motion } })
	assert buffer_state.text == 'word' && last_edits.len == 0
	assert weak_motion.upgrade() == none && motion_releases == 1
	assert layout_releases == 1 && snapshot_releases == 1
	assert editor.strong_count() == 1
	editor.drop()
	assert native_payloads.len == 0
}
