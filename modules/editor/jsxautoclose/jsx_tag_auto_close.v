// SPDX-License-Identifier: GPL-3.0-or-later
module jsxautoclose

// The first named tag child is its name; this contract is not configurable.
pub fn should_auto_close(buffer &BufferSnapshot, edited_ranges &[]Range, config &JsxTagAutoCloseConfig) ?[]JsxTagCompletionState {
	mut to_auto_edit := []JsxTagCompletionState{}
	for index, edited_range in edited_ranges {
		text := buffer.text[edited_range.start..edited_range.end]
		if !text.ends_with('>') { continue }
		layer := buffer.smallest_layer(edited_range) or { continue }
		node := buffer.descendant_for_range(layer.root, edited_range, true) or { continue }
		mut open_tag := node
		if buffer.grammar_name(node) != config.open_tag_node_name {
			parent := buffer.nodes[node].parent
			if parent >= 0 && buffer.grammar_name(parent) == config.open_tag_node_name { open_tag = parent }
		}
		if buffer.grammar_name(open_tag) != config.open_tag_node_name { continue }
		open_range := buffer.range_of(open_tag)
		characters := buffer.text[open_range.start..open_range.end].runes()
		if characters.len >= 2 {
			if characters[0] != rune(60) || characters[1] in [rune(33), rune(47)] { continue }
		}
		to_auto_edit << JsxTagCompletionState{edit_index: index, open_tag_range: open_range}
	}
	if to_auto_edit.len == 0 { return none }
	return to_auto_edit
}

pub fn generate_auto_close_edits(buffer &BufferSnapshot, ranges &[]Range, config &JsxTagAutoCloseConfig, state []JsxTagCompletionState) ![]TextEdit {
	mut edits := []TextEdit{cap: state.len}
	for auto_edit in state {
		edited_range := ranges[auto_edit.edit_index]
		layer := buffer.smallest_layer(edited_range) or { continue }
		root := layer.root
		open_tag := buffer.descendant_for_range(root, auto_edit.open_tag_range, false) or { continue }
		assert buffer.nodes[open_tag].kind == config.open_tag_node_name
		mut tag_name := ''.to_owned()
		if name_node := buffer.named_child(open_tag, ts_node_tag_name_child_index) {
			node := &buffer.nodes[name_node]
			if node.kind == config.tag_name_node_name || node.kind in config.tag_name_node_name_alternates {
				tag_name = buffer.text[node.range.start..node.range.end]
			}
		}

		// Count matching open and close tags within a bounded ancestor scope.
		// Error-recovered trees can pair a newly typed tag with an ancestor's
		// closer. Walk farther while same-name parent elements continue; stop
		// after reaching a different-name parent, an error, or a non-element.
		// A full parser reconstruction is intentionally avoided, and unrelated
		// distant closing tags must not suppress a local auto-close.
		mut ancestors := []int{cap: 16}
		// Capacity is an estimate to avoid repeated allocation.
		ancestors << root
		mut current := root
		// Walk down to the open tag, matching tree-sitter parent traversal.
		for {
			descendant := buffer.child_with_descendant(current, open_tag) or { break }
			if descendant == open_tag { break }
			ancestors << descendant
			current = descendant
		}
		assert ancestors.len > 0
		mut tree_root := open_tag
		mut parent_element_count := 0
		mut doing_deep_search := false
		for index := ancestors.len - 1; index >= 0; index-- {
			ancestor := ancestors[index]
			tree_root = ancestor
			node := &buffer.nodes[ancestor]
			is_element := node.kind == config.jsx_element_node_name
			if node.is_error || !is_element { break }
			if is_element {
				is_first := parent_element_count == 0
				if !is_first {
					mut same_name := false
					if element_open := buffer.named_child(ancestor, 0) {
						same_name = buffer.nodes[element_open].kind == config.open_tag_node_name
							&& buffer.tag_name_equals(element_open, &tag_name)
					}
					if same_name { doing_deep_search = true } else if doing_deep_search { break }
				}
				parent_element_count++
				if !doing_deep_search && parent_element_count >= already_closed_parent_element_walk_back_limit { break }
			}
		}
		mut unclosed_open_count := 0
		mut stack := buffer.nodes[tree_root].children.clone()
		erroneous_name := config.erroneous_close_tag_node_name or { '' }
		has_erroneous := config.erroneous_close_tag_node_name != none
		// Traverse open, close, element and configured erroneous-close nodes.
		// Other node kinds do not recurse, preserving the source's scope filter.
		for stack.len > 0 {
			node_index := stack.pop()
			node := &buffer.nodes[node_index]
			if node.kind == config.open_tag_node_name {
				if buffer.tag_name_equals(node_index, &tag_name) { unclosed_open_count++ }
			} else if node.kind == config.close_tag_node_name {
				if buffer.tag_name_equals(node_index, &tag_name) { unclosed_open_count-- }
			} else if has_erroneous && node.kind == erroneous_name {
				open_start := buffer.nodes[open_tag].range.start
				entirely_before := node.range.start < open_start && node.range.end < open_start
				if buffer.tag_name_equals(node_index, &tag_name) && !entirely_before { unclosed_open_count-- }
			} else if node.kind == config.jsx_element_node_name {
				stack << node.children
			}
		}
		if unclosed_open_count <= 0 {
			// Skip a tag already closed within the selected scope.
			continue
		}
		edits << TextEdit{range: Range{start: edited_range.end, end: edited_range.end},
			text: '</' + tag_name + '>', bias: .right}
	}
	return edits
}

