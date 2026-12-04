// SPDX-License-Identifier: GPL-3.0-or-later
module inlineprompt

import sync.arc

pub struct Host {
pub:
	new_owner               fn () arc.Arc[inlineprompt.Resource]                      = missing_new_owner
	new_editor              fn (EditorConfig, &Window) arc.Arc[inlineprompt.Resource] = missing_new_editor
	editor_focus            fn (&Resource) arc.Arc[inlineprompt.Resource]             = missing_editor_focus
	contains_focus          fn (&Resource, &Window) bool      = missing_contains_focus
	focus                   fn (&Resource, &Window)           = missing_focus
	subscribe_editor        fn (&Resource, &Window) Resource  = missing_subscribe_editor
	observe_codegen         fn (&Resource, ModeKind) Resource = missing_observe_codegen
	set_completion_provider fn (&Resource, arc.Weak[inlineprompt.Resource], arc.Arc[inlineprompt.Resource], arc.Weak[inlineprompt.Resource]) = missing_set_completion_provider
	show_cursor             fn (&Resource, bool)                   = missing_show_cursor
	editor_text             fn (&Resource) string                  = missing_editor_text
	set_editor_text         fn (&Resource, &string, &Window)       = missing_set_editor_text
	move_cursor             fn (&Resource, bool, &Window)          = missing_move_cursor
	editor_snapshot         fn (&Resource, &Window) EditorSnapshot = missing_editor_snapshot
	editor_menu             fn (&Resource) MenuState               = missing_editor_menu
	editor_max_row          fn (&Resource) u32                     = missing_editor_max_row
	set_read_only           fn (&Resource, bool)                   = missing_set_read_only
	insert_text             fn (&Resource, &string, &Window)       = missing_insert_text
	show_completions        fn (&Resource, &Window)                = missing_show_completions
	new_mentions            fn (arc.Weak[inlineprompt.Resource], arc.Arc[inlineprompt.Resource]) arc.Arc[inlineprompt.Resource] = missing_new_mentions
	mention_ids             fn (&Resource) map[u64]bool                   = missing_mention_ids
	clear_mentions          fn (&Resource) []MentionEntry                 = missing_clear_mentions
	set_mentions            fn (&Resource, []MentionEntry)                = missing_set_mentions
	remove_invalid_mentions fn (&Resource, &EditorSnapshot)               = missing_remove_invalid_mentions
	buffer_snapshot         fn (&Resource) arc.Arc[inlineprompt.Resource] = missing_buffer_snapshot
	anchor                  fn (&Resource, int, AnchorBias) Anchor        = missing_anchor
	crease_for_mention      fn (string, string, AnchorRange, arc.Weak[inlineprompt.Resource]) Crease = missing_crease_for_mention
	insert_creases          fn (&Resource, []Crease) []u64           = missing_insert_creases
	fold_creases            fn (&Resource, []Crease, bool, &Window)  = missing_fold_creases
	codegen_snapshot        fn (&Resource, ModeKind) CodegenSnapshot = missing_codegen_snapshot
	cycle_codegen           fn (&Resource, bool)                     = missing_cycle_codegen
	model_registry          fn () ModelRegistry                      = missing_model_registry
	new_model_picker        fn (ModelCallbacks, arc.Arc[inlineprompt.Resource], bool, &Window) arc.Arc[inlineprompt.Resource] = missing_new_model_picker
	new_model_selector      fn (arc.Arc[inlineprompt.Resource]) arc.Arc[inlineprompt.Resource] = missing_new_model_selector
	set_model_settings      fn (arc.Arc[inlineprompt.Resource], ModelSettingsEdit)             = missing_set_model_settings
	toggle_favorite         fn (&Model, bool, arc.Arc[inlineprompt.Resource])                  = missing_toggle_favorite
	active_model            fn (&Resource) []Model             = missing_active_model
	use_streaming_tools     fn (&Model) bool                   = missing_use_streaming_tools
	toggle_model_selector   fn (&Resource, &Window)            = missing_toggle_model_selector
	cycle_favorite_models   fn (&Resource, &Window)            = missing_cycle_favorite_models
	action_keybinding       fn (&string, &Window) OptionalText = missing_action_keybinding
	paste_images            fn (arc.Arc[inlineprompt.Resource], arc.Arc[inlineprompt.Resource], arc.Weak[inlineprompt.Resource], &Window) ?Resource = missing_paste_images
	detach                  fn (Resource) = missing_detach
	stop_propagation        fn ()         = missing_stop_propagation
	workspace_for_window    fn (&Window) ?arc.Arc[inlineprompt.Resource] = missing_workspace_for_window
	is_remote               fn (&Resource) bool           = missing_is_remote
	log_edit                fn (&Resource, &string, bool) = missing_log_edit
	telemetry               fn (TelemetryEvent)           = missing_telemetry
	show_toast              fn (&Resource, Toast)         = missing_show_toast
	write_clipboard         fn (&string)                  = missing_write_clipboard
	emit                    fn (PromptEditorEvent)        = missing_emit
	notify                  fn ()                         = missing_notify
	feedback_enabled        fn () bool                    = missing_feedback_enabled
	theme                   fn () ThemeSnapshot           = missing_theme
	window_text_style       fn (&Window) TextStyle        = missing_window_text_style
	markdown_state          fn (&Resource, &Window) arc.Arc[inlineprompt.Resource] = missing_markdown_state
	reset_markdown          fn (&Resource, &string)   = missing_reset_markdown
	resolve_agent_image     fn (&string) OptionalText = missing_resolve_agent_image
}

