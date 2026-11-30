// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

import sync.arc

pub struct BaseConfig implements Owned {
pub:
	read_only          bool = true
	set_language_async bool = true
	language           NativeOwners
	language_registry  NativeOwners
}

pub enum LineEnding {
	lf
	crlf
}

// Opaque sibling-owned edits retain their native allocation. Only the native
// buffer applies these; source-local code still checks their base version and
// sequences line-ending changes, speculative snapshots and fast-forward.
pub struct NativeBufferDiff implements Owned, IClone {
pub:
	base_version Version
	line_ending  LineEnding
	edits        NativeOwners
}

pub struct EditedSnapshot implements Owned, IClone {
pub:
	base_version Version
	snapshot     TextSnapshot
	state        NativeOwners
}

pub struct DiffPoll implements Owned {
pub:
	ready bool
pub mut:
	values []NativeBufferDiff
}

pub struct EditedPoll implements Owned {
pub:
	ready bool
pub mut:
	values []EditedSnapshot
}

pub struct NativeApi {
pub:
	create_buffer             fn (&string, &BaseConfig) !NativeHandle            = missing_create_buffer
	read_buffer               fn (&NativeHandle) !TextSnapshot                   = missing_read_buffer
	secondary_snapshot        fn (&NativeHandle) !DiffSnapshot                   = missing_secondary_snapshot
	start_diff                fn (&NativeHandle, SharedText) !NativeHandle       = missing_start_diff
	poll_diff                 fn (&NativeHandle) !DiffPoll                       = missing_poll_diff
	set_line_ending           fn (&NativeHandle, LineEnding) !                   = missing_set_line_ending
	start_snapshot_with_edits fn (&NativeHandle, NativeBufferDiff) !NativeHandle = missing_start_snapshot
	poll_edited_snapshot      fn (&NativeHandle) !EditedPoll                     = missing_poll_edited
	fast_forward              fn (&NativeHandle, EditedSnapshot) !               = missing_fast_forward
}

fn missing_create_buffer(text &string, config &BaseConfig) !NativeHandle {
	_ = text
	_ = config
	return error('missing GPUI language::Buffer::local adapter')
}

fn missing_read_buffer(owner &NativeHandle) !TextSnapshot {
	_ = owner
	return error('missing native buffer snapshot adapter')
}

fn missing_secondary_snapshot(owner &NativeHandle) !DiffSnapshot {
	_ = owner
	return error('missing secondary BufferDiff entity adapter')
}

fn missing_start_diff(owner &NativeHandle, text SharedText) !NativeHandle {
	_ = owner
	_ = text
	return error('missing native buffer diff task adapter')
}

fn missing_poll_diff(owner &NativeHandle) !DiffPoll {
	_ = owner
	return error('missing native diff task polling adapter')
}

fn missing_set_line_ending(owner &NativeHandle, ending LineEnding) ! {
	_ = owner
	_ = ending
	return error('missing native set_line_ending adapter')
}

fn missing_start_snapshot(owner &NativeHandle, diff NativeBufferDiff) !NativeHandle {
	_ = owner
	_ = diff
	return error('missing native snapshot_with_edits adapter')
}

fn missing_poll_edited(owner &NativeHandle) !EditedPoll {
	_ = owner
	return error('missing edited snapshot polling adapter')
}

fn missing_fast_forward(owner &NativeHandle, edited EditedSnapshot) ! {
	_ = owner
	_ = edited
	return error('missing native fast_forward adapter')
}

pub struct StageRequest implements Owned {
pub:
	diff          NativeHandle
	buffer        NativeOwners
	buffer_ranges []AnchorRange
	app           NativeOwners
}

pub struct DiffOperations implements Owned {
pub:
	native             NativeOwners
	supports_staging   fn (&DiffOperations) bool          = restore_supports_staging
	supports_unstaging fn (&DiffOperations) bool          = restore_supports_unstaging
	supports_restore   fn (&DiffOperations) bool          = restore_supports_restore
	stage              fn (&DiffOperations, StageRequest) = operations_default_stage
	unstage            fn (&DiffOperations, StageRequest) = operations_default_unstage
}

pub struct SharedOperations implements IClone {
	owner arc.Arc[DiffOperations]
}

pub struct OperationsList implements Owned, IClone {
pub:
	values []SharedOperations
}

pub fn shared_operations(value DiffOperations) SharedOperations {
	return SharedOperations{ owner: arc.new(value) }
}

pub fn (value &SharedOperations) clone() SharedOperations {
	return SharedOperations{ owner: value.owner.clone() }
}

pub fn operations_supports_staging(value &SharedOperations) bool {
	return value.owner.get().supports_staging(value.owner.get())
}

pub fn operations_supports_unstaging(value &SharedOperations) bool {
	return value.owner.get().supports_unstaging(value.owner.get())
}

pub fn operations_supports_restore(value &SharedOperations) bool {
	return value.owner.get().supports_restore(value.owner.get())
}

pub fn operations_stage(value &SharedOperations, request StageRequest) {
	value.owner.get().stage(value.owner.get(), request)
}

pub fn operations_unstage(value &SharedOperations, request StageRequest) {
	value.owner.get().unstage(value.owner.get(), request)
}

pub fn operations_default_stage(value &DiffOperations, request StageRequest) {
	_ = value
	_ = request.buffer_ranges.len
}

pub fn operations_default_unstage(value &DiffOperations, request StageRequest) {
	_ = value
	_ = request.buffer_ranges.len
}

pub fn restore_supports_staging(value &DiffOperations) bool {
	_ = value
	return false
}

pub fn restore_supports_unstaging(value &DiffOperations) bool {
	_ = value
	return false
}

pub fn restore_supports_restore(value &DiffOperations) bool {
	_ = value
	return true
}
