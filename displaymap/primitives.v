// SPDX-License-Identifier: GPL-3.0-or-later
module displaymap

pub enum Bias {
	left
	right
}

pub struct Point {
pub mut:
	row    int
	column int
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct OffsetRange {
pub:
	start int
	end   int
}

pub struct RowRange {
pub:
	start int
	end   int
}

pub struct DisplayPoint {
pub mut:
	row_value    int
	column_value int
}

pub struct DisplayRow {
pub:
	value int
}

pub struct DisplayRange {
pub:
	start DisplayPoint
	end   DisplayPoint
}

pub struct Anchor {
pub:
	offset    int
	buffer_id u64
	valid     bool = true
	bias      Bias
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct MultiBufferOffset {
pub:
	value int
}

pub struct MultiBufferOffsetUtf16 {
pub:
	value int
}

pub struct NavigationOverlayKey {
pub:
	value u64
}

// A process-unique type token comes from the host TypeId registry.
pub fn navigation_overlay_unique(type_id u64) NavigationOverlayKey {
	return NavigationOverlayKey{ value: type_id }
}

pub enum HighlightKind {
	colorize_bracket
	semantic_token
	buffer_search_highlights
	console_ansi_highlight
	debug_stack_frame_line
	document_highlight_read
	document_highlight_write
	edit_prediction_highlight
	editor
	highlight_on_yank
	highlights_tree_view
	hover_state
	hovered_link_state
	inline_assist
	input_composition
	matching_bracket
	navigation_overlay
	pending_input
	picker_preview
	project_search_view
	rename
	search_within_range
	selected_text_highlight
	syntax_tree_view
	vim_exchange
}

pub struct HighlightKey {
pub:
	kind  HighlightKind
	index u64
}

pub interface ToDisplayPoint {
	to_display_point(snapshot &DisplaySnapshot) DisplayPoint
}

pub struct Color {
pub:
	r f32
	g f32
	b f32
	a f32 = 1
}

pub struct UnderlineStyle {
pub:
	color     ?Color
	thickness f32 = 1
	wavy      bool
}

pub struct HighlightStyle {
pub:
	color            ?Color
	background_color ?Color
	underline        ?UnderlineStyle
	fade_out         ?f32
	font_weight      ?int
	font_style       ?int
	strikethrough    ?bool
}

pub struct StatusColors {
pub:
	error           Color
	warning         Color
	info            Color
	hint            Color
	ignored         Color
	hint_background Color
}

pub struct EditPredictionStyles {
pub:
	insertion  HighlightStyle
	whitespace HighlightStyle
}

pub struct HighlightStyles {
pub:
	inlay_hint      ?HighlightStyle
	edit_prediction ?EditPredictionStyles
}

pub struct EditorStyle implements IClone {
pub:
	syntax                 map[int]HighlightStyle
	status                 StatusColors
	background             Color
	show_underlines        bool = true
	unnecessary_code_fade  f32
	text                   HighlightStyle
	font_size              f32 = 14
	inlay_hints_style      HighlightStyle
	edit_prediction_styles EditPredictionStyles
}

pub enum Severity {
	off
	error
	warning
	information
	hint
	unknown
}

pub struct HighlightStyleId {
pub:
	value int
}

pub struct HighlightStyleInterner implements IClone {
pub mut:
	styles []HighlightStyle
}

pub struct SemanticTokenHighlight implements IClone {
pub:
	range           AnchorRange
	style           HighlightStyleId
	token_type      string
	token_modifiers u32
	server_id       u64
	precedence      u32
}

pub struct SemanticHighlightSet implements IClone {
pub:
	buffer_id u64
	tokens    []SemanticTokenHighlight
	styles    HighlightStyleInterner
}

pub struct InlayHighlight {
pub:
	inlay u64
	range OffsetRange
}

pub struct InlayHighlightEntry {
pub:
	key       HighlightKey
	style     HighlightStyle
	highlight InlayHighlight
}

pub struct FoldPlaceholder implements IClone {
pub:
	collapsed_text  []string
	constrain_width bool = true
	merge_adjacent  bool
	type_tag        u64
	renderer        []NativeHandle
}

pub enum CreaseKind {
	inline
	block
}

pub struct Crease implements IClone {
pub:
	id             u64
	kind           CreaseKind
	range          AnchorRange
	placeholder    FoldPlaceholder
	block_height   int
	block_style    string
	block_priority int
	render_block   []NativeHandle
	render_toggle  []NativeHandle
	render_trailer []NativeHandle
	metadata       map[string]string
}

pub struct PointCrease implements IClone {
pub:
	range  PointRange
	crease Crease
}

pub struct Fold implements IClone {
pub:
	id          u64
	range       AnchorRange
	placeholder FoldPlaceholder
}

pub struct Inlay implements IClone {
pub:
	id             u64
	position       Anchor
	text           string
	rendered_range OffsetRange
}

pub enum Placement {
	above
	below
	near
	replace
}

// A consuming insertion boundary needs an explicit owner for its nested
// renderer leases; a raw array parameter is not sufficient on the pinned V.
pub struct BlockBatch implements Owned {
pub:
	values []BlockProperties
}

pub struct BlockProperties implements IClone {
pub:
	id        u64
	placement Placement
	range     AnchorRange
	height    ?int
	style     string
	priority  int
	renderer  []NativeHandle
}

pub struct Block implements IClone {
pub:
	properties           BlockProperties
	row                  int
	folded_buffer_header bool
}

pub struct LspFoldingRange implements IClone {
pub:
	range          AnchorRange
	collapsed_text []string
}

pub struct RemovedCrease {
pub:
	id    u64
	range AnchorRange
}

pub struct Edit {
pub:
	old PointRange
	new PointRange
}

pub struct CompanionExcerptPatch implements IClone {
pub:
	patch                []Edit
	edited_range         PointRange
	source_excerpt_range PointRange
	target_excerpt_range PointRange
}

pub struct Companion implements IClone {
pub:
	rhs_display_map_id u64
pub mut:
	rhs_custom_block_to_balancing_block map[u64]u64
	lhs_custom_block_to_balancing_block map[u64]u64
}

pub struct CompanionBinding implements IClone {
pub:
	target   WeakHandle
	resource NativeHandle
pub mut:
	state Companion
}

pub struct RowInfo {
pub:
	buffer_row   ?int
	buffer_id    u64
	soft_wrapped bool
}

pub struct LineIndent {
pub:
	raw_len int
	blank   bool
}

pub struct LanguageRow implements IClone {
pub:
	row                 int
	closing_brackets    []string
	scope               string
	syntax_ancestor_end ?int
	tree_sitter         bool = true
}

pub struct BufferSnapshot implements IClone {
pub:
	text                 string
	singleton            bool
	singleton_tab_size   int = 4
	default_tab_size     int = 4
	language_rows        []LanguageRow
	companion_buffer_ids map[u64]u64
	excerpts             []AnchorRange
}
