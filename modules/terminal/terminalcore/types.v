// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. See docs/terminal_core_upstream.json.
module terminalcore

import sync.arc

pub struct HeadlessTerminal {
pub:
	enabled bool
}

// Translated terminal.rs:L78:C001
// Process-wide flag set by headless hosts (e.g. the eval CLI) that have no
// Translated terminal.rs:L79:C002
// controlling TTY. In such sandboxes PTY allocation and acquiring a
// Translated terminal.rs:L80:C003
// controlling terminal fail with `ENOTTY`, so when this is set terminals run
// Translated terminal.rs:L81:C004
// their command as a plain subprocess with piped output instead of through a
// Translated terminal.rs:L82:C005
// PTY. The normal editor leaves it unset to preserve the interactive PTY
// Translated terminal.rs:L83:C006
// experience.
pub fn (h HeadlessTerminal) is_enabled() bool { return h.enabled }

pub enum ScrollKind {
	delta
	page_up
	page_down
	top
	bottom
}

pub struct Scroll {
pub:
	kind   ScrollKind
	amount int
}

pub enum ViMotion {
	up
	down
	left
	right
	first
	last
	first_occupied
	high
	middle
	low
	word_left
	word_right
	word_right_end
	bracket
	paragraph_up
	paragraph_down
}

pub enum SelectionSide {
	left
	right
}

pub enum SelectionType {
	simple
	semantic
	lines
}

pub enum SelectionPhase {
	selecting
	ended
}

pub enum MouseInputMode {
	report_to_terminal
	local_selection
}

pub enum CursorShape {
	block
	underline
	bar
	hollow_block
	hidden
}

pub enum SettingsCursorShape {
	block
	underline
	bar
	hollow
}

pub fn cursor_shape_from(shape SettingsCursorShape) CursorShape {
	return match shape {
		.block { .block }
		.underline { .underline }
		.bar { .bar }
		.hollow { .hollow_block }
	}
}

pub enum PathStyle {
	posix
	windows
}

pub enum AlternateScroll {
	on
	off
}

pub enum GridLinesChange {
	unchanged
	changed
}

pub enum ShellKind {
	posix
	csh
	tcsh
	rc
	fish
	xonsh
	elvish
	powershell
	pwsh
	cmd
	nushell
}

pub enum ShellType {
	system
	program
	with_arguments
}

pub struct Shell implements IClone {
pub:
	kind           ShellType
	program        string
	args           []string
	title_override ?string
	shell_kind     ShellKind
}

pub struct ShellParams implements IClone {
pub:
	program        string
	args           []string
	title_override ?string
}

pub fn ShellParams.new(program string, args []string, title_override ?string) ShellParams {
	return ShellParams{ program: program, args: args, title_override: title_override }
}

pub struct Point {
pub:
	line   int
	column int
}

pub fn Point.new(line int, column int) Point { return Point{ line: line, column: column } }

pub fn point_le(a Point, b Point) bool {
	return a.line < b.line || (a.line == b.line && a.column <= b.column)
}

pub struct Range {
pub:
	first Point
	last  Point
}

pub fn Range.new(start Point, end Point) Range { return Range{ first: start, last: end } }

pub fn (r Range) start() Point { return r.first }

pub fn (r Range) end() Point { return r.last }

pub fn (r Range) contains(point Point) bool {
	return point_le(r.first, point) && point_le(point, r.last)
}

pub struct SelectionAnchor {
pub:
	point Point
	side  SelectionSide
}

pub struct Selection {
pub mut:
	kind  SelectionType
	start SelectionAnchor
	end   SelectionAnchor
	head  Point
}

pub fn Selection.new(kind SelectionType, point Point, side SelectionSide) Selection {
	anchor := SelectionAnchor{ point: point, side: side }
	return Selection{ kind: kind, start: anchor, end: anchor, head: point }
}

