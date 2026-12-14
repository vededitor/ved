// SPDX-License-Identifier: GPL-3.0-or-later
// Pinned source: crates/terminal_view/src/terminal_panel.rs, Zed 1ee5d079e0c70319134f3579db345be210b808bb.
module terminalpanel

import sync.arc

pub enum NativeKind {
	host
	workspace
	project
	fs
	pane
	pane_group
	focus
	terminal
	terminal_view
	failed_view
	receiver
	menu_handle
}

struct NativeResource implements Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) = missing_release
mut:
	parents []Native
}

pub struct Native implements Drop, IClone {
pub:
	id       u64
	kind     NativeKind
	resource arc.Arc[NativeResource]
}

pub struct WeakNative implements Drop, IClone {
pub:
	id       u64
	kind     NativeKind
	resource arc.Weak[NativeResource]
}

pub struct Natives implements Owned, IClone {
pub mut:
	values []Native
}

pub struct Texts implements Owned, IClone {
pub mut:
	values []string
}

pub enum RevealStrategy {
	always
	no_focus
	never
}

pub enum RevealTarget {
	dock
	center
}

pub enum HideStrategy {
	never
	always
	on_success
}

pub enum SaveStrategy {
	none
	all
	current
}

pub enum Direction {
	left
	right
	up
	down
}

pub enum SplitMode {
	clone_pane
	empty_pane
	move_pane
}

pub enum DockPosition {
	left
	bottom
	right
}

pub enum ShellKind {
	system
	program
	program_with_args
}

pub struct Shell implements IClone {
pub mut:
	kind    ShellKind
	program string
	args    []string
}

pub struct SpawnTask implements IClone {
pub mut:
	id                    string
	full_label            string
	label                 string
	command               []string
	command_label         string
	args                  []string
	cwd                   []string
	env                   map[string]string
	shell                 Shell
	allow_concurrent_runs bool
	use_new_terminal      bool
	reveal                RevealStrategy
	reveal_target         RevealTarget
	hide                  HideStrategy
	show_summary          bool
	show_command          bool
	show_rerun            bool
	save                  SaveStrategy
}

pub struct ShellBuild implements IClone {
pub mut:
	command_label string
	command       string
	args          []string
}

pub struct WorkspaceSnapshot implements IClone {
pub mut:
	database_id  ?i64
	session_id   []string
	project      []Native
	fs           []Native
	center_panes []Native
	active_pane  []Native
	active_item  []Native
	has_modal    bool
	dock_open    bool
	default_cwd  []string
	zoomed_item  []Native
	active_call  []Native
	app_state    []Native
}

pub struct ProjectSnapshot implements IClone {
pub mut:
	supports_terminal bool
	via_collab        bool
	is_windows        bool
	remote_shell      []string
	languages         []Native
}

pub struct ItemSnapshot implements IClone {
pub mut:
	view             []Native
	terminal         []Native
	item_id          u64
	focus            []Native
	is_terminal      bool
	acts_as_terminal bool
	rename_focused   bool
	full_label       []string
	cwd              []string
	selection        []string
}

pub struct PaneSnapshot implements IClone {
pub mut:
	items                []ItemSnapshot
	active_index         ?int
	focus                []Native
	has_focus            bool
	context_menu_focused bool
	zoomed               bool
	new_item_menu        []Native
	split_menu           []Native
}

pub struct Settings implements Copy {
pub mut:
	dock             DockPosition
	starts_open      bool
	default_width    f32 = 640
	default_height   f32 = 320
	flexible         bool
	show_count_badge bool
	button           bool = true
}

pub enum UiAction {
	new_terminal
	open_terminal
	toggle
	toggle_focus
	spawn_modal
	split_right
	split_left
	split_up
	split_down
	toggle_zoom
	inline_assist
	open_settings
	open_settings_file
	activate_left
	activate_right
	activate_up
	activate_down
	next_pane
	previous_pane
	activate_pane
	swap_left
	swap_right
	swap_up
	swap_down
	move_left
	move_right
	move_up
	move_down
	move_item
	move_item_direction
	hide_button
}

pub struct UiBinding implements IClone {
pub mut:
	action    UiAction
	context   []Native
	panel     []WeakPanel
	index     int
	direction Direction
	focus     bool
}

