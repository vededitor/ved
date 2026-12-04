// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerpanel

import sync
import sync.arc

pub const debug_panel_key = 'DebugPanel'
pub const debugger_history_feature_flag = 'debugger-history'

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut value NativeResource) drop() { if value.id != 0 { value.release(value.id) } }

pub enum EntityKind {
	workspace
	project
	session
	running
	pane
	editor
	buffer
	worktree
	focus
	filesystem
	breakpoint_list
	subscription
	popover
	context_menu
	task
	terminal
}

pub struct Handle implements IClone {
pub:
	kind  EntityKind
	id    u64
	owner arc.Arc[NativeResource]
}

pub fn native_handle(kind EntityKind, id u64, resource NativeResource) Handle {
	return Handle{ kind: kind, id: id, owner: arc.new(resource) }
}

pub fn (handle &Handle) downgrade() WeakHandle {
	return WeakHandle{ kind: handle.kind, id: handle.id, owner: handle.owner.downgrade() }
}

pub fn (handle &'a Handle) resource['a]() &'a NativeResource { return handle.owner.get() }

pub struct WeakHandle implements IClone {
pub:
	kind  EntityKind
	id    u64
	owner arc.Weak[NativeResource]
}

pub fn (weak &WeakHandle) upgrade() ?Handle {
	if owner := weak.owner.upgrade() { return Handle{ kind: weak.kind, id: weak.id, owner: owner } }
	return none
}

struct Gate implements Drop {
mut:
	mutex &sync.Mutex
}

fn new_gate() Gate { return Gate{ mutex: sync.new_mutex() } }

fn (mut gate Gate) drop() {
	gate.mutex.destroy()
	unsafe { free(gate.mutex) }
}

pub enum DockPosition {
	left
	right
	bottom
}

pub enum Axis {
	horizontal
	vertical
}

pub fn (position DockPosition) axis() Axis {
	return if position == .bottom { Axis.vertical } else { Axis.horizontal }
}

pub enum Direction {
	left
	right
	up
	down
}

pub enum PaneItem {
	console
	variables
	breakpoint_list
	frames
	modules
	loaded_sources
	terminal
	memory
}

