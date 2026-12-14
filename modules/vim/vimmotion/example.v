// SPDX-License-Identifier: GPL-3.0-or-later
module vimmotion

pub fn example_summary() string {
	snapshot := new_snapshot('alphaBeta\n\nnext paragraph'.to_owned(), SnapshotOptions{})
	motion := Motion{ kind: .next_subword_start }
	result := motion.move_point(&snapshot, Point{}, SelectionGoal{}, none, &TextLayoutDetails{}) or { panic('subword motion failed') }
	assert result.point == Point{ column: 5 }
	paragraph := end_of_paragraph(&snapshot, Point{}, 1)
	assert paragraph == Point{ row: 1 }
	return 'vimmotion: Unicode subword at ${result.point.column}; paragraph boundary at row ${paragraph.row}'
}