pub struct Element implements IClone {
pub mut:
	kind             string
	id               string
	text             string
	icon             string
	selected_icon    string
	tooltip          string
	styles           []string
	selected         bool
	children         []Element
	bindings         []UiBinding
	tooltip_bindings []UiBinding
	captures         []Native
}

pub enum Op {
	register_workspace_observer
	register_workspace_actions
	toggle_panel_focus
	close_panel
	workspace_snapshot
	project_snapshot
	pane_snapshot
	item_snapshot
	group_panes
	group_new
	new_focus
	new_pane
	pane_configure
	pane_install_split_callback
	pane_setup_search
	pane_add_breadcrumbs
	panel_subscribe_pane
	panel_observe_pane
	pane_set_buttons
	set_terminal_provider
	notify
	create_terminal
	create_terminal_view
	create_failed_view
	pane_add_item
	pane_take_active
	pane_activate
	focus
	focus_active_item
	focus_panel
	open_panel
	group_remove
	group_first
	group_split
	group_find_direction
	group_swap
	group_move_border
	pane_set_zoom
	panel_event
	workspace_item_added
	workspace_item_removed
	item_added_to_pane
	workspace_activate_item
	workspace_activate_direction
	move_active_item
	set_terminal
	mark_needs_serialize
	read_kvp
	decode_serialized_panel
	deserialize_panel
	cleanup_terminals
	serialize_pane_group
	encode_serialized_panel
	write_kvp
	timer
	wait_terminal_task
	render_group
	search_wrap
	dispatch_action
	update_settings
	focus_dispatch
	tooltip_action
}

pub enum ReplyState {
	ready
	pending
	failed
}

pub enum ExitPlatform {
	unix
	windows
}

pub struct ExitStatus implements Copy {
pub:
	raw      u32
	platform ExitPlatform
}

pub enum FactoryKind {
	shell
	local
	task
	clone_terminal
	custom
}

pub struct Factory implements IClone {
pub mut:
	kind     FactoryKind
	task     SpawnTask
	cwd      []string
	captures []Native
	custom   fn (&Host, &Native, &Factory) !Reply = missing_factory
}

pub struct Request implements IClone {
pub mut:
	op            Op
	handles       []Native
	weak          []WeakNative
	panels        []WeakPanel
	strong_panels []TerminalPanel
	texts         []string
	ids           []u64
	ints          []i64
	flag          bool
	second_flag   bool
	direction     Direction
	split_mode    SplitMode
	position      DockPosition
	factory       Factory
	element       Element
	bindings      []UiBinding
	settings      Settings
}

pub struct Reply implements IClone {
pub mut:
	state       ReplyState
	error_text  string
	handles     []Native
	texts       []string
	ids         []u64
	integer     i64
	exit_status ?ExitStatus
	flag        bool
	workspace   WorkspaceSnapshot
	project     ProjectSnapshot
	pane        PaneSnapshot
	item        ItemSnapshot
	element     Element
}

pub struct Host implements IClone {
pub mut:
	owners            []Native
	context_id        u64
	call              fn (u64, &Request) !Reply                      = missing_call
	poll              fn (u64, &Native) !Reply                       = missing_poll
	shell_build       fn (u64, &SpawnTask, &Shell, bool) !ShellBuild = missing_shell_build
	rust_debug_string fn (u64, &string) !string                      = missing_debug_string
	monotonic_ns      fn () u64       = monotonic_ns
	duration_debug    fn (u64) string = duration_debug
	log               fn (string)     = default_log
}

pub struct TerminalPanel implements Drop, IClone {
	core arc.Arc[PanelCore]
}

pub struct WeakPanel implements Drop, IClone {
	core arc.Weak[PanelCore]
}

pub struct Panels implements Owned {
pub mut:
	values []TerminalPanel
}

struct PanelStorage {
mut:
	states []PanelState
}

struct PanelCore implements Drop {
mut:
	storage shared PanelStorage
	host    Host
}

pub struct PanelState implements IClone {
pub mut:
	active_pane              []Native
	center                   []Native
	focus                    []Native
	fs                       []Native
	workspace                []WeakNative
	pending_serialization    []Task
	pending_terminals_to_add u64
	restoring                bool
	restoration              []Task
	deferred_tasks           map[string]Task
	assistant_enabled        bool
	active                   bool
}