pub fn refresh_enabled_in_any_buffer(mut editor Editor) {
	editor.enabled_buffers.clear()
	for index in 0 .. editor.buffers.len {
		refresh_enabled_for_buffer(mut editor, index)
	}
}

pub fn refresh_enabled_for_buffer(mut editor Editor, index int) {
	id := editor.buffers[index].identity.get().id
	mut enabled := false
	for region in editor.buffers[index].snapshot.languages {
		if region.config != none && region.enabled { enabled = true; break }
	}
	if enabled { editor.enabled_buffers[id] = true } else { editor.enabled_buffers.delete(id) }
}

pub fn construct_initial_buffer_versions_map(editor &Editor, edits &[]TextEdit) map[int]Version {
	mut versions := map[int]Version{}
	if editor.enabled_buffers.len == 0 || edits.len == 0 { return versions }
	for edit in edits {
		if index := editor.buffer_at_global(edit.range.end) {
			buffer := &editor.buffers[index]
			versions[buffer.identity.get().id] = buffer.version.clone()
		}
	}
	return versions
}

// Produces detached owning continuations. The native scheduler supplies parse
// watch events, runs ComputeTask.compute on its background executor, then
// applies PendingEdits only while its editor is still alive.
pub fn handle_from(editor &Editor, initial_buffer_versions map[int]Version) []AutoCloseTask {
	mut tasks := []AutoCloseTask{}
	if editor.enabled_buffers.len == 0 || initial_buffer_versions.len == 0 { return tasks }
	mut contexts := []EditContext{}
	mut context_indices := map[string]int{}
	for buffer_id, initial in initial_buffer_versions {
		buffer_index := editor.buffer_index(buffer_id) or { continue }
		buffer := &editor.buffers[buffer_index]
		for edit_index in 0 .. buffer.edits.len {
			edit := &buffer.edits[edit_index]
			if !has_edits_since(&edit.version, &initial) { continue }
			language_index := buffer.snapshot.language_at(edit.new.end) or { continue }
			language := &buffer.snapshot.languages[language_index]
			config := language.config or { continue }
			if !language.enabled { continue }
			key := buffer_id.str() + '/' + language.id.str()
			if context_index := context_indices[key] {
				contexts[context_index].edits << edit.anchors
			} else {
				context_indices[key] = contexts.len
				contexts << EditContext{buffer_index: buffer_index, config: config.clone(), edits: [edit.anchors]}
			}
		}
	}
	for context in contexts {
		buffer := &editor.buffers[context.buffer_index]
		tasks << AutoCloseTask{
			buffer: buffer.identity.clone()
			config: context.config.clone()
			edited_ranges: context.edits.clone()
			initial_version: buffer.version.clone()
		}
	}
	return tasks
}

pub fn (mut task AutoCloseTask) receive_parse_status(status ?ParseStatus) bool {
	if task.stage in [.cancelled, .ready] { return task.stage == .ready }
	value := status or { task.stage = .cancelled; return false }
	if task.stage == .awaiting_first {
		task.stage = if value == .parsing { TaskStage.awaiting_idle } else { TaskStage.ready }
	} else {
		task.stage = if value == .idle { TaskStage.ready } else { TaskStage.cancelled }
	}
	return task.stage == .ready
}

