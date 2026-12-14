// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text

pub fn version_observed_all(current &text.Version, prior &text.Version) bool {
	for i, value in prior.values {
		if value > 0 && (i >= current.values.len || current.values[i] < value) { return false }
	}
	return true
}

pub fn stored_event_can_merge(event &StoredEvent, next &StoredEvent, latest &text.TextSnapshot, latest_range text.AnchorRange) bool {
	if event.old_snapshot.buffer_id != next.old_snapshot.buffer_id || event.old_snapshot.buffer_id != latest.buffer_id {
		return false
	}
	if !text.version_equal(&event.new_snapshot_version, &next.old_snapshot.version) || !version_observed_all(&latest.version, &next.new_snapshot_version) {
		return false
	}
	a := event_snapshot(&event.event)
	b := event_snapshot(&next.event)
	if a.predicted == b.predicted { return false }
	left := text.anchor_range_points(latest, event.total_edit_range)
	right := text.anchor_range_points(latest, next.total_edit_range)
	last := text.anchor_range_points(latest, latest_range)
	if min_u32(lines_between_ranges(left, last), lines_between_ranges(right, last)) <= change_grouping_line_span {
		return false
	}
	return lines_between_ranges(left, right) <= change_grouping_line_span
}

pub fn lines_between_ranges(left text.PointRange, right text.PointRange) u32 {
	if text.point_cmp(left.start, right.end) > 0 { return left.start.row - right.end.row }
	if text.point_cmp(right.start, left.end) > 0 { return right.start.row - left.end.row }
	return 0
}

pub fn push_recent_file(mut files []RecentFile, file RecentFile) {
	mut incoming := file.clone()
	for i in 0 .. files.len {
		if files[i].path != incoming.path { continue }
		if incoming.cursor_position == none { incoming.cursor_position = files[i].cursor_position }
		files.delete(i)
		break
	}
	files.insert(0, incoming)
	if files.len > recent_path_count_max { files.trim(recent_path_count_max) }
}

pub fn project_events(project &ProjectState, api &NativeApi) StoredEvents {
	mut events := project.events.clone()
	if project.last_event.len > 0 {
		parts := split_by_pause(&project.last_event[0])
		for part in parts.values {
			finalized := finalize_last(&part, &project.license_watchers, api)
			for event in finalized.values { events << event.clone() }
		}
	}
	return StoredEvents{ values: events }
}

pub fn update_recent_file_cursor(mut project ProjectState, path string, position u64) {
	for mut file in project.recently_opened_files {
		if file.path == path && file.cursor_position == none { file.cursor_position = position }
	}
	for mut file in project.recently_viewed_files {
		if file.path == path { file.cursor_position = position }
	}
}

pub fn finalize_last_event(mut project ProjectState, api &NativeApi) {
	if project.last_event.len == 0 { return }
	last := project.last_event.pop()
	finalized := finalize_last(&last, &project.license_watchers, api)
	for mut capture in project.pending_captures {
		try_record_future_event(mut capture, &last, &finalized, &project.license_watchers, api)
	}
	if finalized.values.len == 0 { return }
	if project.events.len + 1 >= event_count_max && project.events.len > 0 {
		project.events.delete(0)
	}
	project.events << finalized.values[0].clone()
}

pub fn project_clear_history(mut project ProjectState) {
	project.events.clear()
	project.last_event.clear()
	for mut capture in project.pending_captures { capture.sample.clear() }
}

pub fn try_record_future_event(mut capture PendingPredictionCapture, last &LastEvent, finalized &StoredEvents, watchers &[]LicenseWatcher, api &NativeApi) {
	if capture.sample.len == 0 { return }
	mut boundary := capture.sample[0].prompt_history_boundary.clone()
	capture.sample[0].prompt_history_boundary.clear()
	if boundary.len > 0 && boundary[0].first_event_sequence != last.sequence {
		capture.sample.clear()
		return
	}
	mut events := []SharedEvent{}
	if boundary.len > 0 && boundary[0].snapshot.len > 0 {
		suffix := suffix_after(last, &boundary[0].snapshot[0])
		if suffix.values.len == 0 { return }
		final_suffix := finalize_last(&suffix.values[0], watchers, api)
		if final_suffix.values.len == 0 { return }
		events << clone_event(&final_suffix.values[0].event)
	} else {
		if finalized.values.len == 0 { return }
		events << clone_event(&finalized.values[0].event)
	}
	owned_event := events.pop()
	event := event_snapshot(&owned_event)
	if !event.in_open_source_repo {
		capture.sample.clear()
		return
	}
	capture.sample[0].edit_events_before_quiescence++
	if capture.sample[0].future_edit_history_events.len < capture_max_future_events {
		capture.sample[0].future_edit_history_events << clone_event(&owned_event)
	}
}

