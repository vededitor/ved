// SPDX-License-Identifier: GPL-3.0-or-later
module editsession

import sync.arc
import modules.project.lsplogstore as native

// Each native request owns the entities, text and snapshots it needs until its
// task completes or its native lease is dropped. No async adapter retains a
// borrowed argument. Requests and replies deliberately remain typed.
pub struct GlobalPathRequest {
pub:
	project native.Entity @[required]
	path    string
}

pub struct GlobalDirectoryRequest {
pub:
	project native.Entity @[required]
	path    string
}

pub struct AuthorizeEditRequest {
pub:
	thread_handle native.WeakEntity @[required]
	event_stream  native.Entity     @[required]
	tool_name     string
	path          string
}

pub struct OpenBufferRequest {
pub:
	project      native.Entity @[required]
	abs_path     string
	project_path []ProjectPath
}

pub struct DirtyPromptRequest {
pub:
	event_stream native.Entity @[required]
	mode         Mode
}

pub struct SaveBufferRequest {
pub:
	project native.Entity @[required]
	buffer  native.Entity @[required]
}

pub struct ReloadBufferRequest {
pub:
	project native.Entity @[required]
	buffer  native.Entity @[required]
}

pub struct FormatBufferRequest {
pub:
	project native.Entity @[required]
	buffer  native.Entity @[required]
}

pub struct SnapshotTextRequest {
pub:
	snapshot Snapshot
}

pub struct ComputeDiffRequest {
pub:
	snapshot Snapshot
	old_text arc.Arc[string] @[required]
}

pub type NativeRequest = AuthorizeEditRequest
	| ComputeDiffRequest
	| DirtyPromptRequest
	| FormatBufferRequest
	| GlobalDirectoryRequest
	| GlobalPathRequest
	| OpenBufferRequest
	| ReloadBufferRequest
	| SaveBufferRequest
	| SnapshotTextRequest

pub struct UnitValue {}

pub struct PathValue {
pub:
	path []string
}

pub struct BoolValue {
pub:
	value []bool
}

pub struct BufferValue {
pub:
	buffer native.Entity @[required]
}

pub struct DirtyValue {
pub:
	decision DirtyDecision
}

pub struct TextValue {
pub:
	text string
}

pub struct DiffValue {
pub:
	new_text string
	diff     string
}

pub type NativeValue = BoolValue
	| BufferValue
	| DiffValue
	| DirtyValue
	| PathValue
	| TextValue
	| UnitValue

pub struct NativePoll {
pub:
	state PollState
	value NativeValue = UnitValue{}
}

// The receiver observes both a sent value and sender cancellation: the source
// ignores the oneshot result when racing it against the permission prompt.
pub struct CleanSignal implements IClone {
mut:
	ready arc.Atomic[bool] @[required]
}

pub fn new_clean_signal() CleanSignal { return CleanSignal{ ready: arc.new_atomic(false) } }

pub fn (signal &CleanSignal) clone() CleanSignal {
	return CleanSignal{ ready: signal.ready.clone() }
}

fn (signal &CleanSignal) resolve() { signal.ready.store(true) }

pub fn (signal &CleanSignal) resolved() bool { return signal.ready.load() }

pub enum CleanBufferEvent {
	saved
	reloaded
	dirty_changed
	other
}

// A subscription owns the one sender. Event selection, the dirty-state guard,
// and taking the sender exactly once are source-local callback logic.
pub struct CleanSender implements Owned, Drop {
mut:
	signal    CleanSignal @[required]
	completed bool
}

pub fn new_clean_sender(signal CleanSignal) CleanSender {
	return CleanSender{ signal: signal }
}

pub fn (mut sender CleanSender) handle_event(event CleanBufferEvent, buffer &native.Entity, mut host Host) {
	if event !in [.saved, .reloaded, .dirty_changed] { return }
	if host.buffer_state(buffer).dirty { return }
	sender.complete()
}

