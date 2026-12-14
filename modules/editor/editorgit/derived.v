// SPDX-License-Identifier: GPL-3.0-or-later
module editorgit

pub fn clone_resolved_diff_hunk(value &ResolvedDiffHunk) ResolvedDiffHunk { return value.clone() }

pub fn clone_resolved_diff_hunks(value &ResolvedDiffHunks) ResolvedDiffHunks {
	return value.clone()
}

pub fn clone_display_diff_hunk(value &DisplayDiffHunk) DisplayDiffHunk { return value.clone() }

pub fn clone_inline_blame_popover_state(value &InlineBlamePopoverState) InlineBlamePopoverState {
	return value.clone()
}

pub fn clone_phantom_diff_review_indicator(value PhantomDiffReviewIndicator) PhantomDiffReviewIndicator {
	return value
}

pub fn clone_diff_review_drag_state(value DiffReviewDragState) DiffReviewDragState { return value }

pub fn clone_diff_hunk_key(value &DiffHunkKey) DiffHunkKey { return value.clone() }

pub fn clone_stored_review_comment(value &StoredReviewComment) StoredReviewComment {
	return value.clone()
}

pub fn equal_phantom_diff_review_indicator(a PhantomDiffReviewIndicator, b PhantomDiffReviewIndicator) bool {
	return equal_anchor(a.start_anchor, b.start_anchor) && equal_anchor(a.end_anchor, b.end_anchor) && a.active == b.active
}

pub fn equal_anchor(a Anchor, b Anchor) bool {
	if a.kind != b.kind { return false }
	if a.kind != .excerpt { return true }
	return a.text == b.text && a.path_index == b.path_index && a.has_diff_base == b.has_diff_base && (!a.has_diff_base || a.diff_base == b.diff_base)
}

pub fn equal_anchor_range(a AnchorRange, b AnchorRange) bool {
	return equal_anchor(a.start, b.start) && equal_anchor(a.end, b.end)
}

pub fn equal_display_diff_hunk(a &DisplayDiffHunk, b &DisplayDiffHunk) bool {
	if a.kind != b.kind { return false }
	if a.kind == .folded { return a.display_row == b.display_row }
	return a.created_file == b.created_file && a.base_range == b.base_range && a.display_rows == b.display_rows && equal_anchor_range(a.multi_range, b.multi_range) && a.status == b.status && a.word_diffs == b.word_diffs
}

fn debug_anchor(host &Host, anchor Anchor) string {
	reply := query(host, Query{ kind: .debug_value, text: 'multi_buffer::Anchor', anchor: anchor })
	return reply.text.clone()
}

fn debug_display_row(host &Host, row u32) string {
	reply := query(host, Query{ kind: .debug_value, text: 'DisplayRow', auxiliary: row })
	return reply.text.clone()
}

fn debug_status(host &Host, status HunkStatus) string {
	reply := query(host, Query{ kind: .debug_value, text: 'DiffHunkStatus', auxiliary: number_status(status) })
	return reply.text.clone()
}

fn debug_multibuffer_offset_range(host &Host, range OffsetRange) string {
	reply := query(host, Query{ kind: .debug_value, text: 'Range<MultiBufferOffset>', offsets: range })
	return reply.text.clone()
}

pub fn debug_display_diff_hunk(value &DisplayDiffHunk, host &Host) string {
	if value.kind == .folded { return debug_folded_hunk(value.display_row, host) }
	start := debug_display_row(host, value.display_rows.start)
	end := debug_display_row(host, value.display_rows.end)
	anchor_start := debug_anchor(host, value.multi_range.start)
	anchor_end := debug_anchor(host, value.multi_range.end)
	status := debug_status(host, value.status)
	mut words := Texts{}
	for word in value.word_diffs { words.values << debug_multibuffer_offset_range(host, word) }
	joined := words.values.join(', ')
	return 'Unfolded { is_created_file: ${value.created_file}, diff_base_byte_range: ${value.base_range.start}..${value.base_range.end}, display_row_range: ${start}..${end}, multi_buffer_range: ${anchor_start}..${anchor_end}, status: ${status}, word_diffs: [${joined}] }'
}

pub fn debug_phantom_diff_review_indicator(value PhantomDiffReviewIndicator, host &Host) string {
	start := debug_anchor(host, value.start_anchor)
	end := debug_anchor(host, value.end_anchor)
	return 'PhantomDiffReviewIndicator { start: ${start}, end: ${end}, is_active: ${value.active} }'
}

pub fn debug_diff_review_drag_state(value DiffReviewDragState, host &Host) string {
	start := debug_anchor(host, value.start_anchor)
	current := debug_anchor(host, value.current_anchor)
	return 'DiffReviewDragState { start_anchor: ${start}, current_anchor: ${current} }'
}

pub fn debug_diff_hunk_key(value &DiffHunkKey, host &Host) string {
	path := query(host, Query{ kind: .debug_value, text: 'Arc<RelPath>', debug_text: value.file_path.clone() })
	anchor := debug_anchor(host, value.hunk_start_anchor)
	return 'DiffHunkKey { file_path: ${path.text}, hunk_start_anchor: ${anchor} }'
}

pub fn example_summary() string {
	return 'Editor Git: ownership-checked hunk selection/staging/restoration, review overlays, blame and resumable tasks; native GPUI/project services are typed adapters.'
}

fn debug_folded_hunk(display_row u32, host &Host) string {
	row := debug_display_row(host, display_row)
	return 'Folded { display_row: ${row} }'
}
