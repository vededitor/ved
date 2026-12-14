// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/editor/src/emmet_ext.rs.
module emmetext

import sync.arc

pub const preview_debounce_ms = i64(150)
pub const max_history_entries = 20
const element_node_kinds = ['element', 'jsx_element', 'jsx_self_closing_element', 'script_element', 'style_element']
const tag_node_kinds = ['start_tag', 'end_tag', 'self_closing_tag', 'jsx_opening_element', 'jsx_closing_element']
const stylesheet_language_ids = ['css', 'sass', 'scss', 'less', 'sss', 'stylus']

pub struct Range {
pub:
	start int
	end   int
}

pub struct Point {
pub:
	row    int
	column int
}

pub struct WrapFilters {
pub mut:
	trim    bool
	comment bool
	bem     bool
}

pub struct ParsedAbbreviation {
pub:
	text    string
	filters WrapFilters
}

pub struct Language {
pub:
	name string
}

pub struct LanguageAdapter {
pub:
	name        string
	language_id string
}

pub struct BufferIdentity {
pub:
	id int
}

// Shared native buffer identity is retained by Arc across task boundaries.
pub struct BufferContext {
pub:
	buffer            arc.Arc[BufferIdentity]
	range             Range
	language          string
	server_id         ?int
	adapter_available bool
	language_id       string
	hard_tabs         bool
	tab_size          int = 4
}

pub struct Project {
pub:
	available    bool
	server_names []string
	buffers      []BufferContext
	adapters     []LanguageAdapter
}

pub struct SyntaxNode {
pub:
	kind  string
	range Range
}

pub struct LanguageRegion {
pub:
	range Range
	name  string
}

pub struct Snapshot {
pub:
	text             string
	nodes            []SyntaxNode
	language_regions []LanguageRegion
}

pub struct Snippet {
pub:
	text     string
	tabstops []Range
}

pub type SnippetParser = fn (text &string) ?Snippet

// The sibling snippet parser must be installed by the native editor host.
// None is the parse-failure branch already handled by the translated source.
fn missing_snippet_parser(text &string) ?Snippet { return none }

pub enum PreviewKind {
	text
	error
}

pub struct Preview {
pub:
	kind    PreviewKind
	message string
}

pub struct InlineInput {
pub:
	has_confirm_task bool = true
	prompt           string
	position         int
	preview_language ?string
	history          []string
	confirm_ranges   []Range
	preview_ranges   []Range
}

pub struct TextEdit {
pub:
	range Range
	text  string
}

pub struct App {
pub mut:
	history []string
}

pub struct Editor {
pub mut:
	snapshot             Snapshot
	project              Project
	selections           []Range
	read_only            bool
	action_registered    bool
	inline_input         ?InlineInput
	preview              ?Preview
	logs                 []string
	confirm_task_detached bool
	snippet_inserted      bool
	inserted_tabstops     []Range
	transaction_count    int
	autoscroll_fit        bool
	parse_snippet         SnippetParser = missing_snippet_parser
	applied_edits         []TextEdit
}

pub struct WrapTarget {
pub:
	range       Range
	text        ?[]string
	buffer      arc.Arc[BufferIdentity]
	server_id   int
	language    string
	indent      string
pub mut:
	base_indent string
}

// Typed placeholder for project.request_lsp(ExpandAbbreviation).
// A native transport consumes this owning request and returns ExpansionResult.
pub struct ExpansionRequest {
pub:
	buffer         arc.Arc[BufferIdentity]
	abbreviation   string
	text           ?[]string
	language       string
	server_id      int
	indent         string
	base_indent    string
	comment_filter bool
	bem_filter     bool
	range          Range
}

pub struct ExpansionResult {
pub:
	expansion ?string
	error     ?string
}

// Explicit owning continuations model GPUI move closures. Their completion
// methods consume them once; editor/app parameters are borrowed only while live.
pub struct ConfirmTask {
pub:
	input        string
	abbreviation string
	requests     []ExpansionRequest
}

pub struct PreviewTask {
pub:
	abbreviation string
	request      ExpansionRequest
	deadline_ms  i64
}

