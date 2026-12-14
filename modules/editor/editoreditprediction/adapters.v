// SPDX-License-Identifier: GPL-3.0-or-later
module editoreditprediction

import sync.arc

pub enum EffectKind {
	notify
	hide_context_menu
	unfold
	select
	clear_row_highlights
	highlight_rows
	autoscroll_fit
	edit
	input_handled
	replace_selections
	splice_inlays
	clear_highlights
	highlight_text
	set_scroll_position
	selection_history
	telemetry
}

pub enum SelectionScroll {
	none
	newest
}

// Owning commands are the missing Editor/Buffer/GPUI primitives. The adapter
// executes them in call order; edits must update Editor.snapshot/selection and
// last_transaction_id before returning so post-edit anchor resolution is fresh.
pub struct Effect implements IClone {
pub:
	kind               EffectKind
	target             Anchor
	ranges             []AnchorRange
	edits              []Edit
	inlays             []Inlay
	remove_inlay_ids   []u64
	text               string
	style              HighlightStyle
	scroll             SelectionScroll
	inclusive          bool
	autoscroll         bool
	selection          Selection
	transaction_id     u64
	x                  f64
	y                  f64
	provider           string
	prediction_id      string
	has_prediction_id  bool
	accepted           bool
	file_extension     string
	has_file_extension bool
}

pub struct NativeOpenResult implements Owned {
pub:
	is_editor bool
	editor    NativeResource
}

pub struct OpenEditorTask implements Owned {
pub:
	workspace  arc.Arc[NativeResource]
	task       NativeResource
	target     Point
	error_text string
	host       Host
}

// All callbacks are static. Their parameters borrow unless passed by value.
// Native IDs always travel with retained owners for delayed/async operations.
pub struct Host {
pub:
	snapshot                        fn (&Editor) MultiBufferSnapshot                    = model_snapshot
	map_position                    fn (&MultiBufferSnapshot, Anchor) ?BufferPosition   = missing_position
	map_range_to_buffer             fn (&MultiBufferSnapshot, AnchorRange) ?AnchorRange = missing_map_range
	map_buffer_range                fn (&MultiBufferSnapshot, AnchorRange) ?AnchorRange = missing_map_range
	anchor_in_excerpt               fn (&MultiBufferSnapshot, Anchor) ?Anchor           = missing_excerpt
	anchor_offset                   fn (&MultiBufferSnapshot, Anchor) int               = missing_offset
	anchor_point                    fn (&MultiBufferSnapshot, Anchor) Point             = missing_point
	buffer_anchor_point             fn (&BufferSnapshot, Anchor) Point                  = missing_buffer_point
	anchor_before                   fn (&MultiBufferSnapshot, Point) Anchor             = missing_point_anchor
	anchor_after                    fn (&MultiBufferSnapshot, Point) Anchor             = missing_point_anchor
	anchor_after_offset             fn (&MultiBufferSnapshot, int) Anchor               = missing_offset_anchor
	bias_right                      fn (&MultiBufferSnapshot, Anchor) Anchor            = missing_bias
	line_len                        fn (&MultiBufferSnapshot, int) int                  = missing_line_len
	line_whitespace_upto            fn (&MultiBufferSnapshot, Anchor) bool              = missing_whitespace
	suggested_indent                fn (&MultiBufferSnapshot, int) ?int                 = missing_indent
	display_row                     fn (&PositionMap, Anchor) int                       = missing_display_row
	resolve_scroll                  fn (ScrollAnchor, &PositionMap) ScrollAnchor        = missing_scroll
	ai_disabled                     fn (&BufferSnapshot) bool                                    = missing_ai_setting
	scope_settings                  fn (&BufferSnapshot, Anchor) ScopeSettings                   = missing_scope_settings
	provider_enabled                fn (&Provider, &BufferSnapshot, Anchor) bool                 = missing_enabled
	provider_suggest                fn (&Provider, &BufferSnapshot, Anchor) ?Suggestion          = missing_suggest
	provider_refresh                fn (&Provider, &BufferSnapshot, Anchor, u64, RequestTrigger) = missing_refresh
	provider_accept                 fn (&Provider)                                                = missing_accept
	provider_discard                fn (&Provider, DiscardReason)                                 = missing_discard
	provider_did_show               fn (&Provider, SuggestionDisplayType)                         = missing_did_show
	provider_show_in_menu           fn (&Provider) bool                                           = model_show_in_menu
	provider_supports_jump          fn (&Provider) bool                                           = model_supports_jump
	provider_show_tab_accept_marker fn (&Provider) bool                                           = model_show_tab_marker
	debounce_millis                 fn (&string) u64                                              = missing_debounce
	observe                         fn (&Provider, arc.Weak[NativeResource]) !ProviderObservation = missing_observe
	bindings                        fn (&Editor, Granularity) []KeyBinding                        = missing_bindings
	theme                           fn () ThemeStatus = missing_theme
	highlight_edits                 fn (&BufferSnapshot, &[]Edit, &EditPreview, bool) HighlightedText = missing_highlight_edits
	effect                          fn (mut Editor, Effect) !                     = missing_effect
	telemetry                       fn (&NativeResource, Effect) !                = missing_telemetry
	is_alphabetic                   fn (rune) bool                                = missing_alphabetic
	is_whitespace                   fn (rune) bool                                = missing_character_whitespace
	now_millis                      fn () i64                                     = missing_now
	find_project_path               fn (&NativeResource, &string) ?string         = missing_project_path
	open_path                       fn (&NativeResource, &string) !NativeResource = missing_open
	await_open                      fn (&NativeResource) !NativeOpenResult        = missing_await_open
	navigate                        fn (&NativeResource, Point) !                 = missing_navigate
	detach_task                     fn (OpenEditorTask)         = missing_detach
	file_name                       fn (&BufferSnapshot) string = missing_file_name
	debug_path                      fn (&BufferSnapshot) string = missing_debug_path
}

