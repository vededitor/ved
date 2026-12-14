// SPDX-License-Identifier: GPL-3.0-or-later
module foldmap

import modules.text.textrope

pub fn (point &FoldPoint) to_inlay_point(snapshot &FoldSnapshot) InlayPoint {
	found := seek_point(&snapshot.transforms, point.point, false, .right)
	overshoot := point.point.sub(&found.start.output.lines)
	return InlayPoint{found.start.input.lines.add(&overshoot)}
}

pub fn (point &FoldPoint) to_offset(snapshot &FoldSnapshot) FoldOffset {
	found := seek_point(&snapshot.transforms, point.point, false, .right)
	overshoot := point.point.sub(&found.start.output.lines)
	mut offset := found.start.output.len
	if overshoot != Point{} {
		assert found.index < snapshot.transforms.len, 'display point out of range'
		assert !snapshot.transforms[found.index].is_fold()
		end_point := found.start.input.lines.add(&overshoot)
		offset += snapshot.inlay_snapshot.to_offset(end_point) - found.start.input.len
	}
	return FoldOffset{offset}
}

pub fn (offset &FoldOffset) to_point(snapshot &FoldSnapshot) FoldPoint {
	found := seek_offset(&snapshot.transforms, offset.value, false, .right)
	overshoot := if found.index >= snapshot.transforms.len || snapshot.transforms[found.index].is_fold() {
		Point{0, u32(offset.value - found.start.output.len)}
	} else {
		inlay_offset := found.start.input.len + offset.value - found.start.output.len
		inlay_point := snapshot.inlay_snapshot.to_point(inlay_offset)
		inlay_point.sub(&found.start.input.lines)
	}
	return FoldPoint{found.start.output.lines.add(&overshoot)}
}

pub fn (snapshot &FoldSnapshot) is_inlay_offset_folded(offset InlayOffset) bool {
	found := seek_offset(&snapshot.transforms, offset.value, true, .right)
	return found.index < snapshot.transforms.len && snapshot.transforms[found.index].is_fold()
}

pub fn (snapshot &FoldSnapshot) fold_width(id FoldId) ?f32 {
	entry := snapshot.metadata[id.value] or { return none }
	return entry.width
}

pub fn (snapshot &FoldSnapshot) has_folds() bool { return snapshot.folds.len != 0 }

pub fn (snapshot &FoldSnapshot) fold_count() int { return snapshot.folds.len }

pub fn (snapshot &FoldSnapshot) len() FoldOffset {
	return FoldOffset{prefix(&snapshot.transforms, snapshot.transforms.len).output.len}
}

pub fn (snapshot &FoldSnapshot) max_point() FoldPoint {
	return FoldPoint{prefix(&snapshot.transforms, snapshot.transforms.len).output.lines}
}

pub fn (snapshot &FoldSnapshot) line_len(row u32) u32 {
	start := new_fold_point(row, 0).to_offset(snapshot).value
	end := if row >= snapshot.max_point().row() {
		snapshot.len().value
	} else {
		new_fold_point(row + 1, 0).to_offset(snapshot).value - 1
	}
	return u32(end - start)
}

pub fn (snapshot &FoldSnapshot) text_summary_for_range(range PointRange) TextSummary {
	mut summary := TextSummary{}
	found := seek_point(&snapshot.transforms, range.start.point, false, .right)
	if found.index < snapshot.transforms.len {
		start := range.start.point.sub(&found.start.output.lines)
		end := min_point(range.end.point, found.end.output.lines).sub(&found.start.output.lines)
		summary = snapshot.partial_summary(found, start, end)
	}
	if range.end.point.cmp(&found.end.output.lines) > 0 {
		mut index := found.index + 1
		for index < snapshot.transforms.len {
			position := at(&snapshot.transforms, index)
			if position.end.output.lines.cmp(&range.end.point) > 0 { break }
			summary.add_assign(&snapshot.transforms[index].value.output)
			index++
		}
		if index < snapshot.transforms.len {
			position := at(&snapshot.transforms, index)
			end := range.end.point.sub(&position.start.output.lines)
			last := snapshot.partial_summary(position, Point{}, end)
			summary.add_assign(&last)
		}
	}
	return summary
}

