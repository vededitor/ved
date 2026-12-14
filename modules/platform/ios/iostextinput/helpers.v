// SPDX-License-Identifier: Apache-2.0
module iostextinput

pub fn native_rect(bounds PixelBounds) Rect {
	return Rect{ x: f64(bounds.x), y: f64(bounds.y), width: f64(bounds.width), height: f64(bounds.height) }
}

pub fn nonempty_caret_rect(rect Rect) Rect {
	// GPUI can report a zero-width insertion location; UIKit needs a visible caret.
	return Rect{ x: rect.x, y: rect.y, width: if rect.width > 1 { rect.width } else { 1 }, height: rect.height }
}

pub fn contains_range(outer Range, inner Range) bool {
	return outer.start <= inner.start && inner.start <= inner.end && inner.end <= outer.end
}

pub fn handler_document_range(id u64, mut host Host) ?Range {
	mut range := ?Range(none)
	if editable := host.editable_range(id) {
		range = editable
	} else if length := host.text_length_utf16(id) {
		range = Range{ end: length }
	}
	if value := range {
		if value.start <= value.end { return value }
	}
	return none
}

pub fn allowed_range(id u64, range Range, mut host Host) bool {
	if document := handler_document_range(id, mut host) { return contains_range(document, range) }
	return false
}

pub fn utf16_length(text &string) u64 {
	mut length := u64(0)
	for value in text.runes() { length += if value > 0xffff { u64(2) } else { u64(1) } }
	return length
}

pub fn read_text(id u64, range Range, mut host Host) ?string {
	if !allowed_range(id, range, mut host) { return none }
	result := host.text_for_range(id, range) or { return none }
	// UIKit cannot represent an adjusted range alongside the returned string.
	// Do not shift the origin or expose text across an editable-region boundary.
	if adjusted := result.adjusted {
		if adjusted != range { return none }
	}
	if utf16_length(&result.text) != range.end - range.start { return none }
	return result.text.clone()
}

pub fn checked_range(location u64, length u64, document_length u64) ?Range {
	if length > ~u64(0) - location { return none }
	end := location + length
	if end > document_length { return none }
	return Range{ start: location, end: end }
}

pub fn composed_character_range(text &string, offset u64, mut host Host) ?Range {
	// NSString uses UTF-16 and keeps surrogate pairs, combining marks, and
	// emoji sequences together. Check first: its API raises on an invalid index.
	length := utf16_length(text)
	if offset >= length { return none }
	range := host.composed_sequence_at_utf16(text, offset)
	return checked_range(range.location, range.length, length)
}

pub fn checked_offset(position u64, offset i64, document_length u64) ?u64 {
	mut next := position
	if offset < 0 {
		// Avoid signed negation of i64::MIN.
		magnitude := u64(-(offset + 1)) + 1
		if magnitude > position { return none }
		next -= magnitude
	} else {
		if u64(offset) > ~u64(0) - position { return none }
		next += u64(offset)
	}
	if next > document_length { return none }
	return next
}
