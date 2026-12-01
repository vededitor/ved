// SPDX-License-Identifier: GPL-3.0-or-later
module editorselection

import sync.arc

// The source's nested update_selection helper is named explicitly to avoid
// colliding with the pointer-gesture method of the same name.
pub fn update_enclosing_selection(selection Selection, snapshot &Snapshot) ?Selection {
	cursor := selection.head()
	for i := snapshot.symbols.len - 1; i >= 0; i-- {
		r := snapshot.symbols[i]
		if r.start <= cursor && r.end >= cursor && (r.start < selection.start || r.end > selection.end) {
			return Selection{ id: selection.id, start: r.start, end: r.end, reversed: selection.reversed }
		}
	}
	return none
}

pub fn (mut e Editor) select_enclosing_symbol(snapshot &Snapshot, mut host Host) {
	mut selections := e.all_selections(snapshot)
	mut larger := false
	for mut s in selections {
		if selected := update_enclosing_selection(s, snapshot) {
			larger = larger || selected.range() != s.range()
			s = selected
		}
	}
	if larger { e.commit(snapshot, selections, Effects{}, mut host) }
}

// selection.rs adapted L660-L660
// For string-content or inline nodes, first select the word at the current selection.
// end selection.rs adapted L660-L660
// selection.rs adapted L663-L663
// Do not repeat the word-expansion step when that word is already selected.
// end selection.rs adapted L663-L663
// selection.rs adapted L666-L666
// Use word expansion only when both selection endpoints belong to the same word.
// end selection.rs adapted L666-L666
// selection.rs adapted L706-L706
// If expansion changed nothing, do not add an entry to syntax-selection history.
// end selection.rs adapted L706-L706
// selection.rs adapted L709-L709
// Choose scrolling from the transformation of the last user-created selection.
// end selection.rs adapted L709-L709
pub fn (mut e Editor) select_larger_syntax_node(snapshot &Snapshot, mut host Host) {
	visible := e.visible_row_count or { return }
	old := e.all_selections(snapshot)
	if old.len == 0 { return }
	mut selections := []Selection{}
	mut larger := false
	for s in old {
		mut selected_word := false
		if i := snapshot.syntax_ancestor(s.range()) {
			if snapshot.nodes[i].kind in ['string_content', 'inline'] {
				word := snapshot.surrounding_word(s.start)
				// String/inline nodes first grow to a single surrounding word.
				if word.start != word.end && word != s.range() && word == snapshot.surrounding_word(s.end) {
					selections << Selection{ id: s.id, start: word.start, end: word.end, reversed: s.reversed }
					larger = true
					selected_word = true
				}
			}
		}
		if selected_word { continue }
		mut range := s.range()
		for {
			i := snapshot.syntax_ancestor(range) or { break }
			range = snapshot.nodes[i].range
			if !snapshot.nodes[i].named { continue }
			if !snapshot.intersects_fold(range.start) && !snapshot.intersects_fold(range.end) {
				break
			}
		}
		larger = larger || range != s.range()
		selections << Selection{ id: s.id, start: range.start, end: range.end, reversed: s.reversed }
	}
	// Unchanged expansion must not enter the syntax-selection history.
	if !larger { return }
	last_old := old[old.len - 1]
	last_new := selections[selections.len - 1]
	reversed := if selections.len == 1 {
		last_old.start != last_new.start
	} else {
		last_new.reversed
	}
	if selections.len == 1 { selections[selections.len - 1].reversed = reversed }
	e.disable_syntax_history_clearing = true
	e.commit(snapshot, selections, no_scroll(), mut host)
	e.disable_syntax_history_clearing = false
	height := snapshot.display_point(last_new.end).row - snapshot.display_point(last_new.start).row + 1
	fits := visible >= height + e.vertical_scroll_margin * 2
	scroll := if fits {
		Scroll.fit
	} else if reversed {
		Scroll.cursor_top
	} else {
		Scroll.cursor_bottom
	}
	e.request_scroll(scroll, mut host)
	mut anchors := []Selection{}
	for s in old { anchors << snapshot.anchor_selection(s) }
	e.syntax_history << SyntaxHistoryEntry{ selections: arc.new(SelectionSet{ values: anchors }), scroll: scroll, reversed: reversed }
}

