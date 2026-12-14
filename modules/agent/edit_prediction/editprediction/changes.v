// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text

pub fn report_changes_for_buffer(mut store EditPredictionStore, buffer &Buffer, project &NativeHandle, predicted bool, local bool, mut host Host) ! {
	i := get_or_init_project(mut store, project, mut host)!
	weak := weak_store_handles(store)
	j := register_buffer_impl(mut store.projects[i], buffer, project, weak, mut host)!
	if text.version_equal(&store.projects[i].registered_buffers[j].snapshot.version, &buffer.text.version) {
		return
	}
	old := store.projects[i].registered_buffers[j].snapshot.clone()
	old_file := store.projects[i].registered_buffers[j].file.clone()
	store.projects[i].registered_buffers[j].file = buffer.file.clone()
	store.projects[i].registered_buffers[j].snapshot = buffer.text.clone()
	edits := buffer.text.api.anchored_edits(&buffer.text, &old.version, text.AnchorRange{ start: text.min_anchor(buffer.text.buffer_id), end: text.max_anchor(buffer.text.buffer_id) })
	if edits.ranges.len == 0 { return }
	range := text.AnchorRange{ start: text.copy_anchor(edits.ranges[0].start), end: text.copy_anchor(edits.ranges[edits.ranges.len - 1].end) }
	for mut capture in store.projects[i].pending_captures {
		if capture.buffer_id != buffer.entity_id || !anchor_ranges_overlap(capture.editable_range, range, &buffer.text) {
			continue
		}
		capture.last_edit_at = host.now_ns
		if local && !predicted && capture.sample.len > 0 && capture.sample[0].next_edit_cursor_offset == none {
			capture.sample[0].next_edit_cursor_offset = text.anchor_offset(&buffer.text, range.start)
		}
	}
	if !local {
		state := store.projects[i].clone()
		snapshot := host.api.read_project(project.id)!
		if !collaborator_edit_overlaps_locality_region(&state, &snapshot, buffer, range, &host.api) {
			return
		}
	}
	diff := compute_diff_between_snapshots_in_range(&old, &buffer.text, range, &host.api)
	if diff.values.len == 0 {
		finalize_last_event(mut store.projects[i], &host.api)
		return
	}
	if store.projects[i].last_event.len > 0 {
		last := store.projects[i].last_event[0].clone()
		if old.buffer_id == last.new_snapshot.buffer_id && text.version_equal(&old.version, &last.new_snapshot.version) && last.predicted == predicted && lines_between_ranges(text.anchor_range_points(&buffer.text, last.latest_edit_range), text.anchor_range_points(&buffer.text, range)) <= change_grouping_line_span {
			if previous := last.last_edit_at {
				if duration_since(host.now_ns, previous) >= last_change_grouping_time_ns {
					store.projects[i].last_event[0].after_pause_snapshot = [last.new_snapshot.clone()]
					store.projects[i].last_event[0].total_edit_range_at_last_pause = text.copy_anchor_range(last.total_edit_range)
				}
			}
			store.projects[i].last_event[0].latest_edit_range = range
			store.projects[i].last_event[0].total_edit_range = merge_anchor_ranges(last.total_edit_range, range, &buffer.text)
			store.projects[i].last_event[0].new_snapshot = buffer.text.clone()
			store.projects[i].last_event[0].last_edit_at = host.now_ns
			return
		}
	}
	finalize_last_event(mut store.projects[i], &host.api)
	merge_trailing_events_if_needed(mut store.projects[i].events, &old, &buffer.text, range, &host.api)
	mut contexts := []FileContextRef{}
	if buffer.file.len > 0 {
		path := ProjectPath{ worktree_id: buffer.file[0].worktree_id, path: buffer.file[0].relative_path.clone() }
		context := file_context_for_path(mut store.projects[i], path.clone(), store.next_file_context_id)
		store.next_file_context_id++
		project_snapshot := host.api.read_project(project.id)!
		ensure_git_changed_file_sets_loading(&context, &project_snapshot, &path, &host.api)!
		contexts << clone_file_context(&context)
	}
	sequence := store.projects[i].next_event_sequence
	store.projects[i].next_event_sequence++
	store.projects[i].last_event = [LastEvent{ sequence: sequence, old_snapshot: old.clone(), new_snapshot: buffer.text.clone(), old_file: old_file.clone(), new_file: buffer.file.clone(), latest_edit_range: range, total_edit_range: range, predicted: predicted, last_edit_at: host.now_ns, file_context: contexts }]
}

pub fn collaborator_edit_overlaps_locality_region(project &ProjectState, snapshot &ProjectSnapshot, buffer &Buffer, range text.AnchorRange, api &NativeApi) bool {
	active := active_buffer(project, snapshot)
	if active.buffer.len == 0 || active.buffer[0].entity_id != buffer.entity_id { return false }
	position := active.position or { return false }
	locality := api.expand_locality(&buffer.text, position, collaborator_edit_locality_context_tokens)
	return anchor_ranges_overlap(range, anchor_range_inside(&buffer.text, locality), &buffer.text)
}

pub fn anchor_range_inside(snapshot &text.TextSnapshot, range text.ByteRange) text.AnchorRange {
	return text.AnchorRange{ start: text.anchor_after(snapshot, range.start), end: text.anchor_before(snapshot, range.end) }
}

pub fn anchor_ranges_overlap(left text.AnchorRange, right text.AnchorRange, snapshot &text.TextSnapshot) bool {
	return text.anchor_cmp(snapshot, left.start, right.end) < 0 && text.anchor_cmp(snapshot, right.start, left.end) < 0
}

pub fn prediction_at(mut store EditPredictionStore, project_id u64, buffer &Buffer, position ?text.Anchor) PredictionsAt {
	i := project_index(store, project_id) or { return PredictionsAt{} }
	if anchor := position {
		if buffer.file.len > 0 {
			update_recent_file_cursor(mut store.projects[i], buffer.file[0].relative_path.clone(), text.anchor_offset(&buffer.text, anchor))
		}
		state := store.projects[i].clone()
		if j := registered_index(&state, buffer.entity_id) {
			store.projects[i].registered_buffers[j].last_position = text.copy_anchor(anchor)
		}
	}
	if store.projects[i].current_prediction.len == 0 { return PredictionsAt{} }
	current := store.projects[i].current_prediction[0].clone()
	if current.prediction.snapshot.buffer_id == buffer.text.buffer_id {
		return PredictionsAt{ values: [BufferPrediction{ kind: .local, prediction: current.prediction.clone() }] }
	}
	if current.requested_by == buffer.entity_id {
		return PredictionsAt{ values: [BufferPrediction{ kind: .jump, prediction: current.prediction.clone() }] }
	}
	return PredictionsAt{}
}

pub fn should_replace_prediction(current &CurrentPrediction, next &CurrentPrediction, snapshot &text.TextSnapshot, api &NativeApi) bool {
	new_edits := api.interpolate(&next.prediction, snapshot)
	if !new_edits.present { return false }
	if current.prediction.buffer.entity_id != next.prediction.buffer.entity_id { return true }
	old_edits := api.interpolate(&current.prediction, snapshot)
	if !old_edits.present { return true }
	if next.requested_by == next.prediction.buffer.entity_id && next.requested_by == current.prediction.buffer.entity_id && old_edits.values.len == 1 && new_edits.values.len == 1 {
		return new_edits.values[0].range == old_edits.values[0].range && new_edits.values[0].text.starts_with(old_edits.values[0].text)
	}
	return true
}
