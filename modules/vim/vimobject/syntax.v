// SPDX-License-Identifier: GPL-3.0-or-later
module vimobject

import modules.vim.vimmotion

pub fn read_tag(buffer &SyntaxBuffer, range OffsetRange) string {
	mut end := range.start
	for index := buffer.text.char_index(range.start); index < buffer.text.characters.len; index++ {
		ch := buffer.text.characters[index]
		if ch.offset >= range.end { break }
		if !vimmotion.rust_is_alphanumeric(ch.value) && ch.value !in [`:`, `-`, `_`, `.`] { break }
		end = ch.offset + ch.len
	}
	return buffer.text.text[range.start..end].clone()
}

pub fn open_tag(buffer &SyntaxBuffer, range OffsetRange) ?string {
	if range.start >= range.end || (buffer.text.char_at(range.start) or { rune(0) }) != `<` { return none }
	return read_tag(buffer, OffsetRange{start: range.start + 1, end: range.end})
}

pub fn close_tag(buffer &SyntaxBuffer, range OffsetRange) ?string {
	if range.start + 1 >= range.end || (buffer.text.char_at(range.start) or { rune(0) }) != `<`
		|| (buffer.text.char_at(range.start + 1) or { rune(0) }) != `/` { return none }
	return read_tag(buffer, OffsetRange{start: range.start + 2, end: range.end})
}

pub fn surrounding_html_tag(snapshot &Snapshot, head vimmotion.Point, range Range, around bool) ?Range {
	head_offset := snapshot.to_offset(head, .left)
	input := offset_range(snapshot, range)
	head_is_start := head_offset <= input.start
	for excerpt in snapshot.excerpts {
		local := mapped_input(excerpt, input) or { continue }
		if !valid_buffer(snapshot, excerpt.buffer) { return none }
		buffer := &snapshot.buffers[excerpt.buffer]
		offset := if head_is_start { local.start } else { local.end }
		mut cursor := syntax_layer_at(buffer, offset) or { return none }
		for _ in 0 .. buffer.nodes.len {
			child := first_child_for_byte(buffer, cursor, offset) or { break }
			cursor = child
		}
		for _ in 0 .. buffer.nodes.len {
			if !valid_node(buffer, cursor) { return none }
			if buffer.nodes[cursor].children.len >= 2 {
				first := buffer.nodes[cursor].children[0]
				last := buffer.nodes[cursor].children[buffer.nodes[cursor].children.len - 1]
				if valid_node(buffer, first) && valid_node(buffer, last) {
                    first_range := node_range(buffer, first)
                    last_range := node_range(buffer, last)
					valid := if max(0, input.end - input.start) <= 1 {
						offset <= last_range.end
					} else { local.start >= first_range.start && local.end <= last_range.start + 1 }
					if name := open_tag(buffer, first_range) {
						if closing_name := close_tag(buffer, last_range) {
							if valid && name == closing_name {
								result := if around {
									OffsetRange{start: first_range.start, end: last_range.end}
								} else { OffsetRange{start: first_range.end, end: last_range.start} }
								return display_range(snapshot, map_result(excerpt, result)?)
							}
						}
					}
				}
			}
			cursor = buffer.nodes[cursor].parent
		}
		return none
	}
	return none
}

fn around_target(target TextObjectKind) ?TextObjectKind {
	return match target {
		.inside_function { TextObjectKind.around_function }
		.inside_class { TextObjectKind.around_class }
		.inside_comment { TextObjectKind.around_comment }
		else { none }
	}
}

fn object_overlaps(buffer &SyntaxBuffer, range OffsetRange, query OffsetRange) bool {
	// BufferSnapshot::text_object_ranges widens each endpoint by one UTF-8
	// character before applying RangeExt::overlaps (strict at both endpoints).
	start_index := buffer.text.char_index(query.start)
	end_index := buffer.text.char_index(query.end)
	start := if start_index > 0 { buffer.text.characters[start_index - 1].offset } else { 0 }
	end := if end_index < buffer.text.characters.len {
		buffer.text.characters[end_index].offset + buffer.text.characters[end_index].len
	} else { buffer.text.text.len }
	return range.start < end && start < range.end
}

