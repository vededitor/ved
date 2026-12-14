module debugstackframes

import sync.arc
import modules.foundation.utilpaths

fn workspace_snapshot(weak &arc.Weak[WorkspaceIdentity], mut backend Backend) ?WorkspaceSnapshot {
	owner := weak.upgrade() or { return none }
	return backend.workspace(owner.get().id) or { return none }
}

fn workspace_prefixes(weak &arc.Weak[WorkspaceIdentity], mut backend Backend) []string {
	snapshot := workspace_snapshot(weak, mut backend) or { return []string{} }
	result := snapshot.visible_worktrees.clone()
	drop_owned(snapshot)
	return result
}

fn running_snapshot(weak &arc.Weak[RunningIdentity], mut backend Backend) ?RunningSnapshot {
	owner := weak.upgrade() or { return none }
	return backend.running_state(owner.get().id) or { return none }
}

pub fn new_stack_frame_list(workspace &arc.Arc[WorkspaceIdentity], session arc.Arc[SessionIdentity], state &arc.Arc[RunningIdentity], mut backend Backend) StackFrameList {
	focus := backend.new_focus_handle()
	subscription := backend.subscribe(session.get().id)
	weak_workspace := workspace.downgrade()
	mut list_filter := StackFrameFilter.all
	if snapshot := workspace_snapshot(&weak_workspace, mut backend) {
		if database_id := snapshot.database_id {
			key := stack_frame_filter_key(&session.get().adapter, database_id)
			stored := backend.read_kvp(&key) or { StoredValue{} }
			if stored.present { list_filter = from_str_or_default(&stored.value) }
		}
	}
	mut list := StackFrameList{ focus: focus, subscription: subscription, session: session, state: state.downgrade(), workspace: weak_workspace, list_filter: list_filter }
	list.schedule_refresh(true, mut backend)
	return list
}

pub fn (mut list StackFrameList) on_session_event(event SessionEvent, mut backend Backend) {
	match event {
		.threads { list.schedule_refresh(false, mut backend) }
		.stopped, .stack_trace, .historic_snapshot_selected {
			list.schedule_refresh(true, mut backend)
		}
		.other {}
	}
}

pub fn (list &StackFrameList) stack_frames(mut backend Backend) ![]StackFrame {
	if snapshot := running_snapshot(&list.state, mut backend) {
		if thread_id := snapshot.thread_id {
			return backend.stack_frames(list.session.get().id, thread_id)
		}
	}
	return []StackFrame{}
}

pub fn (list &StackFrameList) opened_stack_frame_id() ?u64 { return list.opened_frame_id }

pub fn (mut list StackFrameList) schedule_refresh(select_first bool, mut backend Backend) {
	frames := list.stack_frames(mut backend) or { []StackFrame{} }
	list.refresh_generation++
	job := RefreshJob{
		generation:   list.refresh_generation
		delay_ms:     if frames.len == 0 && list.entries.len > 0 {
			u64(20)
		} else {
			u64(0)
		}
		select_first: select_first
	}
	list.refresh_task = backend.schedule_refresh(job)
	list.pending_job = job
	drop_owned(frames)
}

pub fn (list &StackFrameList) refresh_job() ?RefreshJob { return list.pending_job }

pub fn (mut list StackFrameList) finish_refresh(job RefreshJob, mut backend Backend) {
	if job.generation != list.refresh_generation || list.pending_job == none { return }
	list.pending_job = none
	list.build_entries(job.select_first, mut backend)
	list.refresh_task = Lease{}
}

fn (mut list StackFrameList) emit_built() {
	list.events << StackFrameListEvent{ kind: .built_entries }
	list.notifications++
}

fn source_snapshot(frame &StackFrame) Source {
	if frame.source != none { return frame.source.clone() }
	return Source{}
}

