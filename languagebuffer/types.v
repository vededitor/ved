// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

import sync.arc

pub const max_rows_in_a_chunk = u32(50)
pub const local_replica = u32(0)
pub const agent_replica = u32(0xffffffff)

pub enum Capability { read_write read read_only }
pub enum ParseStatus { idle parsing }
pub enum CursorShape { bar block underline hollow }
pub enum BufferEditSource { user agent remote }
pub enum Bias { left right }
pub enum LineEnding { lf crlf }
pub enum DiskStateKind { new_file present deleted historic }
pub enum AutoindentKind { each_line preserve_single_line block }
pub enum AutoIndentExclusion { preceding_line following_line }
pub enum DiagnosticSeverity { unknown error warning information hint }
pub enum OperationKind { buffer diagnostics selections completion_triggers line_ending }
pub enum EventKind { operation edited dirty_changed saved file_handle_changed reloaded reload_needed language_changed reparsed settings_changed diagnostics_updated capability_changed }
pub enum QueryKind { highlights indents errors outline debug_variables text_objects redactions injections custom }

pub struct OffsetRange implements Copy {
pub mut:
	start int
	end int
}
pub struct RowRange implements Copy {
pub mut:
	start u32
	end u32
}
pub struct Point implements Copy {
pub mut:
	row u32
	column u32
}
pub struct PointRange implements Copy {
pub mut:
	start Point
	end Point
}
pub struct Timestamp implements Copy {
pub:
	value u64
	replica_id u32
}
pub struct Version implements IClone {
pub mut:
	entries map[u32]u64
}
pub struct Anchor implements Copy {
pub:
	buffer_id u64
	timestamp Timestamp
	offset int
	bias Bias
	minimum bool
	maximum bool
}
pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end Anchor
}
pub struct DiskState implements Copy {
pub:
	kind DiskStateKind
	modified_ns i64
	byte_size u64
	was_deleted bool
}
pub struct EncodingState implements IClone {
pub:
	encoding string = 'UTF-8'
	has_bom bool
}

// Native registration values are real owners. IDs route release callbacks; Arc
// retains the registered resource across snapshots and pending continuations.
pub struct NativeResource implements Drop, Owned {
pub:
	id u64
	release fn (u64) = no_release
}
fn no_release(_ u64) {}
@[markused]
fn (mut value NativeResource) drop() { if value.id != 0 { value.release(value.id) } }

pub struct SharedResource implements IClone {
pub:
	owner arc.Arc[NativeResource]
}
pub fn shared_resource(id u64, release fn (u64)) SharedResource {
	return SharedResource{owner: arc.new(NativeResource{id:id,release:release})}
}

pub struct SharedText implements IClone {
	owner arc.Arc[string]
}
pub fn shared_text(value string) SharedText { return SharedText{owner:arc.new(value)} }
pub fn (value &^a SharedText) get[^a]() &^a string { return value.owner.get() }

pub struct FileData implements IClone {
pub:
	resource ?SharedResource
	path string
	full_path_value string
	absolute_path ?string
	name string
	worktree u64
	local bool
	private bool
	windows_paths bool
	state DiskState
	proto_value []u8
	load_text fn (&FileData) !string = missing_file_text
	load_bytes fn (&FileData) ![]u8 = missing_file_bytes
}
pub struct FileHandle implements IClone {
	owner arc.Arc[FileData]
}
pub fn file_handle(data FileData) FileHandle { return FileHandle{owner:arc.new(data)} }
pub fn (file &^a FileHandle) get[^a]() &^a FileData { return file.owner.get() }