pub fn Selection.simple_range(r Range) Selection {
	mut selection := Selection.new(.simple, r.start(), .left)
	selection.update(r.end(), .right)
	return selection
}

pub fn (mut s Selection) update(point Point, side SelectionSide) {
	s.end = SelectionAnchor{ point: point, side: side }
	s.head = point
}

pub struct SelectionRange {
pub:
	start    Point
	end      Point
	is_block bool
}

pub fn (s SelectionRange) point_range() Range { return Range.new(s.start, s.end) }

pub type Modes = u32

pub const mode_none = Modes(0)
pub const mode_app_cursor = Modes(1 << 0)
pub const mode_app_keypad = Modes(1 << 1)
pub const mode_show_cursor = Modes(1 << 2)
pub const mode_line_wrap = Modes(1 << 3)
pub const mode_origin = Modes(1 << 4)
pub const mode_insert = Modes(1 << 5)
pub const mode_line_feed_new_line = Modes(1 << 6)
pub const mode_focus_in_out = Modes(1 << 7)
pub const mode_alternate_scroll = Modes(1 << 8)
pub const mode_bracketed_paste = Modes(1 << 9)
pub const mode_sgr_mouse = Modes(1 << 10)
pub const mode_utf8_mouse = Modes(1 << 11)
pub const mode_alt_screen = Modes(1 << 12)
pub const mode_mouse_report_click = Modes(1 << 13)
pub const mode_mouse_drag = Modes(1 << 14)
pub const mode_mouse_motion = Modes(1 << 15)
pub const mode_vi = Modes(1 << 16)
pub const mode_mouse = Modes((1 << 13) | (1 << 14) | (1 << 15))

pub fn Modes.empty() Modes { return mode_none }

pub fn (m Modes) contains(other Modes) bool { return u32(m) & u32(other) == u32(other) }

pub fn (m Modes) intersects(other Modes) bool { return u32(m) & u32(other) != 0 }

pub fn (mut m Modes) insert(other Modes) { m = Modes(u32(m) | u32(other)) }

pub fn (mut m Modes) remove(other Modes) { m = Modes(u32(m) & ~u32(other)) }

pub fn (m Modes) bitor(other Modes) Modes { return Modes(u32(m) | u32(other)) }

pub fn (mut m Modes) bitor_assign(other Modes) { m.insert(other) }

pub struct PixelPoint {
pub:
	x f32
	y f32
}

pub struct Bounds {
pub:
	origin PixelPoint
	width  f32
	height f32
}

pub fn (b Bounds) contains(p PixelPoint) bool {
	return p.x >= b.origin.x && p.y >= b.origin.y && p.x <= b.origin.x + b.width && p.y <= b.origin.y + b.height
}

pub fn relative_point(p PixelPoint, origin PixelPoint) PixelPoint {
	return PixelPoint{ x: p.x - origin.x, y: p.y - origin.y }
}

pub struct Cursor {
pub:
	shape CursorShape
	point Point
}

pub enum ColorKind {
	named
	indexed
	rgb
}

pub struct Rgb {
pub:
	r u8
	g u8
	b u8
}

pub struct Color {
pub:
	kind  ColorKind
	index int
	rgb   Rgb
}

pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct Theme {
pub:
	ansi              [16]Hsla
	dim               [8]Hsla
	foreground        Hsla
	background        Hsla
	cursor            Hsla
	bright_foreground Hsla
}

pub struct AnsiSpan {
pub:
	start int
	end   int
	color ?Color
}

pub struct ParsedAnsiText implements IClone {
pub:
	text             string
	foreground_spans []AnsiSpan
	background_spans []AnsiSpan
}

pub struct Hyperlink implements IClone {
pub:
	id  ?string
	uri string
}

pub struct Cell implements IClone {
pub:
	character  rune
	hyperlink  ?Hyperlink
	zero_width []rune
}

