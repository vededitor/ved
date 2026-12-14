// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import modules.text.textbuffer as tb

// Multiple selections follow Zed's SelectionsCollection. The newest
// selection, which has the largest id, is the one `cursor` and `anchor`
// hold: the status bar, scrolling and single-selection commands use it. The
// others are kept beside it. Overlapping selections merge, as Zed's do. A
// command that edits or moves only the newest selection drops the others.

struct OtherSelections implements Owned {
mut:
	before []SelectionState
	after  []SelectionState
}

pub fn (s SelectionState) range() SelectionRange {
	return SelectionRange{ start: imin(s.anchor, s.cursor), end: imax(s.anchor, s.cursor) }
}

pub fn (d &Document) selection_count() int { return d.others.len + 1 }

pub fn (d &Document) has_other_selections() bool { return d.others.len > 0 }

// selections lists every selection in document order.
pub fn (d &Document) selections() []SelectionState {
	mut all := d.others.clone()
	all << SelectionState{ cursor: d.cursor, anchor: d.anchor, id: d.newest_id }
	all.sort_with_compare(compare_selections)
	return all
}

// other_selections lists the selections besides the newest, for drawing.
pub fn (d &Document) other_selections() []SelectionState { return d.others.clone() }

fn compare_selections(a &SelectionState, b &SelectionState) int {
	x := a.range()
	y := b.range()
	if x.start != y.start { return if x.start < y.start { -1 } else { 1 } }
	return if x.end < y.end { -1 } else if x.end > y.end { 1 } else { 0 }
}

pub fn (mut d Document) clear_other_selections() {
	if d.others.len > 0 { d.others.clear() }
}

// set_selections replaces every selection. Selections that overlap, or
// carets at one place, merge into one, which keeps the larger id.
pub fn (mut d Document) set_selections(all &[]SelectionState) {
	d.assign_selections(all)
	d.break_undo_group()
}

// assign_selections sets the selections without ending the undo group, so
// typing at several carets groups as typing at one does.
fn (mut d Document) assign_selections(all &[]SelectionState) {
	if all.len == 0 { return }
	mut clipped := []SelectionState{cap: all.len}
	for selection in *all {
		clipped << SelectionState{ cursor: d.clip_offset(selection.cursor), anchor: d.clip_offset(selection.anchor), id: selection.id }
	}
	clipped.sort_with_compare(compare_selections)
	mut merged := []SelectionState{cap: clipped.len}
	for selection in clipped {
		if merged.len > 0 {
			last := merged.last()
			lr := last.range()
			sr := selection.range()
			if sr.start < lr.end || (sr.start == lr.end && (sr.start == sr.end || lr.start == lr.end)) {
				end := imax(lr.end, sr.end)
				id := imax(last.id, selection.id)
				// The merged selection keeps the earlier one's direction.
				merged[merged.len - 1] = if last.cursor < last.anchor {
					SelectionState{ anchor: end, cursor: lr.start, id: id }
				} else {
					SelectionState{ anchor: lr.start, cursor: end, id: id }
				}
				continue
			}
		}
		merged << selection
	}
	mut newest := 0
	for index, selection in merged {
		if selection.id > merged[newest].id { newest = index }
	}
	d.others.clear()
	for index, selection in merged {
		if index == newest {
			d.anchor = selection.anchor
			d.cursor = selection.cursor
			d.newest_id = selection.id
		} else {
			d.others << selection
		}
	}
	d.preferred_column = -1
	d.prune_bracket_pairs()
}

// add_selection adds a selection, which becomes the newest.
pub fn (mut d Document) add_selection(anchor int, cursor int) {
	mut all := d.selections()
	d.next_selection_id = imax(d.next_selection_id, d.newest_id) + 1
	all << SelectionState{ anchor: anchor, cursor: cursor, id: d.next_selection_id }
	d.select_ranges(&all)
}

