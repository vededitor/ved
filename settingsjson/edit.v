module settingsjson

import strconv

pub fn update_value_in_json_text(mut text Text, mut key_path []string, tab_size int, old_value &JsonValue, new_value &JsonValue, mut edits []Edit) {
	// If the old and new values are both objects, then compare them key by key,
	// preserving the comments and formatting of the unchanged parts. Otherwise,
	// replace the old value with the new value.
	if old_value.kind == .object_value && new_value.kind == .object_value {
		for index, key in old_value.keys {
			key_path << key.clone()
			new_index := new_value.key_index(&key)
			if new_index >= 0 {
				update_value_in_json_text(mut text, mut key_path, tab_size, &old_value.children[index], &new_value.children[new_index], mut edits)
			} else {
				edit := replace_value_in_json_text(&text.value, &key_path, 0, none, none)
				edit.apply(mut text)
				edits << edit
			}
			key_path.delete_last()
		}
		for index, key in new_value.keys {
			key_path << key.clone()
			if old_value.key_index(&key) < 0 {
				null := JsonValue{}
				update_value_in_json_text(mut text, mut key_path, tab_size, &null, &new_value.children[index], mut edits)
			}
			key_path.delete_last()
		}
	} else if !old_value.equals(new_value) {
		mut replacement := new_value.clone()
		if replacement.kind == .object_value {
			mut keys := []string{}
			mut values := []JsonValue{}
			for index, key in replacement.keys {
				if replacement.children[index].kind != .null_value { keys << key.clone(); values << replacement.children[index].clone() }
			}
			replacement.keys = keys.clone()
			replacement.children = values.clone()
		}
		edit := replace_value_in_json_text(&text.value, &key_path, tab_size, &replacement, none)
		edit.apply(mut text)
		edits << edit
	}
}
pub fn find_value_range_in_json_text(text &string, key_path &[]string) ?Range {
	// This reads syntax, not the decoded object value: duplicate pairs must
	// remain visible in their original order, as in the source syntax tree.
	mut parser := JsonParser{text: text.clone(), comments: true, tolerant: true}
	tree := parser.value() or { return none }
	mut node := tree.clone()
	for key_index in 0 .. key_path.len {
		key := &(*key_path)[key_index]
		mut found := -1
		quoted := json_quote(key)
		for index, range in node.key_ranges {
			if text[range.start..range.end] == quoted { found = index; break }
		}
		if found < 0 { return none }
		node = node.children[found].clone()
	}
	return node.range
}

