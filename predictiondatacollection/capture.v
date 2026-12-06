// SPDX-License-Identifier: GPL-3.0-or-later
module predictiondatacollection

import sync.arc

pub struct EditableTask implements Owned, Drop {
mut:
	jobs []EditableContextJob
}

pub fn editable_task(job EditableContextJob) EditableTask { return EditableTask{ jobs: [job] } }

pub fn (mut task EditableTask) drop() {
	for task.jobs.len > 0 {
		mut job := task.jobs.pop()
		job.close()
		drop_owned(job)
	}
	unsafe { task.jobs.free() }
}

pub fn (task EditableTask) run() ![]arc.Arc[RelatedFile] {
	mut owned := task
	defer { owned.drop() }
	if owned.jobs.len == 0 { return error('editable context task has no connected job') }
	mut job := owned.jobs.pop()
	defer {
		job.close()
		drop_owned(job)
	}
	return job.run()!
}

pub struct CaptureTask implements Owned, Drop {
	snapshot BufferSnapshot @[required]
	cursor   Anchor
mut:
	uncommitted    []UncommittedTask
	editable       []EditableTask
	repository_url ?string
	revision       ?string
}

pub fn (mut task CaptureTask) drop() {
	task.snapshot.drop()
	for task.uncommitted.len > 0 {
		mut pending := task.uncommitted.pop()
		pending.drop()
	}
	for task.editable.len > 0 {
		mut pending := task.editable.pop()
		pending.drop()
	}
	if mut text := task.repository_url { unsafe { text.free() } }
	if mut text := task.revision { unsafe { text.free() } }
	unsafe {
		task.uncommitted.free()
		task.editable.free()
	}
}

pub struct CaptureSelection implements Owned, Drop {
mut:
	pending []CaptureTask
}

pub fn (selection &CaptureSelection) is_some() bool { return selection.pending.len > 0 }

pub fn (mut selection CaptureSelection) take() ?CaptureTask {
	if selection.pending.len == 0 { return none }
	return selection.pending.pop()
}

pub fn (mut selection CaptureSelection) drop() {
	for selection.pending.len > 0 {
		mut task := selection.pending.pop()
		task.drop()
	}
	unsafe { selection.pending.free() }
}

pub fn capture_prediction_context(project arc.Arc[Project], buffer arc.Arc[Buffer], cursor Anchor, events StoredEvents, repository_url ?string, revision ?string, editable EditableTask, host &Host) !CaptureSelection {
	mut owned_project := project
	mut owned_buffer := buffer
	mut owned_events := events
	mut owned_editable := editable
	mut url := repository_url
	mut rev := revision
	defer { owned_buffer.drop() }
	mut pinned := host.snapshot(&owned_buffer) or {
		owned_project.drop()
		owned_events.drop()
		owned_editable.drop()
		release_optional_string(url)
		release_optional_string(rev)
		return err
	}
	worktree_id := pinned.data.get().worktree_id or {
		pinned.drop()
		owned_project.drop()
		owned_events.drop()
		owned_editable.drop()
		release_optional_string(url)
		release_optional_string(rev)
		return CaptureSelection{}
	}
	uncommitted := uncommitted_diffs_for_events(owned_project, worktree_id, owned_events, host)
	return CaptureSelection{ pending: [CaptureTask{ snapshot: pinned, cursor: cursor, uncommitted: [uncommitted], editable: [owned_editable], repository_url: url, revision: rev }] }
}

struct DiffText implements Owned {
	value ?string
}

fn captured_diff(task UncommittedTask, host &Host) !DiffText {
	mut result := task.run(host)
	defer { result.drop() }
	if failure := result.shared_error() {
		mut shared := failure
		host.debug('failed to capture uncommitted diff: ${*shared.message()}')
		shared.drop()
		return DiffText{}
	}
	mut data := result.take_snapshot() or { return error('uncommitted task returned no snapshot or error') }
	defer { data.drop() }
	if estimated_diff_size(&data) > max_uncommitted_diff_size { return DiffText{} }
	formatted := render_uncommitted_diff(&data, host)!
	if uint(formatted.len) > max_uncommitted_diff_size {
		drop_owned(formatted)
		return DiffText{}
	}
	return DiffText{ value: formatted }
}

pub fn (task CaptureTask) run(host &Host) !CapturedPredictionContext {
	mut owned := task
	defer { owned.drop() }
	if owned.uncommitted.len != 1 || owned.editable.len != 1 {
		return error('capture task is not initialized')
	}
	uncommitted := owned.uncommitted.pop()
	diff_text := captured_diff(uncommitted, host)!
	row := owned.snapshot.offset_to_point(host.anchor_to_offset(owned.cursor, &owned.snapshot)).row
	diagnostics := host.active_buffer_diagnostics(&owned.snapshot, PointRange{ start: Point{}, end: owned.snapshot.max_point() }, row, 100)
	pending_editable := owned.editable.pop()
	editable := pending_editable.run() or {
		host.debug('failed to capture editable context: ${err.msg()}')
		[]arc.Arc[RelatedFile]{}
	}
	return CapturedPredictionContext{
		repository_url:     captured_repository(&owned)
		revision:           captured_revision(&owned)
		uncommitted_diff:   diff_text.value
		buffer_diagnostics: diagnostics
		editable_context:   editable
	}
}

fn captured_repository(task &CaptureTask) ?string {
	if text := task.repository_url { return text.clone() }
	return none
}

fn captured_revision(task &CaptureTask) ?string {
	if text := task.revision { return text.clone() }
	return none
}
