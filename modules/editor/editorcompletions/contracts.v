// SPDX-License-Identifier: GPL-3.0-or-later
module editorcompletions

// These are imported-service contracts, not implementations of source-local
// editor logic. Every by-value Entity, Snapshot, Provider, CompletionList and
// Operation is consumed. Implementations must own retained callbacks/captures.
// spawn owns its Job and must release it when cancelled; it must not invoke a
// GUI job inline while the caller still holds the editor write guard.
pub interface EditorApi {
	spawn(job Job) Task
	multi_snapshot(context &Entity) Snapshot
	buffer_snapshot(buffer &Entity) Snapshot
	buffer_for_id(context &Entity, id u64) ?Entity
	visible_range(context &Entity, snapshot &Snapshot) AnchorRange
	worktree_for_id(project &Entity, id u64) ?Entity
	entry_for_id(worktree &Entity, id u64) ?WorktreeEntry
	text_system(context &Entity) Entity
	create_style(context &Entity) Entity
	rem_size(context &Entity) f32
	shared_scroll_anchor(context &Entity) Entity
	visible_rows(context &Entity) ?f32
	vertical_scroll_margin(context &Entity) f32
	words(snapshot Snapshot, range ByteRange, skip_digits bool) Operation
	snippet_work(project &Entity, buffer &Entity, position Anchor) SnippetWork
	background_snippets(job SnippetJob) Operation
	project_is_via_collab(project &Entity) bool
	on_type_format(project &Entity, buffer Entity, position Anchor, input string, push_to_host_history bool) ?Operation
	wait_for_autoindent(buffer &Entity) ?Operation
	edited_ranges(buffer &Entity, transaction Transaction) []ByteRange
	push_transaction(buffer &Entity, transaction Transaction)
	finalize_buffer_transaction(buffer &Entity)
	effect(context &Entity, effect Effect)
	create_menu(init &MenuInit) Entity
	filter_existing_menu(menu &Menu, query string, position Anchor, buffer &Entity, providers []Provider) Operation
	async_filter(menu &Menu, query string, position Anchor, buffer Entity) Operation
	set_filter_results(menu &Menu, entries &[]MenuEntry, providers []Provider) MenuFilterResult
	menu_scroll_handle(menu &Menu) Entity
	code_action_scroll_handle(menu &Entity) Entity
	preserve_markdown_cache(menu &Menu, previous &Menu)
	workspace_languages(context &Entity) []Entity
	is_focused(context &Entity) bool
	editor_settings() EditorSettings
	process_completion_for_edit(completion &Completion, intent CompletionIntent, buffer &Entity, position Anchor) CompletionEdit
	begin_transaction(context &Entity)
	insert_snippet(context &Entity, ranges &[]ByteRange, snippet SnippetEdit) !
	edit(context &Entity, ranges &[]AnchorRange, text &string, autoindent ?int)
	new_linked_edits(context &Entity) Entity
	push_linked_edit(linked &Entity, context &Entity, range AnchorRange, text &string)
	apply_linked_edits(linked &Entity)
	end_transaction(context &Entity) ?u64
	invalidate_autoclose(context &Entity, selections &[]Selection, snapshot &Snapshot)
	lsp_store(project &Entity) Entity
	minimum_buffer_range(buffer_id u64) AnchorRange
	execute_commands(lsp_store &Entity, server_id uint) ?[]string
	apply_code_action(lsp_store &Entity, buffer Entity, action CodeAction, push_to_history bool) Operation
	workspace(context &Entity) ?Entity
	open_project_transaction(editor WeakEditor, workspace WeakEntity, transaction Entity, title string) Operation
	merge_transactions(context &Entity, additional u64, initial u64)
	project_completions(project &Entity, buffer &Entity, position Anchor, context CompletionContext) Operation
	resolve_completions(project &Entity, buffer Entity, indices []int, completions CompletionList) Operation
	additional_edits(project &Entity, buffer Entity, completions CompletionList, index int, push_to_history bool, ranges []AnchorRange) Operation
	log_error(message &string)
}

pub enum EffectKind {
	hide_context_menu
	hide_hover
	update_edit_prediction
	discard_prediction_ignored
	discard_prediction_rejected
	notify
	refresh_document_highlights
	select_anchors_no_scroll
	stop_propagation
	input_handled
	refresh_prediction_completion_accepted
	invalidate_autoclose_regions
	show_signature_help
	finalize_last_transaction
}

pub struct Effect implements Owned {
pub:
	kind                   EffectKind
	text                   string
	selections             []Selection
	refresh_debounce       bool
	refresh_user_requested bool
}

pub struct SnippetWork implements Owned {
pub:
	snapshot   Snapshot
	cursor     Anchor
	text       string
	position   int
	scopes     []SnippetScope
	classifier SnippetClassifier
	unicode    SnippetUnicode
	matcher    SnippetFuzzyMatcher
}

pub interface CompletionProvider {
	completions(buffer &Entity, position Anchor, context CompletionContext, editor_context &Entity) Operation
	resolve_completions(buffer Entity, indices []int, completions CompletionList, editor_context &Entity) Operation
	apply_additional_edits_for_completion(buffer Entity, completions CompletionList, index int, push_to_history bool, ranges []AnchorRange, editor_context &Entity) Operation
	is_completion_trigger(buffer &Entity, position Anchor, text &string, trigger_in_words bool) bool
	selection_changed(mat ?&SnippetStringMatch, editor_context &Entity)
	sort_completions() bool
	filter_completions() bool
	show_snippets() bool
}

// GPUI tasks capture a weak editor, so a pending completion cannot keep its
// editor alive. The executor owns this sum and therefore all pending futures.
pub type Job = CompletionJob | FilterJob | FormatJob | MenuJob

pub fn run_job(mut job Job) ! {
	match mut job {
		CompletionJob { job.run()! }
		FilterJob { job.run()! }
		FormatJob { job.run()! }
		MenuJob { job.run()! }
	}
}
