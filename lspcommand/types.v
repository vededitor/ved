// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

import sync.arc

pub enum CommandKind {
	prepare_call_hierarchy
	incoming_calls
	outgoing_calls
	prepare_rename
	rename
	definitions
	edit_prediction_definitions
	declarations
	implementations
	type_definitions
	edit_prediction_type_definitions
	references
	document_highlights
	document_symbols
	signature_help
	hover
	completions
	code_actions
	on_type_formatting
	inlay_hints
	semantic_tokens_full
	semantic_tokens_delta
	code_lens
	linked_editing_ranges
	document_diagnostics
	document_color
	folding_ranges
	document_links
}

pub enum Bias { left right }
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
pub struct ByteRange implements Copy {
pub mut:
	start int
	end int
}
// Anchor identity belongs to the native text/CRDT module. The offset is valid
// only at generation; the resolver adapter handles anchors from other versions.
pub struct Anchor implements Copy, IClone {
pub mut:
	buffer_id u64
	generation u64
	replica_id u32
	timestamp u64
	offset u64
	bias Bias
}
pub struct AnchorRange implements Copy {
pub mut:
	start Anchor
	end Anchor
}
pub struct VersionEntry implements Copy {
pub mut:
	replica_id u32
	timestamp u64
}
pub struct Version implements IClone {
pub mut:
	entries []VersionEntry
}
pub struct FormattingSettings implements Copy {
pub mut:
	tab_size u32 = 4
	hard_tabs bool
	remove_trailing_whitespace_on_save bool
	ensure_final_newline_on_save bool
}
pub struct FormattingOptions implements Copy {
pub mut:
	tab_size u32 = 4
	insert_spaces bool = true
	trim_trailing_whitespace ?bool
	trim_final_newlines ?bool
	insert_final_newline ?bool
}
pub enum MarkupKind { plain_text markdown code }
pub struct Markup implements IClone {
pub mut:
	is_markup bool
	kind MarkupKind
	value string
	language string
}
pub struct JsonData implements IClone {
pub mut:
	encoded string
}
pub struct TextEdit implements IClone {
pub mut:
	range PointRange
	new_text string
}
pub struct AnchoredEdit implements IClone {
pub mut:
	range AnchorRange
	new_text string
}
pub struct ProjectPath implements IClone {
pub mut:
	worktree_id u64
	path string
}
pub struct ProjectPathMatch implements IClone {
pub mut:
	path ProjectPath
	visible bool
	single_file bool
}
pub struct EditPredictionDefinition implements IClone {
pub mut:
	path ProjectPath
	range PointRange
}
pub struct Diagnostic implements IClone {
pub mut:
	range PointRange
	severity ?int
	code ?string
	code_is_number bool
	code_description ?string
	source ?string
	message Markup
	tags []int
	related []DiagnosticRelated
	data ?JsonData
}
pub struct DiagnosticRelated implements IClone {
pub mut:
	location LspLocation
	message string
}
pub struct BufferDiagnostic implements IClone {
pub mut:
	server_id u64
	diagnostic Diagnostic
}
pub struct Snapshot implements IClone {
pub mut:
	id u64
	generation u64
	text string
	version Version
	language OptionalLanguage
	path ?string
	diagnostics []BufferDiagnostic
	anchor_resolver fn (&Snapshot, Anchor) !int = resolve_snapshot_anchor
	anchor_validity fn (&Snapshot, Anchor) bool = snapshot_anchor_validity
	word_classifier fn (&Snapshot, rune, bool) bool = missing_word_classifier
	surrounding_word fn (&Snapshot, int, bool) !(ByteRange, bool) = missing_surrounding_word
}
struct BufferData {
	snapshot Snapshot
	registration NativeRegistration
}
@[heap]
pub struct BufferHandle implements Owned, IClone, Drop {
	owner arc.Arc[BufferData]
}
pub struct BufferView[^a] {
	owner &^a BufferHandle
pub:
	snapshot &^a Snapshot
}