pub fn (mut e Editor) select_smaller_syntax_node(snapshot &Snapshot, mut host Host) {
	if e.syntax_history.len == 0 { return }
	entry := e.syntax_history.pop()
	mut selections := snapshot.resolve_all(&entry.selections.get().values)
	if selections.len > 0 { selections[selections.len - 1].reversed = entry.reversed }
	e.disable_syntax_history_clearing = true
	e.commit(snapshot, selections, no_scroll(), mut host)
	e.disable_syntax_history_clearing = false
	e.request_scroll(entry.scroll, mut host)
}

pub fn (mut e Editor) select_next_syntax_node(snapshot &Snapshot, mut host Host) {
	e.select_syntax_sibling(true, snapshot, mut host)
}

pub fn (mut e Editor) select_prev_syntax_node(snapshot &Snapshot, mut host Host) {
	e.select_syntax_sibling(false, snapshot, mut host)
}

fn (mut e Editor) select_syntax_sibling(next bool, snapshot &Snapshot, mut host Host) {
	mut values := snapshot.resolve_all(&e.selections.values)
	mut selected := false
	for mut s in values {
		if range := snapshot.syntax_sibling(s.range(), next) {
			s.start = range.start
			s.end = range.end
			s.goal = Goal{}
			s.start_anchor = snapshot.anchor(range.start, .right)
			s.end_anchor = snapshot.anchor(range.end, .left)
			s.anchored = true
			selected = true
		}
	}
	if selected { e.commit(snapshot, values, scroll_effects(.fit), mut host) }
}

pub fn (mut e Editor) move_to_start_of_larger_syntax_node(snapshot &Snapshot, mut host Host) {
	e.move_cursors_to_syntax_nodes(false, snapshot, mut host)
}

pub fn (mut e Editor) move_to_end_of_larger_syntax_node(snapshot &Snapshot, mut host Host) {
	e.move_cursors_to_syntax_nodes(true, snapshot, mut host)
}

pub fn (mut e Editor) select_to_start_of_larger_syntax_node(snapshot &Snapshot, mut host Host) {
	e.select_to_syntax_nodes(false, snapshot, mut host)
}

pub fn (mut e Editor) select_to_end_of_larger_syntax_node(snapshot &Snapshot, mut host Host) {
	e.select_to_syntax_nodes(true, snapshot, mut host)
}

pub fn (mut e Editor) select_inside_delimiters(snapshot &Snapshot, mut host Host) {
	e.select_delimiters_impl(false, snapshot, mut host)
}

pub fn (mut e Editor) select_around_delimiters(snapshot &Snapshot, mut host Host) {
	e.select_delimiters_impl(true, snapshot, mut host)
}

// selection.rs adapted L993-L995
// Skip any bracket pair already covered by the current selection.
// Repeated delimiter selection must expand outward to the next enclosing pair.
// end selection.rs adapted L993-L995
pub fn (mut e Editor) select_delimiters_impl(include_brackets bool, snapshot &Snapshot, mut host Host) {
	mut selections := e.all_selections(snapshot)
	for mut s in selections {
		mut best := ?Range(none)
		mut best_length := snapshot.text.len + 1
		for pair in snapshot.enclosing_bracket_ranges(s.range()) {
			range := if include_brackets {
				Range{pair.open.start, pair.close.end}
			} else {
				Range{pair.open.end, pair.close.start}
			}
			// Repeated delimiter selection only expands outwards.
			if s.start <= range.start && s.end >= range.end { continue }
			length := pair.close.end - pair.open.start
			if length < best_length {
				best_length = length
				best = range
			}
		}
		if range := best { s.set_head_tail(range.end, range.start) }
	}
	e.commit(snapshot, selections, Effects{}, mut host)
}