fn frame_in_worktrees(frame &StackFrame, prefixes &[]string) bool {
	source := source_snapshot(frame)
	mut found := false
	if source.path != none {
		path := source.path.clone()
		for prefix in prefixes {
			if path.starts_with(prefix) {
				found = true
				break
			}
		}
	}
	drop_owned(source)
	return found
}

fn frame_has_path(frame &StackFrame) bool {
	source := source_snapshot(frame)
	present := source.path != none
	drop_owned(source)
	return present
}

pub fn (mut list StackFrameList) build_entries(open_first_stack_frame bool, mut backend Backend) {
	mut old_selected_frame_id := ?u64(none)
	if ix := list.selected_ix {
		if ix >= 0 && ix < list.entries.len && list.entries[ix].kind == .normal {
			old_selected_frame_id = list.entries[ix].frame.id
		}
	}
	mut frames := list.stack_frames(mut backend) or {
		list.error_message = err.msg()
		list.entries = []StackFrameEntry{}
		list.selected_ix = none
		list.list_state.count = 0
		list.list_state.scroll_to = none
		list.filter_entries_indices = []int{}
		list.emit_built()
		return
	}
	// Clear the error on a successful fetch so a transient failure (e.g.
	// Delve's "unknown goroutine" at boot) doesn't leave a sticky banner.
	list.error_message = none
	prefixes := workspace_prefixes(&list.workspace, mut backend)
	mut entries := []StackFrameEntry{}
	mut collapsed := []StackFrame{}
	mut filtered := []int{}
	mut first := ?int(none)
	mut first_with_path := ?int(none)
	frames.reverse_in_place()
	for frames.len > 0 {
		frame := frames.pop()
		in_worktree := frame_in_worktrees(&frame, &prefixes)
		has_path := frame_has_path(&frame)
		match frame.presentation_hint {
			.subtle, .deemphasize { collapsed << frame }
			.label { entries << StackFrameEntry{ kind: .label, frame: frame } }
			.normal {
				if collapsed.len > 0 {
					entries << StackFrameEntry{ kind: .collapsed, frames: collapsed }
					collapsed = []StackFrame{}
				}
				if first == none { first = entries.len }
				if first_with_path == none && has_path {
					first_with_path = entries.len
				}
				entries << StackFrameEntry{ kind: .normal, frame: frame }
				if in_worktree { filtered << entries.len - 1 }
			}
		}
	}
	if collapsed.len > 0 {
		entries << StackFrameEntry{ kind: .collapsed, frames: collapsed }
		collapsed = []StackFrame{}
	}
	drop_owned(collapsed)
	drop_owned(frames)
	drop_owned(prefixes)
	list.entries = entries
	list.filter_entries_indices = filtered
	mut chosen := first
	if ix := first_with_path { chosen = ix }
	if ix := chosen {
		if open_first_stack_frame {
			list.select_ix(ix)
			list.activate_selected_entry(mut backend)
		}
	}
	if !open_first_stack_frame || chosen == none {
		if old := old_selected_frame_id {
			list.selected_ix = none
			for ix in 0 .. list.entries.len {
				if list.entries[ix].kind == .normal && list.entries[ix].frame.id == old {
					list.selected_ix = ix
					break
				}
			}
		}
	}
	list.list_state.count = if list.list_filter == .all {
		list.entries.len
	} else {
		list.filter_entries_indices.len
	}
	list.list_state.scroll_to = none
	list.emit_built()
}

pub fn (mut list StackFrameList) go_to_stack_frame(stack_frame_id u64, mut backend Backend) ! {
	frame := find_stack_frame(&list.entries, stack_frame_id) or { return error('No stack frame for ID') }
	return list.go_to_stack_frame_inner(frame, mut backend)
}

fn find_stack_frame(entries &[]StackFrameEntry, stack_frame_id u64) ?StackFrame {
	for ix in 0 .. entries.len {
		if entries[ix].kind == .collapsed {
			for j in 0 .. entries[ix].frames.len {
				if entries[ix].frames[j].id == stack_frame_id {
					return entries[ix].frames[j].clone()
				}
			}
		} else if entries[ix].frame.id == stack_frame_id {
			return entries[ix].frame.clone()
		}
	}
	return none
}

