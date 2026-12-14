// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

// The existing undo stack gives the applied changes in order and groups typing
// in the same way as Undo. Reloads and format-only entries have no change anchor.
pub fn (mut d Document) adjacent_change(backward bool) ?int {
	position := d.change_navigation_index
	step := if backward || position == none { -1 } else { 1 }
	mut index := if current := position { current + step } else { d.buffer.history.undo_stack.len - 1 }
	for index >= 0 && index < d.buffer.history.undo_stack.len {
		key := d.buffer.history.undo_stack[index].transaction_id().key()
		defer { drop_owned(key) }
		if entry := d.transaction_history[key] {
			if change := entry.change_anchor {
				offset := d.offset_for_anchor(&change)
				if offset != d.cursor {
					d.change_navigation_index = index
					return offset
				}
				if !backward && position == none { return none }
			}
		}
		index += step
	}
	return none
}
