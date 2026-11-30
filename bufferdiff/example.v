// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

// Exercise production staging and point mapping without inventing an external
// histogram implementation. This fixture explicitly supplies an absent base.
pub fn example_summary() string {
	buffer := local_text_snapshot(1, 1, 'hello\n')
	base := local_text_snapshot(2, 2, '')
	hunks := compute_hunks(&base, false, &buffer, &DiffOptions{}, &DiffAdapters{}) or { panic(err) }
	snapshot := DiffSnapshot{ hunks: hunks.values, buffer_snapshot: buffer.clone(), base_text: base.clone() }
	visible := snapshot_hunks(&snapshot, &buffer)
	result := snapshot_compute_uncommitted_index_edits(&snapshot, &snapshot, true, &visible, &buffer, true)
	mapped := snapshot_buffer_point_to_base_text_point(&snapshot, Point{ row: 1 }, &buffer)
	return 'bufferdiff: ${visible.values.len} added-file hunk; ${result.index.edits.len} staged edit; base point ${mapped.row}:${mapped.column}'
}
