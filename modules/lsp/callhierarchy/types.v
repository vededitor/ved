// SPDX-License-Identifier: GPL-3.0-or-later
// crates/call_hierarchy/src/call_hierarchy.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module callhierarchy

import sync.arc

pub enum CallHierarchyMode {
	incoming
	outgoing
}

pub fn (mode CallHierarchyMode) opposite() CallHierarchyMode {
	return if mode == .incoming { .outgoing } else { .incoming }
}

pub enum FetchState {
	loading
	no_symbol
	loaded
}

pub struct ByteRange {
pub:
	start int
	end   int
}

pub struct Point {
pub:
	row    int
	column int
}

pub struct ScrollPosition {
pub:
	x f64
	y f64
}

pub struct File implements IClone {
pub:
	full_path       string
	absolute_path   string
	visible_project bool
	local           bool
}

pub struct Buffer implements IClone {
pub:
	remote_id   u64
	text        string
	files       []File
	language    string
	lsp_adapter string
}

pub fn buffer(value Buffer) arc.Arc[Buffer] { return arc.new(value) }

pub struct CallHierarchyItem implements IClone {
pub:
	buffer          arc.Arc[Buffer]
	name            string
	detail          ?string
	kind            int
	selection_range ByteRange
}

pub fn (item &'a CallHierarchyItem) buffer_text['a]() &'a string { return &item.buffer.get().text }

pub struct Location implements IClone {
pub:
	buffer arc.Arc[Buffer]
	range  ByteRange
}

pub struct RawCall implements IClone {
pub:
	item  CallHierarchyItem
	sites []Location
}

pub struct SyntaxRun implements IClone {
pub:
	range     ByteRange
	syntax_id string
}

pub struct CodeLabel implements IClone {
pub:
	text         string
	filter_range ByteRange
	runs         []SyntaxRun
}

pub struct LabelResult implements IClone {
pub:
	labels []CodeLabel
}

pub struct CallDisplay implements IClone {
pub mut:
	name            string
	detail          ?string
	path            ?string
	full_signature  string
	label_text      ?string
	separate_detail ?string
	needs_tooltip   bool
}

pub struct Call implements IClone {
pub:
	item       CallHierarchyItem
	target     Location
	site_count int
pub mut:
	labels                []arc.Arc[CodeLabel]
	label_includes_detail bool
	display               CallDisplay
}

pub struct StringMatchCandidate implements IClone {
pub:
	id   int
	text string
}

pub struct StringMatch implements IClone {
pub:
	candidate_id int
	score        f64
	positions    []int
	string       string
}

pub struct PrepareRequest implements IClone {
pub:
	buffer   arc.Arc[Buffer]
	position int
}

pub struct CallsRequest implements IClone {
pub:
	item CallHierarchyItem
	mode CallHierarchyMode
}

pub struct Symbol implements IClone {
pub:
	name           string
	lsp_kind       int
	container_name ?string
}

pub struct LabelsRequest implements IClone {
pub:
	language string
	adapter  string
	symbols  []Symbol
}

pub struct HighlightRequest implements IClone {
pub:
	language string
	source   string
	range    ByteRange
}

pub struct SearchRequest implements IClone {
pub:
	candidates    []StringMatchCandidate
	query         string
	smart_case    bool
	use_positions bool
	limit         int
	cancelled     bool
}

pub struct ShapeRequest implements IClone {
pub:
	text          string
	byte_len      int
	font          string
	font_size     f64
	color         string
	background    ?string
	underline     bool
	strikethrough bool
}

pub struct WidthRequest {
pub:
	base_pixels      f64
	viewport_pixels  f64
	configured_value f64
	configured_kind  string
}

pub struct OpenRequest implements IClone {
pub:
	buffer            arc.Arc[Buffer]
	position          Point
	secondary         bool
	focus             bool
	activate          bool
	allow_preview     bool
	navigation        bool
	center_autoscroll bool
}

pub struct Backend {
pub:
	prepare     fn (PrepareRequest) ![]CallHierarchyItem = missing_prepare
	fetch       fn (CallsRequest) ![]RawCall             = missing_fetch
	labels      fn (LabelsRequest) ![]LabelResult        = missing_labels
	highlight   fn (HighlightRequest) ![]SyntaxRun       = missing_highlight
	search      fn (SearchRequest) ![]StringMatch        = missing_search
	shape       fn (ShapeRequest) !f64                   = missing_shape
	modal_width fn (WidthRequest) !f64                   = missing_width
	open_target fn (OpenRequest) !                       = missing_open
}

