// SPDX-License-Identifier: GPL-3.0-or-later
module editormovement

// An exclusively borrowed mutable predicate preserves Rust &mut dyn FnMut.
pub interface Boundary {
mut:
	matches(left rune, right rune) bool
}

pub fn find_preceding_boundary_point(buffer &BufferSnapshot, from Point, range FindRange, mut predicate Boundary) Point {
	mut previous := ?rune(none)
	mut offset := buffer.owner.get().api.point_to_offset(from)
	mut chars := buffer_chars(buffer, offset, true)
	for {
		item := chars.next() or { break }
		if range == .single_line && item.ch == `\n` { break }
		if prev := previous {
			if predicate.matches(item.ch, prev) { break }
		}
		offset = item.range.start
		previous = item.ch
	}
	return buffer.owner.get().api.offset_to_point(offset)
}

pub fn find_preceding_boundary_display_point(display &DisplaySnapshot, from DisplayPoint, range FindRange, mut predicate Boundary) DisplayPoint {
	point := find_preceding_boundary_point(&display.buffer, display.owner.get().api.to_point(from), range, mut predicate)
	return display.owner.get().api.clip_point(display.owner.get().api.to_display_point(point), .left)
}

pub fn find_boundary_point(display &DisplaySnapshot, from DisplayPoint, range FindRange, mut predicate Boundary, return_point_before_boundary bool) DisplayPoint {
	mut offset := display.to_offset(from, .right)
	mut previous_offset := offset
	mut previous := ?rune(none)
	mut chars := chars_after(display, offset)
	for {
		item := chars.next() or { break }
		if range == .single_line && item.ch == `\n` { break }
		if prev := previous {
			if predicate.matches(prev, item.ch) {
				if return_point_before_boundary {
					point := display.buffer.owner.get().api.offset_to_point(previous_offset)
					return display.owner.get().api.clip_point(display.owner.get().api.point_to_display_point(point, .right), .right)
				}
				break
			}
		}
		previous_offset = offset
		offset = item.range.end
		previous = item.ch
	}
	point := display.buffer.owner.get().api.offset_to_point(offset)
	return display.owner.get().api.clip_point(display.owner.get().api.point_to_display_point(point, .right), .right)
}

pub fn find_boundary(display &DisplaySnapshot, from DisplayPoint, range FindRange, mut predicate Boundary) DisplayPoint {
	return find_boundary_point(display, from, range, mut predicate, false)
}

pub fn find_boundary_exclusive(display &DisplaySnapshot, from DisplayPoint, range FindRange, mut predicate Boundary) DisplayPoint {
	return find_boundary_point(display, from, range, mut predicate, true)
}

pub fn find_preceding_boundary_trail(display &DisplaySnapshot, head DisplayPoint, mut predicate Boundary) (?DisplayPoint, DisplayPoint) {
	mut offset := display.to_offset(head, .left)
	mut trail := ?u64(none)
	mut after := chars_after(display, offset)
	mut previous := ?rune(none)
	if first := after.next() { previous = first.ch }
	mut chars := chars_before(display, offset)
	mut current := chars.next()
	// Skip newlines
	for {
		item := current or { break }
		if item.ch != `\n` { break }
		previous = item.ch
		offset = item.range.start
		trail = offset
		current = chars.next()
	}
	// Find the boundary
	start := offset
	for {
		item := current or { break }
		if prev := previous {
			if predicate.matches(prev, item.ch) {
				if start == offset { trail = offset } else { break }
			}
		}
		offset = item.range.start
		previous = item.ch
		current = chars.next()
	}
	result := if value := trail {
		?DisplayPoint(display.owner.get().api.clip_point(display.offset_to_display(value), .left))
	} else {
		none
	}
	return result, display.owner.get().api.clip_point(display.offset_to_display(offset), .left)
}

pub fn find_boundary_trail(display &DisplaySnapshot, head DisplayPoint, mut predicate Boundary) (?DisplayPoint, DisplayPoint) {
	mut offset := display.to_offset(head, .right)
	mut trail := ?u64(none)
	mut before := chars_before(display, offset)
	mut previous := ?rune(none)
	if first := before.next() { previous = first.ch }
	mut chars := chars_after(display, offset)
	mut current := chars.next()
	// Skip newlines
	for {
		item := current or { break }
		if item.ch != `\n` { break }
		previous = item.ch
		offset = item.range.end
		trail = offset
		current = chars.next()
	}
	// Find the boundary
	start := offset
	for {
		item := current or { break }
		if prev := previous {
			if predicate.matches(prev, item.ch) {
				if start == offset { trail = offset } else { break }
			}
		}
		offset = item.range.end
		previous = item.ch
		current = chars.next()
	}
	result := if value := trail {
		?DisplayPoint(display.owner.get().api.clip_point(display.owner.get().api.point_to_display_point(display.buffer.owner.get().api.offset_to_point(value), .right), .right))
	} else {
		none
	}
	point := display.buffer.owner.get().api.offset_to_point(offset)
	return result, display.owner.get().api.clip_point(display.owner.get().api.point_to_display_point(point, .right), .right)
}