pub enum ThreadStatus {
	running
	stopped
	stepping
	exited
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct ThreadInfo implements IClone {
pub:
	id     i64
	name   string
	status ThreadStatus
}

pub struct Capabilities implements Copy {
pub:
	single_thread_execution bool
	terminate_threads       bool
}

pub struct PaneVisibility implements Copy {
pub:
	item    PaneItem
	visible bool
}

pub struct Settings implements IClone {
pub:
	dock                      DockPosition = .bottom
	default_width             f32
	default_height            f32
	button                    bool
	history_enabled           bool
	tab_height                f32
	local_settings_folder     string
	local_debug_relative_path string
	initial_debug_content     string
}

pub struct Scenario implements IClone {
pub:
	label     string
	adapter   string
	has_build bool
	payload   string
}

pub struct TaskContext implements IClone {
pub:
	owner arc.Arc[NativeResource]
}

pub struct OptionalWorktree implements Copy {
pub:
	value ?u64
}

pub struct OptionalText implements IClone {
pub:
	found bool
	text  string
}

pub struct OptionalThreadState implements Copy {
pub:
	value ?ThreadStatus
}

pub struct OptionalScheduledScenario implements IClone {
	value ?ScheduledScenario
}

pub fn optional_scheduled_scenario(value ?ScheduledScenario) OptionalScheduledScenario {
	return OptionalScheduledScenario{ value: value }
}

pub fn (optional &OptionalScheduledScenario) get_clone() ?ScheduledScenario {
	if payload := optional.value { return payload.clone() }
	return none
}

fn optional_handle_clone(value ?&Handle) ?Handle {
	if inner := value { return inner.clone() }
	return none
}

fn optional_debug_clone(value ?&DebugSession) ?DebugSession {
	if inner := value { return inner.clone() }
	return none
}

pub fn empty_task_context() TaskContext { return TaskContext{ owner: arc.new(NativeResource{}) } }

pub struct StartRequest implements IClone {
pub:
	request       string
	configuration string
}

pub struct Binary implements IClone {
pub:
	payload      string
	request_args StartRequest
}

pub struct Definition implements IClone {
pub:
	payload string
}

pub struct Quirks implements Copy {
pub:
	compact            bool
	prefer_thread_name bool
}

pub struct AdapterInfo implements IClone {
pub:
	found           bool
	quirks          Quirks
	child_label     string
	has_child_label bool
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub enum TaskSourceKind {
	absolute
	worktree
	other
}

pub struct TaskSource implements IClone {
pub:
	kind          TaskSourceKind
	absolute_path string
	worktree_id   u64
	directory     string
}

pub struct SessionInfo implements IClone {
	parent   ?Handle
	worktree ?Handle
	binary   ?Binary
pub:
	session_id     u64
	label          string
	has_label      bool
	adapter        string
	quirks         Quirks
	task_context   TaskContext
	terminated     bool
	booting        bool
	building       bool
	started        bool
	attached       bool
	ever_stopped   bool
	history_length int
	active_history ?int
	thread_states  map[i64]ThreadStatus
}

pub fn session_info(parent ?Handle, worktree ?Handle, binary ?Binary, data SessionInfo) SessionInfo {
	result := SessionInfo{
		parent:         parent
		worktree:       worktree
		binary:         binary
		session_id:     data.session_id
		label:          data.label.clone()
		has_label:      data.has_label
		adapter:        data.adapter.clone()
		quirks:         data.quirks
		task_context:   data.task_context.clone()
		terminated:     data.terminated
		booting:        data.booting
		building:       data.building
		started:        data.started
		attached:       data.attached
		ever_stopped:   data.ever_stopped
		history_length: data.history_length
		active_history: data.active_history
		thread_states:  data.thread_states.clone()
	}
	drop_owned(data)
	return result
}

pub fn (info &SessionInfo) parent_clone() ?Handle {
	if payload := info.parent { return payload.clone() }
	return none
}

pub fn (info &SessionInfo) worktree_clone() ?Handle {
	if payload := info.worktree { return payload.clone() }
	return none
}

pub fn (info &SessionInfo) binary_clone() ?Binary {
	if payload := info.binary { return payload.clone() }
	return none
}

pub struct RunningInfo implements IClone {
pub:
	session          Handle
	active_pane      Handle
	terminal         Handle
	status           ?ThreadStatus
	thread_id        ?i64
	capabilities     Capabilities
	pane_items       []PaneVisibility
	has_context_menu bool
	pane_zoomed      bool
	threads          []ThreadInfo
}

pub struct DebugSessionData {
pub:
	entity  Handle
	session Handle
	running Handle
	focus   Handle
}

pub struct DebugSession implements IClone {
pub:
	data arc.Arc[DebugSessionData]
}

pub fn debug_session(entity Handle, session Handle, running Handle, focus Handle) DebugSession {
	return DebugSession{ data: arc.new(DebugSessionData{ entity: entity, session: session, running: running, focus: focus }) }
}

pub fn (session &DebugSession) id() u64 { return session.data.get().entity.id }

pub fn (session &DebugSession) downgrade() WeakDebugSession {
	return WeakDebugSession{ data: session.data.downgrade() }
}

pub struct WeakDebugSession implements IClone {
	data arc.Weak[DebugSessionData]
}

pub fn (weak &WeakDebugSession) upgrade() ?DebugSession {
	if data := weak.data.upgrade() { return DebugSession{ data: data } }
	return none
}

pub struct ScenarioContext implements IClone {
	active_buffer ?WeakHandle
pub:
	task_context TaskContext
	worktree_id  ?u64
}

pub fn scenario_context(context TaskContext, worktree ?u64, buffer ?WeakHandle) ScenarioContext {
	return ScenarioContext{ task_context: context, worktree_id: worktree, active_buffer: buffer }
}

pub fn (context &ScenarioContext) active_buffer_clone() ?WeakHandle {
	if payload := context.active_buffer { return payload.clone() }
	return none
}

pub struct ScheduledScenario implements IClone {
pub:
	scenario Scenario
	context  ScenarioContext
}

pub struct ProjectInfo implements IClone {
pub:
	worktrees            []Handle
	visible_worktree_ids []u64
	has_task_inventory   bool
	has_breakpoints      bool
}

pub struct PanelInit implements IClone {
pub:
	project         Handle
	filesystem      Handle
	focus           Handle
	breakpoint_list Handle
	thread_picker   Handle
	session_picker  Handle
}

pub struct SessionEntry implements IClone {
pub:
	session  DebugSession
	children []WeakDebugSession
}

pub struct CreateSession implements IClone {
	parent ?Handle
pub:
	label        string
	has_label    bool
	adapter      string
	task_context TaskContext
	quirks       Quirks
}

pub struct CreateDebugSession implements IClone {
	parent_terminal   ?Handle
	serialized_layout ?string
pub:
	project   Handle
	workspace WeakHandle
	session   Handle
	axis      Axis
}

pub struct ResolveScenario implements IClone {
	active_buffer ?Handle
pub:
	running     Handle
	scenario    Scenario
	context     TaskContext
	worktree_id ?u64
}

pub struct BootSession implements IClone {
	definition ?Definition
	binary     ?Binary
pub:
	session   Handle
	worktree  Handle
	via_store bool
}

pub enum NativeAction {
	notify
	focus
	focus_active_item
	focus_panel
	register_clear_breakpoints
	install_provider
	clear_breakpoints
	pause
	continue_program
	continue_thread
	step_over
	step_in
	step_out
	rerun_session
	stop_thread
	detach_client
	serialize_layout
	go_to_stack_frame
	activate_pane
	activate_item
	remove_pane_item
	add_pane_item
	invert_axes
	set_pane_zoomed
	toggle_popover
	emit_zoom_in
	emit_zoom_out
	dispatch_start
	dispatch_open_debug_json
	dispatch_logs
	dispatch_toggle_bottom
	dispatch_extensions
	open_url
	write_clipboard
	select_history
	console_output
	set_scenario
	record_scheduled
	set_boot_task
	detach_task
	detach_subscription
	shutdown_debug_view
	show_new_process_modal
	defer_new_process_modal
	spawn_task_or_modal
	set_dock
	hide_status_button
}

pub struct Command implements IClone {
	target   ?Handle
	scenario ?Scenario
	context  ?ScenarioContext
	provider ?DebuggerProvider
	task     ?Handle
pub:
	action    NativeAction
	text      string
	direction Direction
	item      PaneItem
	position  Point
	flag      bool
	index     ?int
	dock      DockPosition
}

pub enum SubscriptionKind {
	focus
	breakpoint_store
	session_events
	running_state
	dismiss_menu
}

pub struct SubscriptionRequest implements IClone {
pub:
	kind   SubscriptionKind
	target WeakHandle
	panel  WeakPanel
}

pub enum PersistOperation {
	get_layout
	worktree_absolute_path
	path_for_absolute
	is_dir
	create_dir
	is_file
	create_file
	write_file
	open_editor
	editor_text
	insert_task
	save_editor
	go_to_point
	serialize_scenario
	serialize_binary
}

pub struct PersistRequest implements IClone {
	project      ?Handle
	target       ?Handle
	project_path ?ProjectPath
	scenario     ?Scenario
	binary       ?Binary
pub:
	operation   PersistOperation
	path        string
	text        string
	worktree_id u64
	row         u32
	column      u32
}

pub struct PersistReply implements IClone {
	handle       ?Handle
	project_path ?ProjectPath
pub:
	found bool
	flag  bool
	text  string
}

pub struct Style implements IClone {
pub:
	name  string
	value string
}

pub enum NodeKind {
	row
	column
	button
	icon_button
	divider
	label
	entity
	deferred
	anchor
	split_button
	popover
	external
}

pub struct Node implements IClone {
mut:
	focus  ?Handle
	entity ?Handle
pub mut:
	kind           NodeKind
	id             string
	text           string
	icon           string
	tooltip        string
	tooltip_action string
	disabled       bool
	style          []Style
	children       []Node
	bindings       []Binding
}

pub enum BindingKind {
	native
	panel_action
	context_item
	dismiss_context
	right_click
	history_back
	history_menu
	history_select
}

pub enum PanelAction {
	pane_left
	pane_right
	pane_up
	pane_down
	focus_console
	focus_variables
	focus_breakpoints
	focus_frames
	focus_modules
	focus_sources
	focus_terminal
	toggle_thread_picker
	toggle_session_picker
	toggle_zoom
	toggle_expand
	copy_arguments
}

pub struct Binding implements IClone {
	weak_running ?WeakHandle
	running      ?Handle
pub:
	host         Host
	kind         BindingKind
	panel        WeakPanel
	command      Command
	panel_action PanelAction
	item         PaneItem
	was_visible  bool
	position     Point
	index        ?int
}

pub enum ExternalWidget {
	thread_dropdown
	session_menu
	breakpoint_controls
}

pub struct WidgetRequest implements IClone {
	active_session  ?DebugSession
	running         ?Handle
	breakpoint_list ?Handle
pub:
	widget  ExternalWidget
	threads []ThreadInfo
}