pub fn finalize_last(last &LastEvent, watchers &[]LicenseWatcher, api &NativeApi) StoredEvents {
	path := buffer_path_with_id_fallback(&last.new_file, &last.new_snapshot)
	old_path := buffer_path_with_id_fallback(&last.old_file, &last.old_snapshot)
	open_source := file_watched_open_source(&last.new_file, watchers, api) && file_watched_open_source(&last.old_file, watchers, api)
	diffs := compute_diff_between_snapshots_in_range(&last.old_snapshot, &last.new_snapshot, last.total_edit_range, api)
	if diffs.values.len == 0 { return StoredEvents{} }
	if path == old_path && diffs.values[0].diff.len == 0 { return StoredEvents{} }
	range := diffs.values[0].new_range
	return StoredEvents{ values: [StoredEvent{ event: share_event(Event{ path: path, old_path: old_path, diff: diffs.values[0].diff.clone(), old_range: diffs.values[0].old_range, new_range: range, predicted: last.predicted, in_open_source_repo: open_source }), old_snapshot: last.old_snapshot.clone(), new_snapshot_version: last.new_snapshot.version.clone(), total_edit_range: text.AnchorRange{ start: text.anchor_before(&last.new_snapshot, range.start), end: text.anchor_before(&last.new_snapshot, range.end) }, file_context: last.file_context.clone() }] }
}

pub fn split_by_pause(last &LastEvent) LastEvents {
	if last.after_pause_snapshot.len == 0 { return LastEvents{ values: [last.clone()] } }
	after := suffix_after(last, &last.after_pause_snapshot[0])
	if after.values.len == 0 { return LastEvents{ values: [last.clone()] } }
	range := last.total_edit_range_at_last_pause or { last.total_edit_range }
	mut before := last.clone()
	before.new_snapshot = last.after_pause_snapshot[0].clone()
	before.latest_edit_range = range
	before.total_edit_range = range
	before.total_edit_range_at_last_pause = none
	before.after_pause_snapshot.clear()
	return LastEvents{ values: [before, after.values[0].clone()] }
}

pub fn suffix_after(last &LastEvent, boundary &text.TextSnapshot) LastEvents {
	range := compute_total_edit_range_between_snapshots(boundary, &last.new_snapshot) or { return LastEvents{} }
	mut suffix := last.clone()
	suffix.old_snapshot = boundary.clone()
	suffix.latest_edit_range = range
	suffix.total_edit_range = range
	suffix.total_edit_range_at_last_pause = none
	suffix.after_pause_snapshot.clear()
	return LastEvents{ values: [suffix] }
}

pub fn compute_total_edit_range_between_snapshots(old &text.TextSnapshot, current &text.TextSnapshot) ?text.AnchorRange {
	patch := current.api.edits_since(current, &old.version)
	if patch.edits.len == 0 { return none }
	return text.AnchorRange{ start: text.anchor_before_point(current, patch.edits[0].new.start), end: text.anchor_before_point(current, patch.edits[patch.edits.len - 1].new.end) }
}

pub fn compute_old_range_for_new_range(old &text.TextSnapshot, current &text.TextSnapshot, range text.AnchorRange) ?text.PointRange {
	new_start := text.anchor_offset(current, range.start)
	new_end := text.anchor_offset(current, range.end)
	patch := current.api.edits_since(current, &old.version)
	mut old_start := ?u64(none)
	mut old_end := ?u64(none)
	mut delta := i64(0)
	for edit in patch.edits {
		new_begin := text.point_to_offset(current, edit.new.start)
		new_finish := text.point_to_offset(current, edit.new.end)
		old_begin := text.point_to_offset(old, edit.old.start)
		old_finish := text.point_to_offset(old, edit.old.end)
		if old_start == none && new_start <= new_finish {
			old_start = if new_start < new_begin {
				checked_add_signed(new_start, -delta)?
			} else {
				old_begin
			}
		}
		if old_end == none && new_end <= new_finish {
			old_end = if new_end < new_begin {
				checked_add_signed(new_end, -delta)?
			} else {
				old_finish
			}
		}
		delta += i64(new_finish - new_begin) - i64(old_finish - old_begin)
	}
	start := old_start or { saturating_add_signed(new_start, -delta) }
	end := old_end or { saturating_add_signed(new_end, -delta) }
	return text.PointRange{ start: text.offset_to_point(old, start), end: text.offset_to_point(old, end) }
}

