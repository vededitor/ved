// SPDX-License-Identifier: GPL-3.0-or-later
module editorinput

pub struct Keystroke implements IClone {
pub:
	key_char ?string
}

pub struct TextForRange implements IClone {
pub:
	text           string
	adjusted_range ?Range
}

pub fn (e &Editor) text_for_range(range Range) TextForRange {
	start := e.snapshot.from_utf16(range.start, .left)
	end := e.snapshot.from_utf16(range.end, .right)
	adjusted := Range{e.snapshot.utf16_offset(start), e.snapshot.utf16_offset(end)}
	return TextForRange{
		text:           e.snapshot.slice(Range{start, end})
		adjusted_range: if adjusted != range {
			?Range(adjusted)
		} else {
			none
		}
	}
}

// BEGIN TRANSLATED INPUT COMMENTS Editor.selected_text_range
// input.rs:L2818 — translated comment
// Prevent the IME menu from appearing when holding down an alphabetic key
// input.rs:L2819 — translated comment
// while input is disabled.
// END TRANSLATED INPUT COMMENTS Editor.selected_text_range
pub fn (e &Editor) selected_text_range(ignore_disabled_input bool) ?Utf16Selection {
	// Holding an alphabetic key must not open IME menus when input is disabled.
	if !ignore_disabled_input && !e.input_enabled { return none }
	selection := e.newest()
	return Utf16Selection{ range: Range{e.snapshot.utf16_offset(selection.start), e.snapshot.utf16_offset(selection.end)}, reversed: selection.reversed }
}

pub fn (e &Editor) marked_text_ranges() ?[]Range {
	ranges := e.copy_highlights(false) or { return none }
	mut result := []Range{}
	for range in ranges {
		result << Range{e.snapshot.utf16_offset(range.start), e.snapshot.utf16_offset(range.end)}
	}
	return result
}

pub fn (e &Editor) marked_text_range() ?Range {
	ranges := e.marked_text_ranges() or { return none }
	if ranges.len == 0 { return none }
	return ranges[0]
}

pub fn (mut e Editor) unmark_text() ! {
	e.marked_ranges = none
	e.ime_transaction = none
	e.notice(Notice{ kind: .clear_composition })!
}

// The sibling editor method fans an absolute newest-cursor UTF-16 range out by
// the same relative delta. Returned coordinates are clipped at surrogate edges.
fn (e &Editor) selection_replacement_ranges(range Range) []Range {
	newest := e.newest()
	newest_start := e.snapshot.utf16_offset(newest.start)
	newest_end := e.snapshot.utf16_offset(newest.end)
	mut result := []Range{}
	for selection in e.selections {
		start := e.snapshot.utf16_offset(selection.start) + range.start - newest_start
		end := e.snapshot.utf16_offset(selection.end) + range.end - newest_end
		result << Range{e.snapshot.clip_utf16(max(start, 0), .left), e.snapshot.clip_utf16(max(end, 0), .right)}
	}
	return result
}

fn (e &Editor) relative_replacement(ranges &[]Range) ?Range {
	for i, selection in e.selections {
		if i >= ranges.len { break }
		if selection.id == e.newest().id {
			head := e.snapshot.utf16_offset(selection.head())
			return Range{ranges[i].start - head, ranges[i].end - head}
		}
	}
	return none
}

fn (mut e Editor) select_utf16(ranges &[]Range) ! {
	mut selected := []Selection{}
	for i, range in ranges {
		id := if i < e.selections.len { e.selections[i].id } else { u64(i) }
		a := e.snapshot.from_utf16(range.start, .left)
		b := e.snapshot.from_utf16(range.end, .right)
		selected << Selection{ id: id, start: min(a, b), end: max(a, b), reversed: a > b }
	}
	e.select_with_ids(selected, false, true, true)!
}