// replace_newest_selection drops the newest selection and adds one, which
// becomes the newest, as Zed's Select Next with replace_newest does.
pub fn (mut d Document) replace_newest_selection(anchor int, cursor int) {
	mut all := d.selections()
	for index in 0 .. all.len {
		if all[index].id == d.newest_id {
			all.delete(index)
			break
		}
	}
	d.next_selection_id = imax(d.next_selection_id, d.newest_id) + 1
	all << SelectionState{ anchor: anchor, cursor: cursor, id: d.next_selection_id }
	d.select_ranges(&all)
}

// make_newest makes the selection with a range the newest.
pub fn (mut d Document) make_newest(range SelectionRange) {
	mut all := d.selections()
	for index in 0 .. all.len {
		if all[index].range() == range {
			d.next_selection_id = imax(d.next_selection_id, d.newest_id) + 1
			all[index] = SelectionState{ anchor: all[index].anchor, cursor: all[index].cursor, id: d.next_selection_id }
			d.set_selections(&all)
			return
		}
	}
}

// keep_oldest_selection drops every selection but the oldest, as Zed's
// Cancel does with several selections.
pub fn (mut d Document) keep_oldest_selection() {
	if !d.has_other_selections() { return }
	d.remember_selection()
	// The primary selection is the newest, so the oldest is among the others.
	mut oldest := d.others[0]
	for selection in d.others {
		if selection.id < oldest.id { oldest = selection }
	}
	d.others.clear()
	d.anchor = oldest.anchor
	d.cursor = oldest.cursor
	d.newest_id = oldest.id
	d.break_undo_group()
	d.preferred_column = -1
}

// replace_selections replaces a range for each selection, in document
// order, with text, leaving a caret after each replacement. A range may
// reach past its selection, as Backspace does from a caret.
pub fn (mut d Document) replace_selections(ranges &[]SelectionRange, text string) ! {
	if d.read_only { return error('The document is read-only.') }
	all := d.selections()
	if ranges.len != all.len { return error('Each selection needs one range.') }
	validate_document_text(&text)!
	normalized := tb.normalize_text(&text)
	defer { drop_owned(normalized) }
	mut edits := []tb.TextEdit{cap: ranges.len}
	mut carets := []SelectionState{cap: ranges.len}
	mut shift := 0
	mut previous_end := -1
	for index, range in *ranges {
		d.validate_edit_range(range.start, range.end)!
		if range.start < previous_end { return error('The edit ranges overlap.') }
		previous_end = range.end
		caret := range.start + shift + normalized.len
		carets << SelectionState{ cursor: caret, anchor: caret, id: all[index].id }
		shift += normalized.len - (range.end - range.start)
		if range.start == range.end && normalized.len == 0 { continue }
		edits << tb.TextEdit{ range: tb.Range[int]{ start: range.start, end: range.end }, text: normalized.clone() }
	}
	if edits.len == 0 {
		d.set_selections(&carets)
		return
	}
	d.apply_multi_edits(edits, &carets, true)
}

// replace_selections_each is replace_selections with a text for each range.
pub fn (mut d Document) replace_selections_each(ranges &[]SelectionRange, texts &[]string) ! {
	if d.read_only { return error('The document is read-only.') }
	all := d.selections()
	if ranges.len != all.len || texts.len != all.len { return error('Each selection needs one range.') }
	mut edits := []tb.TextEdit{cap: ranges.len}
	mut carets := []SelectionState{cap: ranges.len}
	mut shift := 0
	mut previous_end := -1
	for index, range in *ranges {
		validate_document_text(&(*texts)[index])!
		d.validate_edit_range(range.start, range.end)!
		if range.start < previous_end { return error('The edit ranges overlap.') }
		previous_end = range.end
		normalized := tb.normalize_text(&(*texts)[index])
		caret := range.start + shift + normalized.len
		carets << SelectionState{ cursor: caret, anchor: caret, id: all[index].id }
		shift += normalized.len - (range.end - range.start)
		if range.start == range.end && normalized.len == 0 {
			drop_owned(normalized)
			continue
		}
		edits << tb.TextEdit{ range: tb.Range[int]{ start: range.start, end: range.end }, text: normalized }
	}
	if edits.len == 0 {
		d.set_selections(&carets)
		return
	}
	d.apply_multi_edits(edits, &carets, true)
}

