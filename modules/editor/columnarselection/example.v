// SPDX-License-Identifier: GPL-3.0-or-later
module columnarselection

pub fn example_summary() string {
	snapshot := DisplaySnapshot{
		tab_rows:    [SnapshotRow{ length: 5, ascii: true }, SnapshotRow{ length: 3, ascii: true }]
		buffer_rows: [SnapshotRow{ length: 5, ascii: true }, SnapshotRow{ length: 3, ascii: true }]
		host:        identity_host()
	}
	ranges := [PointRange{ start: Point{0, 4}, end: Point{0, 1} }]
	columns := columns_for_ranges(&snapshot, &ranges)
	queries := [RowQuery{ row: 1, columns: columns.at(0) },
		RowQuery{ row: 1, columns: ColumnRange{3, 3} }]
	points := points_for_rows(&snapshot, &queries)
	assert columns.len() == 1 && columns.at(0) == ColumnRange{1, 4}
	assert points.at(0).valid && points.at(0).value == PointPair{Point{1, 1}, Point{1, 3}}
	assert points.at(1).valid && points.at(1).value.start == Point{1, 3}
	return 'Columnar selection: borrowed snapshot, batched ranges and clipped row endpoints'
}
