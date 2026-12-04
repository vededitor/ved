// SPDX-License-Identifier: GPL-3.0-or-later
module foldingranges

pub fn (mut editor Editor) refresh_folding_ranges[H](for_buffer ?u64, mut host H) {
	if !host.lsp_data_enabled(editor.identity.get().id) || !editor.use_document_folding_ranges {
		return
	}
	if editor.projects.len == 0 { return }
	weak_project := editor.projects[0].downgrade()
	mut buffers := host.lsp_data_buffers(editor.identity.get().id, for_buffer)
	mut batch := TaskBatch{}
	for buffers.buffers.len > 0 {
		buffer := buffers.buffers.pop_left()
		buffer_id := buffer.get().id
		if !host.folding_setting_enabled(buffer_id) {
			drop_owned(buffer)
			continue
		}
		batch.tasks << FoldingTask{
			project:   weak_project.clone()
			editor:    editor.identity.downgrade()
			buffer:    buffer
			buffer_id: buffer_id
		}
	}
	host.spawn_lsp_data_tasks(editor.identity.get().id, .folding_ranges, for_buffer, batch)
	drop_owned(buffers)
	drop_owned(weak_project)
}

pub fn (editor &Editor) document_folding_ranges_enabled[H](mut host H) bool {
	return editor.use_document_folding_ranges && host.has_lsp_folding_ranges(editor.identity.get().id)
}

/// Removes LSP folding creases for buffers whose `lsp_folding_ranges`
/// setting has been turned off, and triggers a refresh so newly-enabled
/// buffers get their ranges fetched.
pub fn (mut editor Editor) clear_disabled_lsp_folding_ranges[H](mut host H) {
	if !editor.use_document_folding_ranges { return }
	buffers := host.all_buffers(editor.identity.get().id)
	mut to_clear := []u64{}
	for index in 0 .. buffers.buffers.len {
		if !host.folding_setting_enabled(buffers.buffers[index].get().id) {
			to_clear << buffers.buffers[index].get().id
		}
	}
	drop_owned(buffers)
	if to_clear.len > 0 {
		for buffer_id in to_clear {
			host.clear_lsp_folding_ranges(editor.identity.get().id, buffer_id)
		}
		host.notify(editor.identity.get().id)
	}
	drop_owned(to_clear)
	editor.refresh_folding_ranges(none, mut host)
}

fn (task &FoldingTask) start_request[H](mut host H) ?FetchRequest {
	project := task.project.upgrade() or { return none }
	project_id := project.get().id
	request := host.fetch_folding_ranges(project_id, task.buffer_id) or {
		drop_owned(project)
		return none
	}
	drop_owned(project)
	return request
}

// This is the complete body of the source's spawned async task. The host waits
// at the same suspension points; running consumes the task and its buffer owner.
pub fn (task FoldingTask) run[H](mut host H) {
	host.wait_for_debounce(lsp_request_debounce_timeout_ms)
	request := task.start_request[H](mut host) or {
		drop_owned(task)
		return
	}
	ranges := host.await_folding_ranges(request)
	editor := task.editor.upgrade() or {
		drop_owned(ranges)
		drop_owned(task)
		return
	}
	editor_id := editor.get().id
	if !host.begin_editor_update(editor_id) {
		drop_owned(ranges)
		drop_owned(editor)
		drop_owned(task)
		return
	}
	host.set_lsp_folding_ranges(editor_id, task.buffer_id, ranges)
	host.notify(editor_id)
	drop_owned(editor)
	drop_owned(task)
}