fn missing_prepare(_ PrepareRequest) ![]CallHierarchyItem {
	return error('Project.prepare_call_hierarchy adapter unavailable')
}

fn missing_fetch(_ CallsRequest) ![]RawCall {
	return error('Project incoming/outgoing call hierarchy adapter unavailable')
}

fn missing_labels(_ LabelsRequest) ![]LabelResult {
	return error('LspAdapter.labels_for_symbols adapter unavailable')
}

fn missing_highlight(_ HighlightRequest) ![]SyntaxRun {
	return error('Language.highlight_text adapter unavailable')
}

fn missing_search(_ SearchRequest) ![]StringMatch {
	return error('fuzzy.match_strings adapter unavailable')
}

fn missing_shape(_ ShapeRequest) !f64 {
	return error('GPUI text_system.shape_line adapter unavailable')
}

fn missing_width(_ WidthRequest) !f64 {
	return error('Settings ModalWidthContent.to_pixels adapter unavailable')
}

fn missing_open(_ OpenRequest) ! { return error('Workspace.open_project_item adapter unavailable') }

pub fn backend(value Backend) arc.Arc[Backend] { return arc.new(value) }

pub struct CallHierarchySettings implements IClone {
pub:
	modal_max_width  f64
	modal_width_kind string
}

pub struct SettingsContent {
pub:
	call_hierarchy ?CallHierarchySettings
}

pub fn settings_from_settings(content &SettingsContent) !CallHierarchySettings {
	value := content.call_hierarchy or { return error('call_hierarchy settings required') }
	return value.clone()
}

pub struct EditorAnchor implements IClone {
pub:
	buffer arc.Arc[Buffer]
	offset int
}

pub struct Runtime {
pub mut:
	anchors               []EditorAnchor
	editor_alive          bool = true
	workspace_alive       bool = true
	view_alive            bool = true
	picker_alive          bool = true
	editor_full           bool = true
	editor_singleton      bool = true
	editor_buffer_id      u64
	scroll                ScrollPosition
	row_highlights        []ByteRange
	preview_color         string
	preview_autoscroll    bool
	autoscroll_center     bool
	notifications         int
	placeholder_refreshes int
	dismiss_events        int
	errors                []string
	workspace_errors      []string
	registrations         []string
	observing_editors     bool
	modal_toggles         int
	open_requests         []OpenRequest
	rem_size              f64    = 16
	viewport_width        f64    = 1200
	viewport_height       f64    = 800
	spacing_base04        f64    = 4
	spacing_base06        f64    = 6
	buffer_font           string = 'buffer'
	ui_font               string = 'ui'
	buffer_font_size      f64    = 14
	path_font_size        f64    = 12
	buffer_line_height    f64    = 1.3
	home                  string
	settings              CallHierarchySettings
}

pub struct CallHierarchyDelegate {
pub:
	owner arc.Arc[Backend]
pub mut:
	mode                 CallHierarchyMode
	state                FetchState
	root_items           []CallHierarchyItem
	root_stack           []CallHierarchyItem
	prev_scroll_position ?ScrollPosition
	focus                string
	queried_buffers      []arc.Arc[Buffer]
	modal_width          f64
	calls                []Call
	candidates           arc.Arc[[]StringMatchCandidate]
	matches              []StringMatch
	selection            int
	query                string
}

pub struct CallHierarchyView {
pub mut:
	delegate CallHierarchyDelegate
	mode     CallHierarchyMode
pub:
	width_rems      f64
	max_height_rems f64
	show_scrollbar  bool = true
}

pub struct Highlight implements IClone {
pub:
	range ByteRange
	kind  string
	value string
	alpha f64
}

pub struct StyledText implements IClone {
pub:
	text        string
	font        string
	color       string
	overflow    string
	highlights  []Highlight
	line_height f64
}

pub struct UiNode implements IClone {
pub:
	kind       string
	id         string
	label      string
	action     string
	properties map[string]string
	children   []UiNode
	texts      []StyledText
	selected   bool
}

pub struct CallSignatureTooltip implements IClone {
pub:
	labels          []arc.Arc[CodeLabel]
	label_text      ?string
	full_signature  string
	separate_detail ?string
	path            ?string
	max_width       f64
}

pub struct RenderedMatch implements IClone {
pub:
	node     UiNode
	tooltips []CallSignatureTooltip
}