pub enum TaskKind {
	ready
	add_dock_shell
	add_dock_task
	add_center
	replace
	create_pane
	deferred_spawn
	await_task
	split
	activate_new_pane
	restore
	serialize
	provider
	deferred_activate
	reveal_workspace
}

pub enum OutcomeKind {
	pending
	terminal
	pane
	success
	failed
	absent
}

pub struct Outcome implements IClone {
pub mut:
	kind        OutcomeKind
	terminal    []WeakNative
	panes       []Native
	error_text  string
	exit_status ?ExitStatus
	flag        bool
}

pub struct Pending implements IClone {
pub mut:
	receivers []Native
	ready     []Reply
}

pub struct TaskState implements IClone {
pub mut:
	scheduler                 []Scheduler
	kind                      TaskKind
	stage                     int
	outcome                   Outcome
	pending                   Pending
	target                    []WeakPanel
	workspace                 []WeakNative
	project                   []Native
	project_weak              []WeakNative
	captures                  []Native
	matches                   []TerminalMatch
	children                  []Task
	weak_tasks                []WeakTask
	senders                   []Sender
	deliveries                []Delivery
	factory                   Factory
	task                      SpawnTask
	reveal                    RevealStrategy
	item_index                int
	direction                 Direction
	zoomed                    bool
	counted                   bool
	force_local               bool
	key                       string
	alive_ids                 []u64
	database_id               ?i64
	restored                  bool
	finish_restoration_on_end bool
	started_ns                u64
	waits                     []Pending
	provider_panel            []TerminalPanel
	// Continuations retain the executor context separately from weak entity targets.
	host Host
}

struct TaskStorage {
mut:
	states []TaskState
}

struct TaskCore implements Drop {
mut:
	storage shared TaskStorage
}

pub struct Task implements Drop, IClone {
	core arc.Arc[TaskCore]
}

pub struct WeakTask implements Drop, IClone {
	core arc.Weak[TaskCore]
}

pub struct Tasks implements Owned {
pub mut:
	values []Task
}

pub struct Runtime implements Drop {
pub mut:
	queue      []WeakTask
	detached   []Task
	schedulers []Scheduler
}

struct Cancellation implements IClone {
	target WeakPanel
	host   Host
}

struct CancellationStorage {
mut:
	pending []Cancellation
	closed  bool
}

struct SchedulerCore implements Drop {
mut:
	storage shared CancellationStorage
}

pub struct Scheduler implements Drop, IClone {
	core arc.Arc[SchedulerCore]
}

struct DeliveryStorage {
mut:
	outcomes []Outcome
}

struct DeliveryCore implements Drop {
mut:
	storage shared DeliveryStorage
}

pub struct Delivery implements Drop, IClone {
	core arc.Arc[DeliveryCore]
}

struct SenderCore implements Drop {
mut:
	delivery Delivery
}

pub struct Sender implements Drop, IClone {
	core arc.Arc[SenderCore]
}

struct Channel implements Owned {
	sender   Sender
	receiver Delivery
}

pub struct TerminalMatch implements IClone {
pub mut:
	index    int
	pane     Native
	view     Native
	terminal Native
}

pub struct TerminalMatches implements Owned, IClone {
pub mut:
	values []TerminalMatch
}

pub struct Waits implements Owned, IClone {
pub mut:
	values []Pending
}

pub struct PaneEvent implements IClone {
pub mut:
	kind          PaneEventKind
	item          []Native
	item_id       u64
	focus_on_pane []Native
	direction     Direction
	mode          SplitMode
}

pub enum PaneEventKind {
	activate_item
	removed_item
	remove
	zoom_in
	zoom_out
	add_item
	split
	focus
	item_pinned
	item_unpinned
	other
}

pub struct FailedToSpawnTerminal implements IClone {
pub mut:
	error_text string
	focus      []Native
}

pub struct InlineAssistTabBarButton implements Owned, IClone {
pub mut:
	focus []Native
}

pub struct TerminalProvider implements IClone {
pub:
	panel TerminalPanel
}
