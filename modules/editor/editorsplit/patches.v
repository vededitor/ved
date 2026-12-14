// SPDX-License-Identifier: GPL-3.0-or-later
module editorsplit

import modules.text.multibuffer
import modules.editor.blockmap

// These functions belong to buffer_diff, not split.rs. Snapshot arguments are
// borrowed for the call; adapters return independently owned patches.
pub struct InclusivePointRange {
pub:
	start multibuffer.Point
	end multibuffer.Point
}

pub struct DiffAdapters {
pub:
	patch_for_base_text_range fn (&multibuffer.BufferDiffSnapshot, InclusivePointRange, &multibuffer.BufferSnapshot) ![]blockmap.PointEdit = missing_patch
	patch_for_buffer_range fn (&multibuffer.BufferDiffSnapshot, InclusivePointRange, &multibuffer.BufferSnapshot) ![]blockmap.PointEdit = missing_patch
	buffer_point_to_base_text_range fn (&multibuffer.BufferDiffSnapshot, multibuffer.Point, &multibuffer.BufferSnapshot) !multibuffer.PointRange = missing_base_range
	base_text_point_to_buffer_point fn (&multibuffer.BufferDiffSnapshot, multibuffer.Point, &multibuffer.BufferSnapshot) !multibuffer.Point = missing_buffer_point
}

fn missing_patch(_ &multibuffer.BufferDiffSnapshot, _ InclusivePointRange, _ &multibuffer.BufferSnapshot) ![]blockmap.PointEdit {
	return error('editorsplit: missing buffer_diff patch adapter')
}

fn missing_base_range(_ &multibuffer.BufferDiffSnapshot, _ multibuffer.Point, _ &multibuffer.BufferSnapshot) !multibuffer.PointRange {
	return error('editorsplit: missing buffer_diff buffer-to-base projection')
}

fn missing_buffer_point(_ &multibuffer.BufferDiffSnapshot, _ multibuffer.Point, _ &multibuffer.BufferSnapshot) !multibuffer.Point {
	return error('editorsplit: missing buffer_diff base-to-buffer projection')
}

pub fn patches_for_lhs_range(rhs &multibuffer.MultiBufferSnapshot, lhs &multibuffer.MultiBufferSnapshot, bounds multibuffer.PointRange, adapters &DiffAdapters) ![]blockmap.CompanionPatch {
	return patches_for_range(lhs, rhs, bounds, adapters.patch_for_base_text_range)
}

pub fn patches_for_rhs_range(lhs &multibuffer.MultiBufferSnapshot, rhs &multibuffer.MultiBufferSnapshot, bounds multibuffer.PointRange, adapters &DiffAdapters) ![]blockmap.CompanionPatch {
	return patches_for_range(rhs, lhs, bounds, adapters.patch_for_buffer_range)
}

pub fn buffer_range_to_base_text_range(range multibuffer.PointRange, diff &multibuffer.BufferDiffSnapshot, rhs &multibuffer.BufferSnapshot, adapters &DiffAdapters) !multibuffer.PointRange {
	start := adapters.buffer_point_to_base_text_range(diff, multibuffer.Point{row: range.start.row}, rhs)!.start
	end := adapters.buffer_point_to_base_text_range(diff, multibuffer.Point{row: range.end.row}, rhs)!.end
	return multibuffer.PointRange{ start: multibuffer.Point{row: start.row}, end: multibuffer.Point{row: end.row, column: diff.base_text.line_len(end.row)} }
}

struct PendingExcerpt {
	buffer_id u64
	excerpt multibuffer.ExcerptRange
	point_range multibuffer.PointRange
}

// Pending entries identify storage in the borrowed source snapshot. Nothing
// borrows a temporary cloned BufferSnapshot or outlives this function call.
pub fn patches_for_range(source &multibuffer.MultiBufferSnapshot, target &multibuffer.MultiBufferSnapshot, bounds multibuffer.PointRange, translate fn (&multibuffer.BufferDiffSnapshot, InclusivePointRange, &multibuffer.BufferSnapshot) ![]blockmap.PointEdit) ![]blockmap.CompanionPatch {
	mut result := []blockmap.CompanionPatch{}
	mut pending := []PendingExcerpt{}
	mut current_id := ?u64(none)
	mut union_start := ?multibuffer.Point(none)
	mut union_end := ?multibuffer.Point(none)
	ranges := source.range_to_buffer_ranges(multibuffer.OffsetRange{start: source.point_to_offset(bounds.start), end: source.point_to_offset(bounds.end)})
	for ranged in ranges {
		if current_id != ?u64(ranged.buffer_id) {
			if start := union_start {
				if end := union_end { flush_buffer(source, target, &pending, InclusivePointRange{start: start, end: end}, translate, mut result)! }
			}
			pending.clear()
			union_start = none
			union_end = none
			current_id = ranged.buffer_id
		}
		buffer := source.buffer_for_id(ranged.buffer_id) or { return error('source range references absent buffer') }
		context := ranged.excerpt_range.context.to_point(buffer)
		union_start = if start := union_start { start.min(context.start) } else { context.start }
		union_end = if end := union_end { end.max(context.end) } else { context.end }
		pending << PendingExcerpt{ buffer_id: ranged.buffer_id, excerpt: ranged.excerpt_range, point_range: multibuffer.PointRange{start: buffer.offset_to_point(ranged.range.start), end: buffer.offset_to_point(ranged.range.end)} }
	}
	if start := union_start {
		if end := union_end { flush_buffer(source, target, &pending, InclusivePointRange{start: start, end: end}, translate, mut result)! }
	}
	return result
}