pub fn text_object(snapshot &Snapshot, relative_to vimmotion.Point, target TextObjectKind) ?Range {
	offset := snapshot.to_offset(relative_to, .left)
	for excerpt in snapshot.excerpts {
		local := mapped_input(excerpt, OffsetRange{start: offset, end: offset}) or { continue }
		if !valid_buffer(snapshot, excerpt.buffer) { return none }
		buffer := &snapshot.buffers[excerpt.buffer]
		mut result := ?OffsetRange(none)
		mut width := 2147483647
		for capture in buffer.objects {
			if capture.kind == target && object_overlaps(buffer, capture.range, local) && capture.range.end - capture.range.start < width {
				result = capture.range
				width = capture.range.end - capture.range.start
			}
		}
		if found := result { return display_range(snapshot, map_result(excerpt, found)?) }
		around := around_target(target) or { return none }
		mut enclosing := ?OffsetRange(none)
		width = 2147483647
		for capture in buffer.objects {
			if capture.kind == around && object_overlaps(buffer, capture.range, local) && capture.range.end - capture.range.start < width {
				enclosing = capture.range
				width = capture.range.end - capture.range.start
			}
		}
		outer := enclosing or { return none }
		mut first := ?OffsetRange(none)
		mut first_start := 2147483647
		for capture in buffer.objects {
			if capture.kind == target && object_overlaps(buffer, capture.range, outer) && capture.range.start < first_start {
				first = capture.range
				first_start = capture.range.start
			}
		}
		if found := first {
			if found.start != found.end { return display_range(snapshot, map_result(excerpt, found)?) }
		}
		return display_range(snapshot, map_result(excerpt, outer)?)
	}
	return none
}

pub fn comma_delimited_range_at(buffer &SyntaxBuffer, initial_offset int, include_comma bool) ?OffsetRange {
	mut offset := initial_offset
	for index := buffer.text.char_index(offset); index < buffer.text.characters.len; index++ {
		ch := buffer.text.characters[index]
		if !vimmotion.unicode_whitespace(ch.value) { break }
		offset = ch.offset + ch.len
	}
	mut nearest := ?DelimiterRange(none)
	mut width := 2147483647
	for pair in buffer.brackets {
		if pair.open.end == pair.close.start || pair.open.start == offset || pair.close.end == offset { continue }
		if !range_contains(OffsetRange{start: pair.open.start, end: pair.close.end}, offset) { continue }
		if !is_bracket_delimiter(buffer, pair.open.start, pair.close.start) { continue }
		if pair.close.end - pair.open.start < width {
			nearest = pair
			width = pair.close.end - pair.open.start
		}
	}
	pair := nearest or { return none }
	inner := OffsetRange{start: pair.open.end, end: pair.close.start}
	mut cursor := syntax_layer_at(buffer, offset) or { return none }
	mut parent_covers := false
	mut found_child := false
	for _ in 0 .. buffer.nodes.len {
		range := node_range(buffer, cursor)
		covers := range.start == pair.open.start && range.end == pair.close.end
		if parent_covers && !covers { found_child = true; break }
		parent_covers = covers
		cursor = first_child_for_byte(buffer, cursor, offset) or { return none }
	}
	if !found_child { return none }
	if buffer.nodes[cursor].range == pair.open {
		cursor = sibling(buffer, cursor, 1) or { return inner }
	}
	for buffer.nodes[cursor].range == pair.close || buffer.nodes[cursor].kind == ',' {
		cursor = sibling(buffer, cursor, -1) or { return inner }
		if buffer.nodes[cursor].range == pair.open { return inner }
	}
	mut start := buffer.nodes[cursor].range.start
	mut end := buffer.nodes[cursor].range.end
	mut needs_comma := include_comma
	for {
		cursor = sibling(buffer, cursor, -1) or { break }
		previous := &buffer.nodes[cursor]
		if previous.range.start < pair.open.end {
			start = pair.open.end
			break
		} else if previous.kind == ',' {
			if needs_comma { start = previous.range.start; needs_comma = false }
			break
		} else if previous.range.start < start { start = previous.range.start }
	}
	for {
		cursor = sibling(buffer, cursor, 1) or { break }
		next := &buffer.nodes[cursor]
		if next.range.end > pair.close.start {
			end = pair.close.start
			break
		} else if next.kind == ',' {
			if needs_comma {
				if next_arg := sibling(buffer, cursor, 1) { end = buffer.nodes[next_arg].range.start }
				else { end = next.range.end }
			}
			break
		} else if next.range.end > end { end = next.range.end }
	}
	return OffsetRange{start: start, end: end}
}

pub fn argument(snapshot &Snapshot, relative_to vimmotion.Point, around bool) ?Range {
	offset := snapshot.to_offset(relative_to, .left)
	for excerpt in snapshot.excerpts {
		local := mapped_input(excerpt, OffsetRange{start: offset, end: offset}) or { continue }
		if !valid_buffer(snapshot, excerpt.buffer) || !snapshot.bracket_queries_available { return none }
		result := comma_delimited_range_at(&snapshot.buffers[excerpt.buffer], local.start, around)?
		return display_range(snapshot, map_result(excerpt, result)?)
	}
	return none
}
