// SPDX-License-Identifier: GPL-3.0-or-later
module editorlinkedranges

// The returned snapshot is independently owned. It avoids an unchecked
// Option<&RangeGroup> escape on the current compiler while preserving the
// source's immutable lookup result and leaving the cache borrowed.
pub fn (ranges &LinkedEditingRanges) get(buffer_id u64, anchor AnchorRange, snapshot &BufferSnapshot) ?RangeGroup {
	if buffer_id !in ranges.by_buffer { return none }
	mut low := 0
	mut high := ranges.by_buffer[buffer_id].len
	for low < high {
		middle := low + (high - low) / 2
		if snapshot.compare(ranges.by_buffer[buffer_id][middle].range.start, anchor.start) <= 0 {
			low = middle + 1
		} else {
			high = middle
		}
	}
	if low == 0 { return none }
	if snapshot.compare(ranges.by_buffer[buffer_id][low - 1].range.end, anchor.end) < 0 { return none }
	return ranges.by_buffer[buffer_id][low - 1].clone()
}

pub fn (ranges &LinkedEditingRanges) is_empty() bool { return ranges.by_buffer.len == 0 }

pub fn (mut ranges LinkedEditingRanges) clear() { ranges.by_buffer.clear() }

fn sort_groups(mut groups []RangeGroup, snapshot &BufferSnapshot) {
	groups.sort_with_compare(fn [snapshot] (left &RangeGroup, right &RangeGroup) int {
		return snapshot.compare_ranges(left.range, right.range)
	})
}

fn insert_sibling(mut groups []RangeGroup, key AnchorRange, value AnchorRange) {
	for index in 0 .. groups.len {
		if groups[index].range == key {
			groups[index].siblings << value
			return
		}
	}
	groups << RangeGroup{key, [value]}
}

pub fn sibling_groups(edits &[]AnchorRange, selection AnchorRange, snapshot &BufferSnapshot) ?[]RangeGroup {
	mut contains_selection := false
	for range in edits {
		if snapshot.point(range.start).compare(snapshot.point(selection.start)) <= 0
			&& snapshot.point(range.end).compare(snapshot.point(selection.end)) >= 0 {
			contains_selection = true
			break
		}
	}
	if !contains_selection { return none }
	mut groups := []RangeGroup{}
	for first in 0 .. edits.len {
		for second in first + 1 .. edits.len {
			insert_sibling(mut groups, edits[first], edits[second])
			insert_sibling(mut groups, edits[second], edits[first])
		}
	}
	sort_groups(mut groups, snapshot)
	return groups
}

pub fn refresh_linked_ranges[H](mut editor Editor, mut host H) ?bool {
	if !editor.lsp_data_enabled || editor.pending_rename || editor.project.len == 0 { return none }
	editor.pending_refresh = [RefreshTask{
		editor: editor.identity.downgrade()
		project: editor.project[0].downgrade()
		task: host.new_refresh_task()
	}]
	return none
}

pub fn (mut editor Editor) take_refresh_task() ?RefreshTask {
	if editor.pending_refresh.len == 0 { return none }
	return editor.pending_refresh.pop()
}

fn collect_applicable[H](task &RefreshTask, mut host H) ?[]ApplicableSelection {
	editor := task.editor.upgrade() or { return none }
	defer { drop_owned(editor) }
	selections := host.selection_ranges(editor.get().id) or { return none }
	mut applicable := []ApplicableSelection{}
	for selection in selections {
		if mapped := host.range_to_buffer(selection) {
			if buffer := host.buffer_handle(mapped.buffer_id) {
				applicable << ApplicableSelection{buffer, mapped.range}
			}
		}
	}
	return applicable
}

fn start_requests[H](task &RefreshTask, selections []ApplicableSelection, mut host H) ?[]LinkedRequest {
	project := task.project.upgrade() or { return none }
	defer { drop_owned(project) }
	mut pending := selections
	mut requests := []LinkedRequest{}
	for pending.len > 0 {
		selection := pending.pop_left()
		request := host.new_linked_request(project.get().id, selection.buffer.get().id, selection.range.start)
		requests << LinkedRequest{selection.buffer.clone(), selection.range, request}
		drop_owned(selection)
	}
	return requests
}

fn finish_request[H](request LinkedRequest, mut host H) ?BufferGroups {
	defer { drop_owned(request) }
	edits := host.await_linked_edits(request.task.id) or {
		host.log_error(err.msg())
		return none
	}
	buffer_id := request.buffer.get().id
	snapshot := host.buffer_snapshot(buffer_id) or { return none }
	groups := sibling_groups(&edits, request.range, &snapshot) or { return none }
	return BufferGroups{buffer_id, groups}
}

pub fn (task RefreshTask) run[H](mut host H) ?bool { return run_refresh(task, mut host) }

fn run_refresh[H](task RefreshTask, mut host H) ?bool {
	defer { drop_owned(task) }
	host.wait_for_debounce(update_debounce_ms)
	selections := collect_applicable(&task, mut host) or { return none }
	if selections.len == 0 { return none }
	mut requests := start_requests(&task, selections, mut host) or { return none }
	mut updated := LinkedEditingRanges{}
	// All requests have started before awaiting any response, matching join_all.
	for requests.len > 0 {
		request := requests.pop_left()
		if result := finish_request(request, mut host) {
			updated.by_buffer[result.buffer_id] << result.groups.clone()
		}
	}
	editor := task.editor.upgrade() or { return none }
	defer { drop_owned(editor) }
	id := editor.get().id
	if !host.begin_editor_update(id) { return none }
	if host.pending_rename(id) {
		host.install_linked_ranges(id, LinkedEditingRanges{})
		return true
	}
	for buffer_id in updated.by_buffer.keys() {
		if snapshot := host.buffer_snapshot(buffer_id) {
			sort_groups(mut updated.by_buffer[buffer_id], &snapshot)
		}
	}
	host.install_linked_ranges(id, updated)
	host.notify(id)
	return true
}
