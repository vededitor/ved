// SPDX-License-Identifier: GPL-3.0-or-later
module vimmotion

// Native Tree-sitter captures are supplied by DisplaySnapshot.objects. The
// query's maximum start depth and every local filter/order decision are kept.
pub fn method_motion(snapshot &DisplaySnapshot, from Point, times int, direction Direction, is_start bool) Point {
	if !snapshot.singleton { return from }
	mut point := from
	for _ in 0 .. times {
		offset := snapshot.to_offset(point, .left)
		mut destination := offset
		mut found := false
		for object in snapshot.objects {
			if object.start_depth > 4 || object.kind != .around_function { continue }
			relevant := if is_start { object.range.start } else { object.range.end }
			if direction == .prev && relevant < offset {
				if !found || relevant > destination {
					destination = relevant
					found = true
				}
			} else if direction == .next && relevant > offset + 1 {
				if !found || relevant < destination {
					destination = relevant
					found = true
				}
			}
		}
		next := snapshot.clip(snapshot.from_offset(destination), .left)
		if next == point { break }
		point = next
	}
	return point
}

pub fn comment_motion(snapshot &DisplaySnapshot, from Point, times int, direction Direction) Point {
	if !snapshot.singleton { return from }
	mut point := from
	for _ in 0 .. times {
		offset := snapshot.to_offset(point, .left)
		mut destination := offset
		mut found := false
		for object in snapshot.objects {
			if object.start_depth > 6 || object.kind != .around_comment { continue }
			relevant := if direction == .prev { object.range.start } else { object.range.end }
			if direction == .prev && relevant < offset {
				if !found || relevant > destination {
					destination = relevant
					found = true
				}
			} else if direction == .next && relevant > offset + 1 {
				if !found || relevant < destination {
					destination = relevant
					found = true
				}
			}
		}
		next := snapshot.clip(snapshot.from_offset(destination), .left)
		if next == point { break }
		point = next
	}
	return point
}

pub fn section_motion(snapshot &DisplaySnapshot, from Point, times int, direction Direction, is_start bool) Point {
	mut point := from
	if snapshot.singleton {
		for _ in 0 .. times {
			offset := snapshot.to_offset(point, .left)
			mut possibilities := []TextObjectRange{}
			// Sections are top-level, analogous to Vim's '{' in the first column.
			// Limiting start depth also avoids the expensive unbounded query.
			for object in snapshot.objects {
				if object.start_depth > 3 || object.kind !in [.around_class, .around_function] {
					continue
				}
				if direction == .prev && object.range.start > offset { continue }
				if direction == .next && object.range.end < offset { continue }
				possibilities << object
			}
			possibilities.sort(a.range.start < b.range.start)
			mut previous_end := ?int(none)
			mut found := false
			mut destination := if direction == .prev { 0 } else { snapshot.text.len }
			for object in possibilities {
				if object.kind == .around_function {
					if previous := previous_end {
						if previous > object.range.start { continue }
					}
				}
				previous_end = object.range.end
				relevant := if is_start { object.range.start } else { object.range.end }
				if direction == .prev && relevant < offset {
					if !found || relevant > destination {
						destination = relevant
						found = true
					}
				} else if direction == .next && relevant > offset + 1 {
					if !found || relevant < destination {
						destination = relevant
						found = true
					}
				}
			}
			next := snapshot.clip(snapshot.from_offset(destination), .left)
			if next == point { break }
			point = next
		}
		return point
	}
	for _ in 0 .. times {
		next := snapshot.project(ProjectionRequest{ kind: if is_start {
			.excerpt_start
		} else {
			.excerpt_end
		}, point: point, direction: direction }).point
		if next == point { break }
		point = next
	}
	return point
}

pub fn matches_indent_type(target &LineIndent, current &LineIndent, kind IndentType) bool {
	return match kind {
		.lesser { target.spaces < current.spaces || target.tabs < current.tabs }
		.greater { target.spaces > current.spaces || target.tabs > current.tabs }
		.same { target.spaces == current.spaces && target.tabs == current.tabs }
	}
}

pub fn indent_motion(snapshot &DisplaySnapshot, from Point, times int, direction Direction, kind IndentType) Point {
	mut point := from
	current := snapshot.line_indent(snapshot.to_buffer(point).row)
	if current.empty { return point }
	maximum := snapshot.to_buffer(snapshot.max_point()).row
	for _ in 0 .. times {
		row := snapshot.to_buffer(point).row
		mut target := row
		if direction == .next {
			for candidate := row + 1; candidate <= maximum; candidate++ {
				indent := snapshot.line_indent(candidate)
				if !indent.empty && matches_indent_type(&indent, &current, kind) {
					target = candidate
					break
				}
			}
		} else {
			for candidate := row - 1; candidate >= 0; candidate-- {
				indent := snapshot.line_indent(candidate)
				if !indent.empty && matches_indent_type(&indent, &current, kind) {
					target = candidate
					break
				}
			}
		}
		candidate := snapshot.project(ProjectionRequest{ kind: .from_buffer, point: Point{ row: target }, bias: .right }).point
		next := first_non_whitespace(snapshot, false, candidate)
		if next == point { break }
		point = next
	}
	return point
}
