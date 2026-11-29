// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

// The language, parser, settings, and collaboration objects belong to sibling
// crates. Stable typed handles preserve their identity across this boundary;
// missing native queries fail explicitly instead of reporting an empty success.
pub struct File implements IClone {
pub:
	id        u64
	path      string
	file_name string
}

pub struct Language implements IClone {
pub:
	id   u64
	name string
}

pub enum CharKind {
	whitespace
	punctuation
	word
}

pub enum CharScopeContext {
	completion
	linked_edit
}

pub struct LanguageScope implements IClone {
pub:
	id                          u64
	word_characters             []rune
	completion_query_characters []rune
	linked_edit_characters      []rune
	line_comment_prefixes       []string
	documentation_prefix        ?string
	override_name               ?string
}

pub struct CharClassifier implements IClone {
pub:
	scope              ?LanguageScope
	context            ?CharScopeContext
	ignore_punctuation bool
}

pub enum IndentKind {
	space
	tab
}

pub struct IndentSize {
pub mut:
	len  int
	kind IndentKind
}

pub struct LineIndent {
pub mut:
	tabs       int
	spaces     int
	line_blank bool = true
}

pub struct IndentGuideSettings {
pub:
	enabled             bool
	line_width          f32
	active_line_width   f32
	coloring            u64
	background_coloring u64
}

pub struct LanguageSettings {
pub:
	tab_size                  int = 4
	extend_comment_on_newline bool
	indent_guides             IndentGuideSettings
}

pub struct MetadataContext {
pub:
	native_id u64
	defaults  LanguageSettings
}

pub struct IndentGuide {
pub mut:
	buffer_id u64
	start_row int
	end_row   int
	depth     int
	tab_size  int
	settings  IndentGuideSettings
}

pub struct RowIndent {
pub:
	row    int
	indent IndentSize
}

pub enum ControlFlow {
	continue_
	break_
}

pub struct BufferLine {
pub:
	buffer &BufferSnapshot = unsafe { nil }
	range  PointRange
}

pub struct WordRange {
pub:
	range OffsetRange
	kind  ?CharKind
}

pub struct BracketPair {
pub:
	open  OffsetRange
	close OffsetRange
}

pub struct TreeSitterOptions {
pub:
	native_id u64
}

pub struct TextObject implements IClone {
pub:
	native_id u64
	kind      string
}

pub struct RunnableRange implements IClone {
pub:
	native_id u64
	run_range OffsetRange
	tags      []string
}

pub struct RunnableEntry implements IClone {
pub:
	range    AnchorRange
	runnable RunnableRange
}

pub struct Diagnostic implements IClone {
pub:
	native_id u64
	group_id  u64
	message   string
	severity  int
}

pub struct DiagnosticEntry implements IClone {
pub:
	range      OffsetRange
	diagnostic Diagnostic
}

pub struct DiagnosticPointEntry implements IClone {
pub:
	range      PointRange
	diagnostic Diagnostic
}

pub struct DiagnosticBufferEntry implements IClone {
pub:
	range      OffsetRange
	diagnostic Diagnostic
	buffer_id  u64
}

pub struct SyntaxNode {
pub:
	native_id u64
	range     OffsetRange
}

pub struct SyntaxTheme {
pub:
	native_id u64
}

pub struct SyntaxAncestor {
pub:
	node  SyntaxNode
	range OffsetRange
}

pub struct HighlightRange {
pub:
	range        OffsetRange
	highlight_id u64
}

pub struct NativeOutlineItem implements IClone {
pub:
	depth                 int
	range                 TextAnchorRange
	selection_range       TextAnchorRange
	source_range_for_text TextAnchorRange
	text                  string
	highlight_ranges      []HighlightRange
	name_ranges           []OffsetRange
	body_range            ?TextAnchorRange
	annotation_range      ?TextAnchorRange
}

pub struct OutlineItem implements IClone {
pub:
	depth                 int
	range                 AnchorRange
	selection_range       AnchorRange
	source_range_for_text AnchorRange
	text                  string
	highlight_ranges      []HighlightRange
	name_ranges           []OffsetRange
	body_range            ?AnchorRange
	annotation_range      ?AnchorRange
}

pub struct Outline implements IClone {
pub:
	items []OutlineItem
}

pub struct Symbols implements IClone {
pub:
	buffer_id u64
	items     []OutlineItem
}

pub enum CursorShape {
	bar
	block
	underline
	hollow
}

pub struct SelectionGoal {
pub:
	native_id u64
}

pub struct NativeSelection {
pub:
	id       u64
	start    TextAnchor
	end      TextAnchor
	reversed bool
	goal     SelectionGoal
}

