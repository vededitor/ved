// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed agent_ui/src/agent_diff.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module agentdiff

import sync.arc

pub struct AnchorRange implements Copy {
pub:
	start i64
	end   i64
}

pub struct RowRange implements Copy {
pub:
	start u32
	end   u32
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct Hunk implements Copy {
pub:
	buffer_id    u64
	buffer_range AnchorRange
	multi_range  AnchorRange
	rows         RowRange
}

pub struct PathKey implements IClone {
pub:
	sort_prefix ?u64
	path        string
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct BufferData implements IClone {
pub:
	worktree_id  u64
	path         []string
	project_path []ProjectPath
	deleted      bool
	text         string
}

pub struct Buffer implements Owned {
pub:
	id    u64
	state Shared[BufferData]
}

pub fn buffer(id u64, data BufferData) arc.Arc[Buffer] {
	return arc.new(Buffer{ id: id, state: share(data) })
}

pub struct Diff implements IClone {
pub:
	id     u64
	ranges []AnchorRange
}

pub struct ChangedBuffer implements IClone {
pub:
	buffer arc.Arc[Buffer]
	diff   arc.Arc[Diff]
}

pub struct ThreadData implements IClone {
pub mut:
	title              []string
	changed            []ChangedBuffer
	entries_with_diffs []bool
	pending_edit_tools bool
	last_reject_undo   []UndoBuffer
}

pub struct Thread implements Owned {
pub:
	id    u64
	state Shared[ThreadData]
}

pub fn thread(id u64, data ThreadData) arc.Arc[Thread] {
	return arc.new(Thread{ id: id, state: share(data) })
}

pub struct EditorData implements IClone {
pub mut:
	full                bool = true
	buffers             []arc.Arc[Buffer]
	selections          []AnchorRange
	cursor              Point
	hunks               []Hunk
	all_hunks_expanded  bool
	focus_id            u64
	focused             bool
	contains_focus      bool
	workspace           []arc.Weak[Workspace]
	diff_renderer       []arc.Arc[AgentDiffHunkRenderer]
	addons              []string
	folded_buffers      []u64
	dirty               bool
	conflict            bool
	active_project_path []ProjectPath
	nav_history         string
	excerpts            []Excerpt
}

pub struct Editor implements Owned {
pub:
	id    u64
	state Shared[EditorData]
}

pub fn editor(id u64, data EditorData) arc.Arc[Editor] {
	return arc.new(Editor{ id: id, state: share(data) })
}

pub struct WorkspaceData implements IClone {
pub mut:
	editors       []arc.Arc[Editor]
	panes         []arc.Arc[AgentDiffPane]
	active_editor []arc.Arc[Editor]
	active_pane   u64
}

pub struct Workspace implements Owned {
pub:
	id    u64
	state Shared[WorkspaceData]
}

pub fn workspace(id u64, data WorkspaceData) arc.Arc[Workspace] {
	return arc.new(Workspace{ id: id, state: share(data) })
}

pub struct Excerpt implements IClone {
pub:
	path_key  PathKey
	buffer_id u64
	path      string
	location  i64
	ranges    []AnchorRange
}

pub struct PaneData implements IClone {
pub mut:
	excerpts     []Excerpt
	focus_active bool
}

pub struct AgentDiffPane implements Owned {
pub:
	id            u64
	backend       arc.Arc[Backend]
	thread        arc.Arc[Thread]
	editor        arc.Arc[Editor]
	workspace     arc.Weak[Workspace]
	focus_id      u64
	state         Shared[PaneData]
	subscriptions []arc.Arc[Lease]
}

pub struct AgentDiffHunkRenderer implements Owned {
pub:
	thread    arc.Arc[Thread]
	workspace arc.Weak[Workspace]
	backend   arc.Arc[Backend]
}

pub enum EditorState {
	idle
	reviewing
}

pub enum PostReviewState {
	all_reviewed
	pending
}

pub enum ReviewAction {
	keep
	reject
	keep_all
	reject_all
}

pub enum Location {
	hidden
	primary_right
}

pub enum ThreadEvent {
	new_entry
	entry_updated
	stopped
	error
	connection_lost
	load_error
	refusal
	title_updated
	activity_confirmed_idle
	status_changed
	submission_updated
	token_usage_updated
	notices_updated
	subagent_spawned
	subagent_association_updated
	entries_removed
	tool_authorization_requested
	tool_authorization_received
	elicitation_requested
	elicitation_responded
	prompt_capabilities_updated
	available_commands_updated
	retry
	mode_updated
	config_options_updated
	working_directories_updated
	prompt_updated
}

pub enum EditorEvent {
	selections_changed_local
	selections_changed_remote
	title_changed
	other
}

pub enum ActiveKind {
	none
	pane
	editor
}

pub struct ToolbarActive implements IClone {
pub mut:
	editor_id    u64
	kind         ActiveKind
	pane         []arc.Weak[AgentDiffPane]
	editor       []arc.Weak[Editor]
	state        EditorState
	subscription []arc.Arc[Lease]
}

pub struct AgentDiffToolbar implements Owned {
pub:
	backend               arc.Arc[Backend]
	settings_subscription []arc.Arc[Lease]
pub mut:
	active ToolbarActive
}

pub struct EditorLink implements IClone {
pub:
	editor       arc.Weak[Editor]
	subscription arc.Arc[Lease]
}

pub struct EditorGroup implements IClone {
pub:
	buffer arc.Weak[Buffer]
pub mut:
	editors map[u64]EditorLink
}

pub struct WorkspaceThread implements IClone {
pub:
	workspace arc.Weak[Workspace]
pub mut:
	thread                 arc.Weak[Thread]
	thread_subscriptions   []arc.Arc[Lease]
	settings_subscription  []arc.Arc[Lease]
	workspace_subscription []arc.Arc[Lease]
	editors                map[u64]EditorGroup
	was_active             bool
}

pub struct ReviewRecord implements IClone {
pub:
	editor arc.Weak[Editor]
	state  EditorState
}

pub struct Registry implements IClone {
pub mut:
	reviewing             map[u64]ReviewRecord
	workspaces            map[u64]WorkspaceThread
	deferred_registration []arc.Weak[Workspace]
}

pub struct AgentDiff implements Owned {
pub:
	backend arc.Arc[Backend]
	state   Shared[Registry]
}

pub struct App implements Owned {
pub mut:
	globals []arc.Arc[AgentDiff]
}

pub struct Lease implements Owned, Drop {
pub:
	id      string
	release fn (id &string) = missing_release
}

pub fn (mut lease Lease) drop() {
	if lease.id.len > 0 { (lease.release)(&lease.id) }
	unsafe { lease.id.free() }
}

fn missing_release(id &string) { panic('agentdiff: missing release adapter for ${*id}') }

pub struct Observation implements IClone {
pub:
	kind         string
	target       u64
	workspace_id u64
	buffer_id    u64
}

pub struct UndoBuffer implements IClone {
pub:
	buffer_id      u64
	transaction_id u64
	data           string
}

pub struct RejectRequest implements IClone {
pub:
	thread arc.Arc[Thread]
	buffer arc.Arc[Buffer]
	ranges []AnchorRange
}

pub struct RejectResult implements Owned {
pub:
	undo  []UndoBuffer
	tasks []arc.Arc[Lease]
}

pub struct ExcerptRequest implements IClone {
pub:
	path_key      PathKey
	editor_id     u64
	path          string
	buffer        arc.Arc[Buffer]
	ranges        []AnchorRange
	context_lines u32
	diff          arc.Arc[Diff]
	previous      []Excerpt
}

pub struct ExcerptResult implements IClone {
pub:
	newly_added bool
	excerpts    []Excerpt
	hunks       []Hunk
}

pub enum OperationKind {
	activate_item
	add_item
	configure_editor
	register_addon
	unregister_addon
	select
	fold
	remove_excerpts
	focus
	emit_editor_event
	keep_range
	keep_all
	set_last_undo
	undo_toast
	deferred_action
	dispatch_action
	add_diff
	set_renderer
	clear_renderer
	expand_all
	expand_selected
	go_to_hunk
	register_action
	propagate
	notify
	change_location
	deactivated
	navigate
	item_events
	project_items
	active_project_path
	set_nav_history
	save
	reload
	added_to_workspace
	act_as_type
	open_path
	editor_event
}

pub struct Operation implements IClone {
pub:
	project_path []ProjectPath
	kind         OperationKind
	target       u64
	thread_id    u64
	buffer_id    u64
	workspace_id u64
	text         string
	range        AnchorRange
	ranges       []AnchorRange
	enabled      bool
	secondary    bool
	focus        bool
	position     i64
	reverse      bool
	payload      string
	project_id   u64
	source       string
	undo         []UndoBuffer
}

pub struct NativeEntity implements Owned {
pub:
	id        u64
	type_name string
	resources []arc.Arc[Lease]
}

pub struct TypeProjection implements Owned, IClone {
pub:
	panes    []arc.Arc[AgentDiffPane]
	external []arc.Arc[NativeEntity]
}

pub struct Reply implements Owned {
pub:
	entities []arc.Arc[NativeEntity]
	boolean  bool
	ids      []u64
	strings  []string
	tasks    []arc.Arc[Lease]
}

pub struct Backend implements IClone {
pub:
	name     string = 'unconnected agent diff services'
	call     fn (operation &Operation) !Reply                       = missing_call
	observe  fn (observation &Observation) !Lease                   = missing_observe
	hunks    fn (editor &EditorData, ranges &[]AnchorRange) ![]Hunk = missing_hunks
	excerpts fn (request &ExcerptRequest) !ExcerptResult            = missing_excerpts
	reject   fn (request RejectRequest) !RejectResult               = missing_reject
	poll     fn (job &string) !bool = missing_poll
}

pub fn backend(value Backend) arc.Arc[Backend] { return arc.new(value) }

fn missing_call(operation &Operation) !Reply {
	return error('agentdiff: ${operation.kind} adapter unavailable')
}

fn missing_observe(observation &Observation) !Lease {
	return error('agentdiff: ${observation.kind} observer adapter unavailable')
}

fn missing_hunks(_ &EditorData, _ &[]AnchorRange) ![]Hunk {
	return error('agentdiff: Editor.diff_hunks_in_ranges adapter unavailable')
}

fn missing_excerpts(_ &ExcerptRequest) !ExcerptResult {
	return error('agentdiff: SplittableEditor.update_excerpts_for_path adapter unavailable')
}

fn missing_reject(_ RejectRequest) !RejectResult {
	return error('agentdiff: ActionLog.reject_edits_in_ranges adapter unavailable')
}

fn missing_poll(_ &string) !bool { return error('agentdiff: task polling adapter unavailable') }

pub struct PendingTask implements Owned, IClone {
pub:
	backend arc.Arc[Backend]
	lease   arc.Arc[Lease]
}

pub struct Deferred implements IClone {
pub:
	operation Operation
	workspace []arc.Arc[Workspace]
	thread    []arc.Arc[Thread]
}

pub struct Runtime implements Owned {
pub mut:
	single_file_review   bool   = true
	toolbar_agent_review bool   = true
	context_lines        u32    = 3
	opaque_window        bool   = true
	diff_view_style      string = 'unified'
	next_id              u64    = 1000
	notifications        int
	errors               []string
	tasks                []PendingTask
	deferred             []Deferred
	emitted              []string
}

fn fresh_id(mut runtime Runtime) u64 {
	id := runtime.next_id
	runtime.next_id++
	return id
}

fn call(host &arc.Arc[Backend], operation Operation, mut runtime Runtime) Reply {
	return host.get().call(&operation) or {
		runtime.errors << err.msg()
		Reply{}
	}
}

fn effect(host &arc.Arc[Backend], operation Operation, mut runtime Runtime) {
	reply := call(host, operation, mut runtime)
	for task in reply.tasks {
		runtime.tasks << PendingTask{ backend: host.clone(), lease: task.clone() }
	}
}

fn observe(host &arc.Arc[Backend], observation Observation, mut runtime Runtime) []arc.Arc[Lease] {
	lease := host.get().observe(&observation) or {
		runtime.errors << err.msg()
		return []arc.Arc[Lease]{}
	}
	return [arc.new(lease)]
}

fn notify(host &arc.Arc[Backend], mut runtime Runtime) {
	runtime.notifications++
	effect(host, Operation{ kind: .notify }, mut runtime)
}

pub fn (mut runtime Runtime) poll_tasks() {
	mut pending := []PendingTask{}
	for index in 0 .. runtime.tasks.len {
		task := &runtime.tasks[index]
		done := task.backend.get().poll(&task.lease.get().id) or {
			runtime.errors << err.msg()
			true
		}
		if !done { pending << task.clone() }
	}
	runtime.tasks = pending
}

pub fn (mut runtime Runtime) run_deferred(host &arc.Arc[Backend]) {
	pending := runtime.deferred.clone()
	runtime.deferred.clear()
	for action in pending { effect(host, action.operation.clone(), mut runtime) }
}

pub fn (pane &'a AgentDiffPane) service_name['a]() &'a string { return &pane.backend.get().name }

pub struct ButtonView implements IClone {
pub:
	id       string
	title    string
	icon     string
	action   string
	disabled bool
	focus_id u64
	range    AnchorRange
	tooltip  string
	row      u32
	key_size f32 = 12
}

pub struct PaneRender implements IClone {
pub:
	empty       bool
	key_context string
	background  ?string
	focus_id    u64
	title       string
	buttons     []ButtonView
	editor_id   u64
}

pub struct HunkControls implements Owned, IClone {
pub:
	renderer                  arc.Arc[AgentDiffHunkRenderer]
	editor                    arc.Arc[Editor]
	range                     AnchorRange
	line_height               f32
	shadow                    bool
	block_mouse_except_scroll bool = true
	buttons                   []ButtonView
}

pub struct ToolbarRender implements IClone {
pub:
	empty           bool
	spinner         bool
	spinner_seconds int = 3
	tooltip         string
	focus_id        u64
	buttons         []ButtonView
	review_action   bool
}

pub struct TabContent implements IClone {
pub:
	title    string
	muted    bool
	subtitle string
}

pub struct AgentDiffAddon implements Copy {}

pub struct EditorAgentDiffAddon implements Copy {}

fn upgrade_editor(owners &[]arc.Weak[Editor]) ?arc.Arc[Editor] {
	if owners.len > 0 { return owners[0].upgrade() }
	return none
}

fn upgrade_pane(owners &[]arc.Weak[AgentDiffPane]) ?arc.Arc[AgentDiffPane] {
	if owners.len > 0 { return owners[0].upgrade() }
	return none
}

fn upgrade_workspace(owners &[]arc.Weak[Workspace]) ?arc.Arc[Workspace] {
	if owners.len > 0 { return owners[0].upgrade() }
	return none
}
