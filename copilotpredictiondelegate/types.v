// SPDX-License-Identifier: GPL-3.0-or-later
// Native contracts for crates/copilot/src/copilot_edit_prediction_delegate.rs.
module copilotpredictiondelegate

import sync.arc

// A native Entity/Task/snapshot lease retains its actual native allocation.
// Task releases cancel the pending task, as dropping gpui::Task does.
pub interface Release {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releases []Release @[required]
	dropped bool
}

pub fn native_handle(id u64, release Release) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{id: id, releases: [release]})
}

fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.releases.len > 0 {
		mut release := handle.releases.pop()
		release.release(handle.id)
		drop_owned(release)
	}
	unsafe { handle.releases.free() }
}

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	native_id u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end Anchor
}

pub struct OffsetRange implements Copy {
pub:
	start int
	end int
}

pub struct Utf16Point implements Copy {
pub:
	line u32
	character u32
}

pub struct Utf16Range implements Copy {
pub:
	start Utf16Point
	end Utf16Point
}

pub struct BufferSnapshot {
pub:
	lease arc.Arc[NativeHandle]
	buffer_id u64
}

pub struct Command {
pub:
	title string
	command string
	arguments_json string
}

pub fn (command &Command) clone() Command {
	return Command{title: command.title.clone(), command: command.command.clone(), arguments_json: command.arguments_json.clone()}
}

pub enum CompletionSource {
	next_edit_suggestion
	inline_completion
}

pub struct CopilotEditPrediction {
pub:
	buffer arc.Arc[NativeHandle]
	source CompletionSource
	command ?Command
pub mut:
	range AnchorRange
	text string
	snapshot BufferSnapshot
}

pub struct Edit {
pub:
	range AnchorRange
	text arc.Arc[string]
}

pub struct ActiveCompletion {
pub:
	completion CopilotEditPrediction
	edit_preview arc.Arc[NativeHandle]
}

pub struct EditPrediction {
pub:
	id ?string
	edits []Edit
	cursor_position ?Anchor
	edit_preview ?arc.Arc[NativeHandle]
}

pub struct IconSet {
pub:
	icon string
	disabled string
	error string
}

pub struct InlineCompletionItem {
pub:
	insert_text string
	range Utf16Range
	command ?Command
}

pub struct TrimmedCompletion {
pub:
	range AnchorRange
	text arc.Arc[string]
	snapshot BufferSnapshot
}

// GPUI's async task owns the strong Copilot/buffer captures and a weak `this`.
// The executor invokes run after scheduling, and cancels it with its task lease.
pub struct RefreshJob {
pub:
	owner arc.Weak[NativeHandle]
	copilot arc.Arc[NativeHandle]
	buffer arc.Arc[NativeHandle]
	cursor_position Anchor
	debounce_millis u64
}

// Required adapters for the missing native executor, Copilot, language buffer,
// edit interpolation and LSP services. There are no successful dummy defaults.
pub interface Host {
mut:
	is_authorized(copilot_id u64) bool
	spawn_refresh(job RefreshJob) arc.Arc[NativeHandle]
	wait_millis(duration u64) !
	completions(copilot_id u64, buffer_id u64, cursor Anchor) ![]CopilotEditPrediction
	buffer_snapshot(buffer_id u64) BufferSnapshot
	range_offsets(buffer_id u64, range AnchorRange) OffsetRange
	text_for_range(buffer_id u64, range OffsetRange) string
	anchor_after(snapshot_id u64, offset int) Anchor
	preview_edits(buffer_id u64, edits []Edit) !arc.Arc[NativeHandle]
	complete_refresh(delegate_id u64, completion ActiveCompletion) !
	notify(delegate_id u64)
	accept_completion(copilot_id u64, completion &CopilotEditPrediction)
	anchor_valid(buffer_id u64, anchor Anchor) bool
	interpolate_edits(previous &BufferSnapshot, current &BufferSnapshot, edits &[]Edit) ?[]Edit
	server_authenticated(copilot_id u64) bool
	notify_inline_edit(copilot_id u64, arguments_json &string) !
	notify_completion(copilot_id u64, item InlineCompletionItem) !
	to_point_utf16(snapshot_id u64, anchor Anchor) Utf16Point
}
