// SPDX-License-Identifier: GPL-3.0-or-later
module editsession

import sync.arc
import lsplogstore as native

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

// Signals hold actual shared atomic ownership. Dropping the subscription cancels
// further native callbacks. A native saved/reloaded/dirty-changed callback sets
// this signal only once the buffer is clean, matching the source's oneshot race.
pub struct CleanSignal implements IClone {
mut:
	ready arc.Atomic[bool] @[required]
}

pub fn new_clean_signal() CleanSignal { return CleanSignal{ ready: arc.new_atomic(false) } }

pub fn (signal &CleanSignal) clone() CleanSignal {
	return CleanSignal{ ready: signal.ready.clone() }
}

pub fn (signal &CleanSignal) resolve() { signal.ready.store(true) }

pub fn (signal &CleanSignal) resolved() bool { return signal.ready.load() }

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
	subscribe_clean(buffer &native.Entity, signal CleanSignal) native.Entity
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
