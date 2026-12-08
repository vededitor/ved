module projectsearchquery

pub fn prepare_replacement_template(expression &NativeRegex, replacement &string) string {
	mut resolved := ''.to_owned()
	mut index := 0
	for index < replacement.len {
		if (*replacement)[index] == `\\` && index + 1 < replacement.len {
			next := (*replacement)[index + 1]
			if next == `\\` {
				resolved += '\\'
				index += 2
				continue
			}
			if next == `n` {
				resolved += '\n'
				index += 2
				continue
			}
			if next == `t` {
				resolved += '\t'
				index += 2
				continue
			}
		}
		resolved += (*replacement)[index].ascii_str()
		index++
	}
	return delimit_capture_references(expression, &resolved)
}

fn capture_name_end(text &string, start int) int {
	mut cursor := start
	for cursor < text.len {
		next := next_boundary(text, cursor)
		character := (*text)[cursor..next].runes()[0]
		if !word_character(character) { break }
		cursor = next
	}
	return cursor
}

pub fn delimit_capture_references(expression &NativeRegex, replacement &string) string {
	mut result := ''.to_owned()
	mut copied := 0
	mut search_start := 0
	for search_start < replacement.len {
		offset := (*replacement)[search_start..].index('$') or { break }
		start := search_start + offset + 1
		if start < replacement.len && (*replacement)[start] == `$` {
			search_start = start + 1
			continue
		}
		end := capture_name_end(replacement, start)
		search_start = end
		name := (*replacement)[start..end]
		mut ascii_len := 0
		for byte in name.bytes() {
			if byte >= 128 { break }
			ascii_len++
		}
		if ascii_len == 0 || ascii_len == name.len { continue }
		// Checking the entire name is performed once when preparing a template,
		// never on every replacement hit.
		if _ := expression.capture_number(&name) { continue }
		ascii_end := start + ascii_len
		result += (*replacement)[copied..start] + '{' + (*replacement)[start..ascii_end] + '}'
		copied = ascii_end
	}
	if result == '' { return replacement.clone() }
	return result + (*replacement)[copied..]
}

fn expand_captures(expression &NativeRegex, text &string, captures &CaptureSet, template &string) string {
	mut output := ''.to_owned()
	mut index := 0
	for index < template.len {
		if (*template)[index] != `$` {
			output += (*template)[index].ascii_str()
			index++
			continue
		}
		if index + 1 < template.len && (*template)[index + 1] == `$` {
			output += '$'
			index += 2
			continue
		}
		mut start := index + 1
		mut end := start
		mut after := start
		if start < template.len && (*template)[start] == `{` {
			close := (*template)[start + 1..].index('}') or {
				output += '$'
				index++
				continue
			}
			start++
			end = start + close
			after = end + 1
		} else {
			end = capture_name_end(template, start)
			after = end
		}
		if end == start {
			output += '$'
			index++
			continue
		}
		name := (*template)[start..end]
		if capture_name_end(&name, 0) != name.len {
			output += (*template)[index..after]
			index = after
			continue
		}
		if group := expression.capture_number(&name) {
			if group < captures.ranges.len {
				if range := captures.ranges[group] { output += (*text)[range.start..range.end] }
			}
		}
		index = after
	}
	return output
}
