// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed surrounds.rs, revision
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module vimsurround

import sync.arc

pub fn (mut vim Vim) add_surrounds(text arc.Arc[string], target SurroundsType) {
	mut text_owner := text
	defer { text_owner.drop() }
	target_owner := TargetOwner{ values: [target] }
	defer { drop_owned(target_owner) }
	text_value := text_owner.get()
	vim.services.stop_recording(vim.id)
	count := vim.services.take_count(vim.id)
	forced_motion := vim.services.take_forced_motion(vim.id)
	mode := vim.mode
	if owner := vim.editor.upgrade() {
		mut editor := owner
		id := editor.get().id
		services := editor.get().services
		layout := services.text_layout_details(id)
		services.begin_transaction(id)
		services.set_clip_at_line_ends(id, false)
		pair := bracket_pair_for_str_vim(text_value)
		surround := pair.end != surround_alias(text_value)
		display := services.display_snapshot(id)
		selections := services.selections(id, &display, true)
		mut edits := []Edit{}
		mut anchors := []AnchorRange{}
		for selection in selections {
			range := target_range(&target_owner.values[0], &display, selection, count, &layout, forced_motion)
			if selected_range := range {
				start := display.services.to_offset(display.id, selected_range.start, .right)
				end := display.services.to_offset(display.id, selected_range.end, .left)
				start_text := if mode == .visual_line {
					pair.start + '\n'
				} else {
					pair.start + if surround { ' ' } else { '' }
				}
				end_text := if mode == .visual_line {
					'\n' + pair.end
				} else {
					(if surround { ' ' } else { '' }) + pair.end
				}
				anchor := display.services.anchor_before(display.id, start)
				edits << Edit{ range: OffsetRange{ start: start, end: start }, text: start_text, order: edits.len }
				edits << Edit{ range: OffsetRange{ start: end, end: end }, text: end_text, order: edits.len }
				anchors << AnchorRange{ start: anchor, end: anchor }
			} else {
				start := display.services.to_offset(display.id, selection.head(), .left)
				anchor := display.services.anchor_before(display.id, start)
				anchors << AnchorRange{ start: anchor, end: anchor }
			}
		}
		services.edit(id, edits)
		services.set_clip_at_line_ends(id, true)
		if mode == .visual_block {
			mut first := []AnchorRange{}
			if anchors.len > 0 { first << anchors[0] }
			services.select_anchor_ranges(id, first)
		} else {
			services.select_anchor_ranges(id, anchors)
		}
		services.end_transaction(id)
		drop_owned(display)
		drop_owned(layout)
		editor.drop()
	}
	vim.services.switch_mode(vim.id, .normal, false)
	vim.mode = .normal
}

fn target_range(target &SurroundsType, display &DisplaySnapshot, selection Selection, count ?uint, layout &LayoutDetails, forced ?ForcedMotion) ?DisplayRange {
	match target {
		ObjectTarget {
			return display.services.object_range(display.id, target.object, selection, target.around, ?uint(none))
		}
		SelectionTarget { return selection.range() }
		MotionTarget {
			mut range := display.services.motion_range(display.id, &target.motion, selection, count, layout, forced) or { return none }
			// CurrentLine includes its newline and surrounding whitespace. Trim
			// both ends before adding the requested surround.
			if target.motion.kind == .current_line {
				range.start = display.services.first_non_whitespace(display.id, false, range.start)
				last := display.services.last_non_whitespace(display.id, range.end, 1)
				range.end = display.services.saturating_right(display.id, last)
			}
			return range
		}
	}
}

