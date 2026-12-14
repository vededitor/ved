// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerrunning

import sync.arc

pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

@[markused]
fn (mut resource Resource) drop() { resource.release(resource.id) }

pub struct Window implements Copy {
pub:
	id u64
}

pub struct OptionalText implements IClone {
pub:
	present bool
	text    string
}

pub fn some_text(text string) OptionalText { return OptionalText{ present: true, text: text } }

pub enum Axis {
	horizontal
	vertical
}

pub fn (axis Axis) invert() Axis {
	return if axis == .horizontal { Axis.vertical } else { Axis.horizontal }
}

pub enum Direction {
	left
	right
	up
	down
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub enum ThreadStatus {
	running
	stopped
	exited
}

pub struct Thread implements IClone {
pub:
	id     i64
	name   string
	status ThreadStatus
}

pub struct Capabilities implements Copy {
pub:
	modules        bool
	loaded_sources bool
	read_memory    bool
}

pub enum PaneKind {
	console
	variables
	breakpoints
	frames
	modules
	loaded_sources
	terminal
	memory
}

pub fn all_pane_kinds() []PaneKind {
	return [.console, .variables, .breakpoints, .frames, .modules, .loaded_sources, .terminal,
		.memory]
}

pub fn (kind PaneKind) supported(caps Capabilities) bool {
	return match kind {
		.modules { caps.modules }
		.loaded_sources { caps.loaded_sources }
		.memory { caps.read_memory }
		else { true }
	}
}

pub fn (kind PaneKind) label() string {
	return match kind {
		.console { 'Console' }
		.variables { 'Variables' }
		.breakpoints { 'Breakpoints' }
		.frames { 'Frames' }
		.modules { 'Modules' }
		.loaded_sources { 'Sources' }
		.terminal { 'Terminal' }
		.memory { 'Memory View' }
	}
}

pub fn (kind PaneKind) tooltip() string {
	return match kind {
		.console { 'Displays program output and allows manual input of debugger commands' }
		.variables {
			'Shows current values of local and global variables in the current stack frame'
		}
		.breakpoints { 'Lists all active breakpoints set in the code' }
		.frames { 'Displays the call stack, letting you navigate between function calls' }
		.modules { 'Shows all modules or libraries loaded by the program' }
		.loaded_sources { 'Lists all source files currently loaded and used by the debugger' }
		.terminal { 'Provides an interactive terminal session within the debugging environment' }
		.memory { 'Allows inspection of memory contents' }
	}
}

pub struct PaneStatus implements Copy {
pub:
	kind    PaneKind
	present bool
}

pub struct PaneItem implements IClone {
pub:
	owner      arc.Arc[debuggerrunning.Resource]
	id         u64
	is_subview bool
	kind       PaneKind
	hovered    bool
	label      string
	tooltip    OptionalText
}

pub struct PaneSnapshot implements IClone {
pub:
	items                []PaneItem
	active_index         ?int
	zoomed               bool
	has_focus            bool
	drag_split_direction ?Direction
}

pub struct DraggedTab implements IClone {
pub:
	item       arc.Arc[debuggerrunning.Resource]
	pane       arc.Arc[debuggerrunning.Resource]
	item_id    u64
	is_subview bool
	detail     uint
	is_active  bool
	index      int
}

pub struct Dropped {
pub:
	tabs []DraggedTab
}

pub struct PaneOptions {
pub:
	workspace              arc.Weak[debuggerrunning.Resource]
	project                arc.Arc[debuggerrunning.Resource]
	no_action              bool = true
	can_drop_subviews_only bool = true
	debugger_pane          bool = true
}

pub struct PaneCallbacks {
pub:
	running                    arc.Weak[debuggerrunning.Resource]
	focus                      arc.Arc[debuggerrunning.Resource]
	can_toggle_zoom            bool
	navigation_history_buttons bool
	display_tab_bar            bool = true
	empty_tab_bar_buttons      bool = true
}

pub struct PaneSubscription {
pub:
	pane_id u64
	handle  Resource
}

pub struct LayoutNode implements IClone {
pub:
	is_group    bool
	axis        Axis
	children    []LayoutNode
	items       []PaneKind
	active_item ?PaneKind
	flexes      []f32
}

pub struct SerializedLayout implements IClone {
pub:
	panes     LayoutNode
	dock_axis Axis
}

pub struct LayoutRestore {
pub:
	restored      bool
	groups        []arc.Arc[debuggerrunning.Resource]
	subscriptions []PaneSubscription
}

pub struct ChildInit {
pub:
	kind              PaneKind
	session           arc.Arc[debuggerrunning.Resource]
	workspace         []arc.Weak[debuggerrunning.Resource]
	running           []arc.Weak[debuggerrunning.Resource]
	project           []arc.Arc[debuggerrunning.Resource]
	dependencies      []arc.Arc[debuggerrunning.Resource]
	weak_dependencies []arc.Weak[debuggerrunning.Resource]
}

pub enum ObserverKind {
	app_quit
	module_change
	session
	focus_out
	session_state
}

pub struct Observer {
pub:
	kind    ObserverKind
	running arc.Weak[debuggerrunning.Resource]
	source  []arc.Arc[debuggerrunning.Resource]
	focus   []arc.Arc[debuggerrunning.Resource]
}

pub enum SessionEventKind {
	stopped
	threads
	capabilities_loaded
	run_in_terminal
	other
}

pub struct SessionEvent {
pub:
	kind      SessionEventKind
	thread_id ?i64
	request   TerminalRequest
	sender    []arc.Arc[debuggerrunning.Resource]
}

pub enum SessionStateEvent {
	shutdown
	other
}

pub enum PaneEventKind {
	add_item
	remove
	focus
	other
}

pub struct PaneEvent {
pub:
	kind       PaneEventKind
	item       []arc.Arc[debuggerrunning.Resource]
	is_subview bool
}

pub enum SessionCommandKind {
	continue_program
	continue_thread
	step_over
	step_in
	step_out
	step_back
	restart
	pause
	terminate_threads
	disconnect
	toggle_breakpoints
}

pub struct SessionCommand implements IClone {
pub:
	kind        SessionCommandKind
	thread_id   ?i64
	granularity string
}

pub struct SessionSnapshot implements IClone {
pub:
	session_id     u64
	adapter        string
	caps           Capabilities
	threads        []Thread
	binary_present bool
	binary_cwd     OptionalText
	project_env    map[string]string
	is_building    bool
	is_booting     bool
}

pub struct RunningState {
pub:
	owner                arc.Arc[debuggerrunning.Resource]
	session_owner        arc.Arc[debuggerrunning.Resource]
	focus_owner          arc.Arc[debuggerrunning.Resource]
	workspace            arc.Weak[debuggerrunning.Resource]
	project              arc.Weak[debuggerrunning.Resource]
	session_identifier   u64
	variable_owner       arc.Arc[debuggerrunning.Resource]
	stack_frame_owner    arc.Arc[debuggerrunning.Resource]
	loaded_sources_owner arc.Arc[debuggerrunning.Resource]
	debug_terminal       arc.Arc[debuggerrunning.Resource]
	module_owner         arc.Arc[debuggerrunning.Resource]
	console_owner        arc.Arc[debuggerrunning.Resource]
	breakpoint_owner     arc.Arc[debuggerrunning.Resource]
	memory_owner         arc.Arc[debuggerrunning.Resource]
pub mut:
	selected_thread          ?i64
	remote_id                ?u64
	subscriptions            []Resource
	panes                    arc.Arc[debuggerrunning.Resource]
	active_pane_owner        arc.Arc[debuggerrunning.Resource]
	pane_close_subscriptions []PaneSubscription
	dock_axis                Axis
	scheduled_serialization  []Resource
	scenario                 []DebugScenario
	scenario_context         []DebugScenarioContext
}

pub struct Indicator {
pub:
	callback fn (&Indicator, &Host) bool = no_indicator
	captures []arc.Weak[debuggerrunning.Resource]
	owners   []arc.Arc[debuggerrunning.Resource]
}

fn no_indicator(_ &Indicator, _ &Host) bool { return false }

pub struct ActionBuilder {
pub:
	callback fn (mut ActionBuilder, &Host) Element = no_actions
	captures []arc.Weak[debuggerrunning.Resource]
	owners   []arc.Arc[debuggerrunning.Resource]
}

fn no_actions(mut _ ActionBuilder, _ &Host) Element { return Element{} }

pub struct SubView {
pub:
	inner      arc.Arc[debuggerrunning.Resource]
	item_focus arc.Arc[debuggerrunning.Resource]
	kind       PaneKind
	running    arc.Weak[debuggerrunning.Resource]
pub mut:
	host_pane arc.Weak[debuggerrunning.Resource]
	indicator Indicator
	actions   []ActionBuilder
	hovered   bool
}

pub struct DebugTerminal {
pub:
	focus         arc.Arc[debuggerrunning.Resource]
	subscriptions []Resource
pub mut:
	terminal []arc.Arc[debuggerrunning.Resource]
}

pub enum ElementKind {
	empty
	horizontal
	vertical
	label
	indicator
	native
	icon_button
}

pub enum Color {
	none
	text
	accent
	border
	focused_border
	elevated_background
	editor_background
	tab_bar_background
	hover
}

pub struct Style implements Copy {
pub:
	full                 bool
	flex_1               bool
	pointer              bool
	small                bool
	ui_label_line_height bool
	rounded              bool
	shadow               bool
	justify_between      bool
	gap_1                bool
	gap_2                bool
	pad_1                bool
	px_1                 bool
	height_6             bool
	border_1             bool
	border_left_2        bool
	border_bottom_1      bool
	focus_border         bool
	visible              bool
	left_padding         f32
	right_padding        f32
	opacity              f32 = 1
	background           Color
	background_opacity   f32 = 1
	hover_background     Color
	hover_opacity        f32 = 1
	border_color         Color
	text_color           Color
	height               f32
}

pub enum UiActionKind {
	none
	hover
	tab_click
	tab_drop
	tab_bar_drop
	stop_drag
	toggle_zoom
}

pub struct UiAction {
pub:
	item_id u64
	kind    UiActionKind
	index   int
	item    []arc.Arc[debuggerrunning.Resource]
	focus   []arc.Arc[debuggerrunning.Resource]
	zoomed  bool
}

pub struct Element {
pub:
	kind             ElementKind
	id               string
	text             string
	tooltip          OptionalText
	tooltip_action   string
	group            string
	visible_on_hover string
	key_context      string
	font             string
	style            Style
	native           []arc.Arc[debuggerrunning.Resource]
	focus            []arc.Arc[debuggerrunning.Resource]
	actions          []UiAction
	drag             []DraggedTab
	drag_over_border Color
	children         []Element
}

pub struct TabContentParams implements Copy {
pub:
	selected     bool
	deemphasized bool
	color        Color
}

pub struct Theme implements IClone {
pub:
	ui_font    string
	tab_height f32
}

pub enum JsonKind {
	null_value
	boolean
	number
	string_value
	array
	object
}

pub struct JsonField implements IClone {
pub mut:
	key   string
	value JsonValue
}

pub struct JsonValue implements IClone {
pub mut:
	kind    JsonKind
	text    string
	boolean bool
	items   []JsonValue
	fields  []JsonField
}

pub fn json_string(text string) JsonValue { return JsonValue{ kind: .string_value, text: text } }

pub struct TaskContext {
pub:
	project_env map[string]string
	variables   map[string]string
}

pub enum ShellKind {
	system
	program
}

pub struct Shell implements IClone {
pub:
	kind    ShellKind
	program string
	args    []string
}

pub struct SpawnInTerminal implements IClone {
pub mut:
	id                    string
	full_label            string
	label                 string
	command               OptionalText
	args                  []string
	command_label         string
	cwd                   OptionalText
	env                   map[string]string
	use_new_terminal      bool
	allow_concurrent_runs bool
	reveal_no_focus       bool
	reveal_in_dock        bool
	hide_never            bool
	shell                 Shell
	show_summary          bool
	show_command          bool
	show_rerun            bool
	save                  string
}

pub struct TaskTemplate implements IClone {
pub:
	owner arc.Arc[debuggerrunning.Resource]
}

pub struct ResolvedTask implements IClone {
pub:
	original TaskTemplate
pub mut:
	resolved SpawnInTerminal
}

pub enum BuildKind {
	template
	by_name
}

pub struct BuildDefinition implements IClone {
pub:
	kind       BuildKind
	template   []TaskTemplate
	locator    OptionalText
	label      string
	debug_text string
}

pub struct DebugScenario implements IClone {
pub:
	adapter        string
	label          string
	build          []BuildDefinition
	config         JsonValue
	tcp_connection []TcpConnection
}

pub struct DebugTaskDefinition {
pub:
	label          string
	adapter        string
	config         JsonValue
	tcp_connection []TcpConnection
}

pub struct DebugScenarioContext {
pub:
	task_context  arc.Arc[debuggerrunning.TaskContext]
	active_buffer []arc.Weak[debuggerrunning.Resource]
	worktree_id   ?u64
}

pub struct ProjectSnapshot {
pub:
	dap_store    arc.Arc[debuggerrunning.Resource]
	task_store   arc.Arc[debuggerrunning.Resource]
	is_windows   bool
	remote_shell OptionalText
}

pub struct LocatedBuild {
pub:
	found    bool
	scenario DebugScenario
}

pub struct ShellCommand implements IClone {
pub:
	label   string
	command string
	args    []string
}

pub struct ZedDebugConfig {
pub:
	label         string
	adapter       string
	request       JsonValue
	stop_on_entry ?bool
}

pub struct TerminalRequest implements IClone {
pub:
	cwd   string
	args  []string
	env   JsonValue
	title OptionalText
}

pub struct ResolveScenarioData {
pub:
	running      arc.Weak[debuggerrunning.Resource]
	project      arc.Arc[debuggerrunning.Resource]
	workspace    arc.Weak[debuggerrunning.Resource]
	weak_project arc.Weak[debuggerrunning.Resource]
	dap_store    arc.Weak[debuggerrunning.Resource]
	task_store   arc.Weak[debuggerrunning.Resource]
	registry     arc.Arc[debuggerrunning.Resource]
	scenario     DebugScenario
	task_context arc.Arc[debuggerrunning.TaskContext]
	buffer       []arc.Arc[debuggerrunning.Resource]
	worktree_id  ?u64
	is_windows   bool
	remote_shell OptionalText
}

pub struct RunTerminalData {
pub:
	running   arc.Arc[debuggerrunning.Resource]
	task      []arc.Arc[debuggerrunning.Resource]
	workspace arc.Weak[debuggerrunning.Resource]
	project   arc.Weak[debuggerrunning.Resource]
	sender    arc.Arc[debuggerrunning.Resource]
}

pub struct DropSplitJob implements Owned {
pub:
	running   arc.Weak[debuggerrunning.Resource]
	this_pane arc.Arc[debuggerrunning.Resource]
	source    arc.Arc[debuggerrunning.Resource]
	item_id   u64
	direction Direction
}

pub struct SplitRequest implements Owned {
pub:
	pane      arc.Arc[debuggerrunning.Resource]
	direction Direction
}

pub struct ActivatePanelJob implements Owned {
pub:
	panel      arc.Arc[debuggerrunning.Resource]
	session_id u64
}

pub struct SerializeJob implements Owned {
pub:
	running      arc.Weak[debuggerrunning.Resource]
	delay_millis int = 100
}

pub struct SerializationInput {
pub:
	adapter string
	layout  SerializedLayout
}

pub enum RunningUpdateKind {
	install_terminal
	finish_serialization
}

pub struct RunningUpdate implements Owned {
pub:
	kind     RunningUpdateKind
	terminal []arc.Arc[debuggerrunning.Resource]
}

pub struct QuitJob implements Owned {
pub:
	shutdown arc.Arc[debuggerrunning.Resource]
	terminal arc.Arc[debuggerrunning.Resource]
}

pub struct StartSession {
pub:
	scenario    DebugScenario
	context     arc.Arc[debuggerrunning.TaskContext]
	buffer      []arc.Arc[debuggerrunning.Resource]
	worktree_id ?u64
}

pub struct AddItemOptions implements Copy {
pub:
	activate  bool
	focus     bool
	emit      bool
	use_inner bool
}

pub struct ProcessPickerRequest {
pub:
	workspace          arc.Weak[debuggerrunning.Resource]
	project            arc.Arc[debuggerrunning.Resource]
	resolve_process_id bool = true
	immediate          bool = true
}

pub struct ResolveScenarioJob implements Owned {
pub:
	error OptionalText
	data  []ResolveScenarioData
}

pub struct RunTerminalJob implements Owned {
pub:
	error OptionalText
	data  []RunTerminalData
}

pub struct RestoreContext {
pub:
	workspace   arc.Weak[debuggerrunning.Resource]
	running     arc.Weak[debuggerrunning.Resource]
	project     arc.Arc[debuggerrunning.Resource]
	stack       arc.Arc[debuggerrunning.Resource]
	variables   arc.Arc[debuggerrunning.Resource]
	modules     arc.Arc[debuggerrunning.Resource]
	console     arc.Arc[debuggerrunning.Resource]
	breakpoints arc.Arc[debuggerrunning.Resource]
	sources     arc.Arc[debuggerrunning.Resource]
	terminal    arc.Arc[debuggerrunning.Resource]
	memory      arc.Arc[debuggerrunning.Resource]
}

pub struct TcpConnection implements IClone {
pub:
	configuration JsonValue
}
