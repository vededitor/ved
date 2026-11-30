// SPDX-License-Identifier: GPL-3.0-or-later
module displaymap

import sync.arc

pub enum LayerKind {
	inlay
	fold
	tab
	wrap
	block
	crease
}

// Immutable sibling-map snapshots retain owned data and projection callbacks.
pub struct ProjectionCursor {
pub mut:
	index    int
	position Point
}

pub struct LayerSnapshot implements IClone {
pub:
	cursor_forward        fn (&LayerSnapshot, mut ProjectionCursor, Point, Bias) Point        = project_cursor
	cursor_isomorphic     fn (&LayerSnapshot, mut ProjectionCursor, OffsetRange) []PointRange = project_isomorphic_cursor
	kind                  LayerKind
	text                  string
	input_text            string
	forward               fn (&LayerSnapshot, Point, Bias) Point        = missing_projection
	backward              fn (&LayerSnapshot, Point, Bias) Point        = missing_projection
	clip                  fn (&LayerSnapshot, Point, Bias) Point        = missing_projection
	isomorphic            fn (&LayerSnapshot, OffsetRange) []PointRange = missing_isomorphic
	row_infos             []RowInfo
	soft_wrap_indents     map[int]int
	folds                 []Fold
	inlays                []Inlay
	blocks                []Block
	replacement_rows      []RowRange
	folded_buffers        []u64
	disabled_headers      []u64
	buffer_header_height  int
	excerpt_header_height int
	placeholder_ranges    []PointRange
	folded_inlay_ranges   []OffsetRange
	inlay_biases          map[int]Bias
	rewrapping            bool
}

pub struct Pipeline implements IClone {
pub mut:
	buffer BufferSnapshot
	inlay  LayerSnapshot
	fold   LayerSnapshot
	tab    LayerSnapshot
	wrap   LayerSnapshot
	block  LayerSnapshot
}

pub struct LayerReply implements IClone {
pub:
	companion_state []Companion
	snapshot        LayerSnapshot
	edits           []Edit
	ids             []u64
	removed         []RemovedCrease
	changed         bool
}

pub enum LayerOperation {
	create
	sync
	read
	write
	fold
	remove_folds
	unfold_intersecting
	update_widths
	splice
	insert_blocks
	resize_blocks
	replace_blocks
	remove_blocks
	disable_header
	fold_buffers
	unfold_buffers
	retain_nonreplacement
	retain_except
	defer_full_refresh
	set_font
	set_wrap_width
	set_soft_wrap_indent
	insert_creases
	remove_creases
}

pub struct LayerRequest implements IClone {
pub mut:
	display_map_id        u64
	buffer_id             u64
	kind                  LayerKind
	operation             LayerOperation
	input                 LayerSnapshot
	buffer                BufferSnapshot
	edits                 []Edit
	tab_size              int
	font                  string
	font_size             f32
	wrap_width            ?f32
	soft_wrap_indent      int
	buffer_header_height  int
	excerpt_header_height int
	creases               []Crease
	ranges                []OffsetRange
	type_tag              u64
	inclusive             bool
	ids                   []u64
	blocks                []BlockProperties
	heights               map[u64]int
	widths                map[u64]f32
	renderers             map[u64][]NativeHandle
	inlays                []Inlay
	companion             []CompanionView
}

pub struct CompanionView implements IClone {
pub:
	display_map_id u64
	target_id      u64
	snapshot       Pipeline
	edits          []Edit
	state          Companion
}

pub enum CompanionOperation {
	sync_through_wrap
	sync_blocks
	snapshot_simple
	bind
	balance_block
	fold_buffers
}

pub struct CompanionRequest implements IClone {
pub:
	target_wrap_snapshot LayerSnapshot
	target_edits         []Edit
	operation            CompanionOperation
	target               NativeHandle
	display_map_id       u64
	wrap_snapshot        LayerSnapshot
	edits                []Edit
	state                Companion
	buffer_ids           []u64
	blocks               []BlockProperties
	self_target          []WeakHandle
	companion_resource   []NativeHandle
	source_buffer        BufferSnapshot
	target_buffer        BufferSnapshot
}

pub struct CompanionReply implements IClone {
pub:
	pipeline  Pipeline
	edits     []Edit
	snapshot  []DisplaySnapshot
	block_ids []u64
	state     Companion
}

pub struct SplitRequest implements IClone {
pub:
	rhs       bool
	companion BufferSnapshot
	ours      BufferSnapshot
	bounds    PointRange
}

pub struct ChunkReplacement implements IClone {
pub:
	renderer []NativeHandle
	text     string
	has_text bool
}

