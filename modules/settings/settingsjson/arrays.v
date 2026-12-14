module settingsjson

pub fn replace_top_level_array_value_in_json_text(text &string, key_path &[]string, new_value ?&JsonValue, replace_key ?&string, array_index u64, tab_size int) Edit {
	tree := syntax_tree(text)
	if tree.kind != .array_value {
		value := construct_json_value(key_path, new_value)
		array := json_array([value])
		return Edit{range: Range{end: text.len}, replacement: to_pretty_json(&array, tab_size, 0)}
	}
	if array_index >= u64(tree.children.len) {
		if value := new_value { return append_top_level_array_value_in_json_text(text, value, tab_size) }
		return Edit{}
	}
	node := &tree.children[int(array_index)]
	row, column := row_column(text, node.range.start)
	if new_value == none && key_path.len == 0 {
		mut range := Range{start: node.range.start, end: node.range.end}
		if array_index == 0 {
			mut cursor := next_token(text, range.end)
			comma := ','
			if cursor.kind == ',' || is_error_of_kind(mut cursor, &comma) { range.end = cursor.range.end }
			whitespace := whitespace_prefix(text, range.end)
			remaining := text[range.end..]
			if remaining[whitespace..].starts_with(']') {
				if remaining[..whitespace].contains('\n') {
					trimmed := text[..range.start].trim_right(' \t')
					if trimmed.ends_with('\n') {
						range.start = trimmed[..trimmed.len - 1].trim_right('\r').len
						for range.end < text.len && (*text)[range.end] in [` `, `\t`] { range.end++ }
					}
				}
			} else { range.end += whitespace }
		} else {
			previous_end := tree.children[int(array_index) - 1].range.end
			cursor := next_token(text, previous_end)
			if cursor.kind == ',' { range.start = cursor.range.start }
		}
		return Edit{range: range}
	}
	if edit := handle_possible_array_value(Range{start: node.range.start, end: node.range.end}, node, text, key_path, new_value, replace_key, tab_size) { return edit }
	value_text := text[node.range.start..node.range.end]
	mut edit := replace_value_in_json_text(&value_text, key_path, tab_size, new_value, replace_key)
	edit.range.start += node.range.start
	edit.range.end += node.range.start
	if row > 0 { edit.replacement = edit.replacement.replace('\n', '\n' + ' '.repeat(column)) }
	else { edit.replacement = inline_json(&edit.replacement) }
	return edit
}
pub fn append_top_level_array_value_in_json_text(text &string, new_value &JsonValue, tab_size int) Edit {
	tree := syntax_tree(text)
	if tree.kind != .array_value {
		array := json_array([new_value.clone()])
		return Edit{range: Range{end: text.len}, replacement: to_pretty_json(&array, tab_size, 0)}
	}
	close := tree.range.end - 1
	mut range := Range{start: close, end: close}
	empty_path := []string{}
	empty_text := ''
	base := replace_value_in_json_text(&empty_text, &empty_path, tab_size, new_value, none)
	mut replacement := base.replacement.clone()
	if tree.children.len > 0 {
		previous := tree.children.last().range
		mut cursor := next_token(text, previous.end)
		comma_kind := ','
		has_comma := cursor.kind == ',' || is_error_of_kind(mut cursor, &comma_kind)
		row, column := row_column(text, previous.start)
		mut indent_width := column
		if newline := text[..previous.start].last_index('\n') {
			line_prefix := &text[newline + 1..previous.start]
			indent_width -= line_prefix.len - unicode_whitespace_prefix(line_prefix, 0)
		}
		end := if has_comma { cursor.range.end } else { previous.end }
		if only_whitespace(&text[end..range.start]) { range.start = end }
		if row > 0 {
			indent := '\n' + ' '.repeat(indent_width)
			replacement = indent + replacement.replace('\n', indent) + '\n'
		} else { replacement = ' ' + inline_json(&replacement) }
		if !has_comma { replacement = ',' + replacement }
	} else if replacement.contains('\n') || text.contains('\n') {
		if newline := text[..range.start].last_index('\n') {
			if only_whitespace(&text[newline..range.start]) { range.start = newline }
		}
		indent := '\n' + ' '.repeat(tab_size)
		replacement = indent + replacement.replace('\n', indent) + '\n'
	}
	return Edit{range: range, replacement: replacement}
}
fn inline_json(text &string) string {
	mut result := text.clone()
	for result.contains('\n ') { result = result.replace_once('\n ', '\n') }
	return result.replace('\n', ' ')
}

// The syntax adapter exposes punctuation and an optional error child, matching
// the TreeCursor surface used by the source's comma recovery branch. Native
// tree-sitter parsers can supply ERROR nodes without changing edit policy.
pub struct SyntaxCursor implements IClone {
pub mut:
	kind string
	first_child_kind ?string
	descendant_index int
	range Range
}
pub fn is_error_of_kind(mut cursor SyntaxCursor, kind &string) bool {
	if cursor.kind != 'ERROR' { return false }
	index := cursor.descendant_index
	mut matches := false
	if child := cursor.first_child_kind { cursor.descendant_index++; matches = child == *kind }
	cursor.descendant_index = index
	return matches
}
fn next_token(text &string, from int) SyntaxCursor {
	mut offset := from
	for offset < text.len {
		if ascii_whitespace((*text)[offset]) { offset++; continue }
		if text[offset..].starts_with('//') {
			for offset < text.len && (*text)[offset] != `\n` { offset++ }
			continue
		}
		if text[offset..].starts_with('/*') {
			end := text[offset + 2..].index('*/') or { return SyntaxCursor{range: Range{start: text.len, end: text.len}} }
			offset += end + 4; continue
		}
		return SyntaxCursor{kind: (*text)[offset].ascii_str(), range: Range{start: offset, end: offset + 1}}
	}
	return SyntaxCursor{range: Range{start: offset, end: offset}}
}