fn model_snapshot(editor &Editor) MultiBufferSnapshot { return editor.snapshot.clone() }

fn missing_release(id u64) { panic('missing native release for resource ${id}') }

fn missing_position(_ &MultiBufferSnapshot, _ Anchor) ?BufferPosition {
	panic('missing MultiBuffer::text_anchor_for_position')
}

fn missing_map_range(_ &MultiBufferSnapshot, _ AnchorRange) ?AnchorRange {
	panic('missing MultiBuffer anchor-range mapping')
}

fn missing_excerpt(_ &MultiBufferSnapshot, _ Anchor) ?Anchor {
	panic('missing MultiBuffer::anchor_in_excerpt')
}

fn missing_offset(_ &MultiBufferSnapshot, _ Anchor) int {
	panic('missing CRDT anchor-to-offset resolution')
}

fn missing_point(_ &MultiBufferSnapshot, _ Anchor) Point {
	panic('missing multibuffer anchor-to-point resolution')
}

fn missing_buffer_point(_ &BufferSnapshot, _ Anchor) Point {
	panic('missing buffer anchor-to-point resolution')
}

fn missing_point_anchor(_ &MultiBufferSnapshot, _ Point) Anchor {
	panic('missing multibuffer point-to-anchor resolution')
}

fn missing_offset_anchor(_ &MultiBufferSnapshot, _ int) Anchor {
	panic('missing multibuffer offset-to-anchor resolution')
}

fn missing_bias(_ &MultiBufferSnapshot, _ Anchor) Anchor { panic('missing anchor bias_right') }

fn missing_line_len(_ &MultiBufferSnapshot, _ int) int { panic('missing multibuffer line length') }

fn missing_whitespace(_ &MultiBufferSnapshot, _ Anchor) bool {
	panic('missing line whitespace query')
}

fn missing_indent(_ &MultiBufferSnapshot, _ int) ?int {
	panic('missing suggested-indents callback')
}

fn missing_display_row(_ &PositionMap, _ Anchor) int {
	panic('missing display-map point resolution')
}

fn missing_scroll(_ ScrollAnchor, _ &PositionMap) ScrollAnchor {
	panic('missing scroll-anchor position resolution')
}

fn missing_ai_setting(_ &BufferSnapshot) bool { panic('missing DisableAiSettings query') }

fn missing_scope_settings(_ &BufferSnapshot, _ Anchor) ScopeSettings {
	panic('missing language/file/scope edit-prediction settings')
}

fn missing_enabled(_ &Provider, _ &BufferSnapshot, _ Anchor) bool {
	panic('missing provider is_enabled')
}

fn missing_suggest(_ &Provider, _ &BufferSnapshot, _ Anchor) ?Suggestion {
	panic('missing provider suggest')
}

fn missing_refresh(_ &Provider, _ &BufferSnapshot, _ Anchor, _ u64, _ RequestTrigger) {
	panic('missing provider refresh')
}

fn missing_accept(_ &Provider) { panic('missing provider accept') }

fn missing_discard(_ &Provider, _ DiscardReason) { panic('missing provider discard') }

fn missing_did_show(_ &Provider, _ SuggestionDisplayType) { panic('missing provider did_show') }

fn missing_debounce(_ &string) u64 { panic('missing delegate debounce settings') }

fn missing_observe(_ &Provider, _ arc.Weak[NativeResource]) !ProviderObservation {
	return error('missing GPUI observe_in subscription')
}

fn missing_bindings(_ &Editor, _ Granularity) []KeyBinding {
	panic('missing window bindings_for_action_in_context')
}

fn missing_theme() ThemeStatus { panic('missing theme status colors') }

fn missing_highlight_edits(_ &BufferSnapshot, _ &[]Edit, _ &EditPreview, _ bool) HighlightedText {
	panic('missing EditPreview::highlight_edits')
}

fn missing_effect(mut _ Editor, effect Effect) ! {
	return error('missing Editor/Buffer/GPUI effect: ${effect.kind}')
}

fn missing_now() i64 { panic('missing monotonic clock') }

fn missing_project_path(_ &NativeResource, _ &string) ?string {
	panic('missing workspace project path resolution')
}

fn missing_open(_ &NativeResource, _ &string) !NativeResource {
	return error('missing workspace open_path')
}

fn missing_await_open(_ &NativeResource) !NativeOpenResult {
	return error('missing workspace open future')
}

fn missing_navigate(_ &NativeResource, _ Point) ! {
	return error('missing Editor::go_to_singleton_buffer_point')
}

fn missing_detach(_ OpenEditorTask) { panic('missing foreground executor detach_and_log_err') }

fn missing_telemetry(_ &NativeResource, _ Effect) ! { return error('missing telemetry event sink') }

fn missing_alphabetic(_ rune) bool { panic('missing Unicode Alphabetic property') }

fn missing_character_whitespace(_ rune) bool { panic('missing Unicode White_Space property') }

fn model_show_in_menu(provider &Provider) bool { return provider.show_in_menu }

fn model_supports_jump(provider &Provider) bool { return provider.supports_jump }

fn model_show_tab_marker(provider &Provider) bool { return provider.show_tab_accept_marker }

fn missing_file_name(_ &BufferSnapshot) string { panic('missing file.file_name(cx)') }

fn missing_debug_path(_ &BufferSnapshot) string {
	panic('missing native Option<Path> Debug formatter')
}
