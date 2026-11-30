// SPDX-License-Identifier: GPL-3.0-or-later
module hoverpopover

pub const min_popover_character_width = f32(20)
pub const min_popover_line_height = f32(4)
pub const popover_right_offset = f32(8)
pub const hover_popover_gap = f32(10)
pub const debugger_hover_header_height = f32(24)

pub struct PixelPoint {
pub:
	x f32
	y f32
}

pub struct PixelSize {
pub:
	width  f32
	height f32
}

pub struct Bounds {
pub:
	origin PixelPoint
	size   PixelSize
}

pub struct DisplayPoint {
pub:
	row    int
	column int
}

pub struct RowRange {
pub:
	start int
	end   int
}

pub struct Anchor {
pub:
	offset    int
	buffer_id u64
	valid     bool = true
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct OffsetRange {
pub:
	start int
	end   int
}

pub struct InlayHighlight {
pub:
	inlay_position Anchor
	inlay_id       u64
	range          OffsetRange
}

pub enum RangeKind {
	text
	inlay
}

pub struct SymbolRange {
pub:
	kind  RangeKind
	text  AnchorRange
	inlay InlayHighlight
}

pub struct Settings {
pub:
	hover_popover_enabled      bool = true
	hover_popover_sticky       bool = true
	hover_popover_delay        u64  = 300
	hover_popover_hiding_delay u64  = 300
}

pub enum CharKind {
	whitespace
	punctuation
	word
}

pub enum Severity {
	error
	warning
	information
	hint
	other
}

pub struct Diagnostic implements IClone {
pub:
	buffer_id u64
	range     AnchorRange
	group_id  u64
	severity  Severity
	message   string
}

// MultiBuffer supplies stable anchor offsets, buffer identities, syntax spans,
// and classification facts. The host refreshes these coordinates after edits.
pub struct BufferSnapshot implements IClone {
pub:
	text                        string
	edit_count                  u64
	non_text_state_update_count u64
	syntax_ranges               []OffsetRange
	word_ranges                 []OffsetRange
	punctuation_ranges          []OffsetRange
	diagnostics                 []Diagnostic
	buffers                     []u64
}

pub struct InlayHintLabelPart implements IClone {
pub:
	value   string
	tooltip []HoverBlock
}

pub struct HoveredHintPart implements Owned {
pub:
	part  InlayHintLabelPart
	range OffsetRange
}

pub struct InlayHover implements Owned {
pub:
	range   InlayHighlight
	tooltip HoverBlock
}

pub struct HoverResult implements IClone {
pub:
	contents []HoverBlock
	range    ?AnchorRange
	language []string
}

pub struct DebuggerResponse implements Owned, IClone {
pub:
	range ?AnchorRange
	data  []u8
}

pub struct DocumentLink implements IClone {
pub:
	range   ?AnchorRange
	tooltip []string
}

pub struct FallbackHoverState {
pub:
	edit_count                  u64
	non_text_state_update_count u64
	includes_end                bool
}

pub struct InfoPopover implements Owned {
pub:
	symbol_range   SymbolRange
	parsed_content []NativeHandle
	debugger_hover []NativeHandle
	cells          PopoverCells
	anchor         ?Anchor
	subscriptions  []NativeHandle
pub mut:
	fallback_state ?FallbackHoverState
}

pub struct DiagnosticPopover implements Owned {
pub:
	local_diagnostic Diagnostic
	markdown         NativeHandle
	border_color     Color
	background_color Color
	cells            PopoverCells
	anchor           Anchor
	subscription     []NativeHandle
}

pub struct HoverState implements Owned {
pub mut:
	info_popovers          []InfoPopover
	diagnostic_popover     []DiagnosticPopover
	info_task              []PendingHover
	hint_hover_task        []PendingInlay
	hiding_delay_task      []DelayTask
	closest_mouse_distance ?f32
	stable_origin          ?PixelPoint
}

pub struct Editor implements Owned {
pub:
	owner NativeHandle
	host  Host
pub mut:
	hover_state                HoverState
	settings                   Settings
	snapshot                   BufferSnapshot
	selection_head             Anchor
	pending_rename             bool
	project                    []NativeHandle
	provider                   []NativeHandle
	language_registry          []NativeHandle
	workspace                  []NativeHandle
	open_tasks                 []PendingOpen
	theme                      Theme
	all_diagnostics_active     bool
	active_diagnostic_group_id ?u64
	highlights                 []AnchorRange
	notifications              u64
	refreshes                  u64
	sequence                   u64
	errors                     []string
}

pub struct DebuggerFacts {
pub:
	has_menu            bool
	menu_focused        bool
	content_width       ?f32
	selected_row_bounds ?Bounds
}

pub enum DebuggerAction {
	expand
	collapse
	next
	previous
}

pub enum ScrollUnit {
	pixels
	lines
	pages
}

pub struct ScrollAmount {
pub:
	value f32
	unit  ScrollUnit
}
