// SPDX-License-Identifier: GPL-3.0-or-later
// Native boundaries for Zed lsp_command_selector.rs, pinned at
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module lspcommandselector

import sync.arc
import json2

pub interface NativeRelease {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	contexts []NativeRelease
	dropped  bool
}

pub fn native_handle(id u64, context NativeRelease) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, contexts: [context] })
}

@[markused]
fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.contexts.len > 0 {
		mut context := handle.contexts.pop()
		context.release(handle.id)
		drop_owned(context)
	}
	unsafe { handle.contexts.free() }
}

pub struct AvailableCommand implements IClone {
pub:
	server_name string
	server_id   u64
	command     string
}

pub struct CommandList implements Drop {
pub:
	values []AvailableCommand
}

@[markused]
fn (mut list CommandList) drop() {
	unsafe { list.values.free() }
}

pub struct Candidate implements IClone {
pub:
	id   int
	text string
}

pub struct CandidateList implements Drop {
pub:
	values []Candidate
}

@[markused]
fn (mut list CandidateList) drop() {
	unsafe { list.values.free() }
}

pub struct StringMatch implements IClone {
pub:
	candidate_id int
	text         string
	positions    []int
	score        f64
}

pub struct ServerStatus implements IClone {
pub:
	id       u64
	name     string
	worktree ?u64
}

pub struct VisibleWorktree implements Copy {
pub:
	id      u64
	visible bool
}

// These tasks own their native captures. A native worker may suspend in await;
// no delegate or mutable UI borrow is held while either method is waiting.
pub interface MatchSource {
mut:
	await_matches() []StringMatch
	drop()
}

pub struct ExecuteResult {
pub:
	// Exact serde_json::Value Display text, if the native command returned a value.
	display ?string
}

pub interface ExecuteSource {
mut:
	await_result() !ExecuteResult
	drop()
}

// The cancellation lease is the GPUI Task handle retained by Execution::Running.
// Its release must cancel the queued/running worker. The source owns the native
// awaited operation; the scheduler drops it after cancellation is delivered.
pub struct PendingExecution implements Drop {
mut:
	sources      []ExecuteSource
	cancellation []arc.Arc[NativeHandle]
	dropped      bool
}

pub fn pending_execution(source ExecuteSource, cancellation arc.Arc[NativeHandle]) PendingExecution {
	return PendingExecution{ sources: [source], cancellation: [cancellation] }
}

fn (mut pending PendingExecution) take_source() ExecuteSource { return pending.sources.pop() }

fn (mut pending PendingExecution) take_cancellation() arc.Arc[NativeHandle] {
	return pending.cancellation.pop()
}

@[markused]
fn (mut pending PendingExecution) drop() {
	if pending.dropped { return }
	pending.dropped = true
	for pending.sources.len > 0 {
		source := pending.sources.pop()
		drop_owned(source)
	}
	release_handles(mut pending.cancellation)
	unsafe {
		pending.sources.free()
		pending.cancellation.free()
	}
}

pub enum ExecutionKind {
	idle
	running
	failed
}

// DTOs retain every source UI property. The native GPUI renderer installs the
// named module action handler and consumes each retained child entity.
pub struct SelectorRender {
pub:
	vertical               bool   = true
	key_context            string = 'LspCommandSelector'
	toggle_arguments_focus bool   = true
	picker                 arc.Arc[NativeHandle]
}

pub struct MatchRow {
pub:
	id                 int
	inset              bool = true
	sparse             bool = true
	selected           bool
	disabled           bool
	text               string
	positions          []int
	server_label       string
	server_label_small bool = true
	server_label_muted bool = true
}

pub struct Footer {
pub:
	vertical               bool   = true
	padding_units          int    = 2
	gap_units              int    = 1
	top_border_units       int    = 1
	border_variant         bool   = true
	header_gap_units       int    = 2
	header_justify_between bool   = true
	label                  string = 'Arguments'
	label_small            bool   = true
	label_muted            bool   = true
	hint_gap_units         int    = 1
	keybinding             arc.Arc[NativeHandle]
	hint                   string = 'to switch focus'
	hint_small             bool   = true
	hint_muted             bool   = true
	arguments_editor       arc.Arc[NativeHandle]
	status                 ?string
	status_small           bool = true
	status_error           bool
	status_muted           bool
}

pub struct WorkspaceObserver implements Copy {}

pub struct CommandActionRenderer implements Copy {}

pub struct WorkspaceToggle implements Copy {}

// Only native editor/project/GPUI, serde_json and fuzzy services are missing.
// Implementations must perform these operations or propagate failure. There
// are no successful default implementations. spawn_execution schedules the
// owning worker after confirm returns, then calls finish_execution with its
// completion under the matching picker's exclusive update context.
pub interface Host {
mut:
	observe_workspaces(observer WorkspaceObserver)
	register_command_renderer(workspace_id u64, renderer CommandActionRenderer)
	install_toggle_action(workspace_id u64, action WorkspaceToggle)
	active_editor(workspace_id u64) ?arc.Arc[NativeHandle]
	editor_singleton(editor_id u64) ?arc.Arc[NativeHandle]
	editor_active_buffer(editor_id u64) ?arc.Arc[NativeHandle]
	workspace_project(workspace_id u64) arc.Arc[NativeHandle]
	project_lsp_store(project_id u64) arc.Arc[NativeHandle]
	buffer_language(buffer_id u64) ?string
	language_adapters(project_id u64, language &string) []string
	buffer_worktree(buffer_id u64) ?VisibleWorktree
	opened_server_ids(store_id u64, buffer_id u64) ?[]u64
	language_server_statuses(project_id u64) []ServerStatus
	execute_command_provider(store_id u64, server_id u64) ?[]string
	toggle_modal(workspace_id u64, request ModalRequest)
	new_arguments_editor(placeholder &string) arc.Arc[NativeHandle]
	new_picker(delegate Delegate) arc.Arc[NativeHandle]
	picker_arguments_editor(picker_id u64) arc.Arc[NativeHandle]
	focus_handle(entity_id u64) arc.Arc[NativeHandle]
	contains_focused(focus_id u64) bool
	focus(focus_id u64)
	editor_text(editor_id u64) string
	deserialize_json_stream(text &string) ![]json2.Any
	set_editor_read_only(editor_id u64, read_only bool)
	execute_command(store arc.Arc[NativeHandle], server_id u64, command string, arguments []json2.Any) PendingExecution
	spawn_execution(task ExecutionTask)
	background_executor() arc.Arc[NativeHandle]
	begin_fuzzy_match(candidates arc.Arc[CandidateList], query string, case_sensitive bool, smart_case bool, maximum int, cancelled arc.Atomic[bool], background arc.Arc[NativeHandle]) MatchSource
	reset_picker_selection(picker_id u64, index int, notify bool)
	emit_dismiss(selector_id u64)
	notify_picker(picker_id u64)
	log_info(message &string)
	log_error(message &string)
	arguments_keybinding(focus_id u64) arc.Arc[NativeHandle]
}

fn release_handles(mut values []arc.Arc[NativeHandle]) {
	for values.len > 0 {
		value := values.pop()
		drop_owned(value)
	}
}
