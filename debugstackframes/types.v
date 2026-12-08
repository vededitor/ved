module debugstackframes

import sync.arc

pub enum StackFrameFilter {
	all
	only_user_frames
}

pub fn from_str_or_default(value &string) StackFrameFilter {
	return if *value == 'user' { .only_user_frames } else { .all }
}

pub fn (filter StackFrameFilter) str() string { return if filter == .all { 'all' } else { 'user' } }

pub fn stack_frame_filter_key(adapter_name &string, workspace_id i64) string {
	return 'stack-frame-list-filter-${*adapter_name}-${workspace_id}'
}

pub enum PresentationHint {
	normal
	subtle
	deemphasize
	label
}

pub struct Source implements IClone {
pub:
	path   ?string
	name   ?string
	origin ?string
}

pub struct StackFrame implements IClone {
pub:
	id                u64
	name              string
	source            ?Source
	line              u64
	column            u64
	presentation_hint PresentationHint
	can_restart       ?bool
}

pub enum EntryKind {
	normal
	label
	collapsed
}

pub struct StackFrameEntry implements IClone {
pub:
	kind   EntryKind
	frame  StackFrame
	frames []StackFrame
}

pub struct SessionIdentity {
pub:
	id                     u64
	adapter                string
	supports_restart_frame bool
}

pub struct RunningIdentity {
pub:
	id u64
}

pub struct WorkspaceIdentity {
pub:
	id u64
}

pub struct FocusHandle {
pub:
	id u64
}

pub struct AbsolutePath {
pub:
	value string
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct Pane implements IClone {
pub:
	id                  u64
	active_project_path ?ProjectPath
}

pub struct WorkspaceSnapshot implements IClone {
pub:
	database_id       ?i64
	visible_worktrees []string
	active_debug_pane ?u64
	panes             []Pane
}

pub struct RunningSnapshot {
pub:
	thread_id ?u64
}

pub struct StoredValue {
pub:
	present bool
	value   string
}

pub struct BufferIdentity {
pub:
	id           u64
	project_path ?ProjectPath
}

pub struct OpenedItem {
pub:
	id u64
}

pub struct ActiveStackFrame {
pub:
	session_id     u64
	thread_id      u64
	stack_frame_id u64
	path           arc.Arc[AbsolutePath]
	position       u64
}

pub enum SessionEvent {
	threads
	stopped
	stack_trace
	historic_snapshot_selected
	other
}

pub enum ThreadStatus {
	running
	stopped
}

pub enum EventKind {
	selected_stack_frame_changed
	built_entries
}

pub struct StackFrameListEvent {
pub:
	kind           EventKind
	stack_frame_id u64
}

pub struct RefreshJob {
pub:
	generation   u64
	delay_ms     u64
	select_first bool
}

// A lease owns the native subscription/task. Concrete hook destructors release
// their retained resources; dropping a replaced refresh lease cancels that job.
pub interface ReleaseHook {
	release(id u64)
}

pub struct Lease implements Owned, Drop {
pub mut:
	id   u64
	hook ?ReleaseHook
}

fn (mut lease Lease) drop() {
	id := lease.id
	lease.id = 0
	if lease.hook != none && id != 0 { lease.hook.release(id) }
	lease.hook = none
}

// Native debugger sessions, project buffers, panes, GPUI scheduling and KVP are
// external services. All borrowed arguments are valid for the duration of a call.
pub interface Backend {
mut:
	new_focus_handle() arc.Arc[FocusHandle]
	subscribe(session_id u64) Lease
	workspace(workspace_id u64) !WorkspaceSnapshot
	running_state(state_id u64) !RunningSnapshot
	stack_frames(session_id u64, thread_id u64) ![]StackFrame
	read_kvp(key &string) !StoredValue
	write_kvp(key string, value string)
	schedule_refresh(job RefreshJob) Lease
	find_or_create_worktree(workspace_id u64, path &string, visible bool) !ProjectPath
	open_buffer(workspace_id u64, path &ProjectPath) !arc.Arc[BufferIdentity]
	anchor_after(buffer_id u64, row u32, column u32) u64
	open_path_preview(workspace_id u64, path &ProjectPath, pane ?u64, focus bool, activate bool, preview bool) !arc.Arc[OpenedItem]
	pane_for(workspace_id u64, item_id u64) ?u64
	set_active_debug_pane(workspace_id u64, pane_id u64)
	set_active_position(workspace_id u64, position ActiveStackFrame)
	restart_stack_frame(session_id u64, stack_frame_id u64)
	log_error(message &string)
	debug_panic(message &string)
}

pub struct ListState {
pub mut:
	count     int
	scroll_to ?int
pub:
	alignment   string = 'top'
	overdraw_px f32    = 1000
}

pub struct StackFrameList {
	focus        arc.Arc[FocusHandle]
	subscription Lease
	session      arc.Arc[SessionIdentity]
	state        arc.Weak[RunningIdentity]
	workspace    arc.Weak[WorkspaceIdentity]
mut:
	refresh_task       Lease
	refresh_generation u64
	pending_job        ?RefreshJob
pub mut:
	entries                []StackFrameEntry
	selected_ix            ?int
	opened_frame_id        ?u64
	list_state             ListState
	list_filter            StackFrameFilter
	filter_entries_indices []int
	error_message          ?string
	events                 []StackFrameListEvent
	notifications          u64
}
