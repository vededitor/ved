// SPDX-License-Identifier: GPL-3.0-or-later
module wrapmap

pub struct WrapSnapshot implements Owned, IClone, Drop {
mut:
	tab_snapshot TabSnapshot
	transforms   []Transform
	interpolated bool
}

pub fn new_snapshot(tab TabSnapshot) WrapSnapshot {
	mut transforms := []Transform{}
	summary := tab.text_summary()
	if summary.lines != Point{} { transforms << isomorphic(summary) }
	return WrapSnapshot{ tab_snapshot: tab, transforms: transforms, interpolated: true }
}

pub fn (s &WrapSnapshot) clone() WrapSnapshot {
	return WrapSnapshot{ tab_snapshot: s.tab_snapshot.clone(), transforms: s.transforms.clone(), interpolated: s.interpolated }
}

@[markused]
pub fn (mut s WrapSnapshot) drop() {
	s.tab_snapshot.drop()
	s.transforms = []Transform{}
}

pub fn (s &'a WrapSnapshot) deref['a]() &'a TabSnapshot { return &s.tab_snapshot }

pub fn (s &WrapSnapshot) is_interpolated() bool { return s.interpolated }

pub fn (s &WrapSnapshot) max_point() WrapPoint {
	return WrapPoint{ point: total(&s.transforms).output.lines }
}

pub fn (s &WrapSnapshot) longest_row() u32 { return total(&s.transforms).output.longest_row }

pub fn (s &WrapSnapshot) line_len(row u32) u32 {
	c := find_transform(&s.transforms, Point{ row: row + 1 }, false, .left)
	if c.index < s.transforms.len && !s.transforms[c.index].wrapped {
		over := row - c.start.output.lines.row
		tab_row := c.start.input.lines.row + over
		len := s.tab_snapshot.line_len(tab_row)
		return if over == 0 {
			c.start.output.lines.column + len - c.start.input.lines.column
		} else {
			len
		}
	}
	return c.start.output.lines.column
}

pub fn (s &WrapSnapshot) soft_wrap_indent(row u32) ?u32 {
	c := find_transform(&s.transforms, Point{ row: row + 1 }, false, .left)
	if c.index < s.transforms.len && s.transforms[c.index].wrapped {
		return s.transforms[c.index].summary.output.lines.column
	}
	return none
}

pub fn (s &WrapSnapshot) to_tab_point(point WrapPoint) Point {
	c := find_transform(&s.transforms, point.point, false, .right)
	return if c.index < s.transforms.len && !s.transforms[c.index].wrapped {
		c.start.input.lines.add(point.point.sub(c.start.output.lines))
	} else {
		c.start.input.lines
	}
}

pub fn (s &WrapSnapshot) tab_point_to_wrap_point(point Point) WrapPoint {
	c := find_transform(&s.transforms, point, true, .right)
	return WrapPoint{ point: c.start.output.lines.add(point.sub(c.start.input.lines)) }
}

pub fn (s &WrapSnapshot) to_point(point WrapPoint, bias Bias) !Point {
	d := s.tab_snapshot.data.get()
	return d.convert(d.resource.get(), .to_buffer, s.to_tab_point(point), bias)
}

pub fn (s &WrapSnapshot) make_wrap_point(point Point, bias Bias) !WrapPoint {
	d := s.tab_snapshot.data.get()
	return s.tab_point_to_wrap_point(d.convert(d.resource.get(), .from_buffer, point, bias)!)
}

pub fn (s &WrapSnapshot) clip_point(point WrapPoint, bias Bias) !WrapPoint {
	mut p := point
	if bias == .left {
		c := find_transform(&s.transforms, p.point, false, .right)
		if c.index < s.transforms.len && s.transforms[c.index].wrapped {
			p = WrapPoint{ point: c.start.output.lines }
			p.point.column--
		}
	}
	return s.tab_point_to_wrap_point(s.tab_snapshot.clip(s.to_tab_point(p), bias)!)
}

pub fn (s &WrapSnapshot) prev_row_boundary(point WrapPoint) u32 {
	if s.transforms.len == 0 { return 0 }
	p := Point{ row: point.row() }
	mut c := find_transform(&s.transforms, p, false, .right)
	if c.index == s.transforms.len { c = cursor_at(&s.transforms, c.index - 1) }
	for {
		t := s.transforms[c.index]
		if !t.wrapped {
			if t.summary.input.lines.row > 1 {
				return min_u32(c.end.output.lines.row - 1, p.row)
			} else if c.start.input.lines.column == 0 {
				return min_u32(c.end.output.lines.row, p.row)
			}
		}
		if c.index == 0 { break }
		c = cursor_at(&s.transforms, c.index - 1)
	}
	return 0
}

pub fn (s &WrapSnapshot) next_row_boundary(point WrapPoint) ?u32 {
	p := point.point.add(Point{ row: 1 })
	mut c := find_transform(&s.transforms, p, false, .right)
	for c.index < s.transforms.len {
		if !s.transforms[c.index].wrapped && c.start.input.lines.column == 0 {
			return max_u32(c.start.output.lines.row, p.row)
		}
		c = cursor_at(&s.transforms, c.index + 1)
	}
	return none
}