fn missing_new_owner() arc.Arc[inlineprompt.Resource] {
	panic('inlineprompt: implement GPUI entity lifetime registration')
}

fn missing_new_editor(_ EditorConfig, _ &Window) arc.Arc[inlineprompt.Resource] {
	panic('inlineprompt: implement Editor construction with explicit translated configuration')
}

fn missing_editor_focus(_ &Resource) arc.Arc[inlineprompt.Resource] {
	panic('inlineprompt: implement Editor::focus_handle')
}

fn missing_contains_focus(_ &Resource, _ &Window) bool {
	panic('inlineprompt: implement FocusHandle::contains_focused')
}

fn missing_focus(_ &Resource, _ &Window) { panic('inlineprompt: implement Window::focus') }

fn missing_subscribe_editor(_ &Resource, _ &Window) Resource {
	panic('inlineprompt: implement Context::subscribe_in editor events')
}

fn missing_observe_codegen(_ &Resource, _ ModeKind) Resource {
	panic('inlineprompt: implement codegen observation routes to local mode-specific callback')
}

fn missing_set_completion_provider(_ &Resource, _ arc.Weak[inlineprompt.Resource], _ arc.Arc[inlineprompt.Resource], _ arc.Weak[inlineprompt.Resource]) {
	panic('inlineprompt: implement Editor completion provider with local PromptEditorCompletionProviderDelegate')
}

fn missing_show_cursor(_ &Resource, _ bool) {
	panic('inlineprompt: implement Editor::set_show_cursor_when_unfocused')
}

fn missing_editor_text(_ &Resource) string { panic('inlineprompt: implement Editor::text') }

fn missing_set_editor_text(_ &Resource, _ &string, _ &Window) {
	panic('inlineprompt: implement Editor::set_text')
}

fn missing_move_cursor(_ &Resource, _ bool, _ &Window) {
	panic('inlineprompt: implement Editor::move_to_beginning/end')
}

fn missing_editor_snapshot(_ &Resource, _ &Window) EditorSnapshot {
	panic('inlineprompt: implement Editor snapshot/display snapshot with offsets and crease metadata')
}

fn missing_editor_menu(_ &Resource) MenuState {
	panic('inlineprompt: implement Editor context menu kind and visibility')
}

fn missing_editor_max_row(_ &Resource) u32 {
	panic('inlineprompt: implement Editor::max_point row')
}

fn missing_set_read_only(_ &Resource, _ bool) {
	panic('inlineprompt: implement Editor::set_read_only')
}

fn missing_insert_text(_ &Resource, _ &string, _ &Window) {
	panic('inlineprompt: implement Editor::insert')
}

fn missing_show_completions(_ &Resource, _ &Window) {
	panic('inlineprompt: implement Editor::show_completions')
}

fn missing_new_mentions(_ arc.Weak[inlineprompt.Resource], _ arc.Arc[inlineprompt.Resource]) arc.Arc[inlineprompt.Resource] {
	panic('inlineprompt: implement MentionSet::new with thread store')
}

fn missing_mention_ids(_ &Resource) map[u64]bool {
	panic('inlineprompt: implement MentionSet::creases')
}

fn missing_clear_mentions(_ &Resource) []MentionEntry {
	panic('inlineprompt: implement MentionSet::clear in original drain order')
}

fn missing_set_mentions(_ &Resource, _ []MentionEntry) {
	panic('inlineprompt: implement MentionSet::set_mentions')
}

fn missing_remove_invalid_mentions(_ &Resource, _ &EditorSnapshot) {
	panic('inlineprompt: implement MentionSet::remove_invalid')
}

fn missing_buffer_snapshot(_ &Resource) arc.Arc[inlineprompt.Resource] {
	panic('inlineprompt: implement Editor MultiBuffer snapshot')
}

fn missing_anchor(_ &Resource, _ int, _ AnchorBias) Anchor {
	panic('inlineprompt: implement MultiBufferSnapshot anchor_after/anchor_before')
}

fn missing_crease_for_mention(_ string, _ string, _ AnchorRange, _ arc.Weak[inlineprompt.Resource]) Crease {
	panic('inlineprompt: implement crease_for_mention with absent path/url/metadata extras')
}