pub struct LspLocation implements IClone {
pub mut:
	uri string
	range PointRange
}
pub enum DefinitionResponseKind { scalar array links }
pub struct LspLocationLink implements IClone {
pub mut:
    origin_selection_range ?PointRange
    target_uri string
    target_range PointRange
    target_selection_range PointRange
}
pub struct LspDefinitionResponse implements IClone {
pub mut:
    kind DefinitionResponseKind
    scalar ?LspLocation
    locations []LspLocation
    links []LspLocationLink
}
pub struct DefinitionLocation implements IClone {
pub mut:
	origin_range ?PointRange
	uri string
	target_range PointRange
}
pub struct Location implements Owned, IClone {
pub mut:
	buffer BufferHandle
	range AnchorRange
}
pub struct LocationLink implements Owned, IClone {
pub mut:
	origin OptionalLocation
	target Location
}
pub struct LspCallHierarchyItem implements IClone {
pub mut:
	name string
	kind int
	detail ?string
	uri string
	range PointRange
	selection_range PointRange
	data ?JsonData
}
pub struct CallHierarchyItem implements IClone {
pub mut:
	buffer BufferHandle
	server_id u64
	name string
	kind int
	detail ?string
	range AnchorRange
	selection_range AnchorRange
	data ?JsonData
}
pub struct LspCall implements IClone {
pub mut:
	item LspCallHierarchyItem
	from_ranges []PointRange
}
pub struct Call implements IClone {
pub mut:
	item CallHierarchyItem
	from_ranges []Location
}
pub enum RenameStatus { invalid_position success only_unprepared_supported }
pub struct PrepareRenameResponse implements Copy {
pub mut:
	status RenameStatus
	range AnchorRange
	server_id ?u64
}
pub enum PrepareRenameKind { range default_behavior }
pub struct LspPrepareRename implements Copy {
pub mut:
	kind PrepareRenameKind
	default_behavior bool
	range ?PointRange
}
pub struct Transaction implements IClone {
pub mut:
	id u64
	buffer_ids []u64
	payload JsonData
}
pub struct DocumentHighlight implements Copy {
pub mut:
	range AnchorRange
	kind int = 2
}
pub struct LspHighlight implements Copy {
pub mut:
	range PointRange
	kind ?int
}
pub struct DocumentSymbol implements IClone {
pub mut:
	name string
	kind int
	range PointRange
	selection_range PointRange
	children []DocumentSymbol
}
pub struct LspDocumentSymbol implements IClone {
pub mut:
	name string
	kind int
	range PointRange
	selection_range PointRange
	children []LspDocumentSymbol
}
pub struct LspMarkedString implements IClone {
pub mut:
    text string
    language ?string
}
pub struct LspHover implements IClone {
pub mut:
	range ?PointRange
	markup ?Markup
	marked_strings []LspMarkedString
}
pub struct Hover implements IClone {
pub mut:
	contents []Markup
	range ?AnchorRange
	language OptionalLanguage
}
pub struct SignatureHelp implements IClone {
pub mut:
	data JsonData
	server_id ?u64
}
pub enum CompletionTrigger { invoked = 1 character incomplete }
pub struct CompletionContext implements IClone {
pub mut:
	trigger_kind CompletionTrigger = .invoked
	trigger_character ?string
}
pub struct CompletionTextEdit implements IClone {
pub mut:
	replace PointRange
	insert ?PointRange
	new_text string
}
pub struct CompletionDefaults implements IClone {
pub mut:
	edit_range ?CompletionTextEdit
	data ?JsonData
	other_fields JsonData
}
pub struct CompletionItem implements IClone {
pub mut:
	label string
	insert_text ?string
	text_edit_text ?string
	text_edit ?CompletionTextEdit
	data ?JsonData
	other_fields JsonData
}
pub struct SharedCompletionDefaults implements Owned, IClone, Drop {
	owner arc.Arc[CompletionDefaults]
}
pub struct ParsedCompletionEdit implements IClone {
pub mut:
	replace_range AnchorRange
	insert_range ?AnchorRange
	new_text string
}
pub struct Completion implements IClone {
pub mut:
	replace_range AnchorRange
	new_text string
	insert_range ?AnchorRange
	server_id u64
	item CompletionItem
	defaults ?SharedCompletionDefaults
	resolved bool
	is_lsp bool = true
}
pub struct CompletionResponse implements IClone {
pub mut:
	completions []Completion
	is_incomplete bool
}
pub struct LspCompletionResponse implements IClone {
pub mut:
	items []CompletionItem
	is_incomplete bool
	defaults ?CompletionDefaults
}
pub struct RequestedCompletionToken implements IClone {
pub mut:
	position Anchor
	version Version
	prefix AnchorRange
	separator Anchor
}
pub enum ActionKind { action command code_lens }
pub struct LspAction implements IClone {
pub mut:
	kind ActionKind
	title string
	action_kind ?string
	command ?string
	arguments []JsonData
	range PointRange
	data ?JsonData
	workspace_edit ?JsonData
	other_fields JsonData
}
pub struct CodeAction implements IClone {
pub mut:
	server_id u64
	range AnchorRange
	action LspAction
	resolved bool
}
pub enum SemanticKind { full delta partial }
pub struct SemanticTokensEdit implements IClone {
pub mut:
	start u32
	delete_count u32
	data []u32
}
pub struct SemanticTokensResponse implements IClone {
pub mut:
	kind SemanticKind = .delta
	data []u32
	edits []SemanticTokensEdit
	result_id ?string
}
pub struct Color implements Copy {
pub mut:
	red f64
	green f64
	blue f64
	alpha f64
}
pub struct DocumentColor implements IClone {
pub mut:
	lsp_range PointRange
	color Color
	resolved bool
	color_presentations []JsonData
}
pub struct LspFoldingRange implements IClone {
pub mut:
	start_line u32
	end_line u32
	start_character ?u32
	end_character ?u32
	collapsed_text ?string
}
pub struct FoldingRange implements IClone {
pub mut:
	range AnchorRange
	collapsed_text ?string
}
pub struct LspDocumentLink implements IClone {
pub mut:
	range PointRange
	target ?string
	tooltip ?string
	data ?JsonData
}
pub struct DocumentLink implements IClone {
pub mut:
	range AnchorRange
	target ?string
	tooltip ?string
	data ?JsonData
	resolved bool
}
