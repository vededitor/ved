// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/debugger_ui/src/session/running/module_list.rs.
module debuggermodulelist

import sync.arc
import modules.debugger.debuggerrunning as running
import modules.project.debuggersession
import modules.debugger.dapprotoconversions as dap

pub struct ProjectPath implements Owned {
pub:
	worktree_id u64
	path string
}

pub struct PreviewOptions implements Copy {
pub:
	focus_item bool
	allow_preview bool
	activate bool
}

pub interface Workspace {
mut:
	find_or_create_worktree(workspace u64, path &string, visible bool) !ProjectPath
	open_buffer(workspace u64, path &ProjectPath) !arc.Arc[running.Resource]
	project_path(buffer u64) ?ProjectPath
	open_path_preview(workspace u64, path &ProjectPath, options PreviewOptions, window running.Window) !
}

// Detached work must not outlive the view that initiated it.
struct ListLifetime {}

pub struct OpenJob implements Owned {
	owner arc.Weak[ListLifetime]
	workspace arc.Weak[running.Resource]
pub:
	path string
	window running.Window
}

pub fn (job &OpenJob) run(mut host Workspace) ! {
	owner := job.owner.upgrade() or { return error('Module list has been dropped') }
	defer { drop_owned(owner) }
	workspace := job.workspace.upgrade() or { return error('Debugger workspace has been dropped') }
	defer { drop_owned(workspace) }
	id := workspace.get().id
	path := host.find_or_create_worktree(id, &job.path, false)!
	defer { drop_owned(path) }
	buffer := host.open_buffer(id, &path)!
	defer { drop_owned(buffer) }
	resolved := host.project_path(buffer.get().id) or {
		return error('Could not select a stack frame for unnamed buffer')
	}
	defer { drop_owned(resolved) }
	host.open_path_preview(id, &resolved, PreviewOptions{focus_item: false, allow_preview: true, activate: true}, job.window)!
}

pub interface Host {
mut:
	new_focus_handle() arc.Arc[running.Resource]
	new_scroll_handle() arc.Arc[running.Resource]
	subscribe(session u64) arc.Arc[running.Resource]
	schedule(generation u64) arc.Arc[running.Resource]
	modules(session u64) []dap.Module
	scroll_to_center(handle u64, index int)
	notify()
	detach(job OpenJob)
}

pub struct ModuleList implements Owned {
	owner arc.Arc[ListLifetime]
	session arc.Arc[running.Resource]
	workspace arc.Weak[running.Resource]
	focus arc.Arc[running.Resource]
	scroll arc.Arc[running.Resource]
	subscription arc.Arc[running.Resource]
mut:
	task ?arc.Arc[running.Resource]
	generation u64
	pending bool
	entries []dap.Module
	selected ?int
}

pub fn new(init &running.ChildInit, mut host Host) !ModuleList {
	if init.kind != .modules || init.workspace.len != 1 { return error('expected a Modules pane with a workspace') }
	return ModuleList{
		owner: arc.new(ListLifetime{})
		session: init.session.clone()
		workspace: init.workspace[0].clone()
		focus: host.new_focus_handle()
		subscription: host.subscribe(init.session.get().id)
		scroll: host.new_scroll_handle()
	}
}

pub fn (list &ModuleList) focus_handle() arc.Arc[running.Resource] {
	return list.focus.clone()
}

fn (mut list ModuleList) schedule_rebuild(mut host Host) {
	list.generation++
	list.pending = true
	list.task = host.schedule(list.generation)
}

pub fn (mut list ModuleList) on_session_event(event debuggersession.EventKind, mut host Host) {
	if list.task != none && event in [.stopped, .historic_snapshot_selected, .modules] {
		list.schedule_rebuild(mut host)
	}
}

// The host calls back on the UI thread. A replacement task supersedes any
// callback already queued for the previous generation.
pub fn (mut list ModuleList) rebuild(generation u64, mut host Host) {
	if !list.pending || generation != list.generation { return }
	list.pending = false
	list.entries = host.modules(list.session.get().id)
	host.notify()
}

