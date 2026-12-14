// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/edit_prediction_cli/src/format_prompt.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module formatprompt

pub const editable_region_start = '<|editable_region_start|>\n'
pub const editable_region_end = '\n<|editable_region_end|>'
pub const user_cursor_marker = '<|user_cursor|>'
pub const no_edits = 'NO_EDITS'
pub const default_related_files_budget = 8192
pub const max_history_lines = 128
pub const max_history_tokens = 4000
pub const marker_tag_prefix = '<|marker_'

pub enum ProviderKind {
	teacher
	teacher_non_batching
	teacher_jumps
	teacher_jumps_non_batching
	zeta2
	unsupported
}

pub enum ZetaFormat {
	v0327_single_file
	v0420_diagnostics
	v0609_hashed_regions
	other
}

pub struct PredictionProvider {
pub:
	kind   ProviderKind
	format ZetaFormat
}

pub struct FormatPromptArgs {
pub:
	provider             PredictionProvider
	related_files_budget int = default_related_files_budget
}

pub struct ByteRange {
pub:
	start int
	end   int
}

pub struct RowRange {
pub:
	start u32
	end   u32
}

pub struct OptionalString implements IClone {
pub:
	found bool
	text  string
}

pub struct ExpectedPatch implements IClone {
pub:
	patch         string
	cursor_offset ?int
}

pub struct ExampleSpec implements IClone {
pub:
	cursor_path      string
	edit_history     string
	expected_patches []ExpectedPatch
	rejected_patch   OptionalString
}

pub struct ExamplePrompt implements IClone {
pub:
	input           string
	expected_output OptionalString
	rejected_output OptionalString
	prefill         OptionalString
	provider        PredictionProvider
}

pub struct Example implements IClone {
pub mut:
	spec              ExampleSpec
	has_prompt_inputs bool
	prompt_inputs     PromptInput
	has_prompt        bool
	prompt            ExamplePrompt
}

pub struct PromptInput implements IClone {
pub mut:
	cursor_excerpt            string
	cursor_offset_in_excerpt  int
	excerpt_start_row         ?u32
	has_related_files         bool
	related_files             []RelatedFile
	events                    []EditEvent
	active_buffer_diagnostics []Diagnostic
}

pub struct EditEvent implements IClone {
pub:
	payload string
}

pub struct Diagnostic implements IClone {
pub:
	message string
	row     u32
}

pub struct RelatedFile implements IClone {
pub:
	path     string
	excerpts []Excerpt
	max_row  u32
}

pub struct Excerpt implements IClone {
pub:
	text      string
	order     int
	row_range RowRange
}

pub struct Marker implements IClone {
pub:
	byte_offset int
	label       string
}

pub struct SnippetMarkers implements IClone {
pub:
	file_ix    int
	excerpt_ix int
	markers    []Marker
}

pub struct RelatedFileCursor {
pub:
	file_ix           int
	excerpt_ix        int
	offset_in_excerpt int
}

pub struct CursorInjection {
pub:
	offset int
	marker string
}

pub struct MarkerSpan implements IClone {
pub:
	start    string
	end      string
	new_text string
}

pub struct PatchCursor implements IClone {
pub:
	path                      string
	cursor_offset_in_new_text int
	new_text                  string
	old_text                  string
	start_row                 u32
}

pub struct PatchWithCursor implements IClone {
pub:
	patch      string
	has_cursor bool
	cursor     PatchCursor
}

pub struct ActualCursor implements IClone {
pub:
	path   string
	row    u32
	column u32
}

pub struct ParseOutput implements IClone {
pub:
	patch      string
	has_cursor bool
	cursor     ActualCursor
}

pub struct ResolvedCursorRegion {
pub:
	editable_in_context ByteRange
	context             ByteRange
}

pub struct AppState implements IClone {
pub:
	identity string
}

pub struct AsyncApp {
pub:
	identity u64
}

pub struct ExampleProgress {
pub:
	identity u64
}

pub struct StepProgress {
pub:
	identity u64
}

pub enum Step {
	format_prompt
}

pub enum ContextRetrievalType {
	lsp
}
