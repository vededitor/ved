// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -gc none -cc gcc -enable-globals -no-parallel
module columnarselection

fn results_after_snapshot_scope() PointResults {
	snapshot := DisplaySnapshot{
		tab_rows:    [SnapshotRow{ length: 4, ascii: true }]
		buffer_rows: [SnapshotRow{ length: 4, ascii: true }]
		host:        identity_host()
	}
	queries := [RowQuery{ row: 0, columns: ColumnRange{1, 3} }]
	return points_for_rows(&snapshot, &queries)
}

fn test_scoped_public_results_own_storage_after_snapshot_drops() {
	results := results_after_snapshot_scope()
	assert results.len() == 1
	assert results.at(0).valid
	assert results.at(0).value == PointPair{Point{0, 1}, Point{0, 3}}
}

// This external-library fixture has known UAX #29 boundary positions. It obeys
// GraphemeCursor's streaming protocol, deliberately requesting chunk/context
// continuations so the selected-source implementation is exercised directly.
struct FixtureGraphemes {
	boundaries   []u32
	need_context bool
}

fn (_ &FixtureGraphemes) new_cursor(byte u32, length u32) GraphemeState {
	return GraphemeState{ offset: byte, length: length }
}

fn (_ &FixtureGraphemes) set_cursor(mut cursor GraphemeState, byte u32) {
	cursor.offset = byte
	cursor.payload = [16]u64{}
}

fn (provider &FixtureGraphemes) query(mut cursor GraphemeState, text &string, start u32, kind BoundaryQuery) BoundaryResult {
	if provider.need_context && start > 0 && cursor.payload[2] == 0 {
		return BoundaryResult{ status: .pre_context, byte: start }
	}
	if kind == .check {
		return if cursor.offset in provider.boundaries {
			BoundaryResult{ status: .boundary, byte: cursor.offset }
		} else {
			BoundaryResult{ status: .none }
		}
	}
	if cursor.payload[0] == 0 {
		mut found := false
		mut target := u32(0)
		if kind == .next {
			for boundary in provider.boundaries {
				if boundary > cursor.offset {
					target = boundary
					found = true
					break
				}
			}
		} else {
			for boundary in provider.boundaries {
				if boundary >= cursor.offset { break }
				target = boundary
				found = true
			}
		}
		if !found { return BoundaryResult{ status: .none } }
		cursor.payload[0] = 1
		cursor.payload[1] = u64(target)
	}
	target := u32(cursor.payload[1])
	if target > start + u32(text.len) {
		cursor.offset = start + u32(text.len)
		return BoundaryResult{ status: .next_chunk }
	}
	if target < start {
		cursor.offset = start
		return BoundaryResult{ status: .previous_chunk }
	}
	cursor.offset = target
	cursor.payload[0] = 0
	return BoundaryResult{ status: .boundary, byte: target }
}

fn (_ &FixtureGraphemes) provide_context(mut cursor GraphemeState, text &string, start u32) {
	assert text.len > 0
	assert start + u32(text.len) <= cursor.length
	cursor.payload[2] = 1
}

fn fixture_row(chunks []InputChunk, boundaries []u32) SnapshotRow {
	mut length := u32(0)
	for chunk in chunks { length += u32(chunk.text.len) }
	return SnapshotRow{ length: length, chunks: chunks, graphemes: FixtureGraphemes{ boundaries: boundaries, need_context: true } }
}

fn test_ascii_ranges_invalid_queries_and_saturation() {
	assert example_summary().contains('batched')
	snapshot := DisplaySnapshot{
		tab_rows:    [SnapshotRow{ length: 5, ascii: true }, SnapshotRow{ length: 0, ascii: true }]
		buffer_rows: [SnapshotRow{ length: 5, ascii: true }, SnapshotRow{ length: 0, ascii: true }]
		host:        identity_host()
	}
	rows := new_rows(&snapshot)
	ranges := [PointRange{Point{0, 5}, Point{0, 2}}, PointRange{Point{0, 0}, Point{0, 4}}]
	assert rows.columns_for_ranges(&ranges) == [ColumnRange{2, 5}, ColumnRange{0, 4}]
	queries := [RowQuery{0, ColumnRange{5, 6}}, RowQuery{0, ColumnRange{9, 9}},
		RowQuery{1, ColumnRange{0, 0}}, RowQuery{1, ColumnRange{0, 1}}, RowQuery{9, ColumnRange{0, 0}},
		RowQuery{0, ColumnRange{4, 2}}, RowQuery{0, ColumnRange{1, 0xffffffff}}]
	answers := rows.points_for_rows(&queries)
	assert !answers[0].valid && !answers[3].valid && !answers[4].valid && !answers[5].valid
	assert answers[1].value == PointPair{Point{0, 5}, Point{0, 5}}
	assert answers[2].valid && answers[2].value == PointPair{Point{1, 0}, Point{1, 0}}
	assert answers[6].value == PointPair{Point{0, 1}, Point{0, 5}}
	empty_ranges := []PointRange{}
	empty_queries := []RowQuery{}
	assert rows.columns_for_ranges(&empty_ranges).len == 0
	assert rows.points_for_rows(&empty_queries).len == 0
}

