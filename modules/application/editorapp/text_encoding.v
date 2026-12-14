// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import encoding.base64
import modules.text.textbuffer as tb

pub fn (mut d Document) convert_base64(range SelectionRange, decode bool) ! {
	if d.read_only { return error('The document is read-only.') }
	d.validate_edit_range(range.start, range.end)!
	if range.start == range.end { return }
	original := d.text_range(range.start, range.end)
	defer { drop_owned(original) }
	converted := transform_base64(&original, decode)!
	d.replace_transformed_text(range, &original, converted)
}

pub fn (mut d Document) convert_base64_at_selections(ranges &[]SelectionRange, decode bool) ! {
	d.convert_selections(ranges, if decode { Base64Operation.decode } else { Base64Operation.encode })!
}

fn transform_base64(source &string, decode bool) !string {
	if !decode { return base64.encode_str(*source) }
	bytes := base64.decode_strict(*source)!
	defer { drop_owned(bytes) }
	text := (&bytes).bytestr()
	defer { drop_owned(text) }
	validate_document_text(&text)!
	return tb.normalize_text(&text)
}

pub fn (d &Document) base64_range_at_caret() SelectionRange {
	return d.base64_range_at_offset(d.cursor)
}

pub fn (d &Document) base64_range_at_offset(offset int) SelectionRange {
	text := &d.buffer.snapshot_value.visible_text
	caret := d.clip_offset(offset)
	mut start := caret
	mut end := caret
	for start > 0 && is_base64_token_byte((*text)[start - 1]) { start-- }
	for end < text.len && is_base64_token_byte((*text)[end]) { end++ }
	return SelectionRange{ start: start, end: end }
}

fn is_base64_token_byte(byte u8) bool {
	return (byte >= `A` && byte <= `Z`) || (byte >= `a` && byte <= `z`)
		|| (byte >= `0` && byte <= `9`) || byte in [`+`, `/`, `=`]
}
