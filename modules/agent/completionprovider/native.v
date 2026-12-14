// SPDX-License-Identifier: GPL-3.0-or-later
module completionprovider

import sync.arc

// External functions only. Missing implementations return named errors. A start
// callback owns all asynchronous captures until release_task; borrowed arguments
// must be copied/retained before returning. A zero branch job means no repository.
pub struct NativeApi {
pub:
	icon_path          fn (u64, string) !string                  = missing_icon_path
	buffer_line_prefix fn (u64, &Handle, Anchor) !LinePrefix     = missing_line_prefix
	buffer_anchor_at   fn (u64, &Handle, int, Bias) !Anchor      = missing_buffer_anchor
	downgrade_handle   fn (u64, HandleKind, NativeIdentity) u64  = missing_downgrade
	upgrade_handle     fn (u64, HandleKind, u64) ?NativeIdentity = missing_upgrade
	release_weak       fn (u64, HandleKind, u64)                 = ignore_weak

	workspace_snapshot      fn (u64, &Handle) !WorkspaceSnapshot           = missing_workspace_snapshot
	terminal_selection      fn (u64, &Handle) !OptionalText                = missing_terminal_selection
	adjusted_selections     fn (u64, &Handle) ![]SelectionPoint            = missing_adjusted_selections
	buffer_location         fn (u64, &Handle, Point, Bias) !LocationResult = missing_buffer_location
	buffer_line_range       fn (u64, &Handle, int) !AnchorRange            = missing_buffer_line_range
	anchor_offset           fn (u64, &Handle, Anchor) !int                 = missing_anchor_offset
	mentions                fn (u64, &Handle) ![]MentionUri                = missing_mentions
	absolute_path           fn (u64, &Handle, &ProjectPath) !OptionalText  = missing_absolute_path
	sessions                fn (u64) ![]ThreadMetadata                     = missing_sessions
	start_strings           fn (u64, &[]StringCandidate, &string, bool, bool, int, &arc.Atomic[bool]) !u64 = missing_start_strings
	poll_strings            fn (u64, u64) !StringPoll = missing_poll_strings
	start_paths             fn (u64, &[]PathCandidateSet, &string, &OptionalText, bool, int, &arc.Atomic[bool]) !u64 = missing_start_paths
	poll_paths              fn (u64, u64) !PathPoll         = missing_poll_paths
	start_symbols           fn (u64, &Handle, &string) !u64 = missing_start_symbols
	poll_symbols            fn (u64, u64) !SymbolPoll       = missing_poll_symbols
	start_branch            fn (u64, &Handle, bool) !u64    = missing_start_branch
	poll_branch             fn (u64, u64) !BranchPoll       = missing_poll_branch
	parse_url               fn (u64, &string) !string       = missing_parse_url
	mention_link            fn (u64, &MentionUri) !string   = missing_mention_link
	mention_uri             fn (u64, &MentionUri) !string   = missing_mention_uri
	mention_icon            fn (u64, &MentionUri) !string   = missing_mention_icon
	mention_name            fn (u64, &MentionUri) !string   = missing_mention_name
	defer                   fn (u64, Deferred) !            = missing_defer
	confirm_mention         fn (u64, &Handle, &Handle, &Handle, &string, Anchor, int, &MentionUri, bool) ! = missing_confirm_mention
	confirm_selections      fn (u64, &Handle, &Handle, &WeakHandle, AnchorRange, &[]EditorCapture) !       = missing_confirm_selections
	anchor_in_excerpt       fn (u64, &Handle, Anchor) !NumberResult = missing_anchor_in_excerpt
	anchor_after            fn (u64, &Handle, int) !Anchor          = missing_anchor_after
	insert_fold_crease      fn (u64, &Handle, &MentionUri, &string, &string, AnchorRange) !NumberResult = missing_insert_fold_crease
	insert_terminal_mention fn (u64, &Handle, u64, &MentionUri, &string) ! = missing_insert_terminal_mention
	release                 fn (u64)                       = ignore_id
	release_handle          fn (u64, HandleKind, u64, u64) = ignore_handle
	release_task            fn (u64, TaskKind, u64, bool)  = ignore_task
	log_error               fn (u64, &string)              = log_error
}

fn missing_workspace_snapshot(_ u64, _ &Handle) !WorkspaceSnapshot {
	return error('missing Workspace.read adapter')
}

fn missing_terminal_selection(_ u64, _ &Handle) !OptionalText {
	return error('missing TerminalView.terminal.last_content adapter')
}

fn missing_adjusted_selections(_ u64, _ &Handle) ![]SelectionPoint {
	return error('missing Editor.selections.all_adjusted adapter')
}

fn missing_buffer_location(_ u64, _ &Handle, _ Point, _ Bias) !LocationResult {
	return error('missing MultiBuffer.text_anchor_for_position adapter')
}

fn missing_buffer_line_range(_ u64, _ &Handle, _ int) !AnchorRange {
	return error('missing BufferSnapshot.line_len/anchors adapter')
}

fn missing_anchor_offset(_ u64, _ &Handle, _ Anchor) !int {
	return error('missing Anchor.to_offset adapter')
}

fn missing_mentions(_ u64, _ &Handle) ![]MentionUri {
	return error('missing MentionSet.mentions adapter')
}

fn missing_absolute_path(_ u64, _ &Handle, _ &ProjectPath) !OptionalText {
	return error('missing Project.absolute_path adapter')
}

fn missing_sessions(_ u64) ![]ThreadMetadata {
	return error('missing ThreadMetadataStore.entries adapter')
}