// replace_key renames an exact key_path match when it is present.
pub fn replace_value_in_json_text(text &string, key_path &[]string, tab_size int, new_value ?&JsonValue, replace_key ?&string) Edit {
	tree := syntax_tree(text)
	mut pairs := []Pair{}
	collect_pairs(&tree, mut pairs)
	mut depth := 0
	mut last_value_range := Range{}
	mut first_key_start := ?int(none)
	mut matched_key_start := ?int(none)
	mut existing_value_range := Range{end: text.len}
	for pair in pairs {
		key_range := pair.key_range
		value_range := pair.value.range
		// Don't enter sub objects until we find an exact match for the current keypath.
		if last_value_range.start <= value_range.start && value_range.end <= last_value_range.end { continue }
		last_value_range = value_range
		if key_range.start > existing_value_range.end { break }
		if first_key_start == none { first_key_start = key_range.start }
		mut found_key := false
		if depth < key_path.len {
			serialized_key := json_quote(&(*key_path)[depth])
			found_key = depth < serialized_key.len && text[key_range.start..key_range.end] == serialized_key
		}
		if found_key {
			matched_key_start = key_range.start
			existing_value_range = value_range
			last_value_range = Range{start: value_range.start, end: value_range.start}
			depth++
			if depth == key_path.len { break }
			remaining := key_path[depth..].clone()
			if edit := handle_possible_array_value(key_range, &pair.value, text, &remaining, new_value, replace_key, tab_size) { return edit }
			first_key_start = none
		}
	}
	if depth == key_path.len {
		if value := new_value {
			new_text := to_pretty_json(value, tab_size, tab_size * depth)
			if key := replace_key {
				if start := matched_key_start { existing_value_range.start = start }
				return Edit{range: existing_value_range, replacement: json_quote(key) + ': ' + new_text}
			}
			return Edit{range: existing_value_range, replacement: new_text}
		}
		mut start := matched_key_start or { first_key_start or { existing_value_range.start } }
		mut end := existing_value_range.end
		mut removed_comma := false
		preceding := &text[..start]
		if comma := preceding.last_index(',') {
			if only_whitespace(&text[comma + 1..start]) { start = comma; removed_comma = true }
		}
		if !removed_comma {
			mut index := end
			for index < text.len {
				c := (*text)[index]
				if c == `,` { end = index + 1; end += unicode_whitespace_prefix(text, end); break }
				whitespace := unicode_whitespace_prefix(text, index)
				if whitespace == 0 { break }
				index += whitespace
			}
		}
		return Edit{range: Range{start: start, end: end}}
	}
	if first := first_key_start {
		key := json_quote(&(*key_path)[depth])
		remaining := key_path[depth + 1..].clone()
		value := construct_json_value(&remaining, new_value)
		row, column := row_column(text, first)
		if row > 0 {
			formatted := to_pretty_json(&value, column / (depth + 1), column)
			return Edit{range: Range{start: first, end: first}, replacement: key + ': ' + formatted + ',\n' + ' '.repeat(column)}
		}
		return Edit{range: Range{start: first, end: first}, replacement: key + ': ' + value.str() + ', '}
	}
	remaining := key_path[depth..].clone()
	value := construct_json_value(&remaining, new_value)
	mut formatted := to_pretty_json(&value, tab_size, tab_size * depth)
	if depth == 0 { formatted += '\n' }
	// best effort to keep comments with best effort indentation
	mut replace_text := text[existing_value_range.start..existing_value_range.end]
	for {
		start := replace_text.last_index('//') or { break }
		if finish := replace_text[start..].index('\n') {
			mut indent_start := replace_text[..start].last_index('\n') or { start }
			if !only_whitespace(&replace_text[indent_start..start]) { indent_start = start }
			if formatted.len > 0 { formatted = formatted[..1] + replace_text[indent_start..start + finish] + formatted[1..] }
		}
		replace_text = replace_text[..start]
	}
	return Edit{range: existing_value_range, replacement: formatted}
}
pub fn construct_json_value(key_path &[]string, new_value ?&JsonValue) JsonValue {
	mut result := if value := new_value { value.clone() } else { JsonValue{} }
	for index := key_path.len - 1; index >= 0; index-- {
		key := &(*key_path)[index]
		if _ := parse_index_key(key) { result = json_array([result.clone()]) }
		else {
			mut parent := json_object()
			parent.put(key.clone(), result.clone())
			result = parent
		}
	}
	return result
}
pub fn parse_index_key(key &string) ?u64 {
	if !key.starts_with('#') { return none }
	// usize::from_str accepts a leading plus but rejects signs without digits,
	// whitespace, separators and values outside its unsigned range.
	start := if key.starts_with('#+') { 2 } else { 1 }
	digits := key[start..]
	if digits.len == 0 { return none }
	for byte in digits.bytes() { if !byte.is_digit() { return none } }
	value := strconv.parse_uint(digits, 10, 64) or { return none }
	return value
}
pub fn handle_possible_array_value(key_range Range, value &JsonValue, text &string, key_path &[]string, new_value ?&JsonValue, replace_key ?&string, tab_size int) ?Edit {
	if key_path.len == 0 { return none }
	index := parse_index_key(&(*key_path)[0]) or { return none }
	array_text := if value.kind == .array_value { text[value.range.start..value.range.end] } else { ''.to_owned() }
	remaining := key_path[1..].clone()
	mut edit := replace_top_level_array_value_in_json_text(&array_text, &remaining, new_value, replace_key, index, tab_size)
	if value.kind == .array_value { edit.range.start += value.range.start; edit.range.end += value.range.start }
	else { edit.range = value.range }
	mut non_whitespace_count := edit.replacement.len
	mut needs_indent := edit.replacement.ends_with('\n')
	for byte_index, byte in edit.replacement.bytes() {
		if ascii_whitespace(byte) { non_whitespace_count-- }
		if byte == `\n` && byte_index + 1 < edit.replacement.len && !ascii_whitespace(edit.replacement[byte_index + 1]) { needs_indent = true }
	}
	contains_comment := (edit.replacement.contains('//') && edit.replacement.contains('\n')) || (edit.replacement.contains('/*') && edit.replacement.contains('*/'))
	if needs_indent {
		_, column := row_column(text, key_range.start)
		edit.replacement = edit.replacement.replace('\n', '\n' + ' '.repeat(column))
	} else if non_whitespace_count < 32 && !contains_comment {
		for edit.replacement.contains('\n ') { edit.replacement = edit.replacement.replace_once('\n ', ' ') }
		for edit.replacement.contains('  ') { edit.replacement = edit.replacement.replace_once('  ', ' ') }
	}
	return edit
}
