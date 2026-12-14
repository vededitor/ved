// SPDX-License-Identifier: GPL-3.0-or-later
// Zed settings_json.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module settingsjson

import encoding.utf8

pub enum JsonKind { null_value string_value number_value boolean_value array_value object_value }
pub struct Range implements Copy {
pub mut:
	start int
	end int
}
pub struct JsonValue implements IClone {
pub mut:
	kind JsonKind
	text string
	boolean bool
	keys []string
	duplicate_keys []string
	children []JsonValue
	range Range
	key_ranges []Range
}
pub struct Edit implements IClone {
pub mut:
	range Range
	replacement string
}
pub struct Text implements Drop {
pub mut:
	value string
}
fn (mut text Text) drop() {
	// The destructor owns the Rust String buffer. It also makes a reference
	// returned by as_str stay borrowed from this unique owner under -ownership.
	drop_owned(text.value)
}
pub fn (edit &Edit) apply(mut text Text) {
	assert edit.range.start >= 0 && edit.range.end >= edit.range.start && edit.range.end <= text.value.len
	text.value = text.value[..edit.range.start] + edit.replacement + text.value[edit.range.end..]
}
struct Pair implements IClone {
	key_range Range
	value JsonValue
}
fn collect_pairs(value &JsonValue, mut output []Pair) {
	for index in 0 .. value.children.len {
		if value.kind == .object_value {
			output << Pair{key_range: value.key_ranges[index], value: value.children[index].clone()}
		}
		collect_pairs(&value.children[index], mut output)
	}
}
fn syntax_tree(text &string) JsonValue {
	mut parser := JsonParser{text: text.clone(), comments: true, tolerant: true}
	return parser.value() or { JsonValue{range: Range{end: text.len}} }
}
fn row_column(text &string, offset int) (int, int) {
	mut row := 0
	mut column := 0
	for byte in text[..offset].bytes() {
		if byte == `\n` { row++; column = 0 } else { column++ }
	}
	return row, column
}
fn ascii_whitespace(c u8) bool { return c in [u8(32), 9, 10, 13, 11, 12] }
fn whitespace_prefix(text &string, from int) int {
	mut index := from
	for index < text.len && ascii_whitespace((*text)[index]) { index++ }
	return index - from
}

// Rust's str::trim and char::is_whitespace operate on Unicode whitespace;
// array comma cleanup deliberately continues to use the ASCII helper above.
fn unicode_whitespace_prefix(text &string, from int) int {
	mut count := 0
	suffix := &text[from..]
	for character in suffix.runes() {
		if !utf8.is_space(character) { break }
		count += character.str().len
	}
	return count
}
fn only_whitespace(text &string) bool {
	return unicode_whitespace_prefix(text, 0) == text.len
}

pub fn (text &'a Text) as_str['a]() &'a string { return &text.value }
