module debuggerbreakpointlist

import sync.arc

pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) = noop_release
}

fn noop_release(_ u64) {}

@[markused]
pub fn (mut value Resource) drop() { value.release(value.id) }

pub fn resource(id u64) arc.Arc[Resource] { return arc.new(Resource{ id: id }) }

pub struct Path {
pub:
	value string
}

pub fn path(value string) arc.Arc[Path] { return arc.new(Path{ value: value }) }

/// Navigates to the previous breakpoint property in the list.
/// Navigates to the next breakpoint property in the list.
pub enum Action {
	select_next
	select_previous
	select_first
	select_last
	dismiss
	confirm
	toggle_enable
	unset
	next_property
	previous_property
}

pub enum SelectedBreakpointKind {
	source
	exception
	data
}

pub enum ActiveBreakpointStripMode {
	log
	condition
	hit_condition
}

pub enum BreakpointEditAction {
	invert_state
	toggle
	edit_log_message
	edit_condition
	edit_hit_condition
}

pub enum BreakpointState {
	enabled
	disabled
}

pub struct SourceBreakpoint {
pub:
	path          arc.Arc[Path]
	row           u32
	state         BreakpointState
	message       ?string
	condition     ?string
	hit_condition ?string
}

pub fn (value &SourceBreakpoint) clone() SourceBreakpoint {
	return SourceBreakpoint{ path: value.path.clone(), row: value.row, state: value.state, message: value.message, condition: value.condition, hit_condition: value.hit_condition }
}

pub struct LineBreakpoint {
pub:
	name       string
	dir        ?string
	line       u32
	breakpoint SourceBreakpoint
}

pub fn (value &LineBreakpoint) clone() LineBreakpoint {
	return LineBreakpoint{ name: value.name.clone(), dir: value.dir, line: value.line, breakpoint: value.breakpoint.clone() }
}

pub struct DataBreakpoint implements IClone {
pub:
	id      string
	label   string
	enabled bool
}

pub struct ExceptionBreakpoint implements IClone {
pub:
	id          string
	label       string
	description ?string
	enabled     bool
}

pub type BreakpointEntryKind = LineBreakpoint | DataBreakpoint | ExceptionBreakpoint

pub struct BreakpointEntry {
pub:
	kind BreakpointEntryKind
	weak arc.Weak[Resource]
}

pub fn (entry &BreakpointEntry) clone() BreakpointEntry {
	kind := match entry.kind {
		LineBreakpoint { BreakpointEntryKind(entry.kind.clone()) }
		DataBreakpoint { BreakpointEntryKind(entry.kind.clone()) }
		ExceptionBreakpoint { BreakpointEntryKind(entry.kind.clone()) }
	}
	return BreakpointEntry{ kind: kind, weak: entry.weak.clone() }
}

@[flag]
pub enum SupportedBreakpointProperties {
	log
	condition
	hit_condition
	// Conditions for exceptions can be set only when exception filters are supported.
	exception_filter_options
}

pub struct Capabilities {
pub:
	log               bool
	condition         bool
	hit_condition     bool
	exception_options bool
}

pub fn no_properties() SupportedBreakpointProperties {
	mut props := SupportedBreakpointProperties.log
	props.clear(.log)
	return props
}

pub fn properties_from_capabilities(caps &Capabilities) SupportedBreakpointProperties {
	mut props := no_properties()
	if caps.log { props.set(.log) }
	if caps.condition { props.set(.condition) }
	if caps.hit_condition { props.set(.hit_condition) }
	if caps.exception_options { props.set(.exception_filter_options) }
	return props
}

pub fn (props SupportedBreakpointProperties) for_exception_breakpoints() SupportedBreakpointProperties {
	// TODO: we don't yet support conditions for exception breakpoints at the data layer, hence all props are disabled here.
	return no_properties()
}

pub fn (props SupportedBreakpointProperties) for_data_breakpoints() SupportedBreakpointProperties {
	// TODO: we don't yet support conditions for data breakpoints at the data layer, hence all props are disabled here.
	return no_properties()
}