pub struct LanguageSettings implements IClone {
pub:
	hard_tabs bool
	tab_size u32 = 4
	syntax_indent bool = true
	settings_key string
}
pub struct ModelineSettings implements IClone {
pub:
	values map[string]string
}
pub struct LanguageRegistry implements IClone {
pub:
	resource ?SharedResource
	version u64
	read_version fn (&LanguageRegistry) u64 = registry_static_version
}
pub struct DecreaseIndentRule implements IClone {
pub:
	pattern string
	valid_after []string
}
pub struct CommentConfig implements IClone {
pub:
	start string
	end string
}
pub struct ScopeOverride implements IClone {
pub:
	id u32
	name string
	word_characters []rune
	completion_word_characters []rune
	linked_word_characters []rune
	block_comment ?CommentConfig
	documentation_comment ?CommentConfig
}
pub struct IndentConfig implements IClone {
pub:
	indent_capture u32
	start_capture ?u32
	end_capture ?u32
	outdent_capture ?u32
	suffixed_start_captures map[u32]string
}
pub struct OutlineConfig {
pub:
	item_capture u32
	name_capture u32
	context_capture ?u32
	extra_context_capture ?u32
	open_capture ?u32
	close_capture ?u32
	annotation_capture ?u32
}
pub struct LanguageData implements IClone {
pub:
	resource ?SharedResource
	id u64
	name string
	plain_text bool
	has_grammar bool
	wrap_characters bool
	auto_indent_using_last_non_empty_line bool
	increase_indent_pattern string
	decrease_indent_pattern string
	decrease_indent_patterns []DecreaseIndentRule
	word_characters []rune
	completion_word_characters []rune
	linked_word_characters []rune
	block_comment ?CommentConfig
	documentation_comment ?CommentConfig
	overrides []ScopeOverride
	indent_config ?IndentConfig
	outline_config ?OutlineConfig
	highlight_map map[u32]u32
	debug_objects map[u32]string
	text_objects map[u32]string
	redaction_capture ?u32
	content_capture ?u32
}
pub struct Language implements IClone {
	owner arc.Arc[LanguageData]
}
pub fn language(data LanguageData) Language { return Language{owner:arc.new(data)} }
pub fn (value &^a Language) get[^a]() &^a LanguageData { return value.owner.get() }
pub fn same_language(a &Language, b &Language) bool { return arc.ptr_eq(&a.owner,&b.owner) }
pub struct LanguageScope implements IClone {
pub:
	language Language
	override_id ?u32
}

pub struct TextEdit implements IClone {
pub:
	range OffsetRange
	text string
}
pub struct AnchorEdit implements IClone {
pub:
	range AnchorRange
	text string
}
pub struct EditDelta {
pub:
	old OffsetRange
	new OffsetRange
}
pub struct TextOperation implements IClone {
pub:
	timestamp Timestamp
	is_edit bool
	new_text []string
	bytes []u8
}
pub struct Transaction implements IClone {
pub:
	id Timestamp
	start_version Version
	edit_ids []Timestamp
}

// text::Buffer and its CRDT history belong to another source module. A host
// supplies exact immutable snapshots and the typed text adapters below.
@[heap]
pub struct TextSnapshot implements IClone {
pub:
	id u64
	replica_id u32
	content SharedText
	base_text SharedText
	version Version
	line_ending LineEnding
	anchor_offset fn (&TextSnapshot, Anchor) int = missing_anchor_offset
	make_anchor fn (&TextSnapshot, int, Bias) Anchor = missing_make_anchor
	can_resolve fn (&TextSnapshot, Anchor) bool = missing_can_resolve
	edits_since fn (&TextSnapshot, &Version) []EditDelta = missing_edits_since
}
pub struct TextState implements IClone {
pub mut:
	snapshot TextSnapshot
	lamport u64
	operations []TextOperation
	transactions []Transaction
	has_deferred bool
	group_interval_us u64
	native_state []u8
}
pub struct EditedTextSnapshot implements IClone {
pub:
	snapshot TextSnapshot
	base_version Version
	did_edit bool
	native_state []u8
}

// The native parser supplies immutable tree nodes and query results. All tree
// navigation, range selection and result orchestration remain local V logic.
pub struct SyntaxNode implements IClone {
pub:
	range OffsetRange
	start_point Point
	end_point Point
	named bool
	parent int = -1
	children []int
}
pub struct SyntaxLayer implements IClone {
pub:
	language Language
	depth u32
	offset int
	root int
	nodes []SyntaxNode
	included_sub_ranges ?[]AnchorRange
	override_ranges []ScopeRange
	hidden bool
}
pub struct ScopeRange {
pub:
	range OffsetRange
	id u32
}
pub struct SyntaxCapture {
pub:
	layer int
	node int
	index u32
}
pub struct SyntaxMatch implements IClone {
pub:
	layer int
	captures []SyntaxCapture
}
pub struct QueryOptions {
pub:
	max_bytes_to_query ?int
	max_start_depth ?u32
	custom_query u64
}
pub struct SyntaxSnapshot implements IClone {
pub:
	resource ?SharedResource
	layers []SyntaxLayer
	parsed_version Version
	registry_version u64
	update_count u64
	unknown_injections bool
	contains_wrap_characters bool
	queries fn (&SyntaxSnapshot, &TextSnapshot, OffsetRange, QueryKind, QueryOptions) []SyntaxMatch = missing_queries
	captures fn (&SyntaxSnapshot, &TextSnapshot, OffsetRange, QueryKind) []SyntaxCapture = missing_captures
}
pub struct HighlightRun {
pub mut:
	range OffsetRange
	highlight u32
}
pub struct RowChunk {
pub:
	id u64
	range AnchorRange
}
pub struct HighlightCache {
pub mut:
	runs map[u64][]HighlightRun
}
pub struct TreeSitterData implements IClone {
pub:
	version_value Version
	chunks []RowChunk
	max_bytes_per_chunk int
pub mut:
	cache shared HighlightCache
}