fn test_unicode_split_clusters_floor_reverse_clone_and_lazy_chunks() {
	// e + combining acute, a four-byte emoji, then ASCII. Each UTF-8 scalar
	// is a separate chunk; the combining cluster spans the first two chunks.
	row := fixture_row([InputChunk{ text: '' }, InputChunk{ text: 'e' }, InputChunk{ text: '\u0301' },
		InputChunk{ text: '🦀' }, InputChunk{ text: 'z' }], [u32(0), 3, 7, 8])
	mut text := row_text(&row)
	assert text.chunks.chunks.len == 0
	mut cursor := text.forward_cursor()
	text.floor_forward(mut cursor, 1)
	assert cursor.column == 0 && cursor.boundary.byte() == 0
	assert text.chunks.chunks.len < row.chunks.len
	text.floor_forward(mut cursor, 7)
	assert cursor.column == 2 && cursor.boundary.byte() == 7
	mut fork := cursor.boundary
	assert text.next_boundary(mut fork) == ?u32(8)
	assert cursor.boundary.byte() == 7
	assert text.floor_at(2).byte() == 0
	assert text.floor_at(5).byte() == 3
	text.retreat_to(mut fork, 6)
	assert fork.byte() == 3
	assert text.previous_boundary(mut fork) == ?u32(0)
	assert text.previous_boundary(mut fork) == none
	text.advance_columns(mut fork, 0xffffffff)
	assert fork.byte() == 8
	assert text.next_boundary(mut fork) == none
}

fn test_tabs_are_control_boundaries_and_not_combining_spaces() {
	row := fixture_row([InputChunk{ text: 'é' }, InputChunk{ text: '   ', is_tab: true },
		InputChunk{ text: '\u0301' }, InputChunk{ text: 'x' }], [u32(0), 2, 3, 4, 5, 7, 8])
	mut text := row_text_with_tabs(&row)
	tab := text.chunks.chunk(1)
	assert *text.chunks.chunk_text(tab) == '\t\t\t'
	mut cursor := text.cursor(0)
	mut observed := [u32(0)]
	for { observed << text.next_boundary(mut cursor) or { break } }
	assert observed == [u32(0), 2, 3, 4, 5, 7, 8]
}

fn test_unicode_batch_queries_and_original_buffer_floors() {
	snapshot := DisplaySnapshot{
		tab_rows:    [fixture_row([InputChunk{ text: 'e' }, InputChunk{ text: '\u0301🦀z' }], [u32(0),
			3, 7, 8])]
		buffer_rows: [fixture_row([InputChunk{ text: 'e\u0301' }, InputChunk{ text: '🦀z' }], [u32(0),
			3, 7, 8])]
		host:        identity_host()
	}
	rows := new_rows(&snapshot)
	ranges := [PointRange{Point{0, 7}, Point{0, 0}}, PointRange{Point{0, 2}, Point{0, 6}}]
	assert rows.columns_for_ranges(&ranges) == [ColumnRange{0, 2}, ColumnRange{0, 1}]
	queries := [RowQuery{0, ColumnRange{1, 3}}, RowQuery{0, ColumnRange{0, 1}},
		RowQuery{0, ColumnRange{2, 2}}]
	answers := rows.points_for_rows(&queries)
	assert answers[0].value == PointPair{Point{0, 3}, Point{0, 8}}
	assert answers[1].value == PointPair{Point{0, 0}, Point{0, 3}}
	assert answers[2].value == PointPair{Point{0, 7}, Point{0, 7}}
}

fn fold_fixture(_ &DisplaySnapshot, point Point) ?PointRange {
	if point.row == 0 && point.column >= 2 && point.column < 5 {
		return PointRange{Point{0, 2}, Point{0, 5}}
	}
	return none
}

fn hidden_fixture(_ &DisplaySnapshot, row u32) bool { return row == 1 }

fn virtual_to_point(_ &DisplaySnapshot, point Point) Point {
	return if point.row == 0 && point.column >= 2 && point.column <= 4 {
		Point{0, 2}
	} else {
		point
	}
}

fn test_fold_interior_virtual_projection_hidden_row_and_frontier() {
	snapshot := DisplaySnapshot{
		tab_rows:    [SnapshotRow{ length: 7, ascii: true }, SnapshotRow{ length: 4, ascii: true }]
		buffer_rows: [SnapshotRow{ length: 7, ascii: true }, SnapshotRow{ length: 4, ascii: true }]
		host:        ProjectionHost{
			point_to_tab:      identity_projection
			tab_to_point:      virtual_to_point
			tab_to_fold:       identity_projection
			fold_to_tab:       identity_projection
			point_to_display:  identity_projection
			display_to_fold:   identity_projection
			placeholder_range: fold_fixture
			is_block_line:     hidden_fixture
		}
	}
	rows := new_rows(&snapshot)
	queries := [RowQuery{0, ColumnRange{3, 4}}, RowQuery{0, ColumnRange{4, 4}},
		RowQuery{0, ColumnRange{5, 6}}, RowQuery{1, ColumnRange{1, 2}}]
	answers := rows.points_for_rows(&queries)
	assert answers[0].value == PointPair{Point{0, 2}, Point{0, 2}}
	assert answers[1].value == PointPair{Point{0, 2}, Point{0, 2}}
	assert answers[2].value == PointPair{Point{0, 5}, Point{0, 6}}
	assert !answers[3].valid
}