// selection.rs adapted L1039-L1039
// If the best pair is adjacent to the cursor and this pair is not, keep the current best pair.
// end selection.rs adapted L1039-L1039
// selection.rs adapted L1044-L1044
// Prefer shorter pairs unless the best candidate is outside the selection and this candidate is inside.
// end selection.rs adapted L1044-L1044
pub fn (mut e Editor) move_to_enclosing_bracket(snapshot &Snapshot, mut host Host) {
	mut selections := e.all_selections(snapshot)
	for mut s in selections {
		mut best_length := snapshot.text.len + 1
		mut best_inside := false
		mut best_in_bracket := false
		mut destination := ?int(none)
		for pair in snapshot.enclosing_bracket_ranges(s.range()) {
			close_end := imax(pair.close.start, pair.close.end - 1)
			open_end := imax(pair.open.start, pair.open.end - 1)
			length := close_end - pair.open.start
			inside := s.start >= pair.open.end && s.end <= pair.close.start
			head := s.head()
			in_bracket := (head >= pair.open.start && head <= open_end) || (head >= pair.close.start && head <= close_end)
			// Prefer a bracket immediately adjacent to the cursor.
			if !in_bracket && best_in_bracket { continue }
			// Prefer shorter pairs unless moving from an outside pair to inside.
			if length > best_length && (best_inside || !inside) { continue }
			best_length = length
			best_inside = inside
			best_in_bracket = in_bracket
			if s.start >= pair.close.start && s.end <= close_end {
				destination = if inside { pair.open.end } else { pair.open.start }
			} else {
				destination = if inside { pair.close.start } else { close_end }
			}
		}
		if point := destination { s.collapse_to(point) }
	}
	e.commit(snapshot, selections, Effects{}, mut host)
}

// selection.rs adapted L2703-L2703
// When moving to a node end, continue upward if the cursor is already at that end.
// end selection.rs adapted L2703-L2703
// selection.rs adapted L2705-L2705
// When moving to a node start, continue upward if the cursor is already at that start.
// end selection.rs adapted L2705-L2705
// selection.rs adapted L2711-L2712
// For string_content, walk to the largest parent whose kind remains string_content.
// This reaches the string boundary in one motion instead of stepping through nested string-content nodes.
// end selection.rs adapted L2711-L2712
pub fn (e &Editor) find_syntax_node_boundary(position int, move_to_end bool, snapshot &Snapshot) int {
	mut search := Range{position, position}
	for {
		i := snapshot.syntax_ancestor(search) or { break }
		search = snapshot.nodes[i].range
		if !snapshot.nodes[i].named || snapshot.intersects_fold(search.start) || snapshot.intersects_fold(search.end) || move_to_end && search.end == position || !move_to_end && search.start == position {
			continue
		}
		mut final_range := search
		// Collapse nested string_content ancestors into one navigation step.
		if snapshot.nodes[i].kind == 'string_content' {
			for {
				parent := snapshot.syntax_ancestor(final_range) or { break }
				if snapshot.nodes[parent].kind != 'string_content' { break }
				final_range = snapshot.nodes[parent].range
			}
		}
		return if move_to_end { final_range.end } else { final_range.start }
	}
	return position
}

pub fn (mut e Editor) move_cursors_to_syntax_nodes(move_to_end bool, snapshot &Snapshot, mut host Host) {
	mut selections := e.all_selections(snapshot)
	if selections.len == 0 { return }
	for mut s in selections {
		if s.start != s.end { continue }
		position := e.find_syntax_node_boundary(s.head(), move_to_end, snapshot)
		s.collapse_to(position)
	}
	e.commit(snapshot, selections, Effects{}, mut host)
	e.request_scroll(.newest, mut host)
}

pub fn (mut e Editor) select_to_syntax_nodes(move_to_end bool, snapshot &Snapshot, mut host Host) {
	mut selections := e.all_selections(snapshot)
	for mut s in selections {
		s.set_head(e.find_syntax_node_boundary(s.head(), move_to_end, snapshot))
	}
	e.commit(snapshot, selections, Effects{}, mut host)
}