pub fn (mut list StackFrameList) go_to_stack_frame_inner(frame StackFrame, mut backend Backend) ! {
	list.opened_frame_id = frame.id
	frame_id := frame.id
	absolute, row := navigation_input(frame)!
	list.events << StackFrameListEvent{ kind: .selected_stack_frame_changed, stack_frame_id: frame_id }
	return navigate_frame(list.workspace.clone(), list.state.clone(), list.session.get().id, frame_id, absolute, row, mut backend)
}

fn navigation_input(frame StackFrame) !(arc.Arc[AbsolutePath], u32) {
	absolute := abs_path_from_stack_frame(&frame) or { return error('no absolute source path in stack frame ${frame.id}, source: ${frame.source}') }
	row := u32(if frame.line > 0 { frame.line - 1 } else { u64(0) })
	return absolute, row
}

fn buffer_project_path(buffer &BufferIdentity) !ProjectPath {
	if buffer.project_path != none { return buffer.project_path.clone() }
	return error('Could not select a stack frame for unnamed buffer')
}

fn navigate_frame(weak_workspace arc.Weak[WorkspaceIdentity], weak_state arc.Weak[RunningIdentity], session_id u64, stack_frame_id u64, absolute arc.Arc[AbsolutePath], row u32, mut backend Backend) ! {
	workspace := weak_workspace.upgrade() or { return error('workspace was released') }
	workspace_id := workspace.get().id
	project_path := backend.find_or_create_worktree(workspace_id, &absolute.get().value, false)!
	buffer := backend.open_buffer(workspace_id, &project_path)!
	anchor := backend.anchor_after(buffer.get().id, row, 0)
	path := buffer_project_path(buffer.get())!
	snapshot := backend.workspace(workspace_id)!
	mut pane := ?u64(none)
	if active := snapshot.active_debug_pane {
		for candidate in snapshot.panes {
			if candidate.id == active {
				pane = active
				break
			}
		}
	}
	if pane == none {
		// No debug pane set yet. Find a pane where the target file
		// is already the active tab so we don't disrupt other panes.
		for candidate in snapshot.panes {
			if active := candidate.active_project_path {
				if active == path {
					pane = candidate.id
					break
				}
			}
		}
	}
	item := backend.open_path_preview(workspace_id, &path, pane, true, true, true)!
	state := weak_state.upgrade() or { return error('running state was released') }
	current := backend.running_state(state.get().id)!
	thread_id := current.thread_id or { return error('No selected thread ID found') }
	if pane_id := backend.pane_for(workspace_id, item.get().id) {
		backend.set_active_debug_pane(workspace_id, pane_id)
	}
	backend.set_active_position(workspace_id, ActiveStackFrame{ session_id: session_id, thread_id: thread_id, stack_frame_id: stack_frame_id, path: absolute, position: anchor })
}

pub fn abs_path_from_stack_frame(frame &StackFrame) ?arc.Arc[AbsolutePath] {
	source := source_snapshot(frame)
	mut result := ?arc.Arc[AbsolutePath](none)
	if source.path != none {
		path := source.path.clone()
		// Since we do not know if we are debugging on the host or (a remote/WSL) target,
		// we need to check if either the path is absolute as Posix or Windows.
		unix := utilpaths.Path{ raw: path.clone(), style: .unix }
		windows := utilpaths.Path{ raw: path.clone(), style: .windows }
		if utilpaths.is_absolute(&unix) || utilpaths.is_absolute(&windows) {
			result = arc.new(AbsolutePath{ value: path.clone() })
		}
	}
	drop_owned(source)
	return result
}

pub fn (mut list StackFrameList) restart_stack_frame(stack_frame_id u64, mut backend Backend) {
	backend.restart_stack_frame(list.session.get().id, stack_frame_id)
}
