// SPDX-License-Identifier: GPL-3.0-or-later
module editorrunnables

import sync.arc

pub const update_debounce_ms = u64(50)

enum RefreshStage {
	debounce
	lsp
	scan
	rows
	done
}

pub struct RefreshJob implements Owned {
	services     arc.Arc[ServiceBox] @[required]
	editor       WeakCell[Editor]
	buffer       WeakNativeHandle @[required]
	project_weak []WeakNativeHandle
	sources      map[string][]u64
mut:
	stage     RefreshStage
	project   []NativeHandle
	timer     []TimerFuture
	lsp       []LspFuture
	scan      []ScanFuture
	rows      []RowsTask
	lsp_tasks []LspTask
	lsp_rows  map[string]RunnableRow
}

pub fn refresh_runnables(owner &SharedCell[Editor], invalidate_buffer_data ?u64) {
	mut guard := write_recover(owner)
	mut editor := unsafe { guard.get() }
	if !editor.full_mode || !editor.gutter_runnables || !editor.enable_runnables {
		editor.clear_runnables(none)
		guard.drop()
		return
	}
	mut snapshot := editor.services.get().api.snapshot(&editor.buffer) or {
		guard.drop()
		return
	}
	defer { snapshot.drop() }
	if id := snapshot.singleton {
		for buffer in &snapshot.buffers {
			if buffer.id == id {
				if !buffer.has_file {
					editor.clear_runnables(none)
					guard.drop()
					return
				}
				if invalidate_buffer_data != ?u64(id) && editor.runnables.has_cached(id, &buffer.version) {
					guard.drop()
					return
				}
				break
			}
		}
	}
	if id := invalidate_buffer_data {
		if id !in editor.runnables.invalidate_buffer_data {
			editor.runnables.invalidate_buffer_data << id
		}
	}
	mut project := []WeakNativeHandle{}
	if editor.project.len > 0 { project << editor.project[0].downgrade() }
	services := editor.services.clone()
	job := RefreshJob{ services: services.clone(), editor: owner.downgrade(), buffer: editor.buffer.downgrade(), project_weak: project, sources: editor.lsp_task_sources(true, true) }
	guard.drop()
	scheduled := services.get().api.schedule_refresh(job)
	mut write := write_recover(owner)
	mut state := unsafe { write.get() }
	mut retired := []ScheduledTask{}
	for state.runnables.update_task.len > 0 { retired << state.runnables.update_task.pop() }
	state.runnables.update_task << scheduled
	write.drop()
	retired.clear()
}

fn row_key(key TaskKey) string { return '${key.buffer_id}:${key.row}' }

fn (mut job RefreshJob) finish() bool {
	job.stage = .done
	job.timer.clear()
	job.lsp.clear()
	job.scan.clear()
	job.rows.clear()
	job.project.clear()
	job.lsp_tasks.clear()
	job.lsp_rows.clear()
	return true
}

fn (job &RefreshJob) current_snapshot() !Snapshot {
	mut owner := job.editor.upgrade() or { return error('editor released') }
	defer { owner.drop() }
	mut guard := read_recover(&owner)
	defer { guard.drop() }
	return job.services.get().api.snapshot(&guard.get().buffer)
}

pub fn (mut job RefreshJob) poll() bool {
	if job.stage == .done { return true }
	if job.stage == .debounce {
		if job.timer.len == 0 { job.timer << job.services.get().api.timer(update_debounce_ms) }
		if !job.timer[0].ready() { return false }
		job.timer.clear()
		if job.project_weak.len == 0 { return job.finish() }
		project := job.project_weak[0].upgrade() or { return job.finish() }
		job.project << project
		if job.services.get().api.is_via_collab(&job.project[0]) { return job.finish() }
		if job.sources.len > 0 {
			pending := job.services.get().api.lsp_tasks(job.project[0].clone(), job.sources.clone()) or { return job.finish() }
			job.lsp << pending
		}
		job.stage = .lsp
	}
	if job.stage == .lsp {
		if job.lsp.len > 0 {
			result := job.lsp[0].poll()
			if result.pending { return false }
			if result.failed { return job.finish() }
			job.lsp_tasks = result.tasks.clone()
			job.lsp.clear()
		}
		mut snapshot := job.current_snapshot() or { return job.finish() }
		defer { snapshot.drop() }
		query := if snapshot.singleton != none {
			AnchorRange{ start: Anchor{ kind: .minimum }, end: Anchor{ kind: .maximum } }
		} else {
			snapshot.visible_range
		}
		job.scan << job.services.get().api.scan_runnables(snapshot.clone(), query)
		job.stage = .scan
	}
	if job.stage == .scan {
		result := job.scan[0].poll()
		if result.pending { return false }
		mut snapshot := job.current_snapshot() or { return job.finish() }
		defer { snapshot.drop() }
		for entry in &job.lsp_tasks {
			if entry.location.len == 0 { continue }
			location := job.services.get().api.refresh_location(&entry.location[0]) or { return job.finish() }
			defer { drop_owned(location) }
			offset := job.services.get().api.anchor_in_excerpt(&snapshot, location.start_anchor) or { continue }
			key := TaskKey{location.buffer.id, location.start.row}
			encoded := row_key(key)
			if encoded !in job.lsp_rows {
				job.lsp_rows[encoded] = RunnableRow{ key: key, tasks: RunnableTasks{ offset: offset, column: location.start.column, context_range: location.range } }
			}
			job.lsp_rows[encoded].tasks.templates << TemplateBinding{ kind: entry.kind.clone(), template: entry.template.clone() }
		}
		mut buffer := job.buffer.upgrade() or { return job.finish() }
		prefer := job.services.get().api.prefer_lsp(&buffer)
		buffer.drop()
		job.rows << runnable_rows(job.services.clone(), job.project[0].clone(), snapshot.clone(), prefer && job.lsp_rows.len > 0, result.ranges.clone())
		job.scan.clear()
		job.stage = .rows
	}
	if job.stage == .rows {
		result := job.rows[0].poll()
		if result.pending { return false }
		mut owner := job.editor.upgrade() or { return job.finish() }
		mut guard := write_recover(&owner)
		mut editor := unsafe { guard.get() }
		invalidated := editor.runnables.invalidate_buffer_data.clone()
		editor.runnables.invalidate_buffer_data.clear()
		for id in invalidated { editor.clear_runnables(id) }
		for row in &result.rows {
			buffer := job.services.get().api.buffer_for_id(&editor.buffer, row.key.buffer_id) or { continue }
			defer { drop_owned(buffer) }
			mut tasks := row.tasks.clone()
			encoded := row_key(row.key)
			if encoded in job.lsp_rows {
				tasks.templates << job.lsp_rows[encoded].tasks.templates.clone()
				job.lsp_rows.delete(encoded)
			}
			editor.insert_runnables(row.key.buffer_id, buffer.version.clone(), row.key.row, tasks)
		}
		for _, row in job.lsp_rows {
			buffer := job.services.get().api.buffer_for_id(&editor.buffer, row.key.buffer_id) or { continue }
			defer { drop_owned(buffer) }
			editor.insert_runnables(row.key.buffer_id, buffer.version.clone(), row.key.row, row.tasks.clone())
		}
		guard.drop()
		owner.drop()
		return job.finish()
	}
	return false
}
