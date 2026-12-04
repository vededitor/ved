// SPDX-License-Identifier: GPL-3.0-or-later
module foldingranges

import sync.arc

// Handles stand for the corresponding GPUI entities. Arc clones share the same
// entity lifetime; a Weak handle does not keep a closed editor/project alive.
pub struct EditorHandle {
pub:
	id u64
}

pub struct ProjectHandle {
pub:
	id u64
}

pub struct BufferHandle implements Owned {
pub:
	id   u64
	name string
}

pub struct FoldingRange implements Owned, IClone {
pub:
	start_line      u32
	start_character ?u32
	end_line        u32
	end_character   ?u32
	kind            ?string
	collapsed_text  ?string
}

pub struct FoldingRanges implements Owned {
pub:
	ranges []FoldingRange
}

pub struct BufferBatch implements Owned {
pub:
	buffers []arc.Arc[BufferHandle]
}

pub enum LspDataKind {
	folding_ranges
}

pub struct Editor implements Owned {
	identity arc.Arc[EditorHandle]
mut:
	projects []arc.Arc[ProjectHandle]
pub mut:
	use_document_folding_ranges bool
}

pub fn new_editor(id u64) Editor {
	return Editor{ identity: arc.new(EditorHandle{ id: id }) }
}

pub fn new_editor_with_project(id u64, project arc.Arc[ProjectHandle]) Editor {
	return Editor{ identity: arc.new(EditorHandle{ id: id }), projects: [project] }
}

pub fn (mut editor Editor) set_project(project arc.Arc[ProjectHandle]) {
	editor.projects.clear()
	editor.projects << project
}

pub fn (mut editor Editor) clear_project() { editor.projects.clear() }

pub fn (editor &Editor) id() u64 { return editor.identity.get().id }

pub fn (editor &'a Editor) handle['a]() &'a EditorHandle { return editor.identity.get() }

// These are the other editor module's buffer selection, settings, display map,
// task ownership/cancellation, and notification boundaries. Scheduling consumes
// the batch; replacing a task must cancel/drop the old task as GPUI does.
pub interface EditorHost {
mut:
	lsp_data_enabled(editor_id u64) bool
	lsp_data_buffers(editor_id u64, for_buffer ?u64) BufferBatch
	all_buffers(editor_id u64) BufferBatch
	folding_setting_enabled(buffer_id u64) bool
	spawn_lsp_data_tasks(editor_id u64, kind LspDataKind, for_buffer ?u64, batch TaskBatch)
	has_lsp_folding_ranges(editor_id u64) bool
	clear_lsp_folding_ranges(editor_id u64, buffer_id u64)
	notify(editor_id u64)
}

// An opaque owner of the LSP request returned by the project update. Waiting
// consumes the request, just as awaiting the Rust task consumes its future.
pub struct FetchRequest implements Owned {
pub:
	id u64
}

// The host implements actual timer/request suspension and editor update access.
// The translated task preserves their order and owns the captured resources.
pub interface TaskHost {
mut:
	wait_for_debounce(milliseconds u64)
	fetch_folding_ranges(project_id u64, buffer_id u64) !FetchRequest
	await_folding_ranges(request FetchRequest) FoldingRanges
	begin_editor_update(editor_id u64) bool
	set_lsp_folding_ranges(editor_id u64, buffer_id u64, ranges FoldingRanges)
	notify(editor_id u64)
}

pub struct FoldingTask implements Owned {
	project   arc.Weak[ProjectHandle]
	editor    arc.Weak[EditorHandle]
	buffer    arc.Arc[BufferHandle]
	buffer_id u64
}

pub struct TaskBatch implements Owned {
pub mut:
	tasks []FoldingTask
}

// The pinned sibling editor.rs defines Duration::from_millis(50).
pub const lsp_request_debounce_timeout_ms = u64(50)