pub fn (mut vim Vim) delete_surrounds(text arc.Arc[string]) {
	mut text_owner := text
	defer { text_owner.drop() }
	text_value := text_owner.get()
	vim.services.stop_recording(vim.id)
	// Only legitimate surrounds can be removed.
	chars := text_value.runes()
	if chars.len == 0 { return }
	surround_pair := surround_pair_for_char_vim(chars[0]) or { return }
	object := surround_pair.to_object() or { return }
	pair := surround_pair.to_bracket_pair()
	surround := pair.end != *text_value
	mut editor := vim.editor.upgrade() or { return }
	defer { editor.drop() }
	id := editor.get().id
	services := editor.get().services
	services.begin_transaction(id)
	defer { services.end_transaction(id) }
	services.set_clip_at_line_ends(id, false)
	display := services.display_snapshot(id)
	defer { drop_owned(display) }
	selections := services.selections(id, &display, false)
	mut edits := []Edit{}
	mut anchors := []OffsetRange{}
	for selection in selections {
		start := display.services.to_offset(display.id, selection.start, .left)
		if range := display.services.object_range(display.id, object, selection, true, ?uint(none)) {
			// A single-line text object must be on the current selection's line.
			if !display.services.object_is_multiline(object) && (selection.start.row != range.start.row || selection.end.row != range.end.row) {
				anchors << OffsetRange{ start: start, end: start }
				continue
			}
			// Object expansion may include extra whitespace. Find each actual
			// delimiter separately, as in: hello«ˇ  "hello in a word"  »again.
			forward := display.characters_at(display.services.to_offset(display.id, range.start, .left))
			for index, character in forward {
				if character.ch.str() == pair.start {
					open := character.offset
					mut end := open + 1
					if surround && index + 1 < forward.len && forward[index + 1].ch == ` ` { end++ }
					edits << Edit{ range: OffsetRange{ start: open, end: end }, text: '', order: edits.len }
					anchors << OffsetRange{ start: open, end: open }
					break
				}
			}
			reverse := display.reverse_characters_at(display.services.to_offset(display.id, range.end, .left))
			for index, character in reverse {
				if character.ch.str() == pair.end {
					mut close := character.offset
					end := close + 1
					if surround && index + 1 < reverse.len && reverse[index + 1].ch == ` ` {
						close--
					}
					edits << Edit{ range: OffsetRange{ start: close, end: end }, text: '', order: edits.len }
					break
				}
			}
		} else {
			anchors << OffsetRange{ start: start, end: start }
		}
	}
	// Rust installs offset selections before applying these deletion edits.
	services.select_ranges(id, anchors)
	sort_edits(mut edits)
	services.edit(id, edits)
	services.set_clip_at_line_ends(id, true)
}

pub fn (mut vim Vim) change_surrounds(text arc.Arc[string], target Object, opening bool, bracket_anchors []?BracketAnchors) {
	mut text_owner := text
	defer { text_owner.drop() }
	text_value := text_owner.get()
	will_replace := vim.object_to_bracket_pair(target) or { return }
	vim.services.stop_recording(vim.id)
	mut editor := vim.editor.upgrade() or { return }
	defer { editor.drop() }
	id := editor.get().id
	services := editor.get().services
	services.begin_transaction(id)
	defer { services.end_transaction(id) }
	services.set_clip_at_line_ends(id, false)
	pair := bracket_pair_for_str_vim(text_value)
	// Add one space only for a non-quote pair requested with its opening side.
	add_space := pair.start != pair.end && pair.end != surround_alias(text_value)
	// Existing spaces survive for quotes and commands using the closing side.
	preserve_space := will_replace.start == will_replace.end || !opening
	display := services.display_snapshot(id)
	defer { drop_owned(display) }
	mut edits := []Edit{}
	mut pairs := []OffsetRange{}
	// Reuse the anchors found before cursors moved; do not search again from
	// the new position. Identical open/close pairs are replaced only once.
	for optional in bracket_anchors {
		if anchors := optional {
			open := display.services.anchor_to_offset(display.id, anchors.open)
			close := display.services.anchor_to_offset(display.id, anchors.close)
			pair_offsets := OffsetRange{ start: open, end: close }
			if pair_offsets !in pairs { pairs << pair_offsets }
		}
	}
	for offsets in pairs {
		open_offset := offsets.start
		close_offset := offsets.end
		mut open_text := pair.start.clone()
		forward := display.characters_at(open_offset)
		mut open_end := open_offset + 1
		// Skip the opening delimiter itself.
		for index := 1; index < forward.len && forward[index].ch == ` `; index++ {
			open_end++
			if preserve_space { open_text += ' ' }
		}
		if add_space { open_text += ' ' }
		edit_len := open_end - open_offset
		edits << Edit{ range: OffsetRange{ start: open_offset, end: open_end }, text: open_text, order: edits.len }
		mut close_text := ''
		close_end := close_offset + 1
		mut close_start := close_offset
		for character in display.reverse_characters_at(close_offset) {
			if character.ch != ` ` || close_text.len >= edit_len - 1 || close_start <= open_end {
				break
			}
			close_start--
			if preserve_space { close_text += ' ' }
		}
		if add_space { close_text += ' ' }
		close_text += pair.end
		edits << Edit{ range: OffsetRange{ start: close_start, end: close_end }, text: close_text, order: edits.len }
	}
	mut stable := []AnchorRange{}
	for selection in services.disjoint_anchors(id) {
		start := display.services.anchor_bias_left(display.id, selection.start)
		stable << AnchorRange{ start: start, end: start }
	}
	sort_edits(mut edits)
	services.edit(id, edits)
	services.set_clip_at_line_ends(id, true)
	services.select_anchor_ranges(id, stable)
}