fn (snapshot &FoldSnapshot) partial_summary(position Position, start Point, end Point) TextSummary {
	transform := &snapshot.transforms[position.index]
	if transform.is_fold() {
		text := transform.placeholders[0].text[int(start.column)..int(end.column)]
		return textrope.summary_from_text(&text)
	}
	inlay_start := snapshot.inlay_snapshot.to_offset(position.start.input.lines.add(&start))
	inlay_end := snapshot.inlay_snapshot.to_offset(position.start.input.lines.add(&end))
	return snapshot.inlay_snapshot.text_summary_for_range(OffsetRange{inlay_start, inlay_end})
}

pub fn (snapshot &FoldSnapshot) to_fold_point(point InlayPoint, bias Bias) FoldPoint {
	found := seek_point(&snapshot.transforms, point.point, true, .right)
	return snapshot.map_point_at(point, bias, found)
}

fn (snapshot &FoldSnapshot) map_point_at(point InlayPoint, bias Bias, found Position) FoldPoint {
	if found.index < snapshot.transforms.len && snapshot.transforms[found.index].is_fold() {
		return FoldPoint{if bias == .left || point.point == found.start.input.lines {
			found.start.output.lines
		} else {
			found.end.output.lines
		}}
	}
	overshoot := point.point.sub(&found.start.input.lines)
	return FoldPoint{min_point(found.start.output.lines.add(&overshoot), found.end.output.lines)}
}

pub fn (snapshot &FoldSnapshot) intersects_fold(offset int) bool {
	return snapshot.is_inlay_offset_folded(InlayOffset{snapshot.inlay_snapshot.to_inlay_offset(offset)})
}

pub fn (snapshot &FoldSnapshot) is_line_folded(buffer_row u32) bool {
	mut point := snapshot.inlay_snapshot.to_inlay_point(Point{buffer_row, 0})
	mut cursor := seek_point(&snapshot.transforms, point, true, .right)
	for cursor.index < snapshot.transforms.len {
		buffer_point := snapshot.inlay_snapshot.to_buffer_point(point)
		if buffer_point.row != buffer_row { return false }
		if snapshot.transforms[cursor.index].is_fold() { return true }
		if cursor.end.input.lines.row == point.row {
			cursor = at(&snapshot.transforms, cursor.index + 1)
		} else {
			point.add_assign(&Point{1, 0})
			cursor = seek_point(&snapshot.transforms, point, true, .right)
		}
	}
	return false
}

pub fn (snapshot &FoldSnapshot) placeholder_range_at(point FoldPoint) ?PointRange {
	found := seek_point(&snapshot.transforms, point.point, false, .right)
	if found.index >= snapshot.transforms.len || !snapshot.transforms[found.index].is_fold() {
		return none
	}
	return PointRange{FoldPoint{found.start.output.lines}, FoldPoint{found.end.output.lines}}
}

pub fn (snapshot &FoldSnapshot) clip_point(point FoldPoint, bias Bias) FoldPoint {
	found := seek_point(&snapshot.transforms, point.point, false, .right)
	if found.index >= snapshot.transforms.len { return snapshot.max_point() }
	if snapshot.transforms[found.index].is_fold() {
		return FoldPoint{if point.point == found.start.output.lines || bias == .left {
			found.start.output.lines
		} else {
			found.end.output.lines
		}}
	}
	overshoot := point.point.sub(&found.start.output.lines)
	inlay_point := found.start.input.lines.add(&overshoot)
	clipped := snapshot.inlay_snapshot.clip_point(inlay_point, bias)
	local := clipped.sub(&found.start.input.lines)
	return FoldPoint{found.start.output.lines.add(&local)}
}

