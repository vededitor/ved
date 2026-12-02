// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Translation of terminal.rs at 1ee5d079.
module zedterminal

import sync.arc

pub const default_scroll_history_lines = 10000
pub const max_scroll_history_lines = 100000
pub const selection_drag_threshold = 2.0

pub enum ScrollKind { delta page_up page_down top bottom }
pub struct Scroll implements Copy {
pub:
	kind ScrollKind
	delta int
}
pub enum ViMotion { up down left right first last first_occupied high middle low word_left word_right word_right_end bracket paragraph_up paragraph_down }
pub enum SelectionSide { left right }
pub enum SelectionType { simple semantic lines }
pub enum SelectionPhase { selecting ended }
pub enum CursorShape { block underline bar hollow_block hidden }
pub enum MouseInputMode { report_to_terminal local_selection }
pub enum GridLinesChange { unchanged changed }
pub enum Platform { unix windows macos freebsd }
pub enum ShellKind { posix csh tcsh rc fish xonsh elvish powershell pwsh cmd nushell }
pub enum ShellType { system program with_arguments }
pub enum TerminalType { pty display_only }
pub enum ModeKind { interactive interactive_with_completion task }
pub enum TaskStatus { unknown running completed }
pub enum HideStrategy { never always on_success }
pub enum MouseButton { left middle right }
pub enum TouchPhase { started moved ended cancelled }
pub enum Action { clear copy paste paste_text show_character_palette scroll_line_up scroll_line_down scroll_page_up scroll_page_down scroll_to_top scroll_to_bottom toggle_vi_mode select_all }

pub struct HeadlessTerminal implements Copy {
pub:
	enabled bool
}
pub fn (h HeadlessTerminal) is_enabled() bool { return h.enabled }

pub struct Modes implements Copy {
pub mut:
	bits u32
}
pub const app_cursor = Modes{bits: 1 << 0}
pub const app_keypad = Modes{bits: 1 << 1}
pub const show_cursor = Modes{bits: 1 << 2}
pub const line_wrap = Modes{bits: 1 << 3}
pub const origin = Modes{bits: 1 << 4}
pub const insert_mode = Modes{bits: 1 << 5}
pub const line_feed_new_line = Modes{bits: 1 << 6}
pub const focus_in_out = Modes{bits: 1 << 7}
pub const alternate_scroll = Modes{bits: 1 << 8}
pub const bracketed_paste = Modes{bits: 1 << 9}
pub const sgr_mouse = Modes{bits: 1 << 10}
pub const utf8_mouse = Modes{bits: 1 << 11}
pub const alt_screen = Modes{bits: 1 << 12}
pub const mouse_report_click = Modes{bits: 1 << 13}
pub const mouse_drag_mode = Modes{bits: 1 << 14}
pub const mouse_motion = Modes{bits: 1 << 15}
pub const vi_mode = Modes{bits: 1 << 16}
pub const mouse_modes = Modes{bits: (1 << 13) | (1 << 14) | (1 << 15)}
pub fn empty_modes() Modes { return Modes{} }
pub fn (m Modes) contains(other Modes) bool { return m.bits & other.bits == other.bits }
pub fn (m Modes) intersects(other Modes) bool { return m.bits & other.bits != 0 }
pub fn (mut m Modes) insert(other Modes) { m.bits |= other.bits }
pub fn (mut m Modes) remove(other Modes) { m.bits &= ~other.bits }
pub fn (m Modes) bitor(other Modes) Modes { return Modes{bits: m.bits | other.bits} }
pub fn (mut m Modes) bitor_assign(other Modes) { m.insert(other) }