pub fn (task AutoCloseTask) prepare(mut editor Editor) ?ComputeTask {
	return prepare_owned(task, mut editor)
}

// Free-function boundaries enforce consuming receivers even on cancellation.
fn prepare_owned(task AutoCloseTask, mut editor Editor) ?ComputeTask {
	if task.stage != .ready { return none }
	index := editor.buffer_index(task.buffer.get().id) or { return none }
	state := should_auto_close(&editor.buffers[index].snapshot, &task.edited_ranges, &task.config) or { return none }
	if !ensure_no_edits_since_start(mut editor, task.buffer.get().id, &task.initial_version) { return none }
	snapshot := editor.buffers[index].snapshot.clone()
	// Capture copies keep fields independent of the consumed outer task.
	// Arc.clone retains the same buffer allocation rather than copying it.
	return ComputeTask{
		buffer: task.buffer.clone()
		config: task.config.clone()
		edited_ranges: task.edited_ranges.clone()
		initial_version: task.initial_version.clone()
		snapshot: snapshot
		state: state
	}
}

pub fn (task ComputeTask) compute() !PendingEdits {
	return compute_owned(task)
}

fn compute_owned(task ComputeTask) !PendingEdits {
	edits := generate_auto_close_edits(&task.snapshot, &task.edited_ranges, &task.config, task.state.clone()) or {
		return error('Auto-close Operation Failed - Failed to compute edits: ' + err.msg())
	}
	return PendingEdits{buffer: task.buffer.clone(), initial_version: task.initial_version.clone(), edits: edits}
}

fn ensure_no_edits_since_start(mut editor Editor, buffer_id int, initial &Version) bool {
	index := editor.buffer_index(buffer_id) or {
		editor.logs << 'Auto-close Operation Failed - Buffer has edits since start'.to_owned()
		return false
	}
	if has_edits_since(&editor.buffers[index].version, initial) {
		editor.logs << 'Auto-close Operation Failed - Buffer has edits since start'.to_owned()
		return false
	}
	return true
}

pub fn (pending PendingEdits) apply(mut editor Editor) bool {
	return apply_owned(pending, mut editor)
}

fn apply_owned(pending PendingEdits, mut editor Editor) bool {
	if pending.edits.len == 0 { return false }
	buffer_id := pending.buffer.get().id
	// Recheck after awaiting background computation, before applying any edit.
	if !ensure_no_edits_since_start(mut editor, buffer_id, &pending.initial_version) { return false }
	mut base := []Selection{}
	mut selections_in_buffer := map[string]Selection{}
	mut adjusted := map[string]Selection{}
	for selection in editor.selections {
		if selection.head.buffer_id != buffer_id || selection.tail.buffer_id != buffer_id {
			base << selection
			continue
		}
		key := selection_key(selection.head.offset, selection.tail.offset)
		selections_in_buffer[key] = selection
	}
	mut need_update := false
	for edit in pending.edits {
		if edit.range.start != edit.range.end { continue }
		key := selection_key(edit.range.start, edit.range.end)
		if selection := selections_in_buffer[key] {
			if selection.head.bias != .right || selection.tail.bias != .right { continue }
			if key !in adjusted {
				need_update = true
				adjusted[key] = Selection{
					id: selection.id
					head: Anchor{buffer_id: buffer_id, offset: selection.head.offset, bias: .left}
					tail: Anchor{buffer_id: buffer_id, offset: selection.tail.offset, bias: .left}
					goal: selection.goal
				}
			}
		}
	}
	if need_update {
		for key, selection in selections_in_buffer {
			base << (adjusted[key] or { selection })
		}
	} else {
		base = editor.selections.clone()
	}
	index := editor.buffer_index(buffer_id) or { return false }
	editor.apply_buffer_edits(index, &pending.edits)
	mut final_selections := []Selection{}
	for selection in base {
		final_selections << remap_selection(selection, buffer_id, &pending.edits)
	}
	final_selections.sort(a.id < b.id)
	editor.selections = final_selections
	if need_update {
		editor.selection_updates++
		editor.no_scroll = true
		editor.completions = false
	}
	return true
}

