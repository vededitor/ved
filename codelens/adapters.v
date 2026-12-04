// SPDX-License-Identifier: GPL-3.0-or-later
module codelens

import sync.arc

// Missing sibling-module APIs are explicit typed host contracts. Default
// callbacks fail loudly; they do not pretend a server, editor or native task ran.
pub struct Host {
pub:
	snapshot fn (&Editor) Snapshot = missing_snapshot
	anchor_in_excerpt fn (&Snapshot, Anchor) ?Anchor = missing_excerpt
	point fn (&Snapshot, Anchor) Point = missing_point
	indent_column fn (&Snapshot, u32) u32 = missing_indent
	buffer_offset fn (&Snapshot, Anchor) u64 = missing_offset
	buffer fn (&Editor, u64) ?arc.Arc[NativeResource] = missing_buffer
	language_name fn (&Editor, u64) ?string = missing_language
	path_style fn (&NativeResource) int = missing_path_style
	workspace_project fn (&NativeResource) arc.Arc[NativeResource] = missing_workspace_project
	client_command fn (&NativeResource, u64, &string, &[]string, int) ?ClientCommand = missing_client_command
	task_id_base fn (&TaskSource) string = missing_task_id_base
	resolve_task fn (&TaskTemplate, &string, &TaskContext) ?ResolvedTask = missing_resolve_task
	runnable_key fn (&Editor, u64, u64) ?RunnableKey = missing_runnable_key
	runnable_status fn (mut Editor, RunnableKey, RunnableTaskStatus) = missing_runnable_status
	schedule_task fn (&NativeResource, TaskSource, ResolvedTask, ?TaskCompletion, bool) = missing_schedule_task
	newest_selection_head fn (&Editor) Anchor = missing_head
	// url::Url::parse from the pinned lsp-types Uri deserializer; returns canonical URL text.
	parse_lsp_uri fn (&string) !string = missing_parse_lsp_uri
	navigation_entry fn (&Editor, Anchor) NavigationEntry = missing_navigation
	navigate fn (mut Editor, []HoverLink, NavigationEntry, bool) = missing_navigate
	lsp_data_buffers fn (&Editor, ?u64) []arc.Arc[NativeResource] = missing_lsp_buffers
	// The host implements Editor::spawn_lsp_data_tasks, including cancellation.
	spawn_fetches fn (mut Editor, ?u64, []FetchTask) = missing_spawn_fetches
	debounce fn () = missing_debounce
	fetch_actions fn (&NativeResource, &NativeResource) !FetchResult = missing_fetch
	log_error fn (&string) = default_log_error
	provider_capabilities fn (&NativeResource) []bool = missing_capabilities
	visible_ranges fn (&Editor) []VisibleRange = missing_visible
	resolve_code_lens fn (&NativeResource, &NativeResource, u64, u64) NativeResource = missing_resolve
	spawn_resolves fn (ResolveBatch) NativeResource = missing_spawn_resolves
	// Poll/await any completed request, as FuturesUnordered::next does. none
	// means the complete batch ended, not that it is temporarily pending.
	next_resolve fn (mut ResolveBatch) ?ResolveCompletion = missing_next_resolve
	remove_blocks fn (mut Editor, &[]u64) = missing_remove
	replace_blocks fn (mut Editor, []RendererReplacement) = missing_replace
	insert_blocks fn (mut Editor, []BlockProperties) []u64 = missing_insert
	notify fn (mut Editor) = missing_notify
	clear_lsp_tasks fn (mut Editor) = missing_clear
	select_anchor fn (mut Editor, Anchor) = missing_select
	apply_code_action fn (&NativeResource, &NativeResource, CodeAction, bool) = missing_apply
}

pub struct FetchResult implements Owned {
pub:
	has_actions bool
	actions map[u64]CodeAction
}