pub struct Point implements Copy {
pub:
	line int
	column int
}
pub fn new_point(line int, column int) Point { return Point{line: line, column: column} }
pub fn (p Point) before(other Point) bool { return p.line < other.line || (p.line == other.line && p.column <= other.column) }
pub struct Range implements Copy {
pub:
	start Point
	end Point
}
pub fn new_range(start Point, end Point) Range { return Range{start: start, end: end} }
pub fn (r Range) start_point() Point { return r.start }
pub fn (r Range) end_point() Point { return r.end }
pub fn (r Range) contains(p Point) bool { return r.start.before(p) && p.before(r.end) }
pub struct SelectionAnchor implements Copy {
pub:
	point Point
	side SelectionSide
}
pub struct Selection implements Copy {
pub mut:
	kind SelectionType
	start SelectionAnchor
	end SelectionAnchor
	head Point
}
pub fn new_selection(kind SelectionType, point Point, side SelectionSide) Selection {
	anchor := SelectionAnchor{point: point, side: side}
	return Selection{kind: kind, start: anchor, end: anchor, head: point}
}
pub fn simple_range(r Range) Selection {
	mut s := new_selection(.simple, r.start, .left)
	s.update(r.end, .right)
	return s
}
pub fn (mut s Selection) update(point Point, side SelectionSide) { s.end = SelectionAnchor{point: point, side: side}; s.head = point }
pub struct SelectionRange implements Copy {
pub:
	start Point
	end Point
	is_block bool
}
pub fn (s SelectionRange) point_range() Range { return new_range(s.start, s.end) }
pub struct PixelPoint implements Copy {
pub:
	x f32
	y f32
}
pub fn (p PixelPoint) minus(q PixelPoint) PixelPoint { return PixelPoint{x: p.x - q.x, y: p.y - q.y} }
pub struct Bounds implements Copy {
pub:
	origin PixelPoint
	width f32
	height f32
}
pub fn (b Bounds) contains(p PixelPoint) bool { return p.x >= b.origin.x && p.y >= b.origin.y && p.x <= b.origin.x + b.width && p.y <= b.origin.y + b.height }
pub struct TerminalBounds implements Copy {
pub mut:
	cell_width f32 = 5
	line_height f32 = 5
	bounds Bounds = Bounds{width: 500, height: 30}
}
pub fn new_bounds(line_height f32, cell_width f32, bounds Bounds) TerminalBounds {
	return TerminalBounds{line_height: line_height, cell_width: cell_width, bounds: bounds}
}
pub struct Cursor implements Copy {
pub:
	shape CursorShape
	point Point
}
pub fn cursor_shape_from_settings(shape CursorShape) CursorShape { return shape }
pub struct Rgb implements Copy {
pub:
	r u8
	g u8
	b u8
}
pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}
pub enum ColorKind { named indexed spec }
pub struct Color implements Copy {
pub:
	kind ColorKind
	index int
	rgb Rgb
}
pub const named_background = 257
pub struct AnsiSpan implements Copy {
pub:
	start int
	end int
	color ?Color
}
pub struct ParsedAnsiText implements Owned, IClone {
pub:
	text string
	foreground_spans []AnsiSpan
	background_spans []AnsiSpan
}
pub struct Hyperlink implements Owned, IClone {
pub:
	id []arc.Arc[string]
	uri arc.Arc[string]
}
pub fn new_hyperlink(id ?string, uri string) Hyperlink {
	mut ids := []arc.Arc[string]{}
	if value := id { ids << arc.new(value.clone()) }
	return Hyperlink{id: ids, uri: arc.new(uri)}
}
pub fn (h &Hyperlink) clone() Hyperlink { return Hyperlink{id: h.id.clone(), uri: h.uri.clone()} }
pub struct Cell implements Owned, IClone {
pub:
	character rune
	extra []NativeHandle
	hyperlinks []Hyperlink
}
pub fn (c &Cell) clone() Cell { return Cell{character: c.character, extra: c.extra.clone(), hyperlinks: c.hyperlinks.clone()} }
pub struct IndexedCell implements Owned, IClone {
pub:
	point Point
	cell Cell
}
pub fn (c &IndexedCell) clone() IndexedCell { return IndexedCell{point: c.point, cell: c.cell.clone()} }
pub fn (c &IndexedCell) deref() &Cell { return &c.cell }
pub struct RenderableCells['a] {
pub:
	cells &'a []IndexedCell
}
pub struct HoveredWord implements Owned, IClone {
pub:
	word string
	word_match Range
	id u64
}
pub fn (w &HoveredWord) clone() HoveredWord { return HoveredWord{word: w.word.clone(), word_match: w.word_match, id: w.id} }
pub struct Content implements Owned, IClone {
pub mut:
	cells []IndexedCell
	mode Modes
	total_lines int
	display_offset int
	columns int
	screen_lines int
	selection_text ?string
	selection ?SelectionRange
	cursor Cursor
	cursor_char rune
	terminal_bounds TerminalBounds
	last_hovered_word []HoveredWord
	grid_lines_change GridLinesChange
	scrolled_to_top bool
	scrolled_to_bottom bool
	bottom_row_occupied bool
}
pub fn (c &Content) clone() Content {
	return Content{cells: c.cells.clone(), mode: c.mode, total_lines: c.total_lines, display_offset: c.display_offset, columns: c.columns, screen_lines: c.screen_lines, selection_text: copy_option_string(c.selection_text), selection: c.selection, cursor: c.cursor, cursor_char: c.cursor_char, terminal_bounds: c.terminal_bounds, last_hovered_word: c.last_hovered_word.clone(), grid_lines_change: c.grid_lines_change, scrolled_to_top: c.scrolled_to_top, scrolled_to_bottom: c.scrolled_to_bottom, bottom_row_occupied: c.bottom_row_occupied}
}
pub fn default_content() Content { return Content{} }
pub struct Search implements Owned, IClone {
pub:
	native NativeHandle
}
pub enum NavigationKind { url path_like }
pub struct NavigationTarget implements Owned, IClone {
pub:
	kind NavigationKind
	text string
	working_directory ?string
}
pub fn (n &NavigationTarget) clone() NavigationTarget { return NavigationTarget{kind: n.kind, text: n.text.clone(), working_directory: copy_option_string(n.working_directory)} }
pub struct HyperlinkMatch implements Owned, IClone {
pub:
	text string
	is_url bool
	range Range
}
pub fn (h &HyperlinkMatch) clone() HyperlinkMatch { return HyperlinkMatch{text: h.text.clone(), is_url: h.is_url, range: h.range} }
pub enum EventKind { title_changed breadcrumbs_changed output_replaced close_terminal bell wakeup blink_changed selections_changed new_navigation_target open }
pub struct Event implements Owned, IClone {
pub:
	kind EventKind
	blinking bool
	targets []NavigationTarget
}
pub enum InternalKind { resize clear scroll scroll_to_point set_selection update_selection find_hyperlink process_hyperlink copy toggle_vi_mode vi_motion move_vi_cursor_to_point }
pub struct InternalEvent implements Owned, IClone {
pub:
	kind InternalKind
	bounds TerminalBounds
	scroll Scroll
	point Point
	selection ?Selection
	position PixelPoint
	open bool
	hyperlinks []HyperlinkMatch
	keep_selection ?bool
	motion ViMotion
}
pub enum BackendKind { mouse_cursor_dirty title reset_title clipboard_store clipboard_load color_request pty_write text_area_size_request cursor_blinking_change wakeup bell exit child_exit }
pub struct BackendEvent implements Owned, IClone {
pub:
	kind BackendKind
	generation u64
	text string
	index int
	exit_status ?ExitStatus
	formatter []NativeHandle
}
pub struct ExitStatus implements Copy {
pub:
	code ?int
	signal ?int
}
pub struct SpawnInTerminal implements Owned, IClone {
pub:
	label string
	full_label string
	command_label string
	show_summary bool
	show_command bool
	hide HideStrategy
}
pub fn (s &SpawnInTerminal) clone() SpawnInTerminal { return SpawnInTerminal{label: s.label.clone(), full_label: s.full_label.clone(), command_label: s.command_label.clone(), show_summary: s.show_summary, show_command: s.show_command, hide: s.hide} }
pub struct TaskState implements Owned {
	completion_rx NativeHandle
pub mut:
	status TaskStatus = .running
	success bool
pub:
	spawned_task SpawnInTerminal
}
pub struct TerminalMode implements Owned {
	kind ModeKind
	task []TaskState
	completion_tx []NativeHandle
}
pub struct Shell implements Owned, IClone {
pub:
	kind ShellType
	shell_kind ShellKind
	program string
	args []string
	title_override ?string
}
pub fn (s &Shell) clone() Shell { return Shell{kind: s.kind, shell_kind: s.shell_kind, program: s.program.clone(), args: s.args.clone(), title_override: copy_option_string(s.title_override)} }
pub struct CopyTemplate implements Owned, IClone {
pub:
	shell Shell
	env map[string]string
	cursor_shape CursorShape
	alternate_scroll bool
	max_scroll_history_lines ?int
	path_hyperlink_regexes []string
	path_hyperlink_timeout_ms i64
	window_id u64
}
pub fn (t &CopyTemplate) clone() CopyTemplate { return CopyTemplate{shell: t.shell.clone(), env: t.env.clone(), cursor_shape: t.cursor_shape, alternate_scroll: t.alternate_scroll, max_scroll_history_lines: t.max_scroll_history_lines, path_hyperlink_regexes: t.path_hyperlink_regexes.clone(), path_hyperlink_timeout_ms: t.path_hyperlink_timeout_ms, window_id: t.window_id} }
pub struct Config implements Copy {
pub mut:
	scrolling_history int
	cursor_shape CursorShape
	display_only bool
}
pub struct CwdHistoryEntry implements Owned {
pub:
	scrollback_position int
	working_directory string
}
pub struct Modifiers implements Copy {
pub:
	shift bool
	control bool
	alt bool
	command bool
	secondary bool
}
pub struct Keystroke implements Owned {
pub:
	key string
	modifiers Modifiers
}
pub struct MouseEvent implements Copy {
pub:
	position PixelPoint
	modifiers Modifiers
	button MouseButton
	pressed_button ?MouseButton
	click_count int
}
pub struct ScrollEvent implements Copy {
pub:
	position PixelPoint
	shift bool
	modifiers Modifiers
	delta PixelPoint
	delta_is_lines bool
	touch_phase TouchPhase
}
pub struct Settings implements Copy {
pub:
	keep_selection_on_copy bool
	open_links_in_mouse_mode bool
	copy_on_select bool
}
pub struct WindowState implements Copy {
pub:
	mouse_position PixelPoint
	modifiers Modifiers
	now_ms i64
}
pub struct ProcessInfo implements Owned {
pub:
	cwd string
	name string
	argv []string
	pid ?u64
}
pub struct TerminalError implements Owned {
pub:
	directory ?string
	program ?string
	args []string
	title_override ?string
	source string
}
pub struct SubprocessHandle implements Owned {
pub:
	child NativeHandle
	reader NativeHandle
	stdout_pipe NativeHandle
	stderr_pipe NativeHandle
	stdout_parser NativeHandle
	stderr_parser NativeHandle
pub mut:
	stdout_previous_cr bool
	stderr_previous_cr bool
	stdout_done bool
	stderr_done bool
}
pub struct TerminalBuilder implements Owned {
pub mut:
	terminal Terminal
pub:
	events_rx NativeHandle
}
pub struct Terminal implements Owned, Drop {
pub mut:
	terminal_type TerminalType
	subprocess []SubprocessHandle
	completion_tx []NativeHandle
	term NativeHandle
	pty_resources []NativeHandle
	process_info []NativeHandle
	term_config Config
	output_processor []NativeHandle
	output_events_tx []NativeHandle
	output_generation u64
	events []InternalEvent
	last_mouse ?SelectionAnchor
	mouse_down_position ?PixelPoint
	matches []Range
	content Content
	selection_head ?Point
	breadcrumb_text string
	title_override ?string
	scroll_px f32
	link_id u64
	selection_phase SelectionPhase = .ended
	hyperlink_regex_searches []NativeHandle
	task_state []TaskState
	vi_enabled bool
	is_remote_terminal bool
	last_mouse_move_time i64
	last_hyperlink_search_position ?PixelPoint
	mouse_down_hyperlink []HyperlinkMatch
	shell_program ?string
	template CopyTemplate
	activation_script []string
	child_exited ?ExitStatus
	keyboard_input_sent bool
	init_command_startup_marker ?string
	init_command_startup_tx []NativeHandle
	event_loop_task []NativeHandle
	path_windows bool
	cwd_history []CwdHistoryEntry
	pending_cwd_boundary ?int
	host Host
}

// Explicit clones preserve Rust's derived Clone semantics for owned payloads.
pub fn (p &ParsedAnsiText) clone() ParsedAnsiText { return ParsedAnsiText{text: p.text.clone(), foreground_spans: p.foreground_spans.clone(), background_spans: p.background_spans.clone()} }
pub fn (s &Search) clone() Search { return Search{native: s.native.clone()} }
pub fn (e &Event) clone() Event { return Event{kind: e.kind, blinking: e.blinking, targets: e.targets.clone()} }
pub fn (e &InternalEvent) clone() InternalEvent { return InternalEvent{kind: e.kind, bounds: e.bounds, scroll: e.scroll, point: e.point, selection: e.selection, position: e.position, open: e.open, hyperlinks: e.hyperlinks.clone(), keep_selection: e.keep_selection, motion: e.motion} }
pub fn (e &BackendEvent) clone() BackendEvent { return BackendEvent{kind: e.kind, generation: e.generation, text: e.text.clone(), index: e.index, exit_status: e.exit_status, formatter: e.formatter.clone()} }
