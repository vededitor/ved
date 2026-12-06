// SPDX-License-Identifier: GPL-3.0-or-later
module customhighlights

import sync.arc

// Typed boundary for multi_buffer anchors resolved against the immutable
// snapshot. Their order is the snapshot's anchor order.
pub struct Anchor {
pub:
	offset int
}

pub struct ByteRange implements Owned, IClone {
pub:
	start int
	end   int
}

pub struct AnchorRange implements Owned, IClone {
pub:
	start Anchor
	end   Anchor
}

pub struct LanguageAwareStyling {
pub:
	tree_sitter bool
	diagnostics bool
}

// Styles are immutable interned handles owned by the host style registry.
// The missing gpui HighlightStyle::highlight operation is an explicit callback.
pub struct HighlightStyle {
pub:
	id u64
}

pub struct StyleHost {
pub:
	highlight fn (HighlightStyle, HighlightStyle) HighlightStyle = missing_highlight
}

fn missing_highlight(_ HighlightStyle, _ HighlightStyle) HighlightStyle {
	panic('customhighlights: gpui HighlightStyle.highlight adapter is not connected')
}

pub enum HighlightKind {
	colorize_bracket
	semantic_token
	buffer_search_highlights
	console_ansi_highlight
	debug_stack_frame_line
	document_highlight_read
	document_highlight_write
	edit_prediction_highlight
	editor
	highlight_on_yank
	highlights_tree_view
	hover_state
	hovered_link_state
	inline_assist
	input_composition
	matching_bracket
	navigation_overlay
	pending_input
	picker_preview
	project_search_view
	rename
	search_within_range
	selected_text_highlight
	syntax_tree_view
	vim_exchange
}

pub struct HighlightKey {
pub:
	kind       HighlightKind
	precedence u64
}

fn (key HighlightKey) cmp(other HighlightKey) int {
	if key.kind != other.kind { return if int(key.kind) < int(other.kind) { -1 } else { 1 } }
	return if key.precedence < other.precedence {
		-1
	} else if key.precedence > other.precedence {
		1
	} else {
		0
	}
}

pub struct TextHighlight implements IClone {
pub:
	tag    HighlightKey
	style  HighlightStyle
	ranges []AnchorRange
}

pub struct TextHighlights implements IClone {
pub:
	entries []TextHighlight
}

pub struct SemanticToken implements IClone {
pub:
	range      AnchorRange
	precedence u64
	style      int
}

pub struct BufferSemanticHighlights implements IClone {
pub:
	buffer_id u64
	tokens    []SemanticToken
	interner  []HighlightStyle
}

pub struct SemanticTokensHighlights implements IClone {
pub:
	buffers []BufferSemanticHighlights
}

// Rust's u128 bitmaps are represented by two scalar halves; shifts >= 128
// produce zero and a prefix of exactly 128 bits keeps every source bit.
pub struct Bitmap128 {
pub mut:
	low  u64
	high u64
}

pub fn (bits Bitmap128) has(index int) bool {
	if index < 0 || index >= 128 { return false }
	return if index < 64 {
		bits.low & (u64(1) << u32(index)) != 0
	} else {
		bits.high & (u64(1) << u32(index - 64)) != 0
	}
}

fn (mut bits Bitmap128) insert(index int) {
	if index < 64 {
		bits.low |= u64(1) << u32(index)
	} else {
		bits.high |= u64(1) << u32(index - 64)
	}
}

fn (bits Bitmap128) prefix(length int) Bitmap128 {
	if length >= 128 { return bits }
	if length == 0 { return Bitmap128{} }
	if length < 64 { return Bitmap128{bits.low & ((u64(1) << u32(length)) - 1), 0} }
	if length == 64 { return Bitmap128{bits.low, 0} }
	return Bitmap128{bits.low, bits.high & ((u64(1) << u32(length - 64)) - 1)}
}

fn (bits Bitmap128) shift_right(amount int) Bitmap128 {
	if amount >= 128 { return Bitmap128{} }
	if amount == 0 { return bits }
	if amount >= 64 { return Bitmap128{bits.high >> u32(amount - 64), 0} }
	return Bitmap128{(bits.low >> u32(amount)) | (bits.high << u32(64 - amount)), bits.high >> u32(amount)}
}

