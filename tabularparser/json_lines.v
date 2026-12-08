// SPDX-License-Identifier: GPL-3.0-or-later
module tabularparser

import json2
import encoding.utf8

// Raw spans implement serde_json::RawValue without converting numeric values.
// Offsets are byte offsets into the original retained BufferSnapshot.
struct RawEntry {
	key   string
	start int
	end   int
}

struct RawRecord {
	entries []RawEntry
}

struct JsonCursor {
	text string
mut:
	index int
}

fn json_space(ch u8) bool { return ch in [u8(32), 9, 13, 10] }

fn (mut cursor JsonCursor) skip_space() {
	for cursor.index < cursor.text.len && json_space(cursor.text[cursor.index]) { cursor.index++ }
}

fn (mut cursor JsonCursor) expect(ch u8) ! {
	if cursor.index >= cursor.text.len || cursor.text[cursor.index] != ch {
		return error('unexpected JSON token')
	}
	cursor.index++
}

fn hex(ch u8) bool {
	return (ch >= `0` && ch <= `9`) || (ch >= `a` && ch <= `f`) || (ch >= `A` && ch <= `F`)
}

fn (mut cursor JsonCursor) skip_string() ! {
	cursor.expect(`"`)!
	for cursor.index < cursor.text.len {
		ch := cursor.text[cursor.index]
		cursor.index++
		if ch == `"` { return }
		if ch < 0x20 { return error('control character in JSON string') }
		if ch == `\\` {
			if cursor.index >= cursor.text.len { return error('unterminated JSON escape') }
			escaped := cursor.text[cursor.index]
			cursor.index++
			if escaped == `u` {
				for _ in 0 .. 4 {
					if cursor.index >= cursor.text.len || !hex(cursor.text[cursor.index]) {
						return error('invalid Unicode escape')
					}
					cursor.index++
				}
			} else if escaped !in [u8(`"`), `\\`, `/`, `b`, `f`, `n`, `r`, `t`] {
				return error('invalid JSON escape')
			}
		}
	}
	return error('unterminated JSON string')
}

fn (mut cursor JsonCursor) skip_number() ! {
	if cursor.index < cursor.text.len && cursor.text[cursor.index] == `-` { cursor.index++ }
	if cursor.index >= cursor.text.len { return error('missing JSON number') }
	if cursor.text[cursor.index] == `0` {
		cursor.index++
	} else {
		if cursor.text[cursor.index] < `1` || cursor.text[cursor.index] > `9` {
			return error('invalid JSON number')
		}
		for cursor.index < cursor.text.len && cursor.text[cursor.index] >= `0` && cursor.text[cursor.index] <= `9` {
			cursor.index++
		}
	}
	if cursor.index < cursor.text.len && cursor.text[cursor.index] == `.` {
		cursor.index++
		start := cursor.index
		for cursor.index < cursor.text.len && cursor.text[cursor.index] >= `0` && cursor.text[cursor.index] <= `9` {
			cursor.index++
		}
		if cursor.index == start { return error('missing JSON fraction') }
	}
	if cursor.index < cursor.text.len && cursor.text[cursor.index] in [u8(`e`), `E`] {
		cursor.index++
		if cursor.index < cursor.text.len && cursor.text[cursor.index] in [u8(`+`), `-`] {
			cursor.index++
		}
		start := cursor.index
		for cursor.index < cursor.text.len && cursor.text[cursor.index] >= `0` && cursor.text[cursor.index] <= `9` {
			cursor.index++
		}
		if cursor.index == start { return error('missing JSON exponent') }
	}
}

fn (mut cursor JsonCursor) skip_value() ! {
	// serde_json's RawValue scanner uses an explicit stack, rather than the
	// recursion limit used when deserializing a recursive Value tree.
	mut closers := []u8{}
	mut expecting_value := true
	for {
		if !expecting_value && closers.len == 0 { return }
		cursor.skip_space()
		if expecting_value {
			if cursor.index >= cursor.text.len { return error('missing JSON value') }
			ch := cursor.text[cursor.index]
			if ch == `{` || ch == `[` {
				closer := if ch == `{` { u8(`}`) } else { u8(`]`) }
				cursor.index++
				cursor.skip_space()
				if cursor.index < cursor.text.len && cursor.text[cursor.index] == closer {
					cursor.index++
					expecting_value = false
					continue
				}
				closers << closer
				if ch == `{` {
					cursor.skip_string()!
					cursor.skip_space()
					cursor.expect(`:`)!
				}
				continue
			}
			if ch == `"` {
				cursor.skip_string()!
			} else if ch in [u8(`t`), `f`, `n`] {
				literal := match ch {
					`t` { 'true' }
					`f` { 'false' }
					else { 'null' }
				}
				if !cursor.text[cursor.index..].starts_with(literal) {
					return error('invalid JSON literal')
				}
				cursor.index += literal.len
			} else {
				cursor.skip_number()!
			}
			expecting_value = false
			continue
		}
		closer := closers.last()
		if cursor.index < cursor.text.len && cursor.text[cursor.index] == closer {
			cursor.index++
			closers.delete_last()
			continue
		}
		cursor.expect(`,`)!
		cursor.skip_space()
		if closer == `}` {
			cursor.skip_string()!
			cursor.skip_space()
			cursor.expect(`:`)!
		}
		expecting_value = true
	}
}

