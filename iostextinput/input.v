// SPDX-License-Identifier: Apache-2.0
module iostextinput

import sync.arc

pub fn (view &TextInputView) text_in_range(native_range &TextRange, mut host Host) ?string {
	range := view.validated_range(native_range) or { return none }
	mut lease := view.with_handler(mut host) or { return none }
	defer { lease.drop() }
	return read_text(lease.id, range, mut host)
}

pub fn (mut view TextInputView) replace_range(native_range &TextRange, text &string, mut host Host) {
	range := view.validated_range(native_range) or { return }
	view.edit(EditAction{ kind: .replace, range: range, text: text.clone() }, mut host)
}

pub fn (view &TextInputView) selected_text_range(mut host Host) ?TextRange {
	mut lease := view.with_handler(mut host) or { return none }
	defer { lease.drop() }
	range := host.selected_text_range(lease.id) or { return none }
	if !allowed_range(lease.id, range, mut host) { return none }
	return view.new_range(range)
}

pub fn (mut view TextInputView) set_selected_text_range(native_range ?&TextRange, mut host Host) {
	native := native_range or { return }
	range := view.validated_range(native) or { return }
	view.edit(EditAction{ kind: .select, range: range }, mut host)
}

pub fn (view &TextInputView) marked_text_range(mut host Host) ?TextRange {
	mut lease := view.with_handler(mut host) or { return none }
	defer { lease.drop() }
	range := host.marked_text_range(lease.id) or { return none }
	if !allowed_range(lease.id, range, mut host) { return none }
	return view.new_range(range)
}

pub fn (view &TextInputView) marked_text_style() ?arc.Arc[NativeObject] {
	if style := view.marked_style { return style.clone() }
	return none
}

pub fn (mut view TextInputView) set_marked_text_style(style ?&arc.Arc[NativeObject], mut host Host) {
	if value := style {
		view.marked_style = host.copy_marked_style(value.get().id)
	} else {
		view.marked_style = none
	}
}

pub fn (mut view TextInputView) set_marked_text(text ?string, selection NativeRange, mut host Host) {
	value := text or { ''.to_owned() }
	selected := checked_range(selection.location, selection.length, utf16_length(&value))
	view.edit(EditAction{ kind: .mark, text: value, selection: selected }, mut host)
}

pub fn (mut view TextInputView) unmark_text(mut host Host) {
	view.edit(EditAction{ kind: .unmark }, mut host)
}

pub fn (view &TextInputView) beginning_of_document(mut host Host) TextPosition {
	if range := view.document_range(mut host) { return view.new_position(range.start) }
	return view.new_position(0)
}

pub fn (view &TextInputView) end_of_document(mut host Host) TextPosition {
	if range := view.document_range(mut host) { return view.new_position(range.end) }
	return view.new_position(0)
}

pub fn (view &TextInputView) text_range(start &TextPosition, end &TextPosition) ?TextRange {
	first := view.validated_offset(start) or { return none }
	last := view.validated_offset(end) or { return none }
	return view.new_range(Range{
		start: if first < last { first } else { last }
		end:   if first > last {
			first
		} else {
			last
		}
	})
}

pub fn (view &TextInputView) position_offset(position &TextPosition, delta i64, mut host Host) ?TextPosition {
	offset := view.validated_offset(position) or { return none }
	range := view.document_range(mut host) or { return none }
	next := checked_offset(offset, delta, range.end) or { return none }
	if next < range.start { return none }
	return view.new_position(next)
}

pub fn (view &TextInputView) position_direction(position &TextPosition, direction Direction, delta i64, mut host Host) ?TextPosition {
	view.validated_offset(position) or { return none }
	if direction == .left {
		if delta == min_i64 { return none }
		return view.position_offset(position, -delta, mut host)
	}
	if direction == .right { return view.position_offset(position, delta, mut host) }
	rectangle := view.caret_rect(position, mut host)
	sign := if direction == .up { -1.0 } else { 1.0 }
	return view.closest_position(Point{ x: rectangle.x, y: rectangle.y + rectangle.height * (0.5 + sign * f64(delta)) }, mut host)
}

pub const min_i64 = i64(-9223372036854775807) - 1
pub const max_i64 = i64(9223372036854775807)

pub fn (view &TextInputView) compare_position(position &TextPosition, other &TextPosition) Comparison {
	a := view.validated_offset(position) or { return .same }
	b := view.validated_offset(other) or { return .same }
	if a < b { return .ascending }
	if a > b { return .descending }
	return .same
}

