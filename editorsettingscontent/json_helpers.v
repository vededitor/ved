// SPDX-License-Identifier: GPL-3.0-or-later
module editorsettingscontent

import json2
import math
import strconv

fn json_validate(source &string) ! {
	root := json_root_span(source)!
	json_validate_span(source, root, 0)!
}

fn json_validate_span(source &string, span JsonSpan, depth int) ! {
	if depth > 128 { return error('JSON recursion limit exceeded') }
	first := (*source)[span.start]
	if first == `{` {
		for member in json_members(source, span)! {
			json_validate_span(source, member.value, depth + 1)!
		}
		return
	}
	if first == `[` {
		for child in json_array_spans(source, span)! {
			json_validate_span(source, child, depth + 1)!
		}
		return
	}
	raw := &(*source)[span.start..span.end]
	if first == `"` {
		_ = json2.decode[string](*raw, strict: true)!
		return
	}
	if *raw in ['null', 'true', 'false'] { return }
	// json2 supplies JSON number grammar; the explicit finite check matches
	// serde_json::Value without treating unsigned integers as floating point.
	_ = json2.decode[JsonNumber](*raw, strict: true)!
}

struct JsonNumber {
mut:
	text string
}

fn (mut value JsonNumber) from_json_number(raw string) ! {
	number := strconv.atof64(raw, allow_extra_chars: false)!
	if math.is_inf(number, 0) || math.is_nan(number) {
		return error('JSON number exceeds finite range')
	}
	value.text = raw
}

fn unit_variant(source &string) !string {
	json_validate(source)!
	root := json_root_span(source)!
	if (*source)[root.start] == `"` { return json2.decode[string](*source, strict: true)! }
	members := json_members(source, root)!
	if members.len != 1 { return error('expected one enum variant') }
	if (*source)[members[0].value.start..members[0].value.end] != 'null' {
		return error('unit variant payload must be null')
	}
	return members[0].name.clone()
}

fn lenient_json(source &string) !string {
	mut out := []u8{}
	mut index := 0
	mut quoted := false
	for index < source.len {
		byte := (*source)[index]
		if quoted {
			out << byte
			index++
			if byte == `\\` && index < source.len {
				out << (*source)[index]
				index++
			} else if byte == `"` {
				quoted = false
			}
			continue
		}
		if byte == `"` {
			quoted = true
			out << byte
			index++
			continue
		}
		if byte == `/` && index + 1 < source.len {
			if (*source)[index + 1] == `/` {
				index += 2
				for index < source.len && (*source)[index] != `\n` { index++ }
				out << ` `
				continue
			}
			if (*source)[index + 1] == `*` {
				index += 2
				for index + 1 < source.len && !((*source)[index] == `*` && (*source)[index + 1] == `/`) {
					index++
				}
				if index + 1 >= source.len { return error('unterminated JSON comment') }
				index += 2
				out << ` `
				continue
			}
		}
		out << byte
		index++
	}
	clean := out.bytestr()
	mut result := []u8{}
	index = 0
	quoted = false
	for index < clean.len {
		byte := clean[index]
		if quoted {
			result << byte
			index++
			if byte == `\\` && index < clean.len {
				result << clean[index]
				index++
			} else if byte == `"` {
				quoted = false
			}
			continue
		}
		if byte == `"` { quoted = true }
		if byte == `,` {
			next := json_skip_space(&clean, index + 1)
			if next < clean.len && clean[next] in [`}`, `]`] {
				index++
				continue
			}
		}
		result << byte
		index++
	}
	return result.bytestr()
}
