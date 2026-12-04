// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/editor/src/jsx_tag_auto_close.rs.
module jsxautoclose

import sync.arc

pub const ts_node_tag_name_child_index = 0
pub const already_closed_parent_element_walk_back_limit = 2

pub struct Range {
pub:
	start int
	end   int
}

pub enum Bias {
	left
	right
}

pub struct Anchor {
pub:
	buffer_id int = -1
	offset    int
	bias      Bias = .right
}

pub struct Selection {
pub:
	id   u64
	head Anchor
	tail Anchor
	goal int
}

pub struct JsxTagCompletionState {
pub:
	edit_index    int
	open_tag_range Range
}

pub struct JsxTagAutoCloseConfig implements IClone {
pub:
	open_tag_node_name           string
	close_tag_node_name          string
	jsx_element_node_name        string
	tag_name_node_name           string
	tag_name_node_name_alternates []string
	erroneous_close_tag_node_name ?string
}

// Native tree-sitter boundary. Node identity is an index within its owned
// snapshot; borrowed nodes cannot escape the snapshot lifetime.
pub struct Node implements IClone {
pub:
	kind         string
	grammar_name string
	range        Range
	parent       int = -1
	children     []int
	named        bool = true
	is_error     bool
}

pub struct SyntaxLayer {
pub:
	range Range
	root  int
}

pub struct LanguageRegion implements IClone {
pub:
	range    Range
	id       int
	config   ?JsxTagAutoCloseConfig
	enabled  bool
}

pub struct BufferSnapshot implements IClone {
pub:
	text      string
	nodes     []Node
	layers    []SyntaxLayer
	languages []LanguageRegion
}

// Vector clock adapter for clock::Global, preserving causal edit checks.
pub struct Version implements IClone {
pub:
	clocks map[int]u64
}

pub struct RecordedEdit implements IClone {
pub:
	version Version
	new     Range
	anchors Range
}

pub struct BufferIdentity {
pub:
	id int
}

pub struct Buffer {
pub:
	identity    arc.Arc[BufferIdentity]
	multi_start int
pub mut:
	snapshot    BufferSnapshot
	version     Version
	edits       []RecordedEdit
}

pub struct TextEdit implements IClone {
pub:
	range Range
	text  string
	bias  Bias = .right
}

pub struct Editor {
pub mut:
	buffers            []Buffer
	enabled_buffers    map[int]bool
	selections         []Selection
	logs               []string
	selection_updates  int
	no_scroll          bool
	completions        bool = true
}

pub enum ParseStatus {
	parsing
	idle
}

pub enum TaskStage {
	awaiting_first
	awaiting_idle
	ready
	cancelled
}

// The host connects the parse-status watch channel to receive_parse_status.
// Its Arc keeps the buffer identity alive while the continuation is pending.
pub struct AutoCloseTask {
pub:
	buffer         arc.Arc[BufferIdentity]
	config         JsxTagAutoCloseConfig
	edited_ranges  []Range
	initial_version Version
pub mut:
	stage          TaskStage
}

// The background computation owns a frozen snapshot and all captured inputs.
pub struct ComputeTask {
pub:
	buffer          arc.Arc[BufferIdentity]
	config          JsxTagAutoCloseConfig
	edited_ranges   []Range
	initial_version Version
	snapshot        BufferSnapshot
	state           []JsxTagCompletionState
}

pub struct PendingEdits {
pub:
	buffer          arc.Arc[BufferIdentity]
	initial_version Version
	edits           []TextEdit
}

struct EditContext {
	buffer_index int
mut:
	config JsxTagAutoCloseConfig
	edits  []Range
}

