// SPDX-License-Identifier: GPL-3.0-or-later
module predictiondatacollection

import sync.arc

pub struct CaptureErrorData implements Owned, Drop {
pub:
	message string
}

pub fn (mut data CaptureErrorData) drop() {
	unsafe { data.message.free() }
}

pub struct SharedCaptureError implements Owned, IClone, Drop {
	data arc.Arc[CaptureErrorData] @[required]
}

pub fn shared_capture_error(message string) SharedCaptureError {
	return SharedCaptureError{ data: arc.new(CaptureErrorData{ message: message }) }
}

pub fn (value &SharedCaptureError) clone() SharedCaptureError {
	return SharedCaptureError{ data: value.data.clone() }
}

pub fn (value &'a SharedCaptureError) message['a]() &'a string { return &value.data.get().message }

pub fn (mut value SharedCaptureError) drop() { value.data.drop() }

pub struct UncommittedDiffResult implements Owned, Drop {
mut:
	snapshots []UncommittedDiffSnapshot
	errors    []SharedCaptureError
}

fn diff_success(snapshot UncommittedDiffSnapshot) UncommittedDiffResult {
	return UncommittedDiffResult{ snapshots: [snapshot] }
}

fn diff_failure(failure SharedCaptureError) UncommittedDiffResult {
	return UncommittedDiffResult{ errors: [failure] }
}

pub fn (value &UncommittedDiffResult) shared_error() ?SharedCaptureError {
	if value.errors.len > 0 { return value.errors[0].clone() }
	return none
}

pub fn (mut value UncommittedDiffResult) take_snapshot() ?UncommittedDiffSnapshot {
	if value.snapshots.len == 0 { return none }
	return value.snapshots.pop()
}

pub fn (mut value UncommittedDiffResult) drop() {
	for value.snapshots.len > 0 {
		mut captured := value.snapshots.pop()
		captured.drop()
	}
	for value.errors.len > 0 {
		mut failure := value.errors.pop()
		failure.drop()
	}
	unsafe {
		value.snapshots.free()
		value.errors.free()
	}
}
