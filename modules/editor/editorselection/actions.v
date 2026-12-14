// SPDX-License-Identifier: GPL-3.0-or-later
module editorselection

pub fn (mut e Editor) set_mark(snapshot &Snapshot, mut host Host) {
	if e.selection_mark_mode {
		mut values := e.all_selections(snapshot)
		for mut s in values { s.collapse_to(s.head()) }
		e.commit(snapshot, values, no_scroll(), mut host)
	}
	e.selection_mark_mode = true
	host.notify()
}

pub fn (mut e Editor) swap_selection_ends(snapshot &Snapshot, mut host Host) {
	mut values := e.all_selections(snapshot)
	for mut s in values { if s.start != s.end { s.reversed = !s.reversed } }
	e.commit(snapshot, values, no_scroll(), mut host)
	e.request_scroll(.newest, mut host)
}

pub fn (mut e Editor) select_to_end(snapshot &Snapshot, mut host Host) {
	all := e.all_selections(snapshot)
	if all.len == 0 { return }
	mut s := all[0]
	s.set_head(snapshot.text.len)
	e.commit(snapshot, [s], Effects{}, mut host)
}

pub fn (mut e Editor) select_all(snapshot &Snapshot, mut host Host) {
	mut collection := e.selections.clone()
	collection.select_ranges(&[Range{0, snapshot.text.len}])
	e.commit(snapshot, collection.values.clone(), no_scroll(), mut host)
}

pub fn (mut e Editor) select_line(snapshot &Snapshot, mut host Host) {
	mut selections := e.all_selections(snapshot)
	for mut s in selections {
		start := snapshot.point(s.start)
		end := snapshot.point(s.end)
		end_row := if end.column == 0 && end.row > start.row { end.row } else { end.row + 1 }
		s.start = snapshot.offset(Point{start.row, 0})
		s.end = snapshot.offset(Point{end_row, 0})
		s.reversed = false
		s.anchored = false
	}
	e.commit(snapshot, selections, Effects{}, mut host)
}

// selection.rs adapted L249-L249
// When keep_selections is enabled, retain each line's selected range.
// end selection.rs adapted L249-L249
// selection.rs adapted L257-L257
// Otherwise collapse each per-line selection to a caret at that line's end.
// end selection.rs adapted L257-L257
// selection.rs adapted L263-L264
// Skip the final line when a multi-line selection ends at column zero.
// This keeps line splitting consistent with other line-selection operations.
// end selection.rs adapted L263-L264
pub fn (mut e Editor) split_selection_into_lines(keep_selections bool, snapshot &Snapshot, mut host Host) {
	selections := e.all_selections(snapshot)
	ranges := selections.map(it.range())
	host.request(Effect{ kind: .unfold_ranges, ranges: ranges, unfold_inclusive: true })
	mut new_ranges := []Range{}
	for s in selections {
		start := snapshot.point(s.start)
		end := snapshot.point(s.end)
		for row in start.row .. end.row {
			line_start := snapshot.offset(Point{row, 0})
			line_end := snapshot.offset(Point{row, snapshot.line_len(row)})
			if keep_selections {
				// Keep the originally selected start on the first line.
				new_ranges << Range{if row == start.row { s.start } else { line_start }, line_end}
			} else {
				new_ranges << Range{line_end, line_end}
			}
		}
		multiline := start.row != end.row
		// A multi-line range ending at a line start excludes that last line.
		if !(multiline && end.column == 0) {
			if keep_selections {
				new_ranges << Range{if multiline {
					snapshot.offset(Point{end.row, 0})
				} else {
					s.start
				}, s.end}
			} else {
				new_ranges << Range{s.end, s.end}
			}
		}
	}
	mut collection := e.selections.clone()
	collection.select_ranges(&new_ranges)
	e.commit(snapshot, collection.values.clone(), no_scroll(), mut host)
}

pub fn (mut e Editor) add_selection_above(skip_soft_wrap bool, snapshot &Snapshot, mut host Host) {
	e.add_selection(true, skip_soft_wrap, snapshot, mut host)
}

pub fn (mut e Editor) add_selection_below(skip_soft_wrap bool, snapshot &Snapshot, mut host Host) {
	e.add_selection(false, skip_soft_wrap, snapshot, mut host)
}
