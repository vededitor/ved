// SPDX-License-Identifier: GPL-3.0-or-later
module editorsplit

import modules.text.multibuffer
import modules.editor.blockmap

pub fn example_summary() string {
	source := multibuffer.PointRange{start: multibuffer.Point{row: 4}, end: multibuffer.Point{row: 8}}
	target := multibuffer.PointRange{start: multibuffer.Point{row: 7}, end: multibuffer.Point{row: 11}}
	patch := [blockmap.PointEdit{old: multibuffer.PointRange{start: multibuffer.Point{row: 5}, end: multibuffer.Point{row: 6}}, new: multibuffer.PointRange{start: multibuffer.Point{row: 8}, end: multibuffer.Point{row: 9}}}]
	projected := patch_between_ranges(multibuffer.PointRange{end: multibuffer.Point{row: 4}}, multibuffer.PointRange{end: multibuffer.Point{row: 4}}, source, target, &patch, source)
	return 'Editor split: ${projected.edits.len} projected edits; ${projected.source_excerpt_range.end.row} excerpt rows'
}
