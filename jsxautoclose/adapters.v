// SPDX-License-Identifier: GPL-3.0-or-later
module jsxautoclose

fn (buffer &BufferSnapshot) grammar_name(index int) string {
	node := &buffer.nodes[index]
	return if node.grammar_name.len > 0 { node.grammar_name.clone() } else { node.kind.clone() }
}

fn (buffer &BufferSnapshot) smallest_layer(range Range) ?SyntaxLayer {
	mut found := false
	mut result := SyntaxLayer{}
	mut size := buffer.text.len + 1
	for layer in buffer.layers {
		if layer.range.start <= range.start && layer.range.end >= range.end {
			extent := layer.range.end - layer.range.start
			if extent < size { result = layer; size = extent; found = true }
		}
	}
	if found { return result }
	return none
}

fn contains_range(outer Range, inner Range) bool {
	return outer.start <= inner.start && outer.end >= inner.end
}

fn (buffer &BufferSnapshot) descendant_for_range(root int, range Range, named_only bool) ?int {
	if root < 0 || root >= buffer.nodes.len || !contains_range(buffer.range_of(root), range) { return none }
	mut current := root
	mut result := if !named_only || buffer.nodes[root].named { root } else { -1 }
	for {
		mut next := -1
		for child in buffer.nodes[current].children {
			if contains_range(buffer.range_of(child), range) {
				next = child
				break
			}
		}
		if next < 0 { break }
		current = next
		if !named_only || buffer.nodes[current].named { result = current }
	}
	if result < 0 { return none }
	return result
}

fn (buffer &BufferSnapshot) range_of(index int) Range {
	return Range{start: buffer.nodes[index].range.start, end: buffer.nodes[index].range.end}
}

fn (buffer &BufferSnapshot) named_child(parent int, wanted int) ?int {
	mut named := 0
	for child in buffer.nodes[parent].children {
		if buffer.nodes[child].named {
			if named == wanted { return child }
			named++
		}
	}
	return none
}

fn (buffer &BufferSnapshot) child_with_descendant(parent int, descendant int) ?int {
	mut current := descendant
	for current >= 0 {
		ancestor := buffer.nodes[current].parent
		if ancestor == parent { return current }
		if ancestor < 0 { break }
		current = ancestor
	}
	return none
}

fn (buffer &BufferSnapshot) tag_name_equals(index int, name &string) bool {
	if child := buffer.named_child(index, ts_node_tag_name_child_index) {
		range := buffer.range_of(child)
		return buffer.text[range.start..range.end] == *name
	}
	return name.len == 0
}

fn (buffer &BufferSnapshot) language_at(offset int) ?int {
	mut best := -1
	mut size := buffer.text.len + 1
	for index in 0 .. buffer.languages.len {
		region := &buffer.languages[index]
		if region.range.start <= offset && offset <= region.range.end {
			extent := region.range.end - region.range.start
			if extent < size { best = index; size = extent }
		}
	}
	if best < 0 { return none }
	return best
}

pub fn has_edits_since(current &Version, initial &Version) bool {
	for replica, clock in current.clocks {
		if clock > initial.clocks[replica] { return true }
	}
	return false
}

fn (editor &Editor) buffer_index(id int) ?int {
	for index in 0 .. editor.buffers.len {
		if editor.buffers[index].identity.get().id == id { return index }
	}
	return none
}

fn (editor &Editor) buffer_at_global(offset int) ?int {
	for index in 0 .. editor.buffers.len {
		buffer := &editor.buffers[index]
		if offset >= buffer.multi_start && offset <= buffer.multi_start + buffer.snapshot.text.len {
			return index
		}
	}
	return none
}

fn selection_key(head int, tail int) string { return head.str() + '/' + tail.str() }

// Text replacement is a typed flat-buffer adapter for the native buffer.edit
// call. The host is responsible for reparsing and emitting real version events.
fn (mut editor Editor) apply_buffer_edits(index int, edits &[]TextEdit) {
	mut ordered := edits.clone()
	ordered.sort(a.range.start < b.range.start)
	mut text := ''.to_owned()
	mut offset := 0
	for edit in ordered {
		assert edit.range.start >= offset && edit.range.end >= edit.range.start
		assert edit.range.end <= editor.buffers[index].snapshot.text.len
		text += editor.buffers[index].snapshot.text[offset..edit.range.start]
		text += edit.text
		offset = edit.range.end
	}
	text += editor.buffers[index].snapshot.text[offset..]
	editor.buffers[index].snapshot = BufferSnapshot{text: text}
	mut clocks := editor.buffers[index].version.clocks.clone()
	clocks[0] = clocks[0] + 1
	editor.buffers[index].version = Version{clocks: clocks}
}

fn remap_anchor(anchor Anchor, buffer_id int, edits &[]TextEdit) Anchor {
	if anchor.buffer_id != buffer_id { return anchor }
	mut offset := anchor.offset
	for edit in edits {
		if anchor.offset > edit.range.end {
			offset += edit.text.len - (edit.range.end - edit.range.start)
		} else if anchor.offset >= edit.range.start {
			if anchor.bias == .right { offset += edit.text.len - (anchor.offset - edit.range.start) }
			else { offset -= anchor.offset - edit.range.start }
		}
	}
	return Anchor{buffer_id: anchor.buffer_id, offset: offset, bias: anchor.bias}
}

fn remap_selection(selection Selection, buffer_id int, edits &[]TextEdit) Selection {
	return Selection{
		id: selection.id
		head: remap_anchor(selection.head, buffer_id, edits)
		tail: remap_anchor(selection.tail, buffer_id, edits)
		goal: selection.goal
	}
}