pub struct Project {
pub:
	breakpoint_store arc.Arc[Resource]
	dap_store        arc.Arc[Resource]
	worktree_store   arc.Arc[Resource]
}

pub enum Operation {
	new_list
	new_editor
	edit_breakpoint
	find_worktree
	open_path
	go_to_point
	toggle_data
	toggle_exception
	adapter_options
	serialize_options
	read_kvp
	write_kvp
	set_options
}

pub struct Request {
pub:
	operation Operation
	entity    u64
	workspace u64
	text      string
	other     string
	row       u32
	action    BreakpointEditAction
}

pub struct Reply {
pub:
	handles []arc.Arc[Resource]
	text    string
	other   string
	id      u64
	found   bool
}

pub interface Host {
mut:
	invoke(request Request) !Reply
}

pub struct PlaceholderHost {}

pub fn (mut host PlaceholderHost) invoke(request Request) !Reply {
	return error('debuggerbreakpointlist external dependency ${request.operation} is not connected')
}

pub struct NavigationTask {
pub:
	worktree_store arc.Arc[Resource]
	workspace      arc.Weak[Resource]
	path           arc.Arc[Path]
	row            u32
}

pub fn (task &NavigationTask) run(mut host Host) ! {
	worktree := host.invoke(Request{ operation: .find_worktree, entity: task.worktree_store.get().id, text: task.path.get().value.clone() })!
	workspace := task.workspace.upgrade() or { return error('workspace was released') }
	item := host.invoke(Request{ operation: .open_path, workspace: workspace.get().id, entity: worktree.id, text: worktree.text.clone() })!
	if item.found {
		host.invoke(Request{ operation: .go_to_point, entity: item.id, row: task.row }) or {}
	}
}

pub struct SerializationTask {
pub:
	session      arc.Arc[Resource]
	dap_store    arc.Arc[Resource]
	adapter_name string
	delay_ms     int = 1000
}

pub struct UiContext {
pub mut:
	notifications int
	propagations  int
	input_focused bool
	list_focused  bool
	scroll_center ?int
}

pub struct BreakpointList {
pub:
	identity         arc.Arc[Resource]
	workspace        arc.Weak[Resource]
	breakpoint_store arc.Arc[Resource]
	dap_store        arc.Arc[Resource]
	worktree_store   arc.Arc[Resource]
	session          []arc.Arc[Resource]
	input            arc.Arc[Resource]
	adapter_name     string
pub mut:
	breakpoints       []BreakpointEntry
	selected_ix       ?int
	max_width_index   ?int
	strip_mode        ?ActiveBreakpointStripMode
	input_text        string
	input_placeholder string
	input_read_only   bool
	serialization     []SerializationTask
	navigation        []NavigationTask
}

pub struct SourceGroup {
pub:
	path             string
	worktree_visible bool
	worktree_root    string
	relative_path    string
	breakpoints      []SourceBreakpoint
}

pub struct Snapshot {
pub:
	groups            []SourceGroup
	data              []DataBreakpoint
	exceptions        []ExceptionBreakpoint
	visible_worktrees int
	capabilities      []Capabilities
	text_pixels       f32 = 14
}

pub enum ClickKind {
	select
	navigate
	toggle_line
	toggle_data
	toggle_exception
	property
	stop_propagation
	ignore_mouse_down
}

pub struct Click {
pub:
	kind  ClickKind
	weak  arc.Weak[Resource]
	index int
	mode  ActiveBreakpointStripMode
	paths []arc.Arc[Path]
	row   u32
	id    string
}

pub struct Ui {
pub mut:
	kind      string
	id        string
	label     string
	tooltip   string
	meta      string
	icon      string
	color     string
	styles    []string
	children  []Ui
	clicks    []Click
	actions   []Action
	disabled  bool
	selected  bool
	indicator bool
	index     int = -1
}

pub struct BreakpointOptionsStrip {
pub:
	props      SupportedBreakpointProperties
	breakpoint BreakpointEntry
	selected   bool
	strip_mode ?ActiveBreakpointStripMode
	index      int
}