// BEGIN TRANSLATED INPUT COMMENTS Editor.replace_text_in_range
// input.rs:L2864 — translated comment
// During IME composition, macOS reports the replacement range
// input.rs:L2865 — translated comment
// relative to the first marked region (the only one visible via
// input.rs:L2866 — translated comment
// marked_text_range). The correct targets for replacement are the
// input.rs:L2867 — translated comment
// marked ranges themselves — one per cursor — so use them directly.
// input.rs:L2870 — translated comment
// An empty replacement range means "insert at cursor" with no text
// input.rs:L2871 — translated comment
// to replace. macOS reports the cursor position from its own
// input.rs:L2872 — translated comment
// (single-cursor) view of the buffer, which diverges from our actual
// input.rs:L2873 — translated comment
// cursor positions after multi-cursor edits have shifted offsets.
// input.rs:L2874 — translated comment
// Treating this as range_utf16=None lets each cursor insert in place.
// input.rs:L2877 — translated comment
// Outside of IME composition (e.g. Accessibility Keyboard word
// input.rs:L2878 — translated comment
// completion), the range is an absolute document offset for the
// input.rs:L2879 — translated comment
// newest cursor. Fan it out to all cursors via
// input.rs:L2880 — translated comment
// selection_replacement_ranges, which applies the delta relative
// input.rs:L2881 — translated comment
// to the newest selection to every cursor.
// input.rs:L2914 — translated comment
// Only backspace if at least one range covers actual text. When all
// input.rs:L2915 — translated comment
// ranges are empty (e.g. a trailing-space insertion from Accessibility
// input.rs:L2916 — translated comment
// Keyboard sends replacementRange=cursor..cursor), backspace would
// input.rs:L2917 — translated comment
// incorrectly delete the character just before the cursor.
// END TRANSLATED INPUT COMMENTS Editor.replace_text_in_range
pub fn (mut e Editor) replace_text_in_range(range_utf16 ?Range, value &string) ! {
	if !e.input_enabled {
		e.notice(Notice{ kind: .input_ignored, text: value.clone() })!
		return
	}
	e.begin()!
	// End this transaction before grouping it with preceding IME transactions.
	e.replace_text_transaction(range_utf16, value) or {
		e.end()
		return err
	}
	e.end()
	if transaction := e.ime_transaction {
		e.notice(Notice{ kind: .group_transaction, transaction: transaction })!
	}
	e.unmark_text()!
}

fn (mut e Editor) replace_text_transaction(range_utf16 ?Range, value &string) ! {
	mut ranges := []Range{}
	mut has_ranges := false
	if range := range_utf16 {
		if marked := e.marked_text_ranges() {
			// macOS composition replacement coordinates describe the first mark.
			// The real targets are the marked ranges for all cursors.
			ranges = marked.clone()
			has_ranges = true
		} else if range.is_empty() {
			// Accessibility Keyboard's stale single-cursor empty range means insert
			// at each actual cursor, not at that absolute document offset.
		} else {
			// Outside composition, fan the newest cursor's absolute range out to all.
			ranges = e.selection_replacement_ranges(range)
			has_ranges = true
		}
	} else if marked := e.marked_text_ranges() {
		ranges = marked.clone()
		has_ranges = true
	}
	relative := if has_ranges { e.relative_replacement(&ranges) } else { ?Range(none) }
	e.notice(Notice{ kind: .input_handled, text: value.clone(), range: relative })!
	if has_ranges {
		mut should_backspace := false
		for range in ranges {
			if !range.is_empty() {
				should_backspace = true
				break
			}
		}
		e.select_utf16(&ranges)!
		// Empty replacement ranges must not erase the preceding character.
		if should_backspace { e.command(.backspace, false)! }
	}
	e.handle_input(value)!
}

// BEGIN TRANSLATED INPUT COMMENTS Editor.replace_and_mark_text_in_range
// input.rs:L3031 — translated comment
// Disable auto-closing when composing text (i.e. typing a `"` on a Brazilian keyboard)
// END TRANSLATED INPUT COMMENTS Editor.replace_and_mark_text_in_range
pub fn (mut e Editor) replace_and_mark_text_in_range(range_utf16 ?Range, value &string, new_selected_range_utf16 ?Range) ! {
	if !e.input_enabled { return }
	e.begin()!
	e.replace_and_mark_transaction(range_utf16, value, new_selected_range_utf16) or {
		e.end()
		return err
	}
	e.end()
	if e.ime_transaction == none { e.ime_transaction = e.transaction_id }
	if transaction := e.ime_transaction {
		e.notice(Notice{ kind: .group_transaction, transaction: transaction })!
	}
	if e.marked_ranges == none { e.ime_transaction = none }
}

fn (mut e Editor) replace_and_mark_transaction(range_utf16 ?Range, value &string, new_selected_range_utf16 ?Range) ! {
	mut ranges := []Range{}
	mut has_ranges := false
	if marked := e.marked_text_ranges() {
		ranges = marked.clone()
		has_ranges = true
		if relative := range_utf16 {
			for mut range in ranges {
				range.end = e.snapshot.clip_utf16(range.start + relative.end, .right)
				range.start = e.snapshot.clip_utf16(range.start + relative.start, .left)
			}
		}
	} else if range := range_utf16 {
		ranges = e.selection_replacement_ranges(range)
		has_ranges = true
	}
	relative := if has_ranges { e.relative_replacement(&ranges) } else { ?Range(none) }
	e.notice(Notice{ kind: .input_handled, text: value.clone(), range: relative })!
	if has_ranges { e.select_utf16(&ranges)! }
	mut marked := []Range{}
	for selection in e.selections { marked << selection.range() }
	e.temporary_ranges = marked.clone()
	defer { e.temporary_ranges = []Range{} }
	if value.len == 0 {
		e.unmark_text()!
	} else {
		e.marked_ranges = marked.clone()
		e.notice(Notice{ kind: .composition_highlight, ranges: marked.clone() })!
	}
	// IME composition must not autoclose or surround, including quote entry on
	// Brazilian keyboards. Restore both flags even if an adapter reports failure.
	autoclose := e.use_autoclose
	autosurround := e.use_auto_surround
	e.set_use_autoclose(false)
	e.set_use_auto_surround(false)
	e.handle_input(value) or {
		e.set_use_autoclose(autoclose)
		e.set_use_auto_surround(autosurround)
		return err
	}
	e.set_use_autoclose(autoclose)
	e.set_use_auto_surround(autosurround)
	if relative_selection := new_selected_range_utf16 {
		mut new_ranges := []Range{}
		// The left-biased mark starts survived the input edits through apply().
		current := e.temporary_ranges.clone()
		for range in current {
			start := e.snapshot.utf16_offset(range.start)
			new_ranges << Range{e.snapshot.clip_utf16(start + relative_selection.start, .left), e.snapshot.clip_utf16(start + relative_selection.end, .right)}
		}
		e.select_utf16(&new_ranges)!
	}
}