pub struct IndexedCell implements IClone {
pub:
	point Point
	cell  Cell
}

pub fn (cell &IndexedCell) deref() Cell { return cell.cell.clone() }

pub struct RenderableCells implements IClone {
pub:
	cells []IndexedCell
}

pub struct HoveredWord implements IClone {
pub:
	word       string
	word_match Range
	id         u64
}

pub struct Content implements IClone {
pub mut:
	cells               []IndexedCell
	mode                Modes
	total_lines         int
	display_offset      int
	columns             int
	screen_lines        int
	selection_text      ?string
	selection           ?SelectionRange
	cursor              Cursor
	cursor_char         rune
	terminal_bounds     TerminalBounds = TerminalBounds.default()
	last_hovered_word   ?HoveredWord
	grid_lines_change   GridLinesChange
	scrolled_to_top     bool
	scrolled_to_bottom  bool
	bottom_row_occupied bool
}

// Translated terminal.rs:L488:C007
// TODO: Un-pub
pub fn Content.default() Content { return Content{} }

pub struct PathLikeTarget implements IClone {
pub:
	maybe_path        string
	working_directory ?string
}

pub enum NavigationKind {
	url
	path_like
}

pub struct NavigationTarget implements IClone {
pub:
	kind NavigationKind
	url  string
	path PathLikeTarget
}

pub struct HyperlinkMatch implements IClone {
pub:
	text   string
	is_url bool
	range  Range
}

pub enum EventKind {
	title_changed
	breadcrumbs_changed
	output_replaced
	close_terminal
	bell
	wakeup
	blink_changed
	selections_changed
	new_navigation_target
	open
}

pub struct Event implements IClone {
pub:
	kind    EventKind
	boolean bool
	target  ?NavigationTarget
}

pub enum InternalKind {
	resize
	clear
	scroll
	scroll_to_point
	set_selection
	update_selection
	find_hyperlink
	process_hyperlink
	copy
	toggle_vi_mode
	vi_motion
	move_vi_cursor_to_point
}

pub struct InternalEvent implements IClone {
pub mut:
	kind           InternalKind
	bounds         TerminalBounds
	scroll         Scroll
	point          Point
	selection      ?Selection
	position       PixelPoint
	hyperlink      ?HyperlinkMatch
	open           bool
	keep_selection ?bool
	motion         ViMotion
}

pub enum BackendEventKind {
	mouse_cursor_dirty
	title
	reset_title
	clipboard_store
	clipboard_load
	color_request
	pty_write
	text_area_size_request
	cursor_blinking_change
	wakeup
	bell
	exit
	child_exit
}

pub enum FormatterKind {
	clipboard
	color
	bounds
}

pub struct BackendEvent implements IClone {
pub:
	kind        BackendEventKind
	text        string
	index       int
	formatter   ?NativeHandle
	exit_status ?ExitStatus
}

pub struct PtyEvent implements IClone {
pub:
	event      BackendEvent
	generation u64
}

pub struct ExitStatus {
pub:
	code   ?int
	signal ?int
}

pub enum HideStrategy {
	never
	always
	on_success
}

pub enum TaskStatusKind {
	unknown
	running
	completed
}

pub struct TaskStatus {
pub mut:
	kind    TaskStatusKind
	success bool
}