fn (list &ModuleList) open_module(path &string, window running.Window, mut host Host) {
	host.detach(OpenJob{owner: list.owner.downgrade(), workspace: list.workspace.clone(), path: path.clone(), window: window})
}

pub struct Row implements Owned {
pub:
	index int
	name string
	path ?string
	selected bool
	id string = 'module-list'
	group string
	full_width bool = true
	rounded string = 'md'
	padding int = 1
	hover_background string = 'element_hover'
	name_size string = 'ui_sm'
	name_gap f32 = 0.5
	path_size string = 'ui_xs'
	path_color string = 'text_muted'
	stop_mouse_down bool = true
}

fn (list &ModuleList) render_entry(index int) Row {
	entry := &list.entries[index]
	return Row{index: index, name: entry.name.clone(), path: if path := entry.path { ?string(path.clone()) } else { none },
		selected: (list.selected or { -1 }) == index}
}

pub fn (mut list ModuleList) click(row &Row, window running.Window, mut host Host) {
	path := row.path or { return }
	list.selected = row.index
	list.open_module(&path, window, mut host)
	host.notify()
}

pub fn (list &ModuleList) confirm(window running.Window, mut host Host) {
	index := list.selected or { return }
	if index < 0 || index >= list.entries.len { return }
	path := list.entries[index].path or { return }
	list.open_module(&path, window, mut host)
}

fn (mut list ModuleList) select_ix(index ?int, mut host Host) {
	list.selected = index
	if ix := index { host.scroll_to_center(list.scroll.get().id, ix) }
	host.notify()
}

pub fn (mut list ModuleList) select_next(mut host Host) {
	if list.entries.len == 0 { list.select_ix(none, mut host) return }
	current := list.selected or { -1 }
	list.select_ix(if current == list.entries.len - 1 { 0 } else { current + 1 }, mut host)
}

pub fn (mut list ModuleList) select_previous(mut host Host) {
	if list.entries.len == 0 { list.select_ix(none, mut host) return }
	current := list.selected or { 0 }
	list.select_ix(if current == 0 { list.entries.len - 1 } else { current - 1 }, mut host)
}

pub fn (mut list ModuleList) select_first(mut host Host) {
	if list.entries.len == 0 { list.select_ix(none, mut host) return }
	list.select_ix(0, mut host)
}

pub fn (mut list ModuleList) select_last(mut host Host) {
	if list.entries.len == 0 { list.select_ix(none, mut host) return }
	list.select_ix(list.entries.len - 1, mut host)
}

pub enum Action {
	select_last
	select_first
	select_next
	select_previous
	confirm
}

pub fn (mut list ModuleList) dispatch(action Action, window running.Window, mut host Host) {
	match action {
		.select_last { list.select_last(mut host) }
		.select_first { list.select_first(mut host) }
		.select_next { list.select_next(mut host) }
		.select_previous { list.select_previous(mut host) }
		.confirm { list.confirm(window, mut host) }
	}
}

pub struct View implements Owned {
pub:
	id string = 'module-list'
	focus arc.Arc[running.Resource]
	scroll arc.Arc[running.Resource]
	count int
	rows []Row
	actions []Action
	vertical_scrollbar bool = true
	full_size bool = true
	padding int = 1
}

fn (list &ModuleList) render_list(start int, end int) []Row {
	mut rows := []Row{}
	for index in start .. end {
		if index >= list.entries.len { break }
		rows << list.render_entry(index)
	}
	return rows
}

pub fn (mut list ModuleList) render(start int, end int, mut host Host) View {
	if list.task == none { list.schedule_rebuild(mut host) }
	return View{
		focus: list.focus_handle()
		scroll: list.scroll.clone()
		count: list.entries.len
		rows: list.render_list(if start < 0 { 0 } else { start }, end)
		actions: [.select_last, .select_first, .select_next, .select_previous, .confirm]
	}
}