pub struct NativeSelectionSet implements IClone {
pub:
	replica_id   u64
	line_mode    bool
	cursor_shape CursorShape
	selections   []NativeSelection
}

pub struct Selection {
pub:
	id       u64
	start    Anchor
	end      Anchor
	reversed bool
	goal     SelectionGoal
}

pub struct SelectionEntry {
pub:
	replica_id   u64
	line_mode    bool
	cursor_shape CursorShape
	selection    Selection
}

pub struct ExcerptContaining {
pub:
	buffer &BufferSnapshot = unsafe { nil }
	range  ExcerptRange
}

pub enum MetadataQueryKind {
	language_at
	settings
	settings_at
	scope_at
	classifier_at
	language_indent_size
	suggested_indents
	indent_size_for_line
	innermost_brackets
	enclosing_brackets
	bracket_ranges
	text_objects
	redacted_ranges
	runnable_ranges
	diagnostics
	syntax_ancestor
	outline
	symbols
	selections
}

pub struct MetadataRequest implements IClone {
pub:
	kind           MetadataQueryKind
	context_id     u64
	offset         int
	row            int
	rows           []int
	range          OffsetRange
	anchor         TextAnchor
	anchor_range   TextAnchorRange
	indent_size    IndentSize
	options        TreeSitterOptions
	theme          ?SyntaxTheme
	include_local  bool
	bracket_filter fn (&BufferSnapshot, OffsetRange, OffsetRange) bool = accept_bracket
}

pub struct MetadataResponse implements IClone {
pub:
	language        ?Language
	scope           ?LanguageScope
	classifier      CharClassifier
	settings        LanguageSettings
	indent_size     IndentSize
	indents         []RowIndent
	brackets        []BracketPair
	text_objects    []Ranged[TextObject]
	redacted_ranges []OffsetRange
	runnables       []RunnableRange
	diagnostics     []DiagnosticEntry
	syntax_node     ?SyntaxNode
	outline_items   []NativeOutlineItem
	selections      []NativeSelectionSet
}

pub struct BufferMetadata implements IClone {
pub:
	has_diagnostics bool
	native          fn (&BufferSnapshot, MetadataRequest) MetadataResponse = missing_metadata_query
}

fn missing_metadata_query(buffer &BufferSnapshot, request MetadataRequest) MetadataResponse {
	panic('multibuffer: native language/metadata adapter required for ${request.kind} on buffer ${buffer.id}')
}

fn accept_bracket(_ &BufferSnapshot, _ OffsetRange, _ OffsetRange) bool { return true }

// A line iterator borrows its immutable snapshot and retains its cursor position.
// It visits no later rows until next() is requested, including across diff regions.
pub struct IndentRow {
pub:
	row    int
	indent LineIndent
	buffer &BufferSnapshot = unsafe { nil }
}

pub struct LineIndentIterator {
pub mut:
	snapshot          &MultiBufferSnapshot = unsafe { nil }
	cursor            MultiBufferCursor
	start_row         int
	reversed          bool
	filter            fn (&BufferSnapshot) bool = accept_buffer
	loaded            bool
	region            MultiBufferRegion
	buffer_row        int
	buffer_start_row  int
	buffer_end_row    int
	region_row        int
	region_buffer_row int
	done              bool
}

fn accept_buffer(_ &BufferSnapshot) bool { return true }

pub enum EnclosingIndentPhase {
	blank_above
	blank_below
	boundary_above
	boundary_below
	done
}

pub struct EnclosingIndentResult {
pub:
	range  OffsetRange
	indent LineIndent
}

pub struct IndentCandidate {
pub:
	row    int
	indent LineIndent
}

pub struct EnclosingIndentPoll {
pub:
	pending bool
	result  ?EnclosingIndentResult
}

// Async yield_now becomes a resumable task. At each 100th inspected row poll()
// returns pending; the executor must schedule the next poll, or drop to cancel.
pub struct EnclosingIndentTask implements Owned {
pub mut:
	snapshot      &MultiBufferSnapshot = unsafe { nil }
	phase         EnclosingIndentPhase
	target_row    int
	target_indent LineIndent
	max_row       int
	start         int
	end           int
	accessed_rows int
	iterator      LineIndentIterator
	above         ?IndentCandidate
	below         ?IndentCandidate
	start_indent  ?IndentCandidate
	pending_row   ?IndentRow
	result        ?EnclosingIndentResult
}

struct MetadataPosition {
	buffer &BufferSnapshot = unsafe { nil }
	offset int
}
