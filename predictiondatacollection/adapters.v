// SPDX-License-Identifier: GPL-3.0-or-later
module predictiondatacollection

import sync.arc

pub struct ExcerptRanges implements Owned, IClone {
pub:
	points        PointRange
	offsets       OffsetRange
	cursor_offset uint
}

pub struct EditableRanges implements Owned, IClone {
pub:
	editable OffsetRange
	context  OffsetRange
}

pub interface EditableContextJob {
mut:
	run() ![]arc.Arc[RelatedFile]
	close()
	drop()
}

pub interface Host {
	buffer_id(buffer &arc.Arc[Buffer]) u64
	snapshot(buffer &arc.Arc[Buffer]) !BufferSnapshot
	git_store(project &arc.Arc[Project]) !arc.Arc[GitStore]
	worktree(project &arc.Arc[Project], id u64) ?Worktree
	strip_absolute_prefix(path &string, root &string) ?string
	compare_paths(left &string, right &string) int
	open_buffer(project &arc.Arc[Project], path ProjectPath) !arc.Arc[Buffer]
	cached_diff(context &arc.Arc[FileContext]) ?arc.Arc[Diff]
	set_cached_diff(context &arc.Arc[FileContext], diff arc.Arc[Diff]) !
	open_uncommitted_diff(store &arc.Arc[GitStore], buffer arc.Arc[Buffer]) !arc.Arc[Diff]
	diff_snapshot(diff &arc.Arc[Diff], buffer &BufferSnapshot) !DiffSnapshot
	anchor_to_offset(anchor Anchor, snapshot &BufferSnapshot) uint
	cursor_excerpt(snapshot &BufferSnapshot, offset uint) ExcerptRanges
	syntax_ranges(snapshot &BufferSnapshot, offset uint, excerpt &OffsetRange) []OffsetRange
	editable_and_context_ranges(text &string, cursor uint, syntax &[]OffsetRange, context_lines uint, editable_lines uint) EditableRanges
	unified_diff(old_text &string, new_text &string, old_row u32, new_row u32) !string
	active_buffer_diagnostics(snapshot &BufferSnapshot, range PointRange, cursor_row u32, limit uint) []arc.Arc[ActiveBufferDiagnostic]
	debug(message string)
}

pub struct MissingHost {}

pub fn (_ &MissingHost) buffer_id(_ &arc.Arc[Buffer]) u64 { panic('native buffer ID unavailable') }

pub fn (_ &MissingHost) snapshot(_ &arc.Arc[Buffer]) !BufferSnapshot {
	return error('native snapshot adapter unavailable')
}

pub fn (_ &MissingHost) git_store(_ &arc.Arc[Project]) !arc.Arc[GitStore] {
	return error('native git_store adapter unavailable')
}

pub fn (_ &MissingHost) worktree(_ &arc.Arc[Project], _ u64) ?Worktree { return none }

pub fn (_ &MissingHost) strip_absolute_prefix(_ &string, _ &string) ?string { return none }

pub fn (_ &MissingHost) compare_paths(_ &string, _ &string) int {
	panic('native compare_paths adapter unavailable')
}

pub fn (_ &MissingHost) open_buffer(_ &arc.Arc[Project], path ProjectPath) !arc.Arc[Buffer] {
	drop_owned(path)
	return error('native open_buffer adapter unavailable')
}

pub fn (_ &MissingHost) cached_diff(_ &arc.Arc[FileContext]) ?arc.Arc[Diff] { return none }

pub fn (_ &MissingHost) set_cached_diff(_ &arc.Arc[FileContext], diff arc.Arc[Diff]) ! {
	mut owned := diff
	owned.drop()
	return error('native set_cached_diff adapter unavailable')
}

pub fn (_ &MissingHost) open_uncommitted_diff(_ &arc.Arc[GitStore], buffer arc.Arc[Buffer]) !arc.Arc[Diff] {
	mut owned := buffer
	owned.drop()
	return error('native open_uncommitted_diff adapter unavailable')
}

pub fn (_ &MissingHost) diff_snapshot(_ &arc.Arc[Diff], _ &BufferSnapshot) !DiffSnapshot {
	return error('native diff_snapshot adapter unavailable')
}

pub fn (_ &MissingHost) anchor_to_offset(_ Anchor, _ &BufferSnapshot) uint {
	panic('native anchor_to_offset adapter unavailable')
}

pub fn (_ &MissingHost) cursor_excerpt(_ &BufferSnapshot, _ uint) ExcerptRanges {
	panic('native cursor_excerpt adapter unavailable')
}

pub fn (_ &MissingHost) syntax_ranges(_ &BufferSnapshot, _ uint, _ &OffsetRange) []OffsetRange {
	panic('native syntax_ranges adapter unavailable')
}

pub fn (_ &MissingHost) editable_and_context_ranges(_ &string, _ uint, _ &[]OffsetRange, _ uint, _ uint) EditableRanges {
	panic('native editable_and_context_ranges adapter unavailable')
}

pub fn (_ &MissingHost) unified_diff(_ &string, _ &string, _ u32, _ u32) !string {
	return error('native unified_diff adapter unavailable')
}

pub fn (_ &MissingHost) active_buffer_diagnostics(_ &BufferSnapshot, _ PointRange, _ u32, _ uint) []arc.Arc[ActiveBufferDiagnostic] {
	panic('native active_buffer_diagnostics adapter unavailable')
}

pub fn (_ &MissingHost) debug(message string) { drop_owned(message) }

fn clone_option(value &?string) ?string {
	if text := *value { return text.clone() }
	return none
}
