// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/edit_prediction_cli/src/format_prompt.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module promptformat

import sync.arc

pub const editable_region_start = '<|editable_region_start|>\n'
pub const editable_region_end = '\n<|editable_region_end|>'
pub const user_cursor_marker = '<|user_cursor|>'
pub const no_edits = 'NO_EDITS'
pub const max_history_lines = 128
pub const max_history_tokens = 4000
pub const default_related_files_budget = 8192

pub struct Range implements Copy {
pub:
	start int
	end   int
}

pub enum ZetaFormat {
	v0327_single_file
	v0420_diagnostics
	v0609_hashed_regions
	other
}

pub enum ContextRetrievalType {
	lsp
}

pub enum ProgressStep {
	format_prompt
}

pub enum ProviderKind {
	teacher
	teacher_non_batching
	teacher_jumps
	teacher_jumps_non_batching
	zeta2
	other
}

pub struct PredictionProvider implements Copy {
pub:
	kind   ProviderKind
	format ZetaFormat
}

pub struct FormatPromptArgs implements Copy {
pub:
	provider             PredictionProvider
	related_files_budget int = default_related_files_budget
}

pub struct RelatedExcerpt implements IClone {
pub:
	text      string
	row_range Range
	order     int
}

pub struct RelatedFile implements IClone {
pub:
	path     string
	excerpts []RelatedExcerpt
	max_row  int
}

pub struct PromptInput implements IClone {
pub:
	cursor_excerpt            string
	cursor_offset_in_excerpt  int
	excerpt_start_row         ?u32
	related_files             ?[]RelatedFile
	events                    []string
	active_buffer_diagnostics []string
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
	rejected_patch   ?string
}

pub struct ExamplePrompt implements IClone {
pub:
	input           string
	expected_output ?string
	rejected_output ?string
	prefill         ?string
	provider        PredictionProvider
}

pub struct Example implements IClone {
pub:
	spec ExampleSpec
pub mut:
	prompt_inputs ?PromptInput
	prompt        ?ExamplePrompt
}

pub struct ActualCursor implements IClone {
pub:
	path   string
	row    int
	column int
}

pub struct ParseResult implements Owned {
pub:
	patch  string
	cursor ?ActualCursor
}

pub struct Marker implements IClone {
pub:
	tag    string
	offset int
}

pub struct SnippetMarkers implements IClone {
pub:
	file_ix    int
	excerpt_ix int
	markers    []Marker
}

pub struct RelatedFileCursor implements Copy {
pub:
	file_ix           int
	excerpt_ix        int
	offset_in_excerpt int
}

pub struct CursorInsertion implements Copy {
pub:
	offset int
}

pub struct MarkerSpan implements IClone {
pub:
	first_marker string
	last_marker  string
	new_text     string
}

pub struct PatchCursor implements IClone {
pub:
	path                      string
	cursor_offset_in_new_text int
	new_text                  string
	old_text                  string
	start_row                 int
}

pub struct SpanPatch implements Owned {
pub:
	patch  string
	cursor ?PatchCursor
}

pub struct ResolvedCursorRegion implements Copy {
pub:
	editable_range_in_context Range
	context_range             Range
}

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = ignore_release
}

fn ignore_release(_ u64) {}

fn (mut resource NativeResource) drop() { if resource.id != 0 { resource.release(resource.id) } }

pub struct ExampleProgress {
pub:
	id u64
}

pub struct StepProgress implements Drop {
pub:
	id     u64
	finish fn (u64) = ignore_release
}

fn (mut step StepProgress) drop() { if step.id != 0 { step.finish(step.id) } }

