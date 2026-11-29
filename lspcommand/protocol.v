// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

pub struct ProtoLocation implements IClone {
pub mut:
	buffer_id u64
	start ?Anchor
	end ?Anchor
}
pub struct ProtoLocationLink implements IClone {
pub mut:
	origin ?ProtoLocation
	target ?ProtoLocation
}
pub struct ProtoCallHierarchyItem implements IClone {
pub mut:
	name string
	kind int
	detail ?string
	buffer_id u64
	server_id u64
	range_start ?Anchor
	range_end ?Anchor
	selection_range_start ?Anchor
	selection_range_end ?Anchor
	data ?[]u8
}
pub struct ProtoCall implements IClone {
pub mut:
	item ?ProtoCallHierarchyItem
	from_ranges []ProtoLocation
}
pub struct ProtoEditPredictionDefinition implements IClone {
pub mut:
	worktree_id u64
	path string
	start ?Point
	end ?Point
}
pub struct ProtoHighlight implements Copy {
pub mut:
	start ?Anchor
	end ?Anchor
	kind int
}
pub struct ProtoDocumentSymbol implements IClone {
pub mut:
	name string
	kind int
	start ?Point
	end ?Point
	selection_start ?Point
	selection_end ?Point
	children []ProtoDocumentSymbol
}
pub struct ProtoHoverBlock implements IClone {
pub mut:
	text string
	language ?string
	is_markdown bool
}
pub struct ProtoCompletion implements IClone { pub mut: payload JsonData }
pub struct ProtoCodeAction implements IClone { pub mut: payload JsonData }
pub struct ProtoTransaction implements IClone { pub mut: payload JsonData }
pub struct ProtoSignatureHelp implements IClone { pub mut: payload JsonData }
pub struct ProtoAnchorRange implements Copy { pub mut: start ?Anchor end ?Anchor }
pub struct ProtoDocumentColor implements Copy {
pub mut:
	start ?Point
	end ?Point
	color Color
}
pub struct ProtoDocumentLink implements IClone {
pub mut:
	range ?ProtoAnchorRange
	target ?string
	tooltip ?string
	data ?string
}
pub struct ProtoDiagnosticRelated implements IClone {
pub mut:
	location_url ?string
	location_start ?Point
	location_end ?Point
	message string
}
pub struct ProtoDiagnostic implements IClone {
pub mut:
	start ?Point
	end ?Point
	severity int
	code ?string
	code_description ?string
	source ?string
	message string
	markup_message_kind ?int
	related_information []ProtoDiagnosticRelated
	tags []int
	data ?string
}
pub struct ProtoPulledDiagnostics implements IClone {
pub mut:
	registration_id ?string
	server_id u64
	uri string
	changed bool
	result_id ?string
	diagnostics []ProtoDiagnostic
}

// Typed envelopes preserve the associated payload family selected by `kind`.
// Transport encoding of LSP and protobuf messages is supplied by their native
// protocol modules; local payload conversion remains in this V module.
pub struct LspResponse implements IClone {
pub mut:
	absent bool
	call_items []LspCallHierarchyItem
	calls []LspCall
	prepare_rename ?LspPrepareRename
	workspace_edit ?JsonData
	definitions ?LspDefinitionResponse
	locations []LspLocation
	highlights []LspHighlight
	symbols []LspDocumentSymbol
	flat_symbols bool
	signature ?JsonData
	hover ?LspHover
	completions ?LspCompletionResponse
	actions []LspAction
	text_edits ?[]TextEdit
	hints []LspInlayHint
	tokens SemanticTokensResponse
	linked_ranges []PointRange
	diagnostic_report DiagnosticReport
	colors []DocumentColor
	folding_ranges []LspFoldingRange
	document_links []LspDocumentLink
}
pub struct Response implements IClone {
pub mut:
	kind CommandKind
	call_items []CallHierarchyItem
	calls []Call
	prepare_rename PrepareRenameResponse
	transaction Transaction
	optional_transaction ?Transaction
	definitions []LocationLink
	edit_predictions []EditPredictionDefinition
	locations []Location
	highlights []DocumentHighlight
	symbols []DocumentSymbol
	signature ?SignatureHelp
	hover ?Hover
	completions CompletionResponse
	actions []CodeAction
	hints []InlayHint
	tokens SemanticTokensResponse
	linked_ranges []AnchorRange
	diagnostics []PulledDiagnostics
	colors []DocumentColor
	folding_ranges []FoldingRange
	document_links []DocumentLink
}
pub struct ProtoResponse implements IClone {
pub mut:
	kind CommandKind
	version Version
	call_items []ProtoCallHierarchyItem
	calls []ProtoCall
	can_rename bool
	only_unprepared_rename_supported bool
	start ?Anchor
	end ?Anchor
	server_id ?u64
	transaction ?ProtoTransaction
	definitions []ProtoLocationLink
	edit_predictions []ProtoEditPredictionDefinition
	locations []ProtoLocation
	highlights []ProtoHighlight
	symbols []ProtoDocumentSymbol
	signature ?ProtoSignatureHelp
	hover_contents []ProtoHoverBlock
	completions []ProtoCompletion
	can_reuse bool
	actions []ProtoCodeAction
	hints []ProtoInlayHint
	token_data []u32
	token_edits []SemanticTokensEdit
	result_id ?string
	linked_ranges []ProtoAnchorRange
	diagnostics []ProtoPulledDiagnostics
	colors []ProtoDocumentColor
	folding_ranges []ProtoAnchorRange
	collapsed_texts []string
	document_links []ProtoDocumentLink
}
fn valid_anchor(anchor &Anchor) bool { return anchor.buffer_id != 0 }
pub fn required_anchor(value ?Anchor, message string) !Anchor {
	anchor := value or { return error(message) }
	if !valid_anchor(&anchor) { return error(message) }
	return anchor
}
pub fn serialize_anchor_range(range AnchorRange) ProtoAnchorRange { return ProtoAnchorRange{start: range.start, end: range.end} }
pub fn deserialize_anchor_range(range ProtoAnchorRange) !AnchorRange { return AnchorRange{start: required_anchor(range.start, 'missing range start')!, end: required_anchor(range.end, 'missing range end')!} }