fn missing_snapshot(_ &Editor) Snapshot { panic('codelens: implement Host.snapshot') }
fn missing_excerpt(_ &Snapshot, _ Anchor) ?Anchor { panic('codelens: implement Host.anchor_in_excerpt') }
fn missing_point(_ &Snapshot, _ Anchor) Point { panic('codelens: implement Host.point') }
fn missing_indent(_ &Snapshot, _ u32) u32 { panic('codelens: implement Host.indent_column') }
fn missing_offset(_ &Snapshot, _ Anchor) u64 { panic('codelens: implement Host.buffer_offset') }
fn missing_buffer(_ &Editor, _ u64) ?arc.Arc[NativeResource] { panic('codelens: implement Host.buffer') }
fn missing_language(_ &Editor, _ u64) ?string { panic('codelens: implement Host.language_name') }
fn missing_path_style(_ &NativeResource) int { panic('codelens: implement Host.path_style') }
fn missing_workspace_project(_ &NativeResource) arc.Arc[NativeResource] { panic('codelens: implement Host.workspace_project') }
fn missing_client_command(_ &NativeResource, _ u64, _ &string, _ &[]string, _ int) ?ClientCommand { panic('codelens: implement Host.client_command') }
fn missing_task_id_base(_ &TaskSource) string { panic('codelens: implement Host.task_id_base') }
fn missing_resolve_task(_ &TaskTemplate, _ &string, _ &TaskContext) ?ResolvedTask { panic('codelens: implement Host.resolve_task') }
fn missing_runnable_key(_ &Editor, _ u64, _ u64) ?RunnableKey { panic('codelens: implement Host.runnable_key') }
fn missing_runnable_status(mut _ Editor, _ RunnableKey, _ RunnableTaskStatus) { panic('codelens: implement Host.runnable_status') }
fn missing_schedule_task(_ &NativeResource, _ TaskSource, _ ResolvedTask, _ ?TaskCompletion, _ bool) { panic('codelens: implement Host.schedule_task') }
fn missing_head(_ &Editor) Anchor { panic('codelens: implement Host.newest_selection_head') }
fn missing_navigation(_ &Editor, _ Anchor) NavigationEntry { panic('codelens: implement Host.navigation_entry') }
fn missing_navigate(mut _ Editor, _ []HoverLink, _ NavigationEntry, _ bool) { panic('codelens: implement Host.navigate') }
fn missing_lsp_buffers(_ &Editor, _ ?u64) []arc.Arc[NativeResource] { panic('codelens: implement Host.lsp_data_buffers') }
fn missing_spawn_fetches(mut _ Editor, _ ?u64, _ []FetchTask) { panic('codelens: implement Host.spawn_fetches') }
fn missing_debounce() { panic('codelens: implement LSP_REQUEST_DEBOUNCE_TIMEOUT timer') }
fn missing_fetch(_ &NativeResource, _ &NativeResource) !FetchResult { return error('codelens: implement Host.fetch_actions') }
fn default_log_error(message &string) { eprintln(*message) }
fn missing_capabilities(_ &NativeResource) []bool { panic('codelens: implement Host.provider_capabilities') }
fn missing_visible(_ &Editor) []VisibleRange { panic('codelens: implement Host.visible_ranges') }
fn missing_resolve(_ &NativeResource, _ &NativeResource, _ u64, _ u64) NativeResource { panic('codelens: implement Host.resolve_code_lens') }
fn missing_spawn_resolves(_ ResolveBatch) NativeResource { panic('codelens: implement Host.spawn_resolves') }
fn missing_next_resolve(mut _ ResolveBatch) ?ResolveCompletion { panic('codelens: implement Host.next_resolve') }
fn missing_remove(mut _ Editor, _ &[]u64) { panic('codelens: implement Host.remove_blocks') }
fn missing_replace(mut _ Editor, _ []RendererReplacement) { panic('codelens: implement Host.replace_blocks') }
fn missing_insert(mut _ Editor, _ []BlockProperties) []u64 { panic('codelens: implement Host.insert_blocks') }
fn missing_notify(mut _ Editor) { panic('codelens: implement Host.notify') }
fn missing_clear(mut _ Editor) { panic('codelens: implement Host.clear_lsp_tasks') }
fn missing_select(mut _ Editor, _ Anchor) { panic('codelens: implement Host.select_anchor') }
fn missing_apply(_ &NativeResource, _ &NativeResource, _ CodeAction, _ bool) { panic('codelens: implement Host.apply_code_action') }

fn missing_parse_lsp_uri(_ &string) !string { return error('codelens: implement url::Url::parse for LSP Uri') }
