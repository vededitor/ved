// SPDX-License-Identifier: GPL-3.0-or-later
module syntaxmap

pub struct ParseBudget {
pub mut:
	remaining ?u64
}

pub fn parse_text(host &Shared[Host], grammar &Grammar, buffer &BufferSnapshot, start_byte u64, ranges &[]TsRange, old_trees &[]Tree, mut budget ParseBudget) !Tree {
	lease_reply := tree_call(host, TreeRequest{ operation: .parser_acquire })!
	if lease_reply.handles.len != 1 {
		drop_owned(lease_reply)
		return error('syntaxmap: parser pool must return one owner')
	}
	parser := lease_reply.handles[0].clone()
	drop_owned(lease_reply)
	h := host.get()
	mut progress := ParseProgress{ started_ns: h.now(), budget_ns: budget.remaining, now: h.now }
	tree_void(host, TreeRequest{ operation: .parser_set_ranges, parser: parser.clone(), ranges: ranges.clone() })!
	tree_void(host, TreeRequest{ operation: .parser_set_language, parser: parser.clone(), grammar: grammar.native.clone() })!
	request := ParseRequest{ parser: parser.clone(), text: buffer.bytes.clone(), start_byte: start_byte, old_trees: old_trees.clone() }
	mut trees := OwnedList[Tree]{ values: h.parse(&h.context, &request, mut progress)! }
	defer { trees.drop() }
	if trees.values.len == 0 {
		if progress.timed_out { return ParseTimeout{} }
		return error('parsing failed')
	}
	if trees.values.len != 1 { return error('syntaxmap: parser returned more than one tree') }
	if remaining := budget.remaining {
		budget.remaining = saturating_sub(remaining, h.now() - progress.started_ns)
	}
	return trees.values[0].clone()
}

struct InjectionGroup implements Owned, IClone, Drop {
mut:
	language   Shared[Language]
	combined   bool
	host_range ByteRange
	ranges     []TsRange
}

fn find_group(groups &[]InjectionGroup, id u64, combined bool, host_range ByteRange) int {
	for i in 0 .. groups.len {
		if groups[i].language.get().id == id && groups[i].combined == combined && (combined || groups[i].host_range == host_range) {
			return i
		}
	}
	return -1
}

fn first_capture(matched &QueryMatch, index ?u32) OwnedList[Node] {
	if capture_index := index {
		for capture_position in 0 .. matched.captures.len {
			capture := &matched.captures[capture_position]
			if capture.index == capture_index {
				return OwnedList[Node]{ values: [capture.node.clone()] }
			}
		}
	}
	return OwnedList[Node]{}
}