fn missing_insert_creases(_ &Resource, _ []Crease) []u64 {
	panic('inlineprompt: implement Editor::insert_creases')
}

fn missing_fold_creases(_ &Resource, _ []Crease, _ bool, _ &Window) {
	panic('inlineprompt: implement Editor::fold_creases')
}

fn missing_codegen_snapshot(_ &Resource, _ ModeKind) CodegenSnapshot {
	panic('inlineprompt: implement BufferCodegen/TerminalCodegen read snapshot')
}

fn missing_cycle_codegen(_ &Resource, _ bool) {
	panic('inlineprompt: implement BufferCodegen::cycle_prev/next')
}

fn missing_model_registry() ModelRegistry {
	panic('inlineprompt: implement LanguageModelRegistry inline/default/alternative model snapshot')
}

fn missing_new_model_picker(_ ModelCallbacks, _ arc.Arc[inlineprompt.Resource], _ bool, _ &Window) arc.Arc[inlineprompt.Resource] {
	panic('inlineprompt: implement language_model_picker with local current/select/favorite callbacks')
}

fn missing_new_model_selector(_ arc.Arc[inlineprompt.Resource]) arc.Arc[inlineprompt.Resource] {
	panic('inlineprompt: implement LanguageModelSelector::new')
}

fn missing_set_model_settings(_ arc.Arc[inlineprompt.Resource], _ ModelSettingsEdit) {
	panic('inlineprompt: implement update_settings_file calling local ModelSettingsEdit.apply')
}

fn missing_toggle_favorite(_ &Model, _ bool, _ arc.Arc[inlineprompt.Resource]) {
	panic('inlineprompt: implement toggle_in_settings')
}

fn missing_active_model(_ &Resource) []Model {
	panic('inlineprompt: implement LanguageModelSelector::active_model zero/one result')
}

fn missing_use_streaming_tools(_ &Model) bool {
	panic('inlineprompt: implement CodegenAlternative::use_streaming_tools')
}

fn missing_toggle_model_selector(_ &Resource, _ &Window) {
	panic('inlineprompt: implement LanguageModelSelector::toggle')
}

fn missing_cycle_favorite_models(_ &Resource, _ &Window) {
	panic('inlineprompt: implement LanguageModelSelector::cycle_favorite_models')
}

fn missing_action_keybinding(_ &string, _ &Window) OptionalText {
	panic('inlineprompt: implement ui::text_for_action')
}

fn missing_paste_images(_ arc.Arc[inlineprompt.Resource], _ arc.Arc[inlineprompt.Resource], _ arc.Weak[inlineprompt.Resource], _ &Window) ?Resource {
	panic('inlineprompt: implement paste_images_as_context')
}

fn missing_detach(_ Resource) { panic('inlineprompt: implement Task::detach') }

fn missing_stop_propagation() { panic('inlineprompt: implement Context::stop_propagation') }

fn missing_workspace_for_window(_ &Window) ?arc.Arc[inlineprompt.Resource] {
	panic('inlineprompt: implement Workspace::for_window')
}

fn missing_is_remote(_ &Resource) bool {
	panic('inlineprompt: implement Workspace project is_via_remote_server')
}

fn missing_log_edit(_ &Resource, _ &string, _ bool) {
	panic('inlineprompt: implement Client telemetry log_edit_event')
}

fn missing_telemetry(_ TelemetryEvent) { panic('inlineprompt: implement telemetry::event') }

fn missing_show_toast(_ &Resource, _ Toast) {
	panic('inlineprompt: implement Workspace::show_toast with unique InlinePromptRating notification')
}

fn missing_write_clipboard(_ &string) {
	panic('inlineprompt: implement ClipboardItem::new_string and App::write_to_clipboard')
}

fn missing_emit(_ PromptEditorEvent) { panic('inlineprompt: implement PromptEditorEvent emission') }

fn missing_notify() { panic('inlineprompt: implement Context::notify') }

fn missing_feedback_enabled() bool {
	panic('inlineprompt: implement AgentSettings::enable_feedback')
}

fn missing_theme() ThemeSnapshot {
	panic('inlineprompt: implement ThemeSettings and active theme font/style snapshot')
}

fn missing_window_text_style(_ &Window) TextStyle {
	panic('inlineprompt: implement Window::text_style')
}

fn missing_markdown_state(_ &Resource, _ &Window) arc.Arc[inlineprompt.Resource] {
	panic('inlineprompt: implement Window::use_state Markdown::new empty state')
}

fn missing_reset_markdown(_ &Resource, _ &string) {
	panic('inlineprompt: implement Markdown::reset')
}

fn missing_resolve_agent_image(_ &string) OptionalText {
	panic('inlineprompt: implement resolve_agent_image with empty context')
}
