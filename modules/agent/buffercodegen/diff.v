// SPDX-License-Identifier: GPL-3.0-or-later
module buffercodegen

fn apply_edits(host &Host, mut state AlternativeState, edits &[]Edit) ! {
	core := host.core.get()
	buffer := state.buffer.id()
	// Finalize the prior transaction so agent changes never group with user edits.
	// BEGIN adapted buffer_codegen L995-L995
	// Finalize the last transaction before starting an agent edit so user changes
	// are never grouped with generated changes.
	// END adapted buffer_codegen
	core.api.finalize_transaction(core.id, buffer)!
	core.api.start_transaction(core.id, buffer)!
	core.api.edit(core.id, buffer, edits)!
	transaction := core.api.end_agent_transaction(core.id, buffer)!
	if transaction.present {
		if state.transformation_transaction_id.present {
			// Every agent edit belongs to its first transformation transaction.
			// BEGIN adapted buffer_codegen L1004-L1004
			// Merge every later agent-edit transaction into the first transformation
			// transaction, preserving one undo step for the generated replacement.
			// END adapted buffer_codegen
			core.api.merge_transactions(core.id, buffer, transaction.value, state.transformation_transaction_id.value)!
		} else {
			state.transformation_transaction_id = transaction
			core.api.finalize_transaction(core.id, buffer)!
		}
	}
}

fn reapply_line_based_diff(host &Host, mut state AlternativeState, operations &[]LineOperation) ! {
	old_range := PointRange{ start: state.snapshot.point(state.range.start)!, end: state.snapshot.point(state.range.end)! }
	current := snapshot(host, &state.buffer)!
	new_range := PointRange{ start: current.point(state.range.start)!, end: current.point(state.range.end)! }
	mut old_row := old_range.start.row
	mut new_row := new_range.start.row
	state.diff.deleted_row_ranges.clear()
	state.diff.inserted_row_ranges.clear()
	for operation in operations {
		if operation.lines < 0 { return error('negative line operation') }
		match operation.kind {
			.keep {
				old_row += operation.lines
				new_row += operation.lines
			}
			.delete {
				if operation.lines == 0 { return error('zero-line deletion') }
				old_end := old_row + operation.lines - 1
				anchor := current.point_anchor(Point{ row: new_row }, .left)!
				last := state.diff.deleted_row_ranges.len - 1
				if last >= 0 && state.diff.deleted_row_ranges[last].end + 1 == old_row {
					previous := state.diff.deleted_row_ranges[last]
					state.diff.deleted_row_ranges[last] = DeletedRows{ at: previous.at, start: previous.start, end: old_end }
				} else {
					state.diff.deleted_row_ranges << DeletedRows{ at: anchor, start: old_row, end: old_end }
				}
				old_row += operation.lines
			}
			.insert {
				if operation.lines == 0 { return error('zero-line insertion') }
				end_row := new_row + operation.lines - 1
				start := current.point_anchor(Point{ row: new_row }, .left)!
				end := current.point_anchor(Point{ row: end_row, column: line_len(&current.content, end_row)! }, .left)!
				state.diff.inserted_row_ranges << AnchorRange{ start: start, end: end }
				new_row += operation.lines
			}
		}
		state.notifications++
	}
}

fn reapply_batch_diff(host &Host, mut state AlternativeState) ! {
	old_range := PointRange{ start: state.snapshot.point(state.range.start)!, end: state.snapshot.point(state.range.end)! }
	current := snapshot(host, &state.buffer)!
	new_range := PointRange{ start: current.point(state.range.start)!, end: current.point(state.range.end)! }
	old_start := offset_at(&state.snapshot.content, Point{ row: old_range.start.row })!
	old_end := offset_at(&state.snapshot.content, Point{ row: old_range.end.row, column: line_len(&state.snapshot.content, old_range.end.row)! })!
	new_start := offset_at(&current.content, Point{ row: new_range.start.row })!
	new_end := offset_at(&current.content, Point{ row: new_range.end.row, column: line_len(&current.content, new_range.end.row)! })!
	old_text := state.snapshot.content[old_start..old_end].clone()
	new_text := current.content[new_start..new_end].clone()
	core := host.core.get()
	changes := core.api.line_diff(core.id, &old_text, &new_text)!
	mut deleted := []DeletedRows{}
	mut inserted := []AnchorRange{}
	for change in changes {
		old_rows := OffsetRange{ start: old_range.start.row + change.old_rows.start, end: old_range.start.row + change.old_rows.end }
		new_rows := OffsetRange{ start: new_range.start.row + change.new_rows.start, end: new_range.start.row + change.new_rows.end }
		if old_rows.start != old_rows.end {
			deleted << DeletedRows{ at: current.point_anchor(Point{ row: new_rows.start }, .left)!, start: old_rows.start, end: old_rows.end - 1 }
		}
		if new_rows.start != new_rows.end {
			end_row := new_rows.end - 1
			inserted << AnchorRange{
				start: current.point_anchor(Point{ row: new_rows.start }, .left)!
				end:   current.point_anchor(Point{ row: end_row, column: line_len(&current.content, end_row)! }, .left)!
			}
		}
	}
	state.diff.deleted_row_ranges = deleted
	state.diff.inserted_row_ranges = inserted
	state.notifications++
}

fn apply_diff_batch(host &Host, mut state AlternativeState, mut generation Generation, batch &DiffBatch) ! {
	state.last_equal_ranges.clear()
	mut edits := []Edit{}
	for operation in batch.char_operations {
		match operation.kind {
			.insert {
				anchor := generation.snapshot.anchor(generation.edit_start, .right)!
				edits << Edit{ range: AnchorRange{ start: anchor, end: anchor }, text: operation.text.clone() }
			}
			.delete, .keep {
				end := generation.edit_start + operation.bytes
				if operation.bytes < 0 { return error('negative character operation length') }
				range := AnchorRange{
					start: generation.snapshot.anchor(generation.edit_start, .right)!
					end:   generation.snapshot.anchor(end, .left)!
				}
				generation.edit_start = end
				if operation.kind == .delete {
					edits << Edit{ range: range }
				} else {
					state.last_equal_ranges << range
				}
			}
		}
	}
	if state.active {
		apply_edits(host, mut state, &edits)!
		reapply_line_based_diff(host, mut state, &batch.line_operations)!
	}
	for edit in edits { state.edits << edit.clone() }
	state.line_operations = batch.line_operations.clone()
	state.edit_position = generation.snapshot.anchor(generation.edit_start, .right)!
	state.has_edit_position = true
	state.notifications++
}
