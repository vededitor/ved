module xtaskgpui

import toml

// Retain source text while validating values with V's TOML parser. Changes are
// applied only to the requested table entries, preserving unrelated comments.
pub struct TomlDocument implements Owned {
pub mut:
	content string
}

pub fn parse_document(content &string) !TomlDocument {
	_ := toml.parse_text(content.clone()) or { return error('Failed to parse TOML: ${err.msg()}') }
	return TomlDocument{ content: content.clone() }
}

fn (doc &TomlDocument) has_table(path string) bool {
	parsed := toml.parse_text(doc.content.clone()) or { return false }
	value := parsed.value(path)
	return value is map[string]toml.Any
}

fn (doc &TomlDocument) has_value(path &string) bool {
	parsed := toml.parse_text(doc.content.clone()) or { return false }
	_ := parsed.value_opt(path.clone()) or { return false }
	return true
}

fn quote(value &string) string {
	return '"' + value.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n').replace('\r', '\\r').replace('\t', '\\t') + '"'
}

fn section_name(line &string) string {
	trimmed := line.trim_space()
	if !trimmed.starts_with('[') { return '' }
	end := trimmed.index(']') or { return '' }
	return trimmed[1..end].trim_space()
}

fn assignment_name(line &string) string {
	trimmed := line.trim_space()
	if trimmed.starts_with('#') || trimmed.starts_with('[') { return '' }
	index := trimmed.index('=') or { return '' }
	return trimmed[..index].trim_space().trim('"\'')
}

fn replace_value(line &string, value &string) string {
	eq := line.index('=') or { return line.clone() }
	mut end := line.len
	mut quote_char := u8(0)
	mut escaped := false
	for i := eq + 1; i < line.len; i++ {
		c := (*line)[i]
		if escaped {
			escaped = false
			continue
		}
		if quote_char != 0 {
			if c == `\\` && quote_char == `"` { escaped = true }
			if c == quote_char { quote_char = 0 }
		} else if c == `"` || c == `'` {
			quote_char = c
		} else if c == `#` {
			end = i
			break
		}
	}
	mut start := eq + 1
	for start < end && ((*line)[start] == ` ` || (*line)[start] == `\t`) { start++ }
	mut value_end := end
	for value_end > start && ((*line)[value_end - 1] == ` ` || (*line)[value_end - 1] == `\t`) {
		value_end--
	}
	return (*line)[..start] + *value + (*line)[value_end..]
}

fn (mut doc TomlDocument) set_table_field(table string, key string, value string) ! {
	mut lines := doc.content.split('\n')
	mut active := ''
	mut section_end := -1
	mut found_section := false
	for i in 0 .. lines.len {
		line := lines[i].clone()
		section := section_name(&line)
		if section.len > 0 {
			if active == table {
				section_end = i
				break
			}
			active = section
			if active == table { found_section = true }
			continue
		}
		if active == table && assignment_name(&line) == key {
			lines[i] = replace_value(&line, &value)
			doc.content = lines.join('\n')
			return
		}
	}
	if found_section {
		if section_end < 0 {
			section_end = lines.len
			if lines.len > 0 && lines.last() == '' { section_end-- }
		}
		lines.insert(section_end, '${key} = ${value}')
		doc.content = lines.join('\n')
		return
	}
	// Inline table values are edited recursively, including a root inline package.
	parts := table.split('.')
	for cut := parts.len - 1; cut >= 0; cut-- {
		parent := parts[..cut].join('.')
		child := parts[cut..].join('.')
		mut current := ''
		for i in 0 .. lines.len {
			line := lines[i].clone()
			section := section_name(&line)
			if section.len > 0 {
				current = section
				continue
			}
			if current == parent && assignment_name(&line) == child {
				lines[i] = set_inline_assignment(&line, &key, &value)!
				doc.content = lines.join('\n')
				return
			}
		}
	}
	return error('TOML editor placeholder: table ${table} uses a dotted/inline layout that requires the toml_edit adapter')
}

fn set_inline_assignment(line &string, key &string, value &string) !string {
	open := line.index('{') or { return error('dependency is not an inline table') }
	close := line.last_index('}') or { return error('unclosed inline table') }
	inner := (*line)[open + 1..close]
	mut segments := []string{}
	mut start := 0
	mut depth := 0
	mut quote_char := u8(0)
	mut escaped := false
	for i, c in inner.bytes() {
		if escaped {
			escaped = false
			continue
		}
		if quote_char != 0 {
			if c == `\\` && quote_char == `"` { escaped = true }
			if c == quote_char { quote_char = 0 }
			continue
		}
		if c == `"` || c == `'` {
			quote_char = c
			continue
		}
		if c == `{` || c == `[` { depth++ }
		if c == `}` || c == `]` { depth-- }
		if c == `,` && depth == 0 {
			segments << inner[start..i]
			start = i + 1
		}
	}
	segments << inner[start..]
	mut found := false
	for i in 0 .. segments.len {
		segment := segments[i].clone()
		if assignment_name(&segment) == *key {
			segments[i] = replace_value(&segment, value)
			found = true
			break
		}
	}
	if !found {
		trailing := if inner.ends_with(' ') { ' ' } else { '' }
		if inner.trim_space().len == 0 {
			segments = [' ${*key} = ${*value}${trailing}']
		} else {
			segments << ' ${*key} = ${*value}${trailing}'
		}
	}
	return (*line)[..open + 1] + segments.join(',') + (*line)[close..]
}

fn (mut doc TomlDocument) rename_table_entry(table string, old &string, renamed &string) ! {
	mut lines := doc.content.split('\n')
	mut active := ''
	mut old_line := -1
	mut end := lines.len
	for i in 0 .. lines.len {
		line := lines[i].clone()
		section := section_name(&line)
		if section.len > 0 {
			if active == table {
				end = i
				break
			}
			active = section
			continue
		}
		if active == table && assignment_name(&line) == *old { old_line = i }
	}
	if old_line >= 0 {
		line := lines[old_line].clone()
		eq := line.index('=') or { return error('invalid profile entry') }
		key_end := line[..eq].trim_right(' \t').len
		prefix := line.len - line.trim_left(' \t').len
		renamed_line := line[..prefix] + *renamed + line[key_end..]
		lines.delete(old_line)
		end--
		if end > 0 && lines[end - 1] == '' { end-- }
		lines.insert(end, renamed_line)
		doc.content = lines.join('\n')
		return
	}
	old_section := '${table}.${*old}'
	new_section := '${table}.${*renamed}'
	for i in 0 .. lines.len {
		line := lines[i].clone()
		section := section_name(&line)
		if section == old_section || section.starts_with(old_section + '.') {
			lines[i] = lines[i].replace(old_section, new_section)
		}
	}
	doc.content = lines.join('\n')
}