fn flush_buffer(source &multibuffer.MultiBufferSnapshot, target &multibuffer.MultiBufferSnapshot, pending &[]PendingExcerpt, union_range InclusivePointRange, translate fn (&multibuffer.BufferDiffSnapshot, InclusivePointRange, &multibuffer.BufferSnapshot) ![]blockmap.PointEdit, mut result []blockmap.CompanionPatch) ! {
	if pending.len == 0 { return }
	source_id := pending[0].buffer_id
	diff := source.diff_for_buffer_id(source_id) or { return }
	source_is_lhs := source_id == diff.base_text.id
	target_id := if source_is_lhs { diff.buffer_id } else { diff.base_text.id }
	target_buffer := target.buffer_for_id(target_id) or { return }
	source_buffer := source.buffer_for_id(source_id) or { return }
	rhs_buffer := if source_is_lhs { target_buffer } else { source_buffer }
	patch := translate(diff, union_range, rhs_buffer)!
	source_excerpts := source.excerpts_for_buffer(source_id)
	target_excerpts := target.excerpts_for_buffer(target_id)
	mut index := 0
	for entry in pending {
		for index < source_excerpts.len && source_excerpts[index] != entry.excerpt { index++ }
		if index < source_excerpts.len && index < target_excerpts.len {
			result << patch_for_excerpt(source, target, source_buffer, target_buffer, source_excerpts[index], target_excerpts[index], &patch, entry.point_range)!
		}
	}
}

pub fn patch_for_excerpt(source &multibuffer.MultiBufferSnapshot, target &multibuffer.MultiBufferSnapshot, source_buffer &multibuffer.BufferSnapshot, target_buffer &multibuffer.BufferSnapshot, source_excerpt multibuffer.ExcerptRange, target_excerpt multibuffer.ExcerptRange, patch &[]blockmap.PointEdit, edited multibuffer.PointRange) !blockmap.CompanionPatch {
	source_buffer_range := source_excerpt.context.to_point(source_buffer)
	target_buffer_range := target_excerpt.context.to_point(target_buffer)
	source_start := source.anchor_in_buffer(source_excerpt.context.start) or { return error('buffer should exist in multibuffer') }
	source_end := source.anchor_in_buffer(source_excerpt.context.end) or { return error('buffer should exist in multibuffer') }
	target_start := target.anchor_in_buffer(target_excerpt.context.start) or { return error('buffer should exist in multibuffer') }
	target_end := target.anchor_in_buffer(target_excerpt.context.end) or { return error('buffer should exist in multibuffer') }
	source_range := multibuffer.PointRange{ start: source_start.to_point(source), end: source_end.to_point(source) }
	target_range := multibuffer.PointRange{ start: target_start.to_point(target), end: target_end.to_point(target) }
	return patch_between_ranges(source_range, target_range, source_buffer_range, target_buffer_range, patch, edited)
}

// The source patch_for_excerpt arithmetic after its four anchor projections.
// This helper also permits callers with already-resolved snapshot coordinates.
pub fn patch_between_ranges(source_range multibuffer.PointRange, target_range multibuffer.PointRange, source_buffer_range multibuffer.PointRange, target_buffer_range multibuffer.PointRange, patch &[]blockmap.PointEdit, edited multibuffer.PointRange) blockmap.CompanionPatch {
	mut merged := [blockmap.PointEdit{ old: multibuffer.PointRange{start: source_range.start, end: source_range.start}, new: multibuffer.PointRange{start: target_range.start, end: target_range.start} }]
	for edit in patch {
		if edit.old.end.lt(source_buffer_range.start) { continue }
		if source_buffer_range.end.lt(edit.old.start) { break }
		old_start := edit.old.start.max(source_buffer_range.start)
		old_end := edit.old.end.min(source_buffer_range.end)
		new_start := edit.new.start.max(target_buffer_range.start).min(target_buffer_range.end)
		new_end := edit.new.end.max(target_buffer_range.start).min(target_buffer_range.end)
		next := blockmap.PointEdit{
			old: multibuffer.PointRange{start: source_range.start.add(old_start.sub(source_buffer_range.start)), end: source_range.start.add(old_end.sub(source_buffer_range.start))}
			new: multibuffer.PointRange{start: target_range.start.add(new_start.sub(target_buffer_range.start)), end: target_range.start.add(new_end.sub(target_buffer_range.start))}
		}
		last := merged.last()
		if next.new.start.le(last.new.end) || next.old.start.le(last.old.end) {
			merged[merged.len - 1] = blockmap.PointEdit{ old: multibuffer.PointRange{ start: last.old.start, end: last.old.end.max(next.old.end) }, new: multibuffer.PointRange{ start: last.new.start, end: last.new.end.max(next.new.end) } }
		} else { merged << next }
	}
	return blockmap.CompanionPatch{
		edits: merged
		edited_range: multibuffer.PointRange{start: source_range.start.add(edited.start.sub(source_buffer_range.start)), end: source_range.start.add(edited.end.sub(source_buffer_range.start))}
		source_excerpt_range: multibuffer.PointRange{start: source_range.start, end: source_range.start.add(source_buffer_range.end.sub(source_buffer_range.start))}
		target_excerpt_range: multibuffer.PointRange{start: target_range.start, end: target_range.start.add(target_buffer_range.end.sub(target_buffer_range.start))}
	}
}
