// SPDX-License-Identifier: GPL-3.0-or-later
module formatprompt

import strings
import sync.arc

// Typed placeholders for sibling zeta_prompt, headless, example, progress,
// language and prompt_assets services. Each receives borrows except the cloned
// Arc moved into context retrieval, and returns owned results. A native host
// may await asynchronous work internally; the portable entry waits for its
// completion before reading the resulting example, matching Rust's await order.
pub struct Host {
pub:
	retrieve_context       fn (mut Example, arc.Arc[AppState], &ExampleProgress, []ContextRetrievalType, bool, AsyncApp) ! = missing_retrieve_context
	ensure_cursor_excerpt  fn (mut PromptInput) !                               = missing_ensure_cursor_excerpt
	start_step             fn (&ExampleProgress, Step) !StepProgress            = missing_start_step
	set_substatus          fn (&StepProgress, &string) !                        = missing_set_substatus
	resolve_cursor_region  fn (&PromptInput, ZetaFormat) !ResolvedCursorRegion  = missing_resolve_cursor_region
	format_zeta_prompt     fn (&PromptInput, ZetaFormat) !OptionalString        = missing_format_zeta_prompt
	get_prefill            fn (&PromptInput, ZetaFormat) !string                = missing_get_prefill
	format_expected_output fn (&PromptInput, ZetaFormat, &string, ?int) !string = missing_format_expected_output
	get_prompt             fn (&string) !string = missing_get_prompt
	format_related_files   fn (&[]RelatedFile, &string, &string, int) !string          = missing_format_related_files
	format_diagnostics     fn (&[]Diagnostic, ?u32, int) !string                       = missing_format_diagnostics
	unified_diff           fn (&string, &string, u32, u32, u32) !string                = missing_unified_diff
	actual_cursor          fn (&string, int, &string, &string, int, int) !ActualCursor = missing_actual_cursor
	build_marker_table     fn (&PromptInput) ![]SnippetMarkers                         = missing_build_marker_table
	locate_cursor          fn (&PromptInput) ?RelatedFileCursor                        = missing_locate_cursor
	extract_marker_span    fn (&string) !MarkerSpan = missing_extract_marker_span
	build_patch            fn (&PromptInput, &[]MarkerSpan, &string) !PatchWithCursor = missing_build_patch
	format_history         fn (&[]EditEvent, &string, &string, int, int) !string      = missing_format_history
	max_edit_events        fn (ZetaFormat) !int = missing_max_edit_events
	write_snippet          fn (mut strings.Builder, &string, &[]Marker, ?CursorInjection) ! = missing_write_snippet
	rows_omitted           fn (&Excerpt, ?u32, u32) !bool = missing_rows_omitted
}

fn missing_retrieve_context(mut _ Example, _ arc.Arc[AppState], _ &ExampleProgress, _ []ContextRetrievalType, _ bool, _ AsyncApp) ! {
	return error('missing run_context_retrieval adapter')
}

fn missing_ensure_cursor_excerpt(mut _ PromptInput) ! {
	return error('missing ensure_cursor_file_excerpt adapter')
}

fn missing_start_step(_ &ExampleProgress, _ Step) !StepProgress {
	return error('missing ExampleProgress.start adapter')
}

fn missing_set_substatus(_ &StepProgress, _ &string) ! {
	return error('missing StepProgress.set_substatus adapter')
}

fn missing_resolve_cursor_region(_ &PromptInput, _ ZetaFormat) !ResolvedCursorRegion {
	return error('missing resolve_cursor_region adapter')
}

fn missing_format_zeta_prompt(_ &PromptInput, _ ZetaFormat) !OptionalString {
	return error('missing format_zeta_prompt adapter')
}

fn missing_get_prefill(_ &PromptInput, _ ZetaFormat) !string {
	return error('missing get_prefill adapter')
}

fn missing_format_expected_output(_ &PromptInput, _ ZetaFormat, _ &string, _ ?int) !string {
	return error('missing format_expected_output adapter')
}

fn missing_get_prompt(_ &string) !string {
	return error('missing prompt_assets.get_prompt adapter')
}

fn missing_format_related_files(_ &[]RelatedFile, _ &string, _ &string, _ int) !string {
	return error('missing format_related_files_within_budget adapter')
}

fn missing_format_diagnostics(_ &[]Diagnostic, _ ?u32, _ int) !string {
	return error('missing format_active_buffer_diagnostics_with_budget adapter')
}

fn missing_unified_diff(_ &string, _ &string, _ u32, _ u32, _ u32) !string {
	return error('missing language.unified_diff_with_context adapter')
}

fn missing_actual_cursor(_ &string, _ int, _ &string, _ &string, _ int, _ int) !ActualCursor {
	return error('missing ActualCursor.from_editable_region adapter')
}

fn missing_build_marker_table(_ &PromptInput) ![]SnippetMarkers {
	return error('missing hashed_regions.build_marker_table adapter')
}

fn missing_locate_cursor(_ &PromptInput) ?RelatedFileCursor { return none }

fn missing_extract_marker_span(_ &string) !MarkerSpan {
	return error('missing hashed_regions.extract_marker_span adapter')
}

fn missing_build_patch(_ &PromptInput, _ &[]MarkerSpan, _ &string) !PatchWithCursor {
	return error('missing hashed_regions.build_patch_from_spans adapter')
}

fn missing_format_history(_ &[]EditEvent, _ &string, _ &string, _ int, _ int) !string {
	return error('missing format_edit_history_within_budget adapter')
}

fn missing_max_edit_events(_ ZetaFormat) !int {
	return error('missing max_edit_event_count_for_format adapter')
}

fn missing_write_snippet(mut _ strings.Builder, _ &string, _ &[]Marker, _ ?CursorInjection) ! {
	return error('missing hashed_regions.write_snippet_with_markers adapter')
}

fn missing_rows_omitted(_ &Excerpt, _ ?u32, _ u32) !bool {
	return error('missing rows_omitted_after_excerpt adapter')
}
