// vtest vflags: -ownership
module debuggermodulelist

import sync.arc
import modules.debugger.debuggerrunning as running
import modules.debugger.dapprotoconversions as dap

fn resource(id u64) arc.Arc[running.Resource] {
	return arc.new(running.Resource{id: id})
}

struct TestHost {
mut:
	generation u64
	reads int
	notifications int
	centers []int
	jobs []OpenJob
	count int = 3
	previews int
	unnamed bool
}

fn (mut h TestHost) new_focus_handle() arc.Arc[running.Resource] { return resource(11) }
fn (mut h TestHost) new_scroll_handle() arc.Arc[running.Resource] { return resource(12) }
fn (mut h TestHost) subscribe(session u64) arc.Arc[running.Resource] {
	assert session == 7
	return resource(13)
}
fn (mut h TestHost) schedule(generation u64) arc.Arc[running.Resource] {
	h.generation = generation
	return resource(generation)
}
fn (mut h TestHost) modules(session u64) []dap.Module {
	assert session == 7
	h.reads++
	mut entries := []dap.Module{}
	for i in 0 .. h.count {
		if i == 1 {
			entries << dap.Module{name: 'anonymous'.to_owned()}
		} else {
			entries << dap.Module{name: 'module-${i}', path: '/lib/m${i}'}
		}
	}
	return entries
}
fn (mut h TestHost) notify() { h.notifications++ }
fn (mut h TestHost) scroll_to_center(handle u64, index int) {
	assert handle == 12
	h.centers << index
}
fn (mut h TestHost) detach(job OpenJob) { h.jobs << job }

fn (mut h TestHost) find_or_create_worktree(workspace u64, path &string, visible bool) !ProjectPath {
	assert workspace == 9 && !visible && *path == '/lib/m2'
	return ProjectPath{3, 'm2'.to_owned()}
}
fn (mut h TestHost) open_buffer(workspace u64, path &ProjectPath) !arc.Arc[running.Resource] {
	assert workspace == 9 && path.path == 'm2' && path.worktree_id == 3
	return resource(14)
}
fn (mut h TestHost) project_path(buffer u64) ?ProjectPath {
	assert buffer == 14
	if h.unnamed { return none }
	return ProjectPath{4, 'resolved'.to_owned()}
}
fn (mut h TestHost) open_path_preview(workspace u64, path &ProjectPath, options PreviewOptions, window running.Window) ! {
	assert workspace == 9 && window.id == 8
	assert path.worktree_id == 4 && path.path == 'resolved'
	assert !options.focus_item && options.allow_preview && options.activate
	h.previews++
}

fn pane(workspace &arc.Arc[running.Resource], mut h TestHost) !ModuleList {
	init := running.ChildInit{kind: .modules, workspace: [workspace.downgrade()], session: resource(7)}
	return new(&init, mut h)!
}

fn test_lazy_refresh_and_virtual_rows() ! {
	workspace := resource(9)
	mut h := TestHost{}
	mut list := pane(&workspace, mut h)!
	list.on_session_event(.modules, mut h)
	assert h.generation == 0
	first := list.render(0, 3, mut h)
	assert first.count == 0 && first.focus.get().id == 11 && first.scroll.get().id == 12
	assert first.actions.len == 5 && first.vertical_scrollbar
	_ = list.render(0, 3, mut h)
	list.on_session_event(.threads, mut h)
	assert h.generation == 1 && h.reads == 0
	list.on_session_event(.stopped, mut h)
	list.on_session_event(.historic_snapshot_selected, mut h)
	list.rebuild(1, mut h)
	assert h.reads == 0 && h.generation == 3
	list.rebuild(3, mut h)
	list.rebuild(3, mut h)
	assert h.reads == 1 && h.notifications == 1
	view := list.render(1, 9, mut h)
	assert view.count == 3 && view.rows.len == 2
	assert view.rows[0].name == 'anonymous' && view.rows[0].path == none
	assert view.rows[1].index == 2 && view.rows[1].stop_mouse_down
	assert (view.rows[1].path or { '' }) == '/lib/m2'
	list.on_session_event(.modules, mut h)
	assert h.generation == 4
}

fn test_keyboard_wrap_and_missing_entries() ! {
	workspace := resource(9)
	mut h := TestHost{}
	mut list := pane(&workspace, mut h)!
	window := running.Window{8}
	_ = list.render(0, 3, mut h)
	list.select_next(mut h)
	assert h.centers.len == 0
	list.rebuild(1, mut h)
	list.confirm(window, mut h)
	for action in [Action.select_previous, .select_next, .select_next, .confirm, .select_first, .select_previous, .select_last] {
		list.dispatch(action, window, mut h)
	}
	assert h.centers == [2, 0, 1, 0, 2, 2]
	assert h.jobs.len == 0
	view := list.render(2, 3, mut h)
	assert view.rows[0].selected
	list.confirm(window, mut h)
	assert h.jobs.len == 1
	h.count = 0
	list.on_session_event(.modules, mut h)
	list.rebuild(2, mut h)
	list.confirm(window, mut h)
	list.select_last(mut h)
	assert list.selected == none && h.jobs.len == 1
	assert view.rows[0].name == 'module-2'
}

fn test_click_uses_captured_path_and_resolved_buffer() ! {
	workspace := resource(9)
	mut h := TestHost{}
	mut list := pane(&workspace, mut h)!
	_ = list.render(0, 3, mut h)
	list.rebuild(1, mut h)
	view := list.render(1, 3, mut h)
	list.click(&view.rows[0], running.Window{8}, mut h)
	assert h.jobs.len == 0 && h.notifications == 1
	list.click(&view.rows[1], running.Window{8}, mut h)
	assert h.jobs.len == 1 && h.notifications == 2 && h.centers.len == 0
	job := h.jobs.pop()
	job.run(mut h)!
	assert workspace.strong_count() == 1 && list.owner.strong_count() == 1
	assert h.previews == 1
	h.unnamed = true
	job.run(mut h) or {
		assert err.msg() == 'Could not select a stack frame for unnamed buffer'
		assert workspace.strong_count() == 1 && list.owner.strong_count() == 1
		assert h.previews == 1
		return
	}
	assert false
}

fn test_open_job_does_not_retain_workspace() ! {
	mut h := TestHost{}
	workspace := resource(9)
	mut list := pane(&workspace, mut h)!
	path := '/lib/m2'
	list.open_module(&path, running.Window{8}, mut h)
	job := h.jobs.pop()
	drop_owned(workspace)
	job.run(mut h) or {
		assert err.msg().contains('dropped')
		return
	}
	assert false
}

fn test_open_job_ignores_closed_pane() ! {
	mut h := TestHost{}
	workspace := resource(9)
	list := pane(&workspace, mut h)!
	path := '/lib/m2'
	list.open_module(&path, running.Window{8}, mut h)
	job := h.jobs.pop()
	drop_owned(list)
	job.run(mut h) or {
		assert err.msg().contains('Module list')
		assert h.previews == 0
		return
	}
	assert false
}
