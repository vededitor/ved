// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/terminal/src/alacritty.rs.
module terminalalacritty

import sync.arc

pub struct NativeLease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct NativeHandle implements IClone {
mut:
	owner arc.Arc[NativeLease] @[required]
}

pub fn native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (handle &NativeHandle) clone() NativeHandle {
	return NativeHandle{ owner: handle.owner.clone() }
}

pub fn (handle &NativeHandle) id() u64 { return handle.owner.get().id }

pub fn (handle &NativeHandle) downgrade() arc.Weak[NativeLease] { return handle.owner.downgrade() }

pub struct Point implements Copy {
pub:
	line   int
	column int
}

pub struct AlacPoint implements Copy {
pub:
	line   int
	column int
}

pub struct Range implements Copy {
pub:
	start Point
	end   Point
}

pub struct AlacRange implements Copy {
pub:
	start AlacPoint
	end   AlacPoint
}

pub struct SelectionRange implements Copy {
pub:
	start    Point
	end      Point
	is_block bool
}

pub struct AlacSelectionRange implements Copy {
pub:
	start    AlacPoint
	end      AlacPoint
	is_block bool
}

pub enum SelectionSide {
	left
	right
}

pub enum AlacDirection {
	left
	right
}

pub enum SelectionType {
	simple
	semantic
	lines
}

pub enum AlacSelectionType {
	simple
	semantic
	lines
}

pub struct SelectionEndpoint implements Copy {
pub:
	point Point
	side  SelectionSide
}

pub struct Selection implements Copy {
pub:
	ty    SelectionType
	start SelectionEndpoint
	end   SelectionEndpoint
}

pub struct AlacSelectionEndpoint implements Copy {
pub:
	point AlacPoint
	side  AlacDirection
}

pub struct AlacSelection implements Copy {
pub mut:
	ty    AlacSelectionType
	start AlacSelectionEndpoint
	end   AlacSelectionEndpoint
}

pub enum ScrollKind {
	delta
	page_up
	page_down
	top
	bottom
}

pub enum AlacScrollKind {
	delta
	page_up
	page_down
	top
	bottom
}

pub struct Scroll implements Copy {
pub:
	kind  ScrollKind
	delta int
}