// Translated terminal.rs:L1500:C091
// Separates retained PTY process metadata from resources needed only while
// Translated terminal.rs:L1501:C092
// the terminal is live.
// Translated terminal.rs:L1517:C093
// Set for non-PTY terminals (see [`HeadlessTerminal`]); owns the spawned
// Translated terminal.rs:L1518:C094
// subprocess and the task pumping its output into the grid.
// Translated terminal.rs:L1527:C095
// This is only used for mouse mode cell change detection
// Translated terminal.rs:L1529:C096
// Window-relative position of the most recent left mouse-down. Used to
// Translated terminal.rs:L1530:C097
// apply a drag threshold before starting a selection (see #58970).
// Translated terminal.rs:L1571:C098
// Line offset in the retained scrollback buffer.
// Translated terminal.rs:L1587:C099
// Runtime state for a task-backed terminal.
// Translated terminal.rs:L1591:C100
// Kept private so it can only be paired by [`TerminalMode.task`] with the
// Translated terminal.rs:L1592:C101
// sender that reports this task's completion.
// Translated terminal.rs:L1597:C102
// A status of the current terminal tab's task.
// Translated terminal.rs:L1600:C103
// The task had been started, but got cancelled or somehow otherwise it did not
// Translated terminal.rs:L1601:C104
// report its exit code before the terminal event loop was shut down.
// Translated terminal.rs:L1603:C105
// The task is started and running currently.
// Translated terminal.rs:L1605:C106
// After the start, the task stopped running and reported its error code back.
pub fn (mut s TaskStatus) register_terminal_exit() { if s.kind == .running { s.kind = .unknown } }

pub fn (mut s TaskStatus) register_task_exit(code int) {
	s.kind = .completed
	s.success = code == 0
}

pub struct SpawnInTerminal implements IClone {
pub:
	label         string
	full_label    string
	command_label string
	show_summary  bool
	show_command  bool
	hide          HideStrategy
}

pub struct TaskState implements IClone {
pub mut:
	status       TaskStatus
	spawned_task SpawnInTerminal
mut:
	completion_rx CompletionReceiver
}

pub enum TerminalModeKind {
	interactive
	interactive_with_completion
	task
}

pub struct TerminalMode {
mut:
	kind          TerminalModeKind
	task_state    ?TaskState
	completion_tx ?CompletionSender
}

pub struct ProcessInfo implements IClone {
pub:
	pid  ?int
	cwd  string
	name string
	argv []string
}

pub struct CwdHistoryEntry implements IClone {
pub:
	scrollback_position int
	working_directory   string
}

pub struct CopyTemplate implements IClone {
pub:
	shell                     Shell
	env                       map[string]string
	cursor_shape              SettingsCursorShape
	alternate_scroll          AlternateScroll
	max_scroll_history_lines  ?int
	path_hyperlink_regexes    []string
	path_hyperlink_timeout_ms u64
	window_id                 u64
}

pub struct TermConfig implements IClone {
pub mut:
	scrolling_history int
	cursor_shape      SettingsCursorShape
	display_only      bool
}

pub enum TerminalType {
	display_only
	pty
}

pub struct Modifiers {
pub:
	shift    bool
	control  bool
	alt      bool
	platform bool
}

pub struct Keystroke implements IClone {
pub:
	key       string
	modifiers Modifiers
}

pub enum MouseButton {
	left
	middle
	right
	navigate
}

pub struct MouseEvent {
pub:
	position       PixelPoint
	modifiers      Modifiers
	button         MouseButton
	pressed_button ?MouseButton
	click_count    int
}

pub enum TouchPhase {
	started
	moved
	ended
	cancelled
}

pub struct ScrollEvent {
pub:
	position       PixelPoint
	modifiers      Modifiers
	shift          bool
	touch_phase    TouchPhase
	delta_y        f32
	delta_is_lines bool
}

pub struct UiContext {
pub:
	settings          Settings
	theme             Theme
	mouse_position    PixelPoint
	modifiers         Modifiers
	now_ms            u64
	macos             bool
	primary_selection bool
}

pub struct Settings {
pub:
	keep_selection_on_copy   bool
	copy_on_select           bool
	open_links_in_mouse_mode bool
}

