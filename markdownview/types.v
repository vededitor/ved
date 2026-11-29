// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/markdown/src/markdown.rs; see docs/markdown_upstream.json.
module markdownview

pub const mermaid_max_zoom = f64(2)
pub const mermaid_zoom_snap_tolerance = f64(0.05)
pub const mermaid_zoom_debounce_ms = i64(300)

pub struct SourceRange {
pub:
	start int
	end   int
}

pub fn (r SourceRange) contains(i int) bool { return r.start <= i && i < r.end }

pub fn (r SourceRange) len() int { return int_max(0, r.end - r.start) }

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn minf(a f64, b f64) f64 { return if a < b { a } else { b } }

fn maxf(a f64, b f64) f64 { return if a > b { a } else { b } }

fn absf(a f64) f64 { return if a < 0 { -a } else { a } }

fn clampf(a f64, lo f64, hi f64) f64 { return minf(maxf(a, lo), hi) }

pub struct Point {
pub:
	x f64
	y f64
}

pub struct Size {
pub:
	width  f64
	height f64
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub fn (b Bounds) right() f64 { return b.origin.x + b.size.width }

pub fn (b Bounds) bottom() f64 { return b.origin.y + b.size.height }

pub fn (b Bounds) contains(p Point) bool {
	return p.x >= b.origin.x && p.x <= b.right() && p.y >= b.origin.y && p.y <= b.bottom()
}

pub fn (b Bounds) intersect(other Bounds) Bounds {
	x := maxf(b.origin.x, other.origin.x)
	y := maxf(b.origin.y, other.origin.y)
	return Bounds{ origin: Point{x, y}, size: Size{maxf(0, minf(b.right(), other.right()) - x), maxf(0, minf(b.bottom(), other.bottom()) - y)} }
}

pub struct Color {
pub:
	h f64
	s f64
	l f64
	a f64
}

pub fn (c Color) opacity(alpha f64) Color { return Color{c.h, c.s, c.l, c.a * alpha} }

pub enum LengthUnit {
	pixels
	rem
	relative
}

pub struct Length {
pub:
	value f64
	unit  LengthUnit
}

pub fn (l Length) pixels(font f64, rem f64) f64 {
	return match l.unit {
		.pixels { l.value }
		.rem { l.value * rem }
		.relative { l.value * font }
	}
}

pub enum TextAlign {
	left
	center
	right
}

pub enum Alignment {
	none
	left
	center
	right
}

pub enum BlockQuoteKind {
	note
	tip
	important
	warning
	caution
}

pub struct BlockQuoteKindColors {
pub:
	note      Color
	tip       Color
	important Color
	warning   Color
	caution   Color
}

pub fn (c BlockQuoteKindColors) for_kind(kind ?BlockQuoteKind, default_color Color) Color {
	k := kind or { return default_color }
	return match k {
		.note { c.note }
		.tip { c.tip }
		.important { c.important }
		.warning { c.warning }
		.caution { c.caution }
	}
}

pub struct Underline {
pub:
	color     ?Color
	thickness f64 = 1
}

pub struct Strikethrough {
pub:
	thickness f64 = 1
	color     ?Color
}

pub struct TextStyle implements IClone {
pub mut:
	font_family      string
	font_fallbacks   ?[]string
	font_features    []string
	font_size        Length = Length{ value: 16 }
	font_weight      int    = 400
	italic           bool
	line_height      Length = Length{ value: 1.3, unit: .relative }
	color            Color
	background_color ?Color
	underline        ?Underline
	strikethrough    ?Strikethrough
	text_align       TextAlign
}

pub struct TextStyleRefinement implements IClone {
pub mut:
	font_family      ?string
	font_fallbacks   ?[]string
	font_features    ?[]string
	font_size        ?Length
	font_weight      ?int
	italic           ?bool
	line_height      ?Length
	color            ?Color
	background_color ?Color
	underline        ?Underline
	strikethrough    ?Strikethrough
	text_align       ?TextAlign
}

pub fn (mut t TextStyle) refine(r TextStyleRefinement) {
	if v := r.font_family { t.font_family = v.clone() }
	if v := r.font_fallbacks { t.font_fallbacks = v.clone() }
	if v := r.font_features { t.font_features = v.clone() }
	if v := r.font_size { t.font_size = v }
	if v := r.font_weight { t.font_weight = v }
	if v := r.italic { t.italic = v }
	if v := r.line_height { t.line_height = v }
	if v := r.color { t.color = v }
	if v := r.background_color { t.background_color = v }
	if v := r.underline { t.underline = v }
	if v := r.strikethrough { t.strikethrough = v }
	if v := r.text_align { t.text_align = v }
}

// Properties preserve the native GPUI builder operations without inventing layout sizes.
// The host receives all style refinements in order and returns actual shaped geometry.
pub struct StyleRefinement implements IClone {
pub mut:
	text       TextStyleRefinement
	properties map[string]string
}

pub fn (mut s StyleRefinement) set(name string, value string) { s.properties[name] = value }

pub fn (mut s StyleRefinement) refine(other StyleRefinement) {
	for k, v in other.properties { s.properties[k] = v.clone() }
	merge_text_refinement(mut s.text, other.text)
}

fn merge_text_refinement(mut t TextStyleRefinement, r TextStyleRefinement) {
	if v := r.font_family { t.font_family = v.clone() }
	if v := r.font_fallbacks { t.font_fallbacks = v.clone() }
	if v := r.font_features { t.font_features = v.clone() }
	if v := r.font_size { t.font_size = v }
	if v := r.font_weight { t.font_weight = v }
	if v := r.italic { t.italic = v }
	if v := r.line_height { t.line_height = v }
	if v := r.color { t.color = v }
	if v := r.background_color { t.background_color = v }
	if v := r.underline { t.underline = v }
	if v := r.strikethrough { t.strikethrough = v }
	if v := r.text_align { t.text_align = v }
}

pub struct HeadingLevelStyles implements IClone {
pub mut:
	h1 ?TextStyleRefinement
	h2 ?TextStyleRefinement
	h3 ?TextStyleRefinement
	h4 ?TextStyleRefinement
	h5 ?TextStyleRefinement
	h6 ?TextStyleRefinement
}

pub enum MarkdownFont {
	agent
	editor
	preview
}

pub struct ThemeColors {
pub:
	text                           Color
	text_muted                     Color
	text_accent                    Color
	editor_foreground              Color
	editor_background              Color
	border                         Color
	border_variant                 Color
	panel_background               Color
	title_bar_background           Color
	element_selection_background   Color
	search_match_background        Color
	search_active_match_background Color
}

pub struct FontSettings implements IClone {
pub:
	family    string
	fallbacks ?[]string
	features  []string
	weight    int = 400
}

pub struct ThemeSettings implements IClone {
pub:
	buffer_font                 FontSettings
	ui_font                     FontSettings
	buffer_font_size            f64 = 14
	ui_font_size                f64 = 14
	agent_buffer_font_size      f64 = 14
	agent_ui_font_size          f64 = 14
	preview_font_size           f64 = 16
	preview_font_family         string
	preview_code_font_family    string
	agent_ui_font_family        string
	agent_buffer_font_family    string
	buffer_line_height          f64 = 1.3
	preview_heading_font_weight int = 600
}

pub struct StatusColors {
pub:
	info    Color
	success Color
	warning Color
	error   Color
}

pub struct ThemeSnapshot implements IClone {
pub:
	colors            ThemeColors
	status            StatusColors
	syntax            map[int]TextStyleRefinement
	settings          ThemeSettings
	window_text_style TextStyle
	rem_size          f64 = 16
}

pub struct MarkdownStyle implements IClone {
pub mut:
	base_text_style                   TextStyle
	container_style                   StyleRefinement
	code_block                        StyleRefinement
	code_block_overflow_x_scroll      bool
	inline_code                       TextStyleRefinement
	block_quote                       TextStyleRefinement
	link                              TextStyleRefinement
	link_callback                     u64
	rule_color                        Color
	block_quote_border_color          Color
	block_quote_kind_colors           BlockQuoteKindColors
	syntax                            map[int]TextStyleRefinement
	selection_background_color        Color
	heading                           StyleRefinement
	heading_level_styles              ?HeadingLevelStyles
	heading_border_color              ?Color
	paragraph_spacing                 f64    = 8
	paragraph_line_height             Length = Length{ value: 1.3, unit: .rem }
	list_spacing                      f64
	table_cell_padding                Point = Point{4, 2}
	height_is_multiple_of_line_height bool
	prevent_mouse_interaction         bool
	links_as_text                     bool
	table_columns_min_size            bool
	soft_break_as_hard_break          bool
	rounded_images                    bool = true
}

pub struct MarkdownOptions {
pub mut:
	parse_links_only        bool
	parse_html              bool
	render_mermaid_diagrams bool
	parse_heading_slugs     bool
	render_metadata_blocks  bool
	defer_parsing           bool
}

pub enum CodeBlockKindTag {
	fenced_lang
	fenced_src
	fenced
	indented
}

// Typed placeholders for the re-exported sibling path_range module.
pub struct LineCol {
pub:
	line u32
	col  ?u32
}

pub struct LineColRange {
pub:
	start LineCol
	end   LineCol
}

pub struct PathWithRange implements IClone {
pub:
	path  string
	range ?LineColRange
}

pub struct CodeBlockKind implements IClone {
pub:
	kind       CodeBlockKindTag
	name       string
	path_range PathWithRange
}

pub struct CodeBlockMetadata {
pub:
	content_range    SourceRange
	line_count       int
	is_fenced_closed bool
}

pub enum TagKind {
	image
	paragraph
	heading
	block_quote
	code_block
	html_block
	list
	item
	emphasis
	strong
	strikethrough
	link
	footnote_definition
	metadata_block
	table
	table_head
	table_row
	table_cell
	superscript
	subscript
	definition_list
	definition_list_title
	definition_list_definition
	unsupported
}

pub enum LinkType {
	inline
	reference
	reference_unknown
	collapsed
	collapsed_unknown
	shortcut
	shortcut_unknown
	wiki_link
	autolink
	email
	other
}

pub struct MarkdownAttribute implements IClone {
pub:
	name  string
	value ?string
}

pub struct MarkdownTag implements IClone {
pub:
	kind             TagKind
	destination      string
	title            string
	heading_id       ?string
	classes          []string
	attributes       []MarkdownAttribute
	reference_id     string
	raw_link_type    string
	wiki_has_pothole bool
	ordered          bool
	level            int = 1
	quote_kind       ?BlockQuoteKind
	code_kind        CodeBlockKind
	code_metadata    CodeBlockMetadata
	bullet_index     ?u64
	link_type        LinkType
	label            string
	alignments       []Alignment
	metadata_kind    string
}

pub enum EventKind {
	root_start
	root_end
	start
	end
	text
	substituted_text
	code
	substituted_code
	html
	inline_html
	rule
	soft_break
	hard_break
	task_list_marker
	footnote_reference
}

pub struct MarkdownEvent implements IClone {
pub:
	range            SourceRange
	kind             EventKind
	tag              MarkdownTag
	text             string
	root_block_index int
	checked          bool
}

pub struct Language implements IClone {
pub:
	id   u64
	name string
	// A supplied classifier table preserves the language scope's character categories.
	word_characters     string
	classifier_callback u64
}

pub struct HighlightRun {
pub:
	range        SourceRange
	highlight_id int
}

pub struct ResolvedHighlights implements IClone {
pub:
	sources []u64
	runs    []HighlightRun
	current bool = true
}

pub struct MetadataRow {
pub:
	key   SourceRange
	value SourceRange
}

pub struct ParsedMetadataBlock implements IClone {
pub:
	content_range SourceRange
	rows          ?[]MetadataRow
}

pub struct MermaidDiagram implements IClone {
pub:
	contents      string
	content_range SourceRange
}

pub struct HtmlNode implements IClone {
pub:
	source_range SourceRange
	tag          string
	text         string
	attributes   map[string]string
	children     []HtmlNode
}

pub struct ParsedHtmlBlock implements IClone {
pub:
	native_id u64
	children  []HtmlNode
}

pub struct ParsedMarkdown implements IClone {
pub mut:
	source_text                  string
	event_stream                 []MarkdownEvent
	languages_by_name            map[string]Language
	languages_by_path            map[string]Language
	root_starts                  []int
	html_blocks                  map[int]ParsedHtmlBlock
	metadata_blocks              map[int]ParsedMetadataBlock
	mermaid_diagrams             map[int]MermaidDiagram
	heading_slugs                map[string]int
	footnote_definitions         map[string]int
	link_definition_spans        []SourceRange
	fallback_code_block_language ?Language
	code_block_highlights        map[int]ResolvedHighlights
}

pub struct ParserOutput implements IClone {
pub:
	events                  []MarkdownEvent
	language_names          []string
	language_paths          []string
	root_block_starts       []int
	html_blocks             map[int]ParsedHtmlBlock
	metadata_blocks         map[int]ParsedMetadataBlock
	heading_slugs           map[string]int
	footnote_definitions    map[string]int
	link_definition_spans   []SourceRange
	has_untagged_code_block bool
	// Supplied by sibling mermaid::extract_mermaid_diagrams, when requested.
	mermaid_diagrams            map[int]MermaidDiagram
	mermaid_extraction_complete bool
}

pub struct ImageSource implements IClone {
pub:
	kind     string
	resource string
	bytes    []u8
}

pub struct TextRun implements IClone {
pub mut:
	len   int
	style TextStyle
}

pub struct SourceMapping {
pub:
	rendered_index int
	source_index   int
}

pub struct ColoredRange {
pub:
	range SourceRange
	color Color
}

pub struct RenderedLink implements IClone {
pub:
	source_range    SourceRange
	destination_url string
}

pub struct RenderedImageLink implements IClone {
pub:
	bounds_cell     u64
	destination_url string
}

pub struct RenderedFootnoteRef implements IClone {
pub:
	source_range SourceRange
	label        string
}

pub enum NodeKind {
	div
	stateful
	text
	image
	label
	icon
	checkbox
	button
	line
	source_anchor
	mermaid
	html
	flex_break
}

pub enum CallbackKind {
	none
	open_url
	capture_context
	checkbox_toggle
	wrap_code
	copy_code
	mermaid_zoom
	custom
}

pub struct ElementAction implements IClone {
pub:
	kind         CallbackKind
	markdown     Markdown
	callback     u64
	source_range SourceRange
	text         string
	id           int
	checked      bool
}

pub struct Node implements IClone {
pub mut:
	kind              NodeKind
	id                string
	style             StyleRefinement
	text              string
	children          []Node
	image             ?ImageSource
	image_bounds_cell u64
	scroll_handle     ?u64
	fallback          ?ImageFallback
	line_index        int = -1
	actions           []ElementAction
}

pub struct ImageFallback implements IClone {
pub:
	destination_url         string
	alt_text                ?string
	open_image_url_on_click bool
}

pub struct AnyDiv implements IClone {
pub mut:
	node     Node
	stateful bool
}

pub fn (d AnyDiv) into_any_element() Node { return d.node.clone() }

pub fn div_from(node Node) AnyDiv { return AnyDiv{ node: node } }

pub fn stateful_div_from(node Node) AnyDiv { return AnyDiv{ node: node, stateful: true } }

pub fn (mut d AnyDiv) style() &StyleRefinement { return &d.node.style }

pub fn (mut d AnyDiv) extend(elements []Node) {
	for e in elements { d.node.children << e.clone() }
}

pub enum CopyButtonVisibility {
	hidden
	always_visible
	visible_on_hover
}

pub enum WrapButtonVisibility {
	hidden
	always_visible
	visible_on_hover
}

pub struct CodeBlockRenderer {
pub:
	custom                 bool
	render_callback        u64
	transform_callback     u64
	copy_button_visibility CopyButtonVisibility = .visible_on_hover
	wrap_button_visibility WrapButtonVisibility = .hidden
	border                 bool
}

pub struct AutoscrollBehavior {
pub:
	controlled    bool
	scroll_handle u64
}

// Stable IDs refer to canonical state in one owned runtime. Retain/release are explicit.
pub struct Markdown {
pub:
	id         u64
	generation u64
}

pub struct ScrollState {
pub mut:
	bounds     Bounds
	offset     Point
	max_offset Point
}

pub struct MermaidViewState {
pub mut:
	showing_code  bool
	zoom          f64 = 1
	zoomed_to_fit bool
	scroll_handle u64
	debounce_task ?u64
}

pub fn (v MermaidViewState) container_width(rt &MarkdownRuntime) ?f64 {
	s := rt.scroll_state(v.scroll_handle) or { return none }
	if s.bounds.size.width > 0 { return s.bounds.size.width }
	return none
}

pub fn mermaid_view_state_default(mut rt MarkdownRuntime) MermaidViewState {
	return MermaidViewState{ scroll_handle: rt.new_scroll_handle() }
}

pub enum SelectMode {
	character
	word
	line
	all
}

pub struct Selection {
pub mut:
	start          int
	end            int
	reversed       bool
	pending        bool
	mode           SelectMode
	original_range SourceRange
}

pub struct MermaidRaster implements IClone {
pub:
	contents     string
	natural_size ?Size
	image        ?ImageSource
	pending      bool
	generation   u64
}

pub struct MarkdownState implements IClone {
pub mut:
	handle                         Markdown
	strong_count                   int  = 1
	alive                          bool = true
	source                         string
	selection                      Selection
	pressed_link                   ?RenderedLink
	pressed_footnote_ref           ?RenderedFootnoteRef
	autoscroll_request             ?int
	pending_heading_scroll         ?string
	pending_autoscroll             ?int
	active_root_block              ?int
	parsed_markdown                ParsedMarkdown
	images_by_source_offset        map[int]ImageSource
	should_reparse                 bool
	pending_parse                  ?u64
	focus_handle                   u64
	language_registry              ?u64
	fallback_code_block_language   ?string
	options                        MarkdownOptions
	mermaid_state                  map[string]MermaidRaster
	mermaid_theme_subscription     bool
	mermaid_views                  map[int]MermaidViewState
	copied_code_blocks             map[string]bool
	wrapped_code_blocks            map[int]bool
	code_block_scroll_handles      map[int]u64
	context_menu_link              ?string
	context_menu_selected_text     ?string
	context_menu_selected_markdown ?string
	search_highlights              []SourceRange
	active_search_highlight        ?int
	read_without_view              bool
	last_parse_error               ?string
}