pub struct ChunkMetadata {
pub:
	syntax_highlight_id ?u32
	diagnostic_severity ?int
	is_unnecessary      bool
	is_tab              bool
	is_inlay            bool
	underline           bool
}

pub struct SourceChunk {
pub:
	start           int
	text            string
	chars           Bitmap128
	tabs            Bitmap128
	newlines        Bitmap128
	highlight_style ?HighlightStyle
	metadata        ChunkMetadata
}

pub fn source_chunk(start int, text string, style ?HighlightStyle, metadata ChunkMetadata) SourceChunk {
	assert text.len <= 128
	mut chars := Bitmap128{}
	mut tabs := Bitmap128{}
	mut newlines := Bitmap128{}
	for i in 0 .. text.len {
		byte := text[i]
		if byte & 0xc0 != 0x80 { chars.insert(i) }
		if byte == `\t` { tabs.insert(i) }
		if byte == `\n` { newlines.insert(i) }
	}
	return SourceChunk{start, text, chars, tabs, newlines, style, metadata}
}

pub struct BufferSpan {
pub:
	buffer_id u64
	range     ByteRange
}

@[heap]
pub struct MultiBufferSnapshot {
	storage arc.Arc[SnapshotStorage]
}

struct SnapshotStorage {
	chunks  []SourceChunk
	buffers []BufferSpan
}

pub fn new_snapshot(chunks []SourceChunk, buffers []BufferSpan) MultiBufferSnapshot {
	return MultiBufferSnapshot{arc.new(SnapshotStorage{chunks, buffers})}
}

pub fn (snapshot &MultiBufferSnapshot) chunk_count() int {
	return snapshot.storage.get().chunks.len
}

// Retained views keep the exact same immutable snapshot allocation alive. This
// mirrors the repository's languagebuffer.SharedTextRange compatibility layer.
pub struct SharedTextRange implements Owned {
	owner        arc.Arc[SnapshotStorage]
	source_index int
	start        int
	end          int
}

pub fn (text &SharedTextRange) len() int { return text.end - text.start }

pub fn (text &SharedTextRange) at(index int) u8 {
	assert index >= 0 && index < text.len()
	return text.owner.get().chunks[text.source_index].text[text.start + index]
}

pub fn (text &SharedTextRange) copy_value() string {
	return text.owner.get().chunks[text.source_index].text[text.start..text.end]
}

pub struct Chunk implements Owned {
pub:
	text            SharedTextRange
	chars           Bitmap128
	tabs            Bitmap128
	newlines        Bitmap128
	highlight_style ?HighlightStyle
	metadata        ChunkMetadata
}

struct InternalChunk {
	source_index    int
	source_start    int
	length          int
	chars           Bitmap128
	tabs            Bitmap128
	newlines        Bitmap128
	highlight_style ?HighlightStyle
	metadata        ChunkMetadata
}

struct MultiBufferChunks {
	storage        arc.Arc[SnapshotStorage]
	language_aware LanguageAwareStyling
mut:
	range ByteRange
	index int
}

fn (mut chunks MultiBufferChunks) seek(range ByteRange) {
	chunks.range = range
	chunks.index = 0
}

fn (mut chunks MultiBufferChunks) next() ?InternalChunk {
	for chunks.index < chunks.storage.get().chunks.len {
		source_index := chunks.index
		source := &chunks.storage.get().chunks[source_index]
		chunks.index++
		if source.start + source.text.len <= chunks.range.start || source.start >= chunks.range.end {
			continue
		}
		start := if chunks.range.start > source.start {
			chunks.range.start - source.start
		} else {
			0
		}
		end := if chunks.range.end < source.start + source.text.len {
			chunks.range.end - source.start
		} else {
			source.text.len
		}
		return InternalChunk{
			source_index:    source_index
			source_start:    start
			length:          end - start
			chars:           source.chars.shift_right(start).prefix(end - start)
			tabs:            source.tabs.shift_right(start).prefix(end - start)
			newlines:        source.newlines.shift_right(start).prefix(end - start)
			highlight_style: source.highlight_style
			metadata:        source.metadata
		}
	}
	return none
}

fn (snapshot &SnapshotStorage) buffer_ids_for_range(range ByteRange) []u64 {
	mut result := []u64{}
	for span in snapshot.buffers {
		if span.range.end > range.start && span.range.start < range.end && span.buffer_id !in result {
			result << span.buffer_id
		}
	}
	return result
}