pub struct Chunk implements IClone {
pub:
	text                string
	row                 int
	syntax_highlight_id ?int
	highlight_style     ?HighlightStyle
	diagnostic_severity ?Severity
	is_unnecessary      bool
	underline           bool
	is_tab              bool
	is_inlay            bool
	renderer            []NativeHandle
}

pub struct HighlightedChunk implements IClone {
pub:
	text                          string
	style                         ?HighlightStyle
	diagnostic_underline_severity ?Severity
	is_tab                        bool
	is_inlay                      bool
	replacement                   ChunkReplacement
}

pub struct ChunkRequest implements IClone {
pub:
	snapshot         Pipeline
	rows             RowRange
	range            OffsetRange
	buffer_range     bool
	tree_sitter      bool
	diagnostics      bool
	masked           bool
	styles           HighlightStyles
	text_highlights  SharedHighlights
	semantic         SharedSemantic
	inlay_highlights []InlayHighlightEntry
}

pub struct TextRun {
pub mut:
	len int
pub:
	style HighlightStyle
}

pub struct LineLayout implements IClone {
pub:
	text      string
	x_by_byte []f32
}

pub struct TextLayoutDetails implements IClone {
pub:
	editor_style EditorStyle
	rem_size     f32 = 1
	layout       fn (&string, f32, &[]TextRun) !LineLayout = missing_layout
}

pub struct StickyHeaderExcerpt implements IClone {
pub:
	excerpt_id u64
	rows       RowRange
	title      string
}

pub struct Host {
pub:
	sticky_header       fn (&LayerSnapshot, f64) ![]StickyHeaderExcerpt = missing_sticky_header
	query_crease        fn (&[]Crease, &BufferSnapshot, int) ![]Crease  = missing_query_crease
	companion_state     fn (&NativeHandle) !Companion                   = missing_companion_state
	update_companion    fn (&NativeHandle, Companion) !                 = missing_update_companion
	buffer_snapshot     fn (u64) !BufferSnapshot                        = missing_buffer
	balancing_block     fn (&BlockProperties, &BufferSnapshot, &BufferSnapshot, u64, &Companion) ![]BlockProperties = missing_balancing_block
	subscribe           fn (u64) !NativeHandle                         = missing_subscription
	consume_edits       fn (&NativeHandle) ![]Edit                     = missing_edits
	layer               fn (&LayerRequest) !LayerReply                 = missing_layer
	companion           fn (&CompanionRequest) !CompanionReply         = missing_companion
	split_patches       fn (&SplitRequest) ![]CompanionExcerptPatch    = missing_split
	map_anchor_range    fn (&BufferSnapshot, AnchorRange) ?AnchorRange = missing_anchor_range
	chunks              fn (&ChunkRequest) ![]Chunk                    = missing_chunks
	standalone_grapheme fn (&string, int, int) bool                    = missing_grapheme_boundary
	first_grapheme      fn (&string) ?string = missing_first_grapheme
	invisible           fn (rune) bool       = missing_invisible
	replacement         fn (rune) ?string    = missing_replacement
	notify              fn (u64)             = missing_notify
	observe_wrap        fn (u64, u64) !      = missing_observe
}

pub struct DisplayMap implements Owned {
pub:
	entity       NativeHandle
	buffer       NativeHandle
	subscription NativeHandle
	host         Host
pub mut:
	pipeline                  Pipeline
	creases                   []Crease
	text_highlights           SharedHighlights
	semantic_token_highlights SharedSemantic
	inlay_highlights          []InlayHighlightEntry
	fold_placeholder          FoldPlaceholder
	diagnostics_max_severity  Severity
	clip_at_line_ends         bool
	masked                    bool
	companion_bindings        []CompanionBinding
	lsp_folding_crease_ids    map[u64][]u64
}

pub struct DisplaySnapshot implements IClone {
	snapshot_id u64 = next_snapshot_id()
pub:
	display_map_id             u64
	companion_display_snapshot []arc.Arc[DisplaySnapshot]
	pipeline                   Pipeline
	crease_snapshot            []Crease
	text_highlights            SharedHighlights
	inlay_highlights           []InlayHighlightEntry
	semantic_token_highlights  SharedSemantic
	clip_at_line_ends          bool
	masked                     bool
	diagnostics_max_severity   Severity
	fold_placeholder           FoldPlaceholder
	use_lsp_folding_ranges     bool
	host                       Host
}

pub struct DisplayPointConverter {
pub mut:
	display_map_id u64
	snapshot_id    u64
	inlay_cursor   ProjectionCursor
	fold_cursor    ProjectionCursor
	tab_cursor     ProjectionCursor
	wrap_cursor    ProjectionCursor
	block_cursor   ProjectionCursor
	prev_end       ?int
	reset_count    int
}