pub fn get_injections(host &Shared[Host], config &InjectionConfig, buffer &BufferSnapshot, outer_range AnchorRange, node &Node, registry &NativeHandle, depth u64, changed_ranges &[]ByteRange, mut queue []ParseStep) ! {
	mut cursor := new_query_cursor(host.clone())!
	defer { cursor.drop() }
	mut groups := []InjectionGroup{}
	defer {
		groups.clear()
		unsafe { groups.free() }
	}
	mut previous_pattern := -1
	mut previous_range := ByteRange{}
	for pattern_index in 0 .. config.patterns.len {
		pattern := &config.patterns[pattern_index]
		if pattern.language.len == 0 || !pattern.combined { continue }
		mut resolved := lookup_language(host, registry, &pattern.language[0])!
		defer { resolved.drop() }
		if resolved.values.len == 0 { continue }
		assert resolved.values.len == 1
		existing := find_group(&groups, resolved.values[0].get().id, true, ByteRange{})
		group := InjectionGroup{ language: resolved.values[0].clone(), combined: true }
		if existing < 0 { groups << group } else { groups[existing] = group }
	}
	for range in changed_ranges {
		cursor.command_void(QueryRequest{ operation: .set_byte_range, range: ByteRange{ start: saturating_sub(range.start, 1), end: range.end + 1 } })!
		cursor.command_void(QueryRequest{ operation: .start_matches, query: config.query.clone(), node: node.clone(), buffer: buffer.native.clone(), bytes: buffer.bytes.clone() })!
		for {
			reply := cursor.command(QueryRequest{ operation: .next_match })!
			if reply.matches.len == 0 {
				drop_owned(reply)
				break
			}
			assert reply.matches.len == 1
			mut matched := reply.matches[0].clone()
			defer { matched.drop() }
			drop_owned(reply)
			mut content := []TsRange{}
			for capture_position in 0 .. matched.captures.len {
				capture := &matched.captures[capture_position]
				if capture.index == config.content_capture_ix { content << capture.node.range }
			}
			if content.len == 0 { continue }
			content_range := ByteRange{ start: content[0].start_byte, end: content.last().end_byte }
			if previous_pattern == matched.pattern_index && previous_range == content_range {
				continue
			}
			previous_pattern = matched.pattern_index
			previous_range = content_range
			assert matched.pattern_index >= 0 && matched.pattern_index < config.patterns.len
			pattern := &config.patterns[matched.pattern_index]
			hosts := first_capture(matched, config.host_capture_ix)
			mut step_range := content_range
			mut names := []string{}
			if pattern.language.len > 0 {
				names << pattern.language[0].clone()
			} else {
				language_nodes := first_capture(matched, config.language_capture_ix)
				if language_nodes.values.len > 0 {
					capture_range := language_nodes.values[0].range
					step_range.start = u64_min(step_range.start, capture_range.start_byte)
					step_range.end = u64_max(step_range.end, capture_range.end_byte)
					assert capture_range.end_byte <= u64(buffer.bytes.len)
					name := buffer.bytes[int(capture_range.start_byte)..int(capture_range.end_byte)].bytestr()
					if dot := name.last_index('.') {
						names << name[dot + 1..].clone()
					} else {
						names << name.clone()
					}
				}
			}
			if names.len > 0 {
				lookup_name := names[0].clone()
				mut resolved := lookup_language(host, registry, &lookup_name)!
				defer { resolved.drop() }
				anchors := range_anchors(host, buffer, step_range)!
				if resolved.values.len > 0 {
					assert resolved.values.len == 1
					combined := hosts.values.len == 0 && pattern.combined
					if hosts.values.len > 0 || combined {
						host_range := if hosts.values.len > 0 {
							ByteRange{ start: hosts.values[0].range.start_byte, end: hosts.values[0].range.end_byte }
						} else {
							ByteRange{}
						}
						existing := find_group(&groups, resolved.values[0].get().id, combined, host_range)
						if existing < 0 {
							groups << InjectionGroup{ language: resolved.values[0].clone(), combined: combined, host_range: host_range, ranges: content.clone() }
						} else {
							groups[existing].ranges << content
						}
					} else {
						queue << ParseStep{ depth: depth, languages: [resolved.values[0].clone()], range: anchors, included_ranges: content.clone() }
					}
				} else {
					queue << ParseStep{ depth: depth, pending_name: names[0].clone(), range: anchors, included_ranges: content.clone() }
				}
			}
		}
	}
	for group_index in 0 .. groups.len {
		mut group := groups[group_index].clone()
		defer { group.drop() }
		mut ranges := group.ranges.clone()
		for i in 1 .. ranges.len {
			mut j := i
			for j > 0 && (ranges[j].start_byte < ranges[j - 1].start_byte || (ranges[j].start_byte == ranges[j - 1].start_byte && ranges[j].end_byte < ranges[j - 1].end_byte)) {
				ranges[j], ranges[j - 1] = ranges[j - 1], ranges[j]
				j--
			}
		}
		mut unique := []TsRange{}
		for range in ranges { if unique.len == 0 || unique.last() != range { unique << range } }
		if group.combined {
			queue << ParseStep{ depth: depth, languages: [group.language.clone()], range: outer_range, included_ranges: unique, mode: .combined, parent_layer_range: range_offsets(host, buffer, outer_range)!, parent_layer_changed_ranges: changed_ranges.clone() }
		} else {
			queue << ParseStep{ depth: depth, languages: [group.language.clone()], range: range_anchors(host, buffer, group.host_range)!, included_ranges: unique }
		}
	}
}

pub struct OptionalCaptureIndex implements Copy {
pub:
	value ?u32
}

pub fn (layer &SyntaxLayer) override_id(offset u64, buffer &BufferSnapshot) !OptionalCaptureIndex {
	language := layer.entry_value.languages[0].get()
	if language.grammars.len == 0 { return OptionalCaptureIndex{} }
	grammar := language.grammars[0].get()
	if grammar.overrides.len == 0 { return OptionalCaptureIndex{} }
	config := &grammar.overrides[0]
	mut cursor := new_query_cursor(layer.host.clone())!
	defer { cursor.drop() }
	cursor.command_void(QueryRequest{ operation: .set_byte_range, range: ByteRange{ start: saturating_sub(offset, 1), end: saturating_add(offset, 1) } })!
	cursor.command_void(QueryRequest{ operation: .set_containing_byte_range, range: ByteRange{ start: saturating_sub(offset, max_bytes_to_query / 2), end: saturating_add(offset, max_bytes_to_query / 2) } })!
	node := layer.node()!
	cursor.command_void(QueryRequest{ operation: .start_matches, query: config.query.clone(), node: node, buffer: buffer.native.clone(), bytes: buffer.bytes.clone() })!
	mut smallest := ?u32(none)
	mut smallest_range := ByteRange{}
	for {
		reply := cursor.command(QueryRequest{ operation: .next_match })!
		if reply.matches.len == 0 {
			drop_owned(reply)
			break
		}
		assert reply.matches.len == 1
		for capture_index in 0 .. reply.matches[0].captures.len {
			capture := &reply.matches[0].captures[capture_index]
			capture_id := u32(capture.index)
			mut present := false
			mut inclusive := false
			for value in config.values {
				if value.capture == capture.index {
					present = true
					inclusive = value.range_is_inclusive
					break
				}
			}
			if !present { continue }
			range := ByteRange{ start: capture.node.range.start_byte, end: capture.node.range.end_byte }
			if inclusive {
				if offset < range.start || offset > range.end { continue }
			} else {
				if offset <= range.start || offset >= range.end { continue }
			}
			if _ := smallest {
				if range.end - range.start < smallest_range.end - smallest_range.start {
					smallest = capture_id
					smallest_range = range
				}
			} else {
				smallest = capture_id
				smallest_range = range
			}
		}
		drop_owned(reply)
	}
	return OptionalCaptureIndex{ value: smallest }
}