pub fn compute_diff_between_snapshots_in_range(old &text.TextSnapshot, current &text.TextSnapshot, range text.AnchorRange, api &NativeApi) Diffs {
	new_range := text.anchor_range_offsets(current, range)
	new_points := text.anchor_range_points(current, range)
	old_points := compute_old_range_for_new_range(old, current, range) or { return Diffs{} }
	old_range := text.ByteRange{ start: text.point_to_offset(old, old_points.start), end: text.point_to_offset(old, old_points.end) }
	old_start_row := saturating_sub_u32(old_points.start.row, 3)
	new_start_row := saturating_sub_u32(new_points.start.row, 3)
	old_end_row := min_u32(old_points.end.row + 4, text.text_max_point(old).row)
	new_end_row := min_u32(new_points.end.row + 4, text.text_max_point(current).row)
	old_context := text.ByteRange{ start: text.point_to_offset(old, text.Point{ row: old_start_row }), end: text.point_to_offset(old, text.point_min(text.Point{ row: old_end_row + 1 }, text.text_max_point(old))) }
	new_context := text.ByteRange{ start: text.point_to_offset(current, text.Point{ row: new_start_row }), end: text.point_to_offset(current, text.point_min(text.Point{ row: new_end_row + 1 }, text.text_max_point(current))) }
	if old_context.end - old_context.start > edit_history_diff_size_limit || new_context.end - new_context.start > edit_history_diff_size_limit {
		return Diffs{}
	}
	diff := api.unified_diff(text.text_slice(old, old_context), text.text_slice(current, new_context), old_start_row, new_start_row)
	return Diffs{ values: [DiffResult{ diff: diff, old_range: old_range, new_range: new_range }] }
}

pub fn buffer_path_with_id_fallback(files &[]File, snapshot &text.TextSnapshot) string {
	if files.len == 0 || !files[0].path_valid { return 'untitled-${snapshot.buffer_id}' }
	return files[0].full_path.clone()
}

pub fn merge_anchor_ranges(left text.AnchorRange, right text.AnchorRange, snapshot &text.TextSnapshot) text.AnchorRange {
	return text.AnchorRange{ start: text.copy_anchor(text.anchor_min(snapshot, left.start, right.start)), end: text.copy_anchor(text.anchor_max(snapshot, left.end, right.end)) }
}

pub fn merge_trailing_events_if_needed(mut events []StoredEvent, end_snapshot &text.TextSnapshot, latest &text.TextSnapshot, latest_range text.AnchorRange, api &NativeApi) {
	if events.len == 0 { return }
	last := events.len - 1
	if events[last].old_snapshot.buffer_id != latest.buffer_id || !version_observed_all(&latest.version, &events[last].new_snapshot_version) {
		return
	}
	mut count := 1
	mut i := last - 1
	for i >= 0 {
		left := events[i].clone()
		right := events[i + 1].clone()
		if !stored_event_can_merge(&left, &right, latest, latest_range) { break }
		count++
		i--
	}
	if count <= 1 { return }
	start := events.len - count
	oldest := events[start].clone()
	mut range := text.copy_anchor_range(oldest.total_edit_range)
	mut all_predicted := event_snapshot(&oldest.event).predicted
	for j in start + 1 .. events.len {
		range = merge_anchor_ranges(range, events[j].total_edit_range, latest)
		event := event_snapshot(&events[j].event)
		all_predicted = all_predicted && event.predicted
	}
	diffs := compute_diff_between_snapshots_in_range(&oldest.old_snapshot, end_snapshot, range, api)
	if diffs.values.len == 0 { return }
	old_event := event_snapshot(&oldest.event)
	new_range := diffs.values[0].new_range
	merged := StoredEvent{ event: share_event(Event{ old_path: old_event.old_path.clone(), path: old_event.path.clone(), diff: diffs.values[0].diff.clone(), old_range: diffs.values[0].old_range, new_range: new_range, in_open_source_repo: old_event.in_open_source_repo, predicted: all_predicted }), old_snapshot: oldest.old_snapshot.clone(), new_snapshot_version: end_snapshot.version.clone(), total_edit_range: text.AnchorRange{ start: text.anchor_before(end_snapshot, new_range.start), end: text.anchor_before(end_snapshot, new_range.end) }, file_context: oldest.file_context.clone() }
	events.trim(start)
	events << merged
}

fn file_watched_open_source(files &[]File, watchers &[]LicenseWatcher, api &NativeApi) bool {
	if files.len == 0 { return false }
	for watcher in watchers {
		if watcher.worktree_id == files[0].worktree_id {
			return api.license_open_source(watcher.worktree_id) or { panic(err.msg()) }
		}
	}
	return false
}

fn min_u32(a u32, b u32) u32 { return if a < b { a } else { b } }

fn saturating_sub_u32(a u32, b u32) u32 { return if a < b { 0 } else { a - b } }

fn checked_add_signed(value u64, delta i64) ?u64 {
	if delta < 0 {
		amount := u64(-(delta + 1)) + 1
		if value < amount { return none }
		return value - amount
	}
	if value > ~u64(0) - u64(delta) { return none }
	return value + u64(delta)
}

fn saturating_add_signed(value u64, delta i64) u64 {
	return checked_add_signed(value, delta) or { if delta < 0 { u64(0) } else { ~u64(0) } }
}

fn duration_since(now u64, earlier u64) u64 {
	return if now >= earlier { now - earlier } else { 0 }
}