pub fn (s &WrapSnapshot) text_summary_for_range(rows RowRange) TextSummary {
	mut summary := TextSummary{}
	start := Point{ row: rows.start }
	end := Point{ row: rows.end }
	mut c := find_transform(&s.transforms, start, false, .right)
	if c.index < s.transforms.len {
		t := s.transforms[c.index]
		a := start.sub(c.start.output.lines)
		b := point_min(end, c.end.output.lines).sub(c.start.output.lines)
		if !t.wrapped {
			summary.add(s.tab_snapshot.range_summary(PointRange{ start: c.start.input.lines.add(a), end: c.start.input.lines.add(b) }))
		} else {
			assert a.row == b.row
			len := b.column - a.column
			summary.add(TextSummary{ lines: Point{ column: len }, first_line_chars: len, last_line_chars: len, longest_row_chars: len })
		}
		c = cursor_at(&s.transforms, c.index + 1)
	}
	if rows.end > c.start.output.lines.row {
		for c.index < s.transforms.len && !point_before(end, c.end.output.lines) {
			summary.add(s.transforms[c.index].summary.output)
			c = cursor_at(&s.transforms, c.index + 1)
		}
		if c.index < s.transforms.len {
			t := s.transforms[c.index]
			offset := end.sub(c.start.output.lines)
			if !t.wrapped {
				summary.add(s.tab_snapshot.range_summary(PointRange{ start: c.start.input.lines, end: c.start.input.lines.add(offset) }))
			} else {
				assert offset == Point{ row: 1 }
				summary.add(TextSummary{ lines: Point{ row: 1 } })
			}
		}
	}
	return summary
}

pub fn (s &WrapSnapshot) compute_edits(tab_edits &[]TabEdit, next &WrapSnapshot) WrapPatch {
	mut edits := []WrapEdit{}
	for edit in *tab_edits {
		old_start := Point{ row: edit.old.start.row }
		old_end := edit.old.end.add(Point{ row: 1 })
		new_start := Point{ row: edit.new.start.row }
		new_end := edit.new.end.add(Point{ row: 1 })
		a := find_transform(&s.transforms, old_start, true, .right)
		b := find_transform(&s.transforms, old_end, true, .right)
		c := find_transform(&next.transforms, new_start, true, .right)
		d := find_transform(&next.transforms, new_end, true, .right)
		edits << WrapEdit{ old: RowRange{ start: a.start.output.lines.add(old_start.sub(a.start.input.lines)).row, end: b.start.output.lines.add(old_end.sub(b.start.input.lines)).row }, new: RowRange{ start: c.start.output.lines.add(new_start.sub(c.start.input.lines)).row, end: d.start.output.lines.add(new_end.sub(d.start.input.lines)).row } }
	}
	return WrapPatch{ edits: consolidate_wrap_edits(edits) }
}

pub fn (mut s WrapSnapshot) interpolate(next TabSnapshot, edits &[]TabEdit) WrapPatch {
	mut transforms := []Transform{}
	if edits.len == 0 {
		transforms = s.transforms.clone()
	} else if !total(&s.transforms).has_wraps() && next.text_summary().lines != Point{} {
		transforms << isomorphic(next.text_summary())
	} else {
		first := find_transform(&s.transforms, (*edits)[0].old.start, true, .right)
		transforms = s.transforms[..first.index].clone()
		for i in 0 .. edits.len {
			edit := (*edits)[i]
			position := total(&transforms).input.lines
			if point_before(position, edit.new.start) {
				push_isomorphic(mut transforms, next.range_summary(PointRange{ start: position, end: edit.new.start }))
			}
			if edit.new.start != edit.new.end {
				push_isomorphic(mut transforms, next.range_summary(edit.new))
			}
			c := find_transform(&s.transforms, edit.old.end, true, .right)
			if i + 1 < edits.len {
				next_start := (*edits)[i + 1].old.start
				if point_before(c.end.input.lines, next_start) {
					if point_before(edit.old.end, c.end.input.lines) {
						push_isomorphic(mut transforms, s.tab_snapshot.range_summary(PointRange{ start: edit.old.end, end: c.end.input.lines }))
					}
					following := find_transform(&s.transforms, next_start, true, .right)
					from := if c.index < s.transforms.len { c.index + 1 } else { c.index }
					for j in from .. following.index { transforms << s.transforms[j] }
				}
			} else {
				if point_before(edit.old.end, c.end.input.lines) {
					push_isomorphic(mut transforms, s.tab_snapshot.range_summary(PointRange{ start: edit.old.end, end: c.end.input.lines }))
				}
				from := if c.index < s.transforms.len { c.index + 1 } else { c.index }
				for j in from .. s.transforms.len { transforms << s.transforms[j] }
			}
		}
	}
	mut old := s.clone()
	defer { old.drop() }
	s.tab_snapshot = next
	s.transforms = transforms
	s.interpolated = true
	s.check_invariants()
	return old.compute_edits(edits, &s)
}

pub fn (s &WrapSnapshot) check_invariants() {
	assert total(&s.transforms).input.lines == s.tab_snapshot.max_point()
	for i in 1 .. s.transforms.len {
		assert s.transforms[i - 1].wrapped != s.transforms[i].wrapped
	}
}

pub struct WrapPointCursor implements Owned {
mut:
	snapshot WrapSnapshot
	index    int
	did_seek bool
}

pub fn (s &WrapSnapshot) wrap_point_cursor() WrapPointCursor {
	return WrapPointCursor{ snapshot: s.clone() }
}

pub fn (mut c WrapPointCursor) reset() {
	c.index = 0
	c.did_seek = false
}

pub fn (mut c WrapPointCursor) map(point Point) WrapPoint {
	found := find_transform(&c.snapshot.transforms, point, true, .right)
	c.index = found.index
	c.did_seek = true
	return WrapPoint{ point: found.start.output.lines.add(point.sub(found.start.input.lines)) }
}