// apply_multi_edits applies edits from every selection as one transaction
// whose undo and redo restore all the selections.
fn (mut d Document) apply_multi_edits(edits []tb.TextEdit, selections &[]SelectionState, record_change bool) tb.Lamport {
	before := SelectionState{ cursor: d.cursor, anchor: d.anchor, id: d.newest_id }
	before_others := d.others.clone()
	start := edits[0].range.start
	d.selection_redo.clear()
	d.change_navigation_index = none
	d.buffer.start_transaction()
	d.buffer.edit(edits)
	completed := d.buffer.end_transaction() or { panic('Edited transaction was not recorded.') }
	d.refresh_index()
	d.assign_selections(selections)
	key := completed.id.key()
	grouped := key in d.transaction_history
	change := if record_change { ?tb.Anchor(d.navigation_anchor(start)) } else { none }
	d.record_transaction(completed.id, before, change)
	if grouped {
		if key in d.others_history {
			d.others_history[key].after = d.others.clone()
		}
	} else {
		d.others_history[key] = OtherSelections{ before: before_others, after: d.others.clone() }
	}
	return completed.id
}

// restore_other_selections sets the other selections a transaction
// recorded, or none for a single-selection transaction.
fn (mut d Document) restore_other_selections(key string, redo bool) {
	d.others.clear()
	if history := d.others_history[key] {
		// Only copy individual selections. Both snapshots stay in the history for later undo and redo.
		count := if redo { history.after.len } else { history.before.len }
		for index in 0 .. count {
			selection := if redo { history.after[index] } else { history.before[index] }
			d.others << SelectionState{ cursor: d.clip_offset(selection.cursor), anchor: d.clip_offset(selection.anchor), id: selection.id }
			d.newest_id = imax(d.newest_id, selection.id + 1)
		}
	}
}

// SelectionAnchors holds selections as text anchors, so they follow edits
// made one selection at a time.
pub struct SelectionAnchors {
	anchors []tb.Anchor
	cursors []tb.Anchor
	ids     []int
}

pub fn (d &Document) anchor_selections(all &[]SelectionState) SelectionAnchors {
	mut anchors := []tb.Anchor{cap: all.len}
	mut cursors := []tb.Anchor{cap: all.len}
	mut ids := []int{cap: all.len}
	for selection in *all {
		anchors << d.navigation_anchor(selection.anchor)
		cursors << d.navigation_anchor(selection.cursor)
		ids << selection.id
	}
	return SelectionAnchors{ anchors: anchors, cursors: cursors, ids: ids }
}

pub fn (d &Document) resolve_selections(anchored &SelectionAnchors) []SelectionState {
	mut all := []SelectionState{cap: anchored.ids.len}
	for index, id in anchored.ids {
		all << SelectionState{
			anchor: d.offset_for_anchor(&anchored.anchors[index])
			cursor: d.offset_for_anchor(&anchored.cursors[index])
			id: id
		}
	}
	return all
}

// undo_depth is the number of transactions Undo can revert.
pub fn (d &Document) undo_depth() int { return d.buffer.history.undo_stack.len }

// group_edits_since merges the transactions after `depth` into one, whose
// undo restores `before` and `before_others` and whose redo restores the
// selections as they are now.
pub fn (mut d Document) group_edits_since(depth int, before SelectionState, before_others &[]SelectionState) {
	count := d.buffer.history.undo_stack.len - depth
	if count <= 0 { return }
	d.buffer.history.group_trailing(count - 1) or { return }
	key := d.buffer.history.undo_stack.last().transaction.id.key()
	mut entry := d.transaction_history[key] or { TransactionHistory{} }
	entry.before = before
	entry.after = SelectionState{ cursor: d.cursor, anchor: d.anchor, id: d.newest_id }
	d.transaction_history[key] = entry
	d.others_history[key] = OtherSelections{ before: before_others.clone(), after: d.others.clone() }
	d.break_undo_group()
}