pub struct Terminal implements Drop {
pub mut:
	host                           Host
	terminal_type                  TerminalType
	term                           NativeHandle
	pty_sender                     ?NativeHandle
	process_info                   ?NativeHandle
	subprocess                     ?SubprocessHandle
	completion_tx                  ?CompletionSender
	term_config                    TermConfig
	output_parser                  ?NativeHandle
	output_events                  bool
	output_generation              u64
	events                         []InternalEvent
	last_mouse                     ?MouseCell
	mouse_down_position            ?PixelPoint
	matches                        []Range
	last_content                   Content
	selection_head                 ?Point
	breadcrumb_text                string
	title_override                 ?string
	scroll_px                      f32
	next_link_id_value             u64
	selection_phase                SelectionPhase = .ended
	task_state                     ?TaskState
	vi_mode                        bool
	is_remote_terminal             bool
	last_mouse_move_time           u64
	last_hyperlink_search_position ?PixelPoint
	mouse_down_hyperlink           ?HyperlinkMatch
	shell_program                  ?string
	template                       CopyTemplate
	activation_script              []string
	child_exited                   ?ExitStatus
	keyboard_input_sent            bool
	init_command_startup_marker    ?string
	init_command_startup_tx        ?CompletionSender
	event_loop                     ?NativeHandle
	events_receiver                ?NativeHandle
	path_style                     PathStyle
	cwd_history                    []CwdHistoryEntry
	pending_cwd_boundary           ?int
	dropped                        bool
}

pub struct MouseCell {
pub:
	point Point
	side  SelectionSide
}

pub struct TerminalBuilder {
pub mut:
	terminal  Terminal
	events_rx NativeHandle
}

pub struct BuildOptions implements IClone {
pub:
	working_directory         ?string
	shell                     Shell
	env                       map[string]string
	cursor_shape              SettingsCursorShape
	alternate_scroll          AlternateScroll
	max_scroll_history_lines  ?int
	path_hyperlink_regexes    []string
	path_hyperlink_timeout_ms u64
	is_remote_terminal        bool
	window_id                 u64
	activation_script         []string
	path_style                PathStyle
	headless                  HeadlessTerminal
	version                   string
	parent_lang_present       bool
	windows                   bool
}

// Only these handles point outside V. Each holds its runtime strongly until the
// final owner releases the corresponding native resource.
pub enum NativeKind {
	term
	term_guard
	parser
	pty_sender
	process_info
	subprocess
	pipe
	receiver
	subscription
	timer
	task
	formatter
}

pub struct Host implements IClone, Drop {
	core arc.Arc[HostCore]
}

struct HostCore implements Drop {
	id       u64
	call     fn (u64, &NativeRequest) !NativeReply @[required]
	schedule fn (u64, BackgroundTask)              @[required]
	release  fn (u64) @[required]
}

pub struct NativeHandle implements IClone, Drop {
	core arc.Arc[NativeResource]
pub:
	id   u64
	kind NativeKind
}

struct NativeResource implements Drop {
	id   u64
	kind NativeKind
	host Host
}

pub struct WeakNativeHandle implements IClone, Drop {
	id   u64
	kind NativeKind
	core arc.Weak[NativeResource]
}

pub struct SubprocessHandle implements Drop {
mut:
	dropped bool
pub mut:
	child  NativeHandle
	reader ?NativeHandle
}

// The bounded channel mirrors async_channel::bounded(1). Sender
// destruction wakes a waiter without fabricating an exit status.
struct CompletionStorage {
mut:
	senders   int = 1
	receivers int = 1
	sent      bool
	closed    bool
	status    ?ExitStatus
}

struct CompletionCore {
	state shared CompletionStorage
}

pub struct CompletionSender implements IClone, Drop {
	core arc.Arc[CompletionCore]
mut:
	released bool
}

pub struct CompletionReceiver implements IClone, Drop {
	core arc.Arc[CompletionCore]
mut:
	released bool
}

pub struct CompletionPoll {
pub:
	ready  bool
	status ?ExitStatus
}

pub struct PendingCompletion implements Drop {
mut:
	receiver ?CompletionReceiver
	ready    bool
	status   ?ExitStatus
}
