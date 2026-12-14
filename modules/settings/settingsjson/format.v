module settingsjson

pub fn infer_json_indent_size(text &string) int {
	tree := syntax_tree(text)
	mut counts := [64]u32{}
	// The document root has depth zero; its value starts at depth one.
	visit_node(&tree, text, mut counts, 1)
	mut max_count := u32(0)
	mut max_indent := 4
	for indent, count in counts {
		if count > max_count { max_count = count; max_indent = indent }
	}
	return if max_count == 0 { 2 } else { max_indent }
}
pub fn visit_node(node &JsonValue, text &string, mut counts [64]u32, depth int) {
	if depth >= 3 { return }
	if node.kind in [.object_value, .array_value] && node.children.len > 0 {
		container_row, container_column := row_column(text, node.range.start)
		start := if node.kind == .object_value { node.key_ranges[0].start } else { node.children[0].range.start }
		child_row, child_column := row_column(text, start)
		if child_row > container_row && child_column > container_column {
			indent := child_column - container_column
			if indent > 0 && indent < 64 { counts[indent]++ }
		}
	}
	for child in node.children {
		// An object pair is an extra tree level between object and value.
		visit_node(&child, text, mut counts, depth + if node.kind == .object_value { 2 } else { 1 })
	}
}
pub fn to_pretty_json(value &JsonValue, indent_size int, indent_prefix_len int) string {
	text := pretty_value(value, indent_size, 0)
	return text.replace('\n', '\n' + ' '.repeat(indent_prefix_len))
}
fn pretty_value(value &JsonValue, indent int, depth int) string {
	if value.kind !in [.array_value, .object_value] { return value.str() }
	object := value.kind == .object_value
	open := if object { '{' } else { '[' }
	close := if object { '}' } else { ']' }
	if value.children.len == 0 { return open + close }
	mut output := open + '\n'
	for index in 0 .. value.children.len {
		output += ' '.repeat(indent * (depth + 1))
		if object { output += json_quote(&value.keys[index]) + ': ' }
		output += pretty_value(&value.children[index], indent, depth + 1)
		if index + 1 < value.children.len { output += ',' }
		output += '\n'
	}
	return output + ' '.repeat(indent * depth) + close
}
pub fn parse_json_with_comments(content &string) !JsonValue {
	// The typed decoder is represented by the owned JSON value. Callers can
	// apply their schema after this parser verifies the entire input was read.
	return parse_json(content, true)!
}