pub fn (view &TextInputView) offset_from_position(start &TextPosition, end &TextPosition) i64 {
	a := view.validated_offset(start) or { return 0 }
	b := view.validated_offset(end) or { return 0 }
	if a > u64(max_i64) || b > u64(max_i64) { return 0 }
	// Both offsets are nonnegative isize values, so their difference fits isize.
	return i64(b) - i64(a)
}

pub fn (view &TextInputView) input_delegate() ?arc.Arc[NativeObject] {
	if weak := view.delegate { return weak.upgrade() }
	return none
}

pub fn (mut view TextInputView) set_input_delegate(delegate ?&arc.Arc[NativeObject]) {
	if value := delegate { view.delegate = value.downgrade() } else { view.delegate = none }
}

pub fn (view &TextInputView) input_tokenizer(mut host Host) arc.Arc[NativeObject] {
	return host.create_tokenizer(view.native.get().id)
}

pub fn (view &TextInputView) farthest_position(range &TextRange, direction Direction) ?TextPosition {
	value := view.validated_range(range) or { return none }
	return view.new_position(if direction == .left || direction == .up {
		value.start
	} else {
		value.end
	})
}

pub fn (view &TextInputView) extending_range(position &TextPosition, direction Direction, mut host Host) ?TextRange {
	offset := view.validated_offset(position) or { return none }
	backwards := direction == .left || direction == .up
	if backwards && offset == 0 { return none }
	return view.character_range(if backwards { offset - 1 } else { offset }, mut host)
}

pub fn (view &TextInputView) base_writing_direction(position &TextPosition) WritingDirection {
	view.validated_offset(position) or { return .natural }
	return .natural
}

pub fn (view &TextInputView) set_base_writing_direction(direction WritingDirection, range &TextRange, mut host Host) {
	view.validated_range(range) or { return }
	if direction != .natural {
		message := 'GPUI input handlers do not support overriding paragraph writing direction'
		host.warn(&message)
	}
}

pub fn (view &TextInputView) first_rect(range &TextRange, mut host Host) Rect {
	value := view.validated_range(range) or { return Rect{} }
	return view.bounds(value, mut host) or { Rect{} }
}

pub fn (view &TextInputView) caret_rect(position &TextPosition, mut host Host) Rect {
	offset := view.validated_offset(position) or { return Rect{} }
	rect := view.bounds(Range{ start: offset, end: offset }, mut host) or { return Rect{} }
	return nonempty_caret_rect(rect)
}

pub fn (view &TextInputView) selection_rects(range &TextRange, mut host Host) []SelectionRect {
	value := view.validated_range(range) or { return []SelectionRect{} }
	mut lease := view.with_handler(mut host) or { return []SelectionRect{} }
	defer { lease.drop() }
	if !allowed_range(lease.id, value, mut host) { return []SelectionRect{} }
	bounds := host.selection_bounds_for_range(lease.id, value)
	mut rectangles := []SelectionRect{cap: bounds.len}
	for index, bound in bounds {
		rectangles << SelectionRect{ rectangle: native_rect(bound), starts: index == 0, ends: index + 1 == bounds.len }
	}
	return rectangles
}

pub fn (view &TextInputView) closest_position(point Point, mut host Host) ?TextPosition {
	mut lease := view.with_handler(mut host) or { return none }
	defer { lease.drop() }
	// GPUI accepts f32 pixels; keep the source's narrowing conversion explicit.
	offset := host.character_index_for_point(lease.id, Point{ x: f64(f32(point.x)), y: f64(f32(point.y)) }) or { return none }
	if !allowed_range(lease.id, Range{ start: offset, end: offset }, mut host) { return none }
	return view.new_position(offset)
}

pub fn (view &TextInputView) closest_position_within_range(point Point, range &TextRange, mut host Host) ?TextPosition {
	value := view.validated_range(range) or { return none }
	position := view.closest_position(point, mut host) or { return none }
	offset := view.validated_offset(&position) or { return none }
	// Rust clamp panics for reversed bounds. Native TextRange construction obeys
	// its Range contract; preserve the explicit failure for malformed ranges.
	assert value.start <= value.end
	return view.new_position(if offset < value.start {
		value.start
	} else if offset > value.end {
		value.end
	} else {
		offset
	})
}

pub fn (view &TextInputView) character_range_at_point(point Point, mut host Host) ?TextRange {
	position := view.closest_position(point, mut host) or { return none }
	offset := view.validated_offset(&position) or { return none }
	return view.character_range(offset, mut host)
}

pub fn (view &TextInputView) text_input_view(mut host Host) arc.Arc[NativeObject] {
	// GPUI's bounds and hit testing use the rendering view's coordinate space,
	// not the hidden responder's one-point frame.
	if parent := host.superview(view.native.get().id) { return parent }
	return view.native.clone()
}