fn missing_start_strings(_ u64, _ &[]StringCandidate, _ &string, _ bool, _ bool, _ int, _ &arc.Atomic[bool]) !u64 {
	return error('missing fuzzy.match_strings adapter')
}

fn missing_poll_strings(_ u64, _ u64) !StringPoll {
	return error('missing fuzzy.match_strings await adapter')
}

fn missing_start_paths(_ u64, _ &[]PathCandidateSet, _ &string, _ &OptionalText, _ bool, _ int, _ &arc.Atomic[bool]) !u64 {
	return error('missing fuzzy.match_path_sets adapter')
}

fn missing_poll_paths(_ u64, _ u64) !PathPoll {
	return error('missing fuzzy.match_path_sets await adapter')
}

fn missing_start_symbols(_ u64, _ &Handle, _ &string) !u64 {
	return error('missing Project.symbols adapter')
}

fn missing_poll_symbols(_ u64, _ u64) !SymbolPoll {
	return error('missing Project.symbols await adapter')
}

fn missing_start_branch(_ u64, _ &Handle, _ bool) !u64 {
	return error('missing active_repository.default_branch adapter')
}

fn missing_poll_branch(_ u64, _ u64) !BranchPoll {
	return error('missing default_branch receiver adapter')
}

fn missing_parse_url(_ u64, _ &string) !string { return error('missing url.Url.parse adapter') }

fn missing_mention_link(_ u64, _ &MentionUri) !string {
	return error('missing MentionUri.as_link adapter')
}

fn missing_mention_uri(_ u64, _ &MentionUri) !string {
	return error('missing MentionUri.to_uri adapter')
}

fn missing_mention_icon(_ u64, _ &MentionUri) !string {
	return error('missing MentionUri.icon_path adapter')
}

fn missing_mention_name(_ u64, _ &MentionUri) !string {
	return error('missing MentionUri.name adapter')
}

fn missing_defer(_ u64, _ Deferred) ! { return error('missing Window.defer/App.defer adapter') }

fn missing_confirm_mention(_ u64, _ &Handle, _ &Handle, _ &Handle, _ &string, _ Anchor, _ int, _ &MentionUri, _ bool) ! {
	return error('missing MentionSet.confirm_mention_completion adapter')
}

fn missing_confirm_selections(_ u64, _ &Handle, _ &Handle, _ &WeakHandle, _ AnchorRange, _ &[]EditorCapture) ! {
	return error('missing MentionSet.confirm_mention_for_selection adapter')
}

fn missing_anchor_in_excerpt(_ u64, _ &Handle, _ Anchor) !NumberResult {
	return error('missing MultiBufferSnapshot.anchor_in_excerpt adapter')
}

fn missing_anchor_after(_ u64, _ &Handle, _ int) !Anchor {
	return error('missing MultiBufferSnapshot.anchor_after adapter')
}

fn missing_insert_fold_crease(_ u64, _ &Handle, _ &MentionUri, _ &string, _ &string, _ AnchorRange) !NumberResult {
	return error('missing Editor.insert_creases/fold_creases adapter')
}

fn missing_insert_terminal_mention(_ u64, _ &Handle, _ u64, _ &MentionUri, _ &string) ! {
	return error('missing MentionSet.insert_mention adapter')
}

fn ignore_id(_ u64) {}

fn ignore_handle(_ u64, _ HandleKind, _ u64, _ u64) {}

fn ignore_task(_ u64, _ TaskKind, _ u64, _ bool) {}

fn log_error(_ u64, value &string) { eprintln(*value) }

// Required delegate operations must be installed by the embedding conversation.
pub struct DelegateApi {
pub:
	supported_modes            fn (u64) []PromptContextType  = no_modes
	supports_images            fn (u64) bool                 = no_images
	available_commands         fn (u64) []AvailableCommand   = no_commands
	available_skills           fn (u64) []AvailableSkill     = no_skills
	available_local_commands   fn (u64) []PromptLocalCommand = no_local_commands
	run_local_command          fn (u64, PromptLocalCommand)  = ignore_local_command
	confirm_command            fn (u64)                      = missing_confirm_command
	slash_autocomplete_invoked fn (u64)                      = ignore_id
	release                    fn (u64)                      = ignore_id
}

fn no_modes(_ u64) []PromptContextType { return []PromptContextType{} }

fn no_images(_ u64) bool { return false }

fn no_commands(_ u64) []AvailableCommand { return []AvailableCommand{} }

fn no_skills(_ u64) []AvailableSkill { return []AvailableSkill{} }

fn no_local_commands(_ u64) []PromptLocalCommand { return []PromptLocalCommand{} }

fn ignore_local_command(_ u64, _ PromptLocalCommand) {}

fn missing_confirm_command(_ u64) {
	panic('missing PromptCompletionProviderDelegate.confirm_command adapter')
}

fn missing_downgrade(_ u64, _ HandleKind, _ NativeIdentity) u64 {
	panic('missing native WeakEntity downgrade adapter')
}

fn missing_upgrade(_ u64, _ HandleKind, _ u64) ?NativeIdentity {
	panic('missing native WeakEntity upgrade adapter')
}

fn ignore_weak(_ u64, _ HandleKind, _ u64) {}

fn missing_line_prefix(_ u64, _ &Handle, _ Anchor) !LinePrefix {
	return error('missing Buffer line prefix adapter')
}

fn missing_buffer_anchor(_ u64, _ &Handle, _ int, _ Bias) !Anchor {
	return error('missing BufferSnapshot.anchor_before/after adapter')
}

fn missing_icon_path(_ u64, _ string) !string { return error('missing IconName.path adapter') }
