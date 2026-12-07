// SPDX-License-Identifier: GPL-3.0-or-later
module pickerpreview

import sync.arc

pub struct PathJob implements Owned {
	request   Handle
	preview   arc.Weak[EditorPreview]
	highlight ?MatchLocation
}

fn (job &PathJob) load_buffer(host &HostApi) !Handle {
	return load_path_buffer(job, host)
}

fn load_path_buffer(job &PathJob, host &HostApi) !Handle {
	mut found := arc.new(host.await_worktree(&job.request)!)
	defer { found.drop() }
	mut retained := job.preview.upgrade() or { return error('preview is no longer available') }
	defer { retained.drop() }
	mut state := unsafe { &EditorPreview(retained.get()) }
	mut project_path := arc.new(ProjectPath{found.get().worktree.id(), found.get().path.clone()})
	defer { project_path.drop() }
	state.worktree.drop()
	state.worktree = found.get().worktree.clone()
	state.has_worktree = true
	if buffer := state.host.get_open_buffer(&state.project, project_path.get()) { return buffer }
	mut request := arc.new(state.host.open_buffer(&state.project, project_path.get().clone()))
	defer { request.drop() }
	found.drop()
	retained.drop()
	return host.await_buffer(request.get())!
}

pub fn (job &PathJob) run(host &HostApi) {
	mut buffer := job.load_buffer(host) or {
		mut retained := job.preview.upgrade() or { return }
		defer { retained.drop() }
		mut state := unsafe { &EditorPreview(retained.get()) }
		state.message = plain_message(root_cause(&err))
		state.has_message = true
		state.host.notify()
		return
	}
	defer { buffer.drop() }
	mut retained := job.preview.upgrade() or { return }
	defer { retained.drop() }
	mut preview := EditorPreviewHandle{retained.clone()}
	defer { preview.drop() }
	preview.update_from_buffer(buffer.clone(), job.highlight)
	retained.get().host.notify()
}

pub struct SymbolJob implements Owned {
	request Handle
	preview arc.Weak[EditorPreview]
	symbol  Symbol
}

pub fn (job &SymbolJob) run(host &HostApi) {
	mut buffer := host.await_buffer(&job.request) or {
		host.log_error(err.msg())
		return
	}
	defer { buffer.drop() }
	mut retained := job.preview.upgrade() or { return }
	defer { retained.drop() }
	state := retained.get()
	mut snapshot := state.host.buffer_text_snapshot(&buffer)
	defer { snapshot.drop() }
	start := snapshot.api.get().clip_point_utf16(job.symbol.range.start, .left)
	end := snapshot.api.get().clip_point_utf16(job.symbol.range.end, .left)
	highlight := MatchLocation{
		anchor_range: BufferAnchorRange{snapshot.api.get().anchor_before(start), snapshot.api.get().anchor_after(end)}
		range:        OffsetRange{snapshot.api.get().point_utf16_to_offset(start), snapshot.api.get().point_utf16_to_offset(end)}
	}
	mut preview := EditorPreviewHandle{retained.clone()}
	defer { preview.drop() }
	preview.update_from_buffer(buffer.clone(), highlight)
	state.host.notify()
}