fn (mut sender CleanSender) complete() {
	if sender.completed { return }
	sender.completed = true
	sender.signal.resolve()
	// tx.take().send(()) consumes the sender immediately, leaving the callback's
	// slot empty even while the subscription itself remains alive.
	sender.signal.ready.drop()
}

fn (mut sender CleanSender) drop() {
	// Dropping an unsent Rust oneshot sender wakes the receiver with cancellation.
	// select_biased! treats this completion like an explicit manual resolution.
	sender.complete()
}

// Missing GPUI, Project, ActionLog, GlobalSkillFiles and executor operations.
// The production module compiles without native libraries; an embedding host
// implements these required methods. begin/poll retain the source await points.
pub interface Host {
mut:
	begin(request NativeRequest) native.Entity
	poll(request &native.Entity) !NativePoll
	find_project_path(project &native.Entity, path &string) ?ProjectPath
	entry_for_path(project &native.Entity, path &ProjectPath) ?Entry
	absolute_path(project &native.Entity, path &ProjectPath) ?string
	short_full_path(project &native.Entity, path &ProjectPath) ?string
	native_path_style() PathStyle
	global_path_style(project &native.Entity) PathStyle
	parent_path(path &string, style PathStyle) ?string
	file_name(path &string, style PathStyle) ?string
	buffer_snapshot(buffer &native.Entity) Snapshot
	buffer_state(buffer &native.Entity) DiskState
	last_read_mtime(action_log &native.Entity, abs_path &string) ?i64
	format_on_save(buffer &native.Entity) bool
	thread_is_subagent(thread_handle &native.Entity) bool
	set_agent_location(project &native.Entity, buffer native.WeakEntity, position Anchor)
	log_buffer(action_log &native.Entity, buffer &native.Entity, kind BufferLogKind)
	begin_effect() native.Entity
	start_transaction(buffer &native.Entity)
	edit_buffer(buffer &native.Entity, edits []BufferEdit)
	end_transaction_agent(buffer &native.Entity)
	new_diff(buffer &native.Entity) native.Entity
	finalize_diff_on_drop(diff native.WeakEntity) native.Entity
	reveal_diff(diff &native.Entity, range AnchorRange)
	update_diff(event_stream &native.Entity, diff native.Entity)
	update_finalized_diff(event_stream &native.Entity, value FinalizedDiff)
	update_location(event_stream &native.Entity, path &string, line ?u32)
	update_content(event_stream &native.Entity, content []string)
	resolve_authorization(event_stream &native.Entity, outcome PermissionOutcome)
	subscribe_clean(buffer &native.Entity, sender CleanSender) native.Entity
	log_error(message string)
	log_debug(message string)
}

fn take_path(value NativePoll) ![]string {
	match value.value {
		PathValue { return value.value.path.clone() }
		else { return error('native request returned an unexpected path response') }
	}
}

fn take_bool(value NativePoll) ![]bool {
	match value.value {
		BoolValue { return value.value.value.clone() }
		else { return error('native request returned an unexpected directory response') }
	}
}

fn take_buffer(value NativePoll) !native.Entity {
	match value.value {
		BufferValue { return value.value.buffer.clone() }
		else { return error('native request returned an unexpected buffer response') }
	}
}

fn take_decision(value NativePoll) !DirtyDecision {
	match value.value {
		DirtyValue { return value.value.decision }
		else { return error('native request returned an unexpected permission response') }
	}
}

fn take_text(value NativePoll) !string {
	match value.value {
		TextValue { return value.value.text.clone() }
		else { return error('native request returned an unexpected text response') }
	}
}

fn take_diff(value NativePoll) !DiffValue {
	match value.value {
		DiffValue {
			return DiffValue{ new_text: value.value.new_text.clone(), diff: value.value.diff.clone() }
		}
		else { return error('native request returned an unexpected diff response') }
	}
}

fn require_unit(value NativePoll) ! {
	if value.value !is UnitValue {
		return error('native request returned an unexpected unit response')
	}
}