// Awaiting adapters complete synchronously at their call boundary. The GPUI
// implementation may schedule and wait internally; cloned Arc handles retain
// app state and the async app for the duration of context retrieval.
pub struct Host {
pub:
	retrieve_context               fn (mut Example, arc.Arc[NativeResource], &ExampleProgress, []ContextRetrievalType, bool, arc.Arc[NativeResource]) ! = missing_retrieve_context
	ensure_cursor_file_excerpt     fn (mut PromptInput) = missing_ensure_cursor
	start_progress                 fn (&ExampleProgress, ProgressStep) StepProgress     = missing_start
	set_substatus                  fn (&StepProgress, &string)                          = missing_status
	resolve_cursor_region          fn (&PromptInput, ZetaFormat) ResolvedCursorRegion   = missing_resolve
	format_zeta_prompt             fn (&PromptInput, ZetaFormat) ?string                = missing_zeta
	get_prefill                    fn (&PromptInput, ZetaFormat) string                 = missing_prefill
	format_expected_output         fn (&PromptInput, ZetaFormat, &string, ?int) !string = missing_expected
	get_prompt                     fn (&string) string = missing_prompt
	related_files_within_budget    fn (&[]RelatedFile, &string, &string, int) string          = missing_related
	active_diagnostics_with_budget fn (&[]string, ?u32, int) string                           = missing_diagnostics
	unified_diff_with_context      fn (&string, &string, u32, u32, u32) string                = missing_diff
	actual_cursor                  fn (&string, int, &string, &string, int, int) ActualCursor = missing_cursor
	build_marker_table             fn (&PromptInput) []SnippetMarkers                         = missing_markers
	locate_cursor                  fn (&PromptInput) ?RelatedFileCursor                       = missing_locate
	marker_tag_prefix              string                   = '<|marker_'
	extract_marker_span            fn (&string) !MarkerSpan = missing_span
	build_patch_from_spans         fn (&PromptInput, &[]MarkerSpan, &string) !SpanPatch = missing_patch
	edit_history_within_budget     fn (&[]string, &string, &string, int, int) string    = missing_history
	max_edit_event_count           fn (ZetaFormat) int = missing_count
	write_snippet                  fn (&string, &[]Marker, ?CursorInsertion, &string) string = missing_write
	rows_omitted_after_excerpt     fn (&RelatedExcerpt, ?int, int) bool                      = missing_omitted
}

fn missing_retrieve_context(mut _ Example, _ arc.Arc[NativeResource], _ &ExampleProgress, _ []ContextRetrievalType, _ bool, _ arc.Arc[NativeResource]) ! {
	return error('promptformat: connect LSP context retrieval (type=Lsp, false)')
}

fn missing_ensure_cursor(mut _ PromptInput) {
	panic('promptformat: connect hashed_regions.ensure_cursor_file_excerpt')
}

fn missing_start(_ &ExampleProgress, _ ProgressStep) StepProgress {
	panic('promptformat: connect progress.start(FormatPrompt)')
}

fn missing_status(_ &StepProgress, _ &string) {
	panic('promptformat: connect progress.set_substatus')
}

fn missing_resolve(_ &PromptInput, _ ZetaFormat) ResolvedCursorRegion {
	panic('promptformat: connect resolve_cursor_region')
}

fn missing_zeta(_ &PromptInput, _ ZetaFormat) ?string {
	panic('promptformat: connect format_zeta_prompt')
}

fn missing_prefill(_ &PromptInput, _ ZetaFormat) string {
	panic('promptformat: connect get_prefill')
}

fn missing_expected(_ &PromptInput, _ ZetaFormat, _ &string, _ ?int) !string {
	return error('promptformat: connect format_expected_output')
}

fn missing_prompt(_ &string) string { panic('promptformat: connect prompt_assets.get_prompt') }

fn missing_related(_ &[]RelatedFile, _ &string, _ &string, _ int) string {
	panic('promptformat: connect format_related_files_within_budget')
}

fn missing_diagnostics(_ &[]string, _ ?u32, _ int) string {
	panic('promptformat: connect format_active_buffer_diagnostics_with_budget')
}

fn missing_diff(_ &string, _ &string, _ u32, _ u32, _ u32) string {
	panic('promptformat: connect language.unified_diff_with_context')
}

fn missing_cursor(_ &string, _ int, _ &string, _ &string, _ int, _ int) ActualCursor {
	panic('promptformat: connect ActualCursor.from_editable_region')
}

fn missing_markers(_ &PromptInput) []SnippetMarkers {
	panic('promptformat: connect hashed_regions.build_marker_table')
}

fn missing_locate(_ &PromptInput) ?RelatedFileCursor {
	panic('promptformat: connect hashed_regions.locate_cursor_in_related_files')
}

fn missing_span(_ &string) !MarkerSpan {
	return error('promptformat: connect hashed_regions.extract_marker_span')
}

fn missing_patch(_ &PromptInput, _ &[]MarkerSpan, _ &string) !SpanPatch {
	return error('promptformat: connect hashed_regions.build_patch_from_spans')
}

fn missing_history(_ &[]string, _ &string, _ &string, _ int, _ int) string {
	panic('promptformat: connect format_edit_history_within_budget')
}

fn missing_count(_ ZetaFormat) int {
	panic('promptformat: connect max_edit_event_count_for_format')
}

fn missing_write(_ &string, _ &[]Marker, _ ?CursorInsertion, _ &string) string {
	panic('promptformat: connect hashed_regions.write_snippet_with_markers')
}

fn missing_omitted(_ &RelatedExcerpt, _ ?int, _ int) bool {
	panic('promptformat: connect rows_omitted_after_excerpt')
}