pub struct AlacScroll implements Copy {
pub:
	kind  AlacScrollKind
	delta int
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

pub enum AlacViMotion {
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

pub enum SettingsCursorShape {
	block
	underline
	bar
	hollow
}

pub enum AlacCursorShape {
	block
	underline
	beam
	hollow_block
	hidden
}

pub enum CursorShape {
	block
	underline
	bar
	hollow_block
	hidden
}

pub struct CursorStyle implements Copy {
pub:
	shape    AlacCursorShape
	blinking bool
}

pub struct RenderableCursor implements Copy {
pub:
	shape AlacCursorShape
	point AlacPoint
}

pub struct Cursor implements Copy {
pub:
	shape CursorShape
	point Point
}

pub struct Rgb implements Copy {
pub:
	r u8
	g u8
	b u8
}

pub enum ColorKind {
	named
	indexed
	rgb
}

pub struct Color implements Copy {
pub:
	kind  ColorKind
	index u32
	rgb   Rgb
}

pub struct TerminalBounds implements Copy {
pub:
	line_count   u64
	column_count u64
	cell_width   f32
	line_height  f32
}

pub struct WindowSize implements Copy {
pub:
	num_lines   u16
	num_cols    u16
	cell_width  u16
	cell_height u16
}

pub enum AlternateScroll {
	on
	off
}

pub enum Osc52 {
	disabled
	only_copy
	only_paste
	copy_paste
}

pub struct TermConfig implements IClone {
pub mut:
	scrolling_history     u64
	default_cursor_style  CursorStyle
	semantic_escape_chars string
	osc52                 Osc52
	native_defaults       []NativeHandle
}

pub struct Shell {
pub:
	program string
	args    []string
}

pub struct EnvironmentVariable {
pub:
	key   string
	value string
}

pub struct PtyOptions {
pub:
	shell             []Shell
	working_directory ?string
	drain_on_exit     bool
	env               map[string]string
	child_signal_mask []NativeHandle
	escape_args       bool
}

pub struct Pty {
pub:
	native         NativeHandle @[required]
	raw_fd         i32
	child_id       u32
	watcher_handle u64
	watcher_pid    ?u32
}

pub struct ProcessIdGetter implements Copy {
pub:
	descriptor i32
	child_id   u32
}

pub enum EventKind {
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

pub struct ClipboardFormat {
pub:
	format fn (string) string @[required]
}

pub struct ColorFormat {
pub:
	format fn (Rgb) string @[required]
}

pub struct AlacSizeFormat {
pub:
	format fn (WindowSize) string @[required]
}

pub struct SizeFormat {
pub:
	native AlacSizeFormat
}

pub struct ExitStatus implements Copy {
pub:
	code   ?int
	signal ?int
}

pub struct AlacEvent {
pub:
	kind             EventKind
	text             string
	clipboard_type   int
	index            int
	clipboard_format []ClipboardFormat
	color_format     []ColorFormat
	size_format      []AlacSizeFormat
	status           ExitStatus
}

pub struct TerminalBackendEvent {
pub:
	kind             EventKind
	text             string
	index            int
	clipboard_format []ClipboardFormat
	color_format     []ColorFormat
	size_format      []arc.Arc[SizeFormat]
	status           ExitStatus
}

pub struct PtyEvent {
pub:
	event      TerminalBackendEvent
	generation u64
}

pub struct EventSender implements IClone {
pub:
	send fn (PtyEvent) ! @[required]
}

pub struct ZedListener implements IClone {
pub:
	sender     EventSender
	generation u64
}

pub enum PtyMessageKind {
	input
	resize
	shutdown
}

pub struct PtyMessage {
pub:
	kind        PtyMessageKind
	bytes       []u8
	window_size WindowSize
}

pub struct PtySender {
pub:
	notifier NativeHandle @[required]
	api      NativeApi
}

pub struct EventLoop {
pub:
	native NativeHandle @[required]
}

pub const cell_inverse = u32(1) << 0
pub const cell_wide_char_spacer = u32(1) << 1
pub const cell_dim = u32(1) << 2
pub const cell_underline = u32(1) << 3
pub const cell_double_underline = u32(1) << 4
pub const cell_undercurl = u32(1) << 5
pub const cell_dotted_underline = u32(1) << 6
pub const cell_dashed_underline = u32(1) << 7
pub const cell_strikeout = u32(1) << 8
pub const cell_bold = u32(1) << 9
pub const cell_italic = u32(1) << 10
pub const cell_wrapline = u32(1) << 11
pub const cell_all_underlines = cell_underline | cell_double_underline | cell_undercurl | cell_dotted_underline | cell_dashed_underline

pub struct AlacHyperlinkData {
pub:
	id     string
	uri    string
	native []NativeHandle
}

pub struct AlacHyperlink implements IClone {
pub:
	data arc.Arc[AlacHyperlinkData] @[required]
}

pub fn (link &AlacHyperlink) clone() AlacHyperlink {
	return AlacHyperlink{ data: link.data.clone() }
}

pub enum HyperlinkKind {
	native
	owned
}

pub struct OwnedHyperlink {
pub:
	id  []arc.Arc[string]
	uri arc.Arc[string] @[required]
}

pub struct Hyperlink implements IClone {
	kind   HyperlinkKind
	native []AlacHyperlink
	owned  []OwnedHyperlink
}

pub fn (link &Hyperlink) clone() Hyperlink {
	if link.kind == .native { return Hyperlink{ kind: .native, native: [link.native[0].clone()] } }
	mut ids := []arc.Arc[string]{}
	if link.owned[0].id.len > 0 { ids << link.owned[0].id[0].clone() }
	return Hyperlink{ kind: .owned, owned: [OwnedHyperlink{ id: ids, uri: link.owned[0].uri.clone() }] }
}

pub struct HyperlinkStringBorrow['a] implements Owned, Drop {
	source &'a Hyperlink
mut:
	slots []&'a string
}

pub fn (view &HyperlinkStringBorrow['a]) value['a]() &'a string { return view.slots[0] }

fn (mut view HyperlinkStringBorrow['a]) drop['a]() { view.slots = []&'a string{} }

pub struct CellExtra {
pub:
	zerowidth_present bool
	zerowidth         []rune
	hyperlinks        []AlacHyperlink
}

pub struct AlacCell implements IClone {
pub:
	c     rune = ` `
	fg    Color
	bg    Color
	extra []arc.Arc[CellExtra]
	flags u32
}

pub fn (cell &AlacCell) clone() AlacCell {
	mut extra := []arc.Arc[CellExtra]{}
	if cell.extra.len > 0 { extra << cell.extra[0].clone() }
	return AlacCell{ c: cell.c, fg: cell.fg, bg: cell.bg, flags: cell.flags, extra: extra }
}

pub struct Cell implements IClone {
pub:
	cell AlacCell
}

pub struct ZeroWidthBorrow['a] implements Owned, Drop {
	source &'a Cell
mut:
	slots []&'a []rune
}

pub fn (view &ZeroWidthBorrow['a]) values['a]() &'a []rune { return view.slots[0] }

fn (mut view ZeroWidthBorrow['a]) drop['a]() { view.slots = []&'a []rune{} }

pub struct IndexedCell implements IClone {
pub:
	point Point
	cell  Cell
}

pub struct AlacIndexedCell implements IClone {
pub:
	point AlacPoint
	cell  AlacCell
}

pub struct Row implements IClone {
pub mut:
	cells []AlacCell
}

pub struct Grid {
pub mut:
	rows           []Row
	topmost        int
	columns        int
	screen_lines   int
	total_lines    u64
	display_offset u64
	cursor         AlacPoint
}

pub enum GridLinesChange {
	unchanged
	changed
}

pub struct HoveredWord implements IClone {
pub mut:
	word       string
	word_match Range
	hyperlink  []Hyperlink
}

pub struct Content {
pub:
	cells               []IndexedCell
	mode                u64
	total_lines         u64
	display_offset      u64
	columns             int
	screen_lines        int
	selection_text      ?string
	selection           []SelectionRange
	cursor              Cursor
	cursor_char         rune
	terminal_bounds     TerminalBounds
	last_hovered_word   []HoveredWord
	grid_lines_change   GridLinesChange
	scrolled_to_top     bool
	scrolled_to_bottom  bool
	bottom_row_occupied bool
}

pub struct RenderableContent {
pub mut:
	cells          []AlacIndexedCell
	mode           u64
	selection      []AlacSelectionRange
	cursor         RenderableCursor
	display_offset u64
}

pub struct Term {
pub mut:
	native         []NativeHandle
	grid           Grid
	selection      []AlacSelection
	rendering      RenderableContent
	cursor_style   CursorStyle
	colors         map[int]Rgb
	mode           u64
	history_size   u64
	vi_mode_cursor AlacPoint
}

struct TermState {
mut:
	value shared Term
}

pub struct TermLock implements IClone {
	state arc.Arc[TermState] @[required]
}

pub fn (term &TermLock) clone() TermLock { return TermLock{ state: term.state.clone() } }

pub struct RenderableCells['a] implements Owned, Drop {
	source &'a Term
mut:
	slots    []&'a []AlacIndexedCell
	position int
}

fn (mut cells RenderableCells['a]) drop['a]() { cells.slots = []&'a []AlacIndexedCell{} }

/// Feeds output that doesn't come through the PTY event loop into a terminal.
pub struct OutputParser {
	native NativeHandle @[required]
	api    NativeApi
}

pub struct AlacrittySearch {
pub:
	native NativeHandle @[required]
}

pub struct Search {
	search AlacrittySearch @[required]
}

pub struct RegexSearches {
pub:
	native NativeHandle @[required]
}

pub enum PathStyle {
	posix
	windows
}

pub struct HyperlinkMatch {
pub:
	range     Range
	hyperlink Hyperlink
}

// These scoped callbacks expose the imported FairMutex read/update operations
// without allowing the locked terminal reference to escape the lock lifetime.
pub fn (term &TermLock) read(action fn (&Term)) {
	state := term.state.get()
	rlock state.value {
		action(&state.value)
	}
}

pub fn (term &TermLock) update(action fn (mut Term)) {
	state := term.state.get()
	lock state.value {
		action(mut state.value)
	}
}