// Used by change-surrounds only. Each selection receives an optional pair of
// anchors so quote searches are not repeated after the cursor has moved.
pub fn (mut vim Vim) prepare_and_move_to_valid_bracket_pair(object Object) []?BracketAnchors {
	mut matched := []?BracketAnchors{}
	pair := vim.object_to_bracket_pair(object) or { return matched }
	mut editor := vim.editor.upgrade() or { return matched }
	defer { editor.drop() }
	id := editor.get().id
	services := editor.get().services
	services.begin_transaction(id)
	defer { services.end_transaction(id) }
	services.set_clip_at_line_ends(id, false)
	display := services.display_snapshot(id)
	defer { drop_owned(display) }
	selections := services.selections(id, &display, true)
	mut updated := []OffsetRange{}
	mut any_matched := false
	for selection in selections {
		start := display.services.to_offset(display.id, selection.start, .left)
		range := display.services.object_range(display.id, object, selection, true, ?uint(none)) or {
			updated << OffsetRange{ start: start, end: start }
			matched << ?BracketAnchors(none)
			continue
		}
		if !display.services.object_is_multiline(object) && (selection.start.row != range.start.row || selection.end.row != range.end.row) {
			updated << OffsetRange{ start: start, end: start }
			matched << ?BracketAnchors(none)
			continue
		}
		range_start := display.services.to_offset(display.id, range.start, .left)
		range_end := display.services.to_offset(display.id, range.end, .left)
		mut open := ?int(none)
		for character in display.characters_at(range_start) {
			if character.ch.str() == pair.start {
				open = character.offset
				break
			}
		}
		mut close := ?int(none)
		for character in display.reverse_characters_at(range_end) {
			if character.ch.str() == pair.end {
				close = character.offset
				break
			}
		}
		if opening_offset := open {
			if closing_offset := close {
				updated << OffsetRange{ start: opening_offset, end: opening_offset }
				matched << ?BracketAnchors(BracketAnchors{ open: display.services.anchor_before(display.id, opening_offset), close: display.services.anchor_before(display.id, closing_offset) })
				any_matched = true
				continue
			}
		}
		updated << OffsetRange{ start: start, end: start }
		matched << ?BracketAnchors(none)
	}
	services.select_ranges(id, updated)
	services.set_clip_at_line_ends(id, true)
	if !any_matched { matched.clear() }
	return matched
}

pub fn (vim &Vim) object_to_bracket_pair(object Object) ?BracketPair {
	if pair := object_to_surround_pair(object) { return pair.to_bracket_pair() }
	return match object.kind {
		.any_brackets { vim.any_pair(&bracket_pairs) }
		.any_quotes { vim.any_pair(&quote_pairs) }
		.mini_quotes, .mini_brackets { vim.mini_pair(object) }
		else { none }
	}
}

pub fn (vim &Vim) any_pair(allowed_pairs &[]SurroundPair) ?BracketPair {
	// Select the smallest enclosing range; ties keep the first allowed pair.
	// As in Rust, only the first adjusted selection decides the pair for all
	// cursors, including AnyBrackets and AnyQuotes.
	mut best := ?SurroundPair(none)
	mut minimum := u64(0xffffffffffffffff)
	mut editor := vim.editor.upgrade() or { return none }
	defer { editor.drop() }
	id := editor.get().id
	services := editor.get().services
	display := services.display_snapshot(id)
	defer { drop_owned(display) }
	selections := services.selections(id, &display, true)
	if selections.len > 0 {
		selection := selections[0]
		relative_to := selection.head()
		cursor := display.services.to_offset(display.id, relative_to, .left)
		for pair in *allowed_pairs {
			if range := display.services.surrounding_markers(display.id, relative_to, true, false, pair.open, pair.close) {
				start := display.services.to_offset(display.id, range.start, .left)
				end := display.services.to_offset(display.id, range.end, .right)
				if cursor >= start && cursor <= end {
					size := u64(end - start)
					if size < minimum {
						minimum = size
						best = pair
					}
				}
			}
		}
	}
	if pair := best { return pair.to_bracket_pair() }
	return none
}

pub fn (vim &Vim) mini_pair(object Object) ?BracketPair {
	mut editor := vim.editor.upgrade() or { return none }
	defer { editor.drop() }
	id := editor.get().id
	services := editor.get().services
	display := services.display_snapshot(id)
	defer { drop_owned(display) }
	selections := services.selections(id, &display, true)
	// Only the primary selection chooses the quote/bracket type, consistently
	// with any_pair; multiple cursors must not silently choose different types.
	if selections.len == 0 { return none }
	range := display.services.object_range(display.id, object, selections[0], true, ?uint(none)) or { return none }
	start := display.services.to_offset(display.id, range.start, .left)
	characters := display.characters_at(start)
	if characters.len == 0 { return none }
	surround := literal_surround_pair(characters[0].ch) or { return none }
	return surround.to_bracket_pair()
}

fn sort_edits(mut edits []Edit) {
	// Rust's sort_by_key is stable. Preserve input order for equal starts.
	edits.sort_with_compare(fn (a &Edit, b &Edit) int {
		if a.range.start < b.range.start { return -1 }
		if a.range.start > b.range.start { return 1 }
		return if a.order < b.order {
			-1
		} else if a.order > b.order {
			1
		} else {
			0
		}
	})
}