pub struct Diagnostic implements IClone {
pub:
	severity DiagnosticSeverity
	group_id u64
	primary bool
	is_unnecessary bool
	underline bool = true
	message string
}
pub struct DiagnosticEntry implements IClone {
pub:
	range AnchorRange
	diagnostic Diagnostic
}
pub struct DiagnosticSet implements IClone {
pub:
	entries []DiagnosticEntry
}
pub struct Selection {
pub:
	id u64
	start Anchor
	end Anchor
	reversed bool
	goal_column ?u32
}
pub struct SelectionSet implements IClone, Drop, Owned {
pub:
	line_mode bool
	cursor_shape CursorShape
	selections arc.Arc[[]Selection]
	timestamp Timestamp
}
fn (mut set SelectionSet) drop() { set.selections.drop() }
pub struct Operation implements IClone {
pub:
	kind OperationKind
	text TextOperation
	server_id u64
	diagnostics []DiagnosticEntry
	selections []Selection
	timestamp Timestamp
	line_mode bool
	cursor_shape CursorShape
	triggers []string
	line_ending LineEnding
}
pub struct BufferEvent implements IClone {
pub:
	kind EventKind
	operation ?Operation
	is_local bool
	source BufferEditSource
	fresh_language bool
}
pub struct AutoindentMode implements IClone {
pub:
	kind AutoindentKind
	original_indent_columns []?u32
}
pub struct AutoindentRequestEntry {
pub:
	range AnchorRange
	old_row ?u32
	indent_size IndentSize
	original_indent_column ?u32
	only_explicit_outdents bool
}
pub struct AutoindentRequest implements IClone {
pub:
	before_edit BufferSnapshot
	entries []AutoindentRequestEntry
	is_block_mode bool
	ignore_empty_lines bool
}
pub struct IndentSuggestion {
pub:
	basis_row u32
	delta Ordering
	within_error bool
	explicit_outdent bool
}
pub struct Diff implements IClone {
pub:
	base_version Version
	line_ending LineEnding
	edits []TextEdit
}

pub struct BufferSnapshot implements IClone {
pub:
	text TextSnapshot
	syntax SyntaxSnapshot
	tree_sitter_data arc.Arc[TreeSitterData]
	diagnostics map[u64]DiagnosticSet
	remote_selections map[u32]SelectionSet
	language_value ?Language
	file_value ?FileHandle
	non_text_updates u64
	capability_value Capability
	modeline_value ?arc.Arc[ModelineSettings]
	settings_value ?arc.Arc[LanguageSettings]
	adapters SnapshotAdapters
}
pub struct EditedBufferSnapshot {
pub:
	text EditedTextSnapshot
	snapshot_value BufferSnapshot
}
pub struct EditPreview implements IClone {
pub:
	old_snapshot TextSnapshot
	applied_edits_snapshot TextSnapshot
	syntax_snapshot SyntaxSnapshot
	adapters SnapshotAdapters
}
pub struct Style implements Copy {
pub:
	foreground ?u32
	background ?u32
	bold ?bool
	italic ?bool
	underline ?bool
}
pub struct StyledRange implements Copy {
pub:
	range OffsetRange
	style Style
}
pub struct HighlightedText implements IClone {
pub:
	text string
	highlights []StyledRange
}
pub struct HighlightedTextBuilder {
pub mut:
	text string
	highlights []StyledRange
}
pub struct StyledText implements IClone {
pub:
	text string
	default_style Style
	highlights []StyledRange
}
pub struct Theme implements IClone {
pub:
	syntax map[u32]Style
	insertion Style
	deletion Style
}
pub struct OutlineItem implements IClone {
pub mut:
	depth int
	range OffsetRange
	selection_range OffsetRange
	source_range_for_text OffsetRange
	text string
	highlight_ranges []StyledRange
	name_ranges []OffsetRange
	body_range ?OffsetRange
	annotation_range ?OffsetRange
}
pub struct AnchorOutlineItem implements IClone {
pub:
	item OutlineItem
	range AnchorRange
	selection_range AnchorRange
	source_range_for_text AnchorRange
	body_range ?AnchorRange
	annotation_range ?AnchorRange
}
pub struct PointOutlineItem implements IClone {
pub:
	item OutlineItem
	range PointRange
	selection_range PointRange
	source_range_for_text PointRange
	body_range ?PointRange
	annotation_range ?PointRange
}
pub struct ObjectRange implements IClone {
pub mut:
	range OffsetRange
	kind string
}
pub struct RunnableRange implements IClone {
pub:
	range AnchorRange
	tags []string
}
pub struct LanguageAwareStyling {
pub:
	tree_sitter bool
	diagnostics bool
}
pub struct WordsQuery[^a] {
pub:
	fuzzy_contents ?&^a string
	skip_digits bool
	range OffsetRange
}
