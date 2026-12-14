// SPDX-License-Identifier: GPL-3.0-or-later
module documentsymbols

// These are required native sibling services, not approximate anchor models.
// All offsets and ranges are UTF-8 byte offsets. Returned highlights are relative
// to the requested range; native snapshots retain their backing buffer storage.
pub interface BufferSnapshot {
	text_for_range(Range[TextAnchor]) string
	chunks(Range[TextAnchor], LanguageAwareStyling) []Chunk
mut:
	drop()
}

pub interface MultiBufferSnapshot {
	anchor_to_buffer_anchor(Anchor) ?CursorBuffer
	compare_text_anchors(TextAnchor, TextAnchor) int
	anchor_in_buffer(TextAnchor) ?Anchor
	text_anchors_to_visible_anchors(Range[TextAnchor]) []?Anchor
	buffer_for_id(u64) ?BufferSnapshot
	buffer_anchor_range_to_anchor_range(Range[TextAnchor]) ?Range[Anchor]
	anchor_to_offset(Anchor) int
	anchor_to_point(Anchor) Point
	point_to_offset(Point) int
	line_len(int) int
	text_for_points(Range[Point]) string
mut:
	drop()
}

pub interface DisplaySnapshot {
	buffer() &MultiBufferSnapshot
	combined_highlights(Range[int], &SyntaxTheme) []Highlight
mut:
	drop()
}

// Exact unicode_segmentation::split_word_bound_indices boundary ranges,
// including punctuation and whitespace segments. No ASCII fallback is supplied.
pub interface WordSegmenter {
	word_boundaries(&string) []Range[int]
}

pub interface OutlineRequest {
mut:
	poll() ?SymbolItems
	drop()
}

pub interface Timer {
mut:
	poll() bool
	drop()
}

pub interface SymbolRequest {
mut:
	poll() ?SymbolItems
	drop()
}

// The native GPUI executor consumes each batch and polls its owned tasks.
// Replacement/cancellation must drop the displaced tasks, like spawn_lsp_data_tasks.
// spawn_outline owns the frozen snapshot and syntax theme on a background worker.
pub interface EditorHost {
	lsp_data_enabled(u64) bool
	visible_buffers(u64) []u64
	is_lsp_relevant(u64) bool
	document_symbols_lsp_enabled(u64) bool
	buffer_snapshot(&BufferIdentity) BufferSnapshot
	syntax_theme() SyntaxTheme
mut:
	spawn_outline(BufferSnapshot, SyntaxTheme) OutlineRequest
	spawn_lsp_data_tasks(u64, LspDataKind, ?u64, TaskBatch)
	refresh_outline_symbols_at_cursor(u64)
}

// The native host returns pending from poll until the actual timer or LSP
// operation completes. Drop cancels/releases the native operation and captures.
pub interface TaskRuntime {
	syntax_theme() SyntaxTheme
	display_snapshot(u64) DisplaySnapshot
	buffer_language(u64) ?Language
	highlight_ranges_from_text(&string, Language, &SyntaxTheme) []Highlight
	word_boundaries(&string) []Range[int]
mut:
	start_timer(u64) Timer
	fetch_document_symbols(&ProjectIdentity, &BufferIdentity) !SymbolRequest
	refresh_outline_symbols_at_cursor(u64)
}