fn raw_record(line &string, offset int) !RawRecord {
	mut cursor := JsonCursor{ text: line.clone() }
	mut entries := []RawEntry{}
	cursor.skip_space()
	cursor.expect(`{`)!
	cursor.skip_space()
	if cursor.index < cursor.text.len && cursor.text[cursor.index] == `}` {
		cursor.index++
	} else {
		for {
			cursor.skip_space()
			key_start := cursor.index
			cursor.skip_string()!
			key := json2.decode[string](cursor.text[key_start..cursor.index])!
			// Rust String keys require Unicode scalar values. V's JSON decoder
			// accepts WTF-8 escapes; reject lone surrogates only for decoded keys.
			if !utf8.validate_str(key) { return error('invalid Unicode in JSON object key') }
			cursor.skip_space()
			cursor.expect(`:`)!
			cursor.skip_space()
			start := cursor.index
			cursor.skip_value()!
			end := cursor.index
			mut existing := -1
			for index, entry in entries {
				if entry.key == key {
					existing = index
					break
				}
			}
			if existing >= 0 {
				// IndexMap keeps the first insertion position and the last value.
				entries[existing] = RawEntry{ key: key, start: offset + start, end: offset + end }
			} else {
				entries << RawEntry{ key: key, start: offset + start, end: offset + end }
			}
			cursor.skip_space()
			if cursor.index < cursor.text.len && cursor.text[cursor.index] == `}` {
				cursor.index++
				break
			}
			cursor.expect(`,`)!
		}
	}
	cursor.skip_space()
	if cursor.index != cursor.text.len { return error('trailing JSON content') }
	return RawRecord{ entries: entries }
}

pub fn compact_json(raw &string) string {
	// Reserializing through Value can round numbers. Remove only insignificant
	// whitespace from the already validated JSON instead.
	mut compact := []u8{cap: raw.len}
	mut in_string := false
	mut escaped := false
	for ch in raw.bytes() {
		if in_string {
			compact << ch
			if escaped {
				escaped = false
			} else if ch == `\\` {
				escaped = true
			} else if ch == `"` {
				in_string = false
			}
		} else if ch == `"` {
			in_string = true
			compact << ch
		} else if !json_space(ch) {
			compact << ch
		}
	}
	return compact.bytestr()
}

pub fn from_json_lines(snapshot &BufferSnapshot) !TableLikeContent {
	text := snapshot.text()
	mut records := []RawRecord{}
	mut columns := []string{}
	mut line_numbers := []LineNumber{}
	mut offset := 0
	mut line_index := 0
	for offset < text.len {
		mut end := offset
		for end < text.len && (*text)[end] != `\n` { end++ }
		mut content_end := end
		if content_end > offset && (*text)[content_end - 1] == `\r` { content_end-- }
		line := (*text)[offset..content_end]
		line_index++
		// Ignore blank lines, but keep physical line numbers for the source gutter.
		if !blank(&line) {
			record := raw_record(&line, offset) or { return error('Cannot preview JSONL line ${line_index}: expected a JSON object: ${err.msg()}') }
			for entry in record.entries {
				if entry.key !in columns { columns << entry.key.clone() }
			}
			records << record
			line_numbers << LineNumber{ first: line_index, last: line_index }
		}
		offset = end + 1
	}
	mut headers := []TableCell{cap: columns.len}
	for name in columns { headers << generated_cell(name.clone()) }
	mut rows := []TableRow{cap: records.len}
	for record in records {
		mut cells := []TableCell{cap: columns.len}
		for name in columns {
			mut found := false
			for entry in record.entries {
				if entry.key != name { continue }
				// RawValue borrows the original text, so its span stays exact even
				// for repeated values, escaped strings, and large numbers.
				if entry.start < 0 || entry.end < entry.start || entry.end > text.len {
					return error('JSON value is outside the source buffer')
				}
				raw := (*text)[entry.start..entry.end]
				cells << cell_from_buffer_position(compact_json(&raw), entry.start, entry.end, snapshot)
				found = true
				break
			}
			if !found { cells << virtual_cell() }
		}
		rows << TableRow{ cells: cells }
	}
	return TableLikeContent{
		headers:        TableRow{ cells: headers }
		rows:           rows
		line_numbers:   line_numbers
		number_of_cols: columns.len
	}
}

fn blank(value &string) bool {
	for ch in value.runes() {
		if ch !in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
			rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)]
			&& !(ch >= 0x2000 && ch <= 0x200a) {
			return false
		}
	}
	return true
}
