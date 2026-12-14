// SPDX-License-Identifier: GPL-3.0-or-later
module editorrunnables

// These contracts describe imported GPUI, project, task inventory, buffer,
// tree-sitter, display mapping and UI functions. Implementations own all
// submitted futures and drop them on cancellation; none reports fake success.
pub interface TimerFuture {
mut:
	ready() bool
	drop()
}

pub interface ScheduledTask {
mut:
	drop()
}

pub struct LspPoll implements Owned {
pub:
	pending bool
	failed  bool
	tasks   []LspTask
}

pub interface LspFuture {
mut:
	poll() LspPoll
	drop()
}

pub struct ScanPoll implements Owned {
pub:
	pending bool
	ranges  []RunnableRange
}

pub interface ScanFuture {
mut:
	poll() ScanPoll
	drop()
}

pub struct TemplatesPoll implements Owned {
pub:
	pending   bool
	templates []TemplateBinding
}

pub interface TemplatesFuture {
mut:
	poll() TemplatesPoll
	drop()
}

pub struct ContextPoll implements Owned {
pub:
	pending  bool
	failed   bool
	contexts []TaskContext
}

pub interface ContextFuture {
mut:
	poll() ContextPoll
	drop()
}

pub interface SyntaxCursor {
	node() SyntaxNode
mut:
	goto_first_child_for_byte(offset u64) bool
	goto_next_sibling() bool
	goto_parent() bool
	drop()
}

pub interface Services {
	snapshot(buffer &NativeHandle) !Snapshot
	buffer_for_id(buffer &NativeHandle, id u64) ?BufferInfo
	selected_location(snapshot &Snapshot) ?Location
	refresh_location(location &Location) !Location
	prefer_lsp(buffer &NativeHandle) bool
	buffer_position(snapshot &Snapshot, anchor Anchor) ?BufferPosition
	point(snapshot &Snapshot, anchor Anchor) Point
	offset_to_point(buffer &BufferInfo, offset u64) Point
	buffer_line_for_row(snapshot &Snapshot, row u32) ?BufferLine
	display_row_to_buffer_line(snapshot &Snapshot, row u32) ?BufferLine
	anchor_in_excerpt(snapshot &Snapshot, anchor Anchor) ?Anchor
	syntax_cursor(buffer &BufferInfo, offset u64) ?SyntaxCursor
	is_via_collab(project &NativeHandle) bool
	timer(milliseconds u64) TimerFuture
	scan_runnables(snapshot Snapshot, query AnchorRange) ScanFuture
	lsp_tasks(project NativeHandle, sources map[string][]u64) !LspFuture
	inventory_selection(project &NativeHandle, buffer_id u64) !InventorySelection
	list_tasks(inventory &NativeHandle, buffer &[]NativeHandle, language &NativeHandle, worktree_id ?u64) TemplatesFuture
	compare_sources(left &TaskSourceKind, right &TaskSourceKind) int
	source_id_base(source &TaskSourceKind) string
	resolve_template(template &TaskTemplate, id_base &string, context &TaskContext) ?ResolvedTask
	task_context_for_location(project NativeHandle, variables map[string]string, location Location) ContextFuture
	build_tasks_context(project &NativeHandle, buffer &BufferInfo, row u32, tasks &RunnableTasks) ContextFuture
	schedule_refresh(job RefreshJob) ScheduledTask
	detach_spawn(job SpawnTask)
	schedule_resolved_task(workspace &NativeHandle, kind TaskSourceKind, task ResolvedTask, omit_from_history bool, completion CompletionCallback)
	notify()
	focus_editor()
	toggle_code_actions(row u32, quick_launch bool)
	gutter_context_menu(row u32, active_breakpoint ?Anchor, position ScreenPoint)
mut:
	drop()
}