pub struct FoldsInRange implements Owned, Drop {
	snapshot FoldSnapshot
	indices  []int
mut:
	index int
}

pub fn (snapshot &FoldSnapshot) folds_in_range(range OffsetRange) FoldsInRange {
	return FoldsInRange{ snapshot: snapshot.clone(), indices: intersecting_folds(&snapshot.inlay_snapshot, &snapshot.folds, range, false) }
}

pub fn (mut folds FoldsInRange) next() ?Fold {
	if folds.index >= folds.indices.len { return none }
	index := folds.indices[folds.index]
	folds.index++
	return folds.snapshot.folds[index].clone()
}

@[markused]
pub fn (mut folds FoldsInRange) drop() {
	folds.snapshot.drop()
	unsafe { folds.indices.free() }
}

pub struct FoldPointCursor implements Owned, Drop {
	snapshot FoldSnapshot
mut:
	index    int
	did_seek bool
}

pub fn (snapshot &FoldSnapshot) fold_point_cursor() FoldPointCursor {
	return FoldPointCursor{ snapshot: snapshot.clone() }
}

@[markused]
pub fn (mut cursor FoldPointCursor) drop() { cursor.snapshot.drop() }

pub fn (mut cursor FoldPointCursor) reset() {
	cursor.index = 0
	cursor.did_seek = false
}

pub fn (mut cursor FoldPointCursor) map(point InlayPoint, bias Bias) FoldPoint {
	if cursor.did_seek {
		start := prefix(&cursor.snapshot.transforms, cursor.index).input.lines
		assert point.point.cmp(&start) >= 0, 'cannot seek backward'
	}
	found := seek_point(&cursor.snapshot.transforms, point.point, true, .right)
	cursor.did_seek = true
	cursor.index = found.index
	return cursor.snapshot.map_point_at(point, bias, found)
}

pub struct FoldRows implements Owned, IClone, Drop {
	snapshot FoldSnapshot
mut:
	index      int
	input_row  u32
	fold_point FoldPoint
}

pub fn (snapshot &FoldSnapshot) row_infos(start_row u32) FoldRows {
	assert start_row <= snapshot.max_point().row(), 'invalid display row ${start_row}'
	mut rows := FoldRows{ snapshot: snapshot.clone() }
	rows.seek(start_row)
	return rows
}

pub fn (rows &FoldRows) clone() FoldRows {
	return FoldRows{ snapshot: rows.snapshot.clone(), index: rows.index, input_row: rows.input_row, fold_point: rows.fold_point }
}

@[markused]
pub fn (mut rows FoldRows) drop() { rows.snapshot.drop() }

pub fn (mut rows FoldRows) seek(row u32) {
	point := Point{row, 0}
	found := seek_point(&rows.snapshot.transforms, point, false, .left)
	overshoot := point.sub(&found.start.output.lines)
	inlay := found.start.input.lines.add(&overshoot)
	rows.index = found.index
	rows.input_row = inlay.row
	rows.fold_point = FoldPoint{point}
}

pub fn (mut rows FoldRows) next() ?RowInfo {
	mut traversed := false
	for {
		position := at(&rows.snapshot.transforms, rows.index)
		if rows.fold_point.point.cmp(&position.end.output.lines) <= 0 { break }
		rows.index++
		traversed = true
		if rows.index >= rows.snapshot.transforms.len { break }
	}
	if rows.index >= rows.snapshot.transforms.len { return none }
	if traversed {
		rows.input_row = prefix(&rows.snapshot.transforms, rows.index).input.lines.row
		_ = rows.snapshot.inlay_snapshot.row_info(rows.input_row)
		rows.input_row++
	}
	rows.fold_point.point.row++
	result := rows.snapshot.inlay_snapshot.row_info(rows.input_row)
	rows.input_row++
	return result
}
