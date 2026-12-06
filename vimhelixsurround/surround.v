// SPDX-License-Identifier: GPL-3.0-or-later
module vimhelixsurround

pub fn apply_helix_surround_edits(mut vim Vim, operation Operation, mut host SurroundHost) ! {
	host.begin_transaction()
	defer { host.end_transaction() }
	host.set_clip_at_line_ends(false)
	defer { host.set_clip_at_line_ends(true) }
	snapshot := host.snapshot()!
	mut edits := []Edit{}
	mut anchors := []AnchorRange{}
	mut edges := []EdgeRange{}
	mut requested_at := map[string]int{}
	for selection in snapshot.selections {
		if operation.kind == .add {
			start := right_offset(&snapshot, selection.start)
			end := left_offset(&snapshot, selection.end)
			// Lengths are keyed by the underlying source position, so opposite
			// sides of an excerpt boundary share the same insertion ordering.
			start_key := insertion_key(&snapshot, start)
			start_skip := requested_at[start_key]
			start_edge := new_edge(&snapshot, start, start_skip)
			requested_at[start_key] = start_skip + operation.pair.start.len
			edits << Edit{Range{start, start}, operation.pair.start.clone(), edits.len}
			end_key := insertion_key(&snapshot, end)
			end_skip := requested_at[end_key] + operation.pair.end.len
			requested_at[end_key] = end_skip
			end_edge := new_edge(&snapshot, end, end_skip)
			edits << Edit{Range{end, end}, operation.pair.end.clone(), edits.len}
			if selection.reversed {
				edges << EdgeRange{end_edge, start_edge}
			} else {
				edges << EdgeRange{start_edge, end_edge}
			}
		} else {
			cursor := selection_cursor(&snapshot, selection, mut host)
			anchors << preserved_selection_anchors(&snapshot, selection)
			if pair := surrounding_pair_ranges(&snapshot, cursor, operation.target, mut host) {
				close := if operation.kind == .delete {
					''.to_owned()
				} else {
					operation.pair.end.clone()
				}
				open := if operation.kind == .delete {
					''.to_owned()
				} else {
					operation.pair.start.clone()
				}
				edits << Edit{pair.close, close, edits.len}
				edits << Edit{pair.open, open, edits.len}
			}
		}
	}
	// The sort is stable, so insertions at the same offset keep the
	// order they were pushed in.
	edits.sort_with_compare(fn (a &Edit, b &Edit) int {
		return if a.range.start != b.range.start {
			a.range.start - b.range.start
		} else {
			a.order - b.order
		}
	})
	host.edit(edits)!
	if operation.kind == .add {
		mut ranges := []Range{}
		for i in 0 .. edges.len {
			ranges << Range{edges[i].start.resolve(mut host), edges[i].end.resolve(mut host)}
		}
		host.select_ranges(ranges)
	} else {
		host.select_anchor_ranges(anchors)
	}
}

pub fn (mut vim Vim) helix_surround_add(text &string, mut host SurroundHost) ! {
	vim.recording = false
	vim.stopped_recordings++
	pair := host.bracket_pair_for_str_helix(text)
	apply_helix_surround_edits(mut vim, Operation{ kind: .add, pair: pair }, mut host)!
}

pub fn (mut vim Vim) helix_surround_replace(old_char rune, new_char rune, mut host SurroundHost) ! {
	vim.recording = false
	vim.stopped_recordings++
	new_text := new_char.str()
	pair := host.bracket_pair_for_str_helix(&new_text)
	apply_helix_surround_edits(mut vim, Operation{ kind: .replace, pair: pair, target: old_char }, mut host)!
}

pub fn (mut vim Vim) helix_surround_delete(target rune, mut host SurroundHost) ! {
	vim.recording = false
	vim.stopped_recordings++
	apply_helix_surround_edits(mut vim, Operation{ kind: .delete, target: target }, mut host)!
}