pub fn (mut e Editor) observe_pending_input(keystrokes &[]Keystroke) ! {
	mut pending := ''
	for keystroke in keystrokes { if c := keystroke.key_char { pending += c } }
	if !e.input_enabled || !e.focused { pending = '' }
	if e.pending_ranges == none && pending.len == 0 { return }
	mut existing := []Range{}
	if previous := e.copy_highlights(true) { existing = previous.clone() }
	e.begin()!
	e.pending_input_transaction(&pending, &existing) or {
		e.end()
		return err
	}
	e.end()
	if pending.len == 0 {
		e.pending_ranges = none
		e.notice(Notice{ kind: .clear_pending })!
	} else {
		ranges := e.copy_highlights(true) or { []Range{} }
		e.notice(Notice{ kind: .pending_highlight, ranges: ranges.clone() })!
	}
	if e.ime_transaction == none { e.ime_transaction = e.transaction_id }
	if transaction := e.ime_transaction {
		e.notice(Notice{ kind: .group_transaction, transaction: transaction })!
	}
	if e.pending_ranges == none { e.ime_transaction = none }
}

fn (mut e Editor) pending_input_transaction(pending &string, existing &[]Range) ! {
	old := e.selections.clone()
	mut anchors := []Anchor{}
	mut edits := []Edit{}
	for selection in old {
		anchors << Anchor{selection.start, .left}
		anchors << Anchor{selection.end, .left}
		anchors << Anchor{selection.end, .left}
		anchors << Anchor{selection.end, .right}
		edits << Edit{ range: Range{selection.end, selection.end}, text: text(pending.clone()) }
	}
	for range in existing {
		anchors << Anchor{range.start, .right}
		anchors << Anchor{range.end, .left}
	}
	mut resolved := e.apply(edits, anchors, .disabled, false)!
	mut selected := []Selection{}
	for i, selection in old {
		selected << Selection{ id: selection.id, start: resolved[4 * i], end: resolved[4 * i + 1] }
	}
	e.select_with_ids(selected, false, true, true)!
	if existing.len > 0 {
		mut removals := []Edit{}
		for i, _ in existing {
			removals << Edit{ range: Range{resolved[old.len * 4 + i * 2], resolved[old.len * 4 + i * 2 + 1]}, text: text('') }
		}
		mut follow := []Anchor{}
		for value in resolved { follow << Anchor{value, .left} }
		resolved = e.apply(removals, follow, .disabled, false)!
	}
	mut inserted := []Range{}
	for i in 0 .. old.len { inserted << Range{resolved[i * 4 + 2], resolved[i * 4 + 3]} }
	e.pending_ranges = inserted
}

pub fn (e &Editor) bounds_for_range(range_utf16 Range, element_bounds Bounds) !Bounds {
	core := e.host.core.get()
	layout := core.api.layout(core.id)!
	position := core.api.display_position(core.id, e.snapshot.from_utf16(range_utf16.start, .left))!
	x := position.x + layout.gutter_width - layout.scroll_x * layout.em_advance
	y := layout.line_height * (f64(position.row) - layout.scroll_y)
	return Bounds{ x: element_bounds.x + x, y: element_bounds.y + y, width: layout.em_width, height: layout.line_height }
}

pub fn (e &Editor) character_index_for_point(x f64, y f64) ?int {
	core := e.host.core.get()
	// The adapter rejects points outside the text hitbox and resolves the last
	// position map's previous-valid display point with left bias.
	hit := core.api.hit_test(core.id, x, y) or { return none }
	return hit.snapshot.utf16_offset(hit.offset)
}

pub fn (e &Editor) accepts_text_input() bool { return e.expects_character_input }

fn (e &Editor) copy_highlights(pending bool) ?[]Range {
	if pending {
		if ranges := e.pending_ranges { return ranges.clone() }
	} else {
		if ranges := e.marked_ranges { return ranges.clone() }
	}
	return none
}
