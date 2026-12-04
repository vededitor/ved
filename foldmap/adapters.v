// SPDX-License-Identifier: GPL-3.0-or-later
// Typed boundaries for the external inlay/multi-buffer and GPUI services.
module foldmap

import sync.arc

pub struct RowInfo implements Copy {
pub:
	buffer_row       ?u32
	buffer_id        u64
	excerpt_id       u64
	is_excerpt_start bool
	is_excerpt_end   bool
}

pub struct RowResult implements Copy {
pub:
	present bool
	row     RowInfo
}

pub struct LanguageAwareStyling implements Copy {
pub:
	tree_sitter bool
	diagnostics bool
}

pub struct HighlightEntry implements Copy {
pub:
	kind  u32
	id    u64
	range OffsetRange
	style u64
}

pub struct Highlights implements Owned, IClone, Drop {
pub:
	entries []HighlightEntry
	owners  []Resource
}

pub fn (highlights &Highlights) clone() Highlights {
	return Highlights{ entries: highlights.entries.clone(), owners: highlights.owners.clone() }
}

@[markused]
pub fn (mut highlights Highlights) drop() {
	highlights.owners.clear()
	unsafe {
		highlights.owners.free()
		highlights.entries.free()
	}
}

pub struct InlayServices implements Owned, Drop {
pub:
	resource                Resource
	text_summary            fn (&NativeResource, OffsetRange) !TextSummary = missing_summary
	to_point                fn (&NativeResource, int) !Point               = missing_offset_point
	to_offset               fn (&NativeResource, Point) !int               = missing_point_offset
	to_buffer_offset        fn (&NativeResource, int) !int                 = missing_offset_mapping
	to_inlay_offset         fn (&NativeResource, int) !int                 = missing_offset_mapping
	buffer_offset_for_point fn (&NativeResource, Point) !int               = missing_point_offset
	to_buffer_point         fn (&NativeResource, Point) !Point             = missing_point_mapping
	to_inlay_point          fn (&NativeResource, Point) !Point             = missing_point_mapping
	clip_point              fn (&NativeResource, Point, Bias) !Point       = missing_clip
	anchor_at               fn (&NativeResource, int, Bias) !Anchor        = missing_anchor
	resolve                 fn (&NativeResource, Anchor) !int              = missing_resolve
	compare_anchors         fn (&NativeResource, Anchor, Anchor) !int      = missing_compare
	same_buffer             fn (&NativeResource, AnchorRange) !bool        = missing_same_buffer
	row_info                fn (&NativeResource, u32) !RowResult           = missing_row
	chunk                   fn (&NativeResource, OffsetRange, LanguageAwareStyling, &Highlights) ![]Chunk = missing_chunk
}

@[markused]
pub fn (mut services InlayServices) drop() { services.resource.drop() }

fn missing_summary(_ &NativeResource, _ OffsetRange) !TextSummary {
	return error('foldmap: InlaySnapshot.text_summary_for_range is unavailable')
}

fn missing_offset_point(_ &NativeResource, _ int) !Point {
	return error('foldmap: InlaySnapshot.to_point is unavailable')
}

fn missing_point_offset(_ &NativeResource, _ Point) !int {
	return error('foldmap: InlaySnapshot.to_offset is unavailable')
}

fn missing_offset_mapping(_ &NativeResource, _ int) !int {
	return error('foldmap: inlay/buffer offset mapping is unavailable')
}

fn missing_point_mapping(_ &NativeResource, _ Point) !Point {
	return error('foldmap: inlay/buffer point mapping is unavailable')
}

fn missing_clip(_ &NativeResource, _ Point, _ Bias) !Point {
	return error('foldmap: InlaySnapshot.clip_point is unavailable')
}

fn missing_anchor(_ &NativeResource, _ int, _ Bias) !Anchor {
	return error('foldmap: MultiBufferSnapshot.anchor creation is unavailable')
}

fn missing_resolve(_ &NativeResource, _ Anchor) !int {
	return error('foldmap: MultiBufferSnapshot.anchor resolution is unavailable')
}

fn missing_compare(_ &NativeResource, _ Anchor, _ Anchor) !int {
	return error('foldmap: MultiBufferSnapshot.anchor comparison is unavailable')
}

fn missing_same_buffer(_ &NativeResource, _ AnchorRange) !bool {
	return error('foldmap: excerpt boundary resolution is unavailable')
}

fn missing_row(_ &NativeResource, _ u32) !RowResult {
	return error('foldmap: InlayBufferRows is unavailable')
}

fn missing_chunk(_ &NativeResource, _ OffsetRange, _ LanguageAwareStyling, _ &Highlights) ![]Chunk {
	return error('foldmap: styled InlayChunks is unavailable')
}

pub struct InlaySnapshot implements Owned, IClone, Drop {
pub:
	version       u64
	length        int
	buffer_length int
mut:
	services arc.Arc[InlayServices] = arc.new(InlayServices{})
}

pub fn new_inlay_snapshot(services InlayServices, version u64, length int, buffer_length int) InlaySnapshot {
	assert length >= 0 && buffer_length >= 0
	return InlaySnapshot{ services: arc.new(services), version: version, length: length, buffer_length: buffer_length }
}

pub fn (snapshot &InlaySnapshot) clone() InlaySnapshot {
	return InlaySnapshot{ services: snapshot.services.clone(), version: snapshot.version, length: snapshot.length, buffer_length: snapshot.buffer_length }
}

@[markused]
pub fn (mut snapshot InlaySnapshot) drop() { snapshot.services.drop() }

pub fn (snapshot &InlaySnapshot) strong_count() u64 { return snapshot.services.strong_count() }

pub fn (snapshot &InlaySnapshot) text_summary_for_range(range OffsetRange) TextSummary {
	s := snapshot.services.get()
	return s.text_summary(s.resource.get(), range) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) text_summary() TextSummary {
	return snapshot.text_summary_for_range(OffsetRange{0, snapshot.length})
}

pub fn (snapshot &InlaySnapshot) to_point(offset int) Point {
	s := snapshot.services.get()
	return s.to_point(s.resource.get(), offset) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) to_offset(point Point) int {
	s := snapshot.services.get()
	return s.to_offset(s.resource.get(), point) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) to_buffer_offset(offset int) int {
	s := snapshot.services.get()
	return s.to_buffer_offset(s.resource.get(), offset) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) to_inlay_offset(offset int) int {
	s := snapshot.services.get()
	return s.to_inlay_offset(s.resource.get(), offset) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) buffer_offset_for_point(point Point) int {
	s := snapshot.services.get()
	return s.buffer_offset_for_point(s.resource.get(), point) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) to_buffer_point(point Point) Point {
	s := snapshot.services.get()
	return s.to_buffer_point(s.resource.get(), point) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) to_inlay_point(point Point) Point {
	s := snapshot.services.get()
	return s.to_inlay_point(s.resource.get(), point) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) clip_point(point Point, bias Bias) Point {
	s := snapshot.services.get()
	return s.clip_point(s.resource.get(), point, bias) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) anchor_at(offset int, bias Bias) Anchor {
	s := snapshot.services.get()
	return s.anchor_at(s.resource.get(), offset, bias) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) resolve(anchor Anchor) int {
	if anchor.kind == .minimum { return 0 }
	if anchor.kind == .maximum { return snapshot.buffer_length }
	s := snapshot.services.get()
	return s.resolve(s.resource.get(), anchor) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) compare_anchors(a Anchor, b Anchor) int {
	if a.kind != .normal || b.kind != .normal {
		if a.kind == b.kind { return 0 }
		if a.kind == .minimum || b.kind == .maximum { return -1 }
		return 1
	}
	s := snapshot.services.get()
	return s.compare_anchors(s.resource.get(), a, b) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) same_buffer(range AnchorRange) bool {
	s := snapshot.services.get()
	return s.same_buffer(s.resource.get(), range) or { panic(err) }
}

pub fn (snapshot &InlaySnapshot) row_info(row u32) ?RowInfo {
	s := snapshot.services.get()
	result := s.row_info(s.resource.get(), row) or { panic(err) }
	if !result.present { return none }
	return result.row
}

struct InlayChunks implements Owned, Drop {
	snapshot       InlaySnapshot
	language_aware LanguageAwareStyling
	highlights     Highlights
mut:
	position int
	end      int
}

fn new_inlay_chunks(snapshot &InlaySnapshot, range OffsetRange, language_aware LanguageAwareStyling, highlights &Highlights) InlayChunks {
	return InlayChunks{ snapshot: snapshot.clone(), language_aware: language_aware, highlights: highlights.clone(), position: range.start, end: range.end }
}

@[markused]
fn (mut chunks InlayChunks) drop() {
	chunks.snapshot.drop()
	chunks.highlights.drop()
}

fn (mut chunks InlayChunks) seek(range OffsetRange) {
	chunks.position = range.start
	chunks.end = range.end
}

fn (mut chunks InlayChunks) next() ?Chunk {
	if chunks.position >= chunks.end { return none }
	s := chunks.snapshot.services.get()
	mut values := s.chunk(s.resource.get(), OffsetRange{chunks.position, chunks.end}, chunks.language_aware, &chunks.highlights) or { panic(err) }
	defer {
		values.clear()
		unsafe { values.free() }
	}
	assert values.len <= 1, 'InlayChunks callback returns zero or one chunk'
	if values.len == 0 { return none }
	mut result := values[0].clone()
	result.owners << s.resource.clone()
	assert result.text.len > 0 && chunks.position + result.text.len <= chunks.end
	chunks.position += result.text.len
	return result
}

pub struct Chunk implements Owned, IClone, Drop {
pub:
	text                string
	syntax_highlight_id ?u64
	highlight_style     ?u64
	diagnostic_severity ?u32
	is_unnecessary      bool
	underline           bool
	is_tab              bool
	is_inlay            bool
	tabs                Bitmap
	chars               Bitmap
	newlines            Bitmap
	// Host-owned style identifiers retain their owning service allocation.
pub mut:
	owners []Resource
mut:
	renderers []ChunkRenderer
}

pub fn (chunk &Chunk) clone() Chunk {
	return Chunk{ text: chunk.text.clone(), syntax_highlight_id: chunk.syntax_highlight_id, highlight_style: chunk.highlight_style, diagnostic_severity: chunk.diagnostic_severity, is_unnecessary: chunk.is_unnecessary, underline: chunk.underline, is_tab: chunk.is_tab, is_inlay: chunk.is_inlay, tabs: chunk.tabs, chars: chunk.chars, newlines: chunk.newlines, owners: chunk.owners.clone(), renderers: chunk.renderers.clone() }
}

@[markused]
pub fn (mut chunk Chunk) drop() {
	chunk.owners.clear()
	chunk.renderers.clear()
	unsafe {
		chunk.text.free()
		chunk.owners.free()
		chunk.renderers.free()
	}
}

pub fn (chunk &'a Chunk) text_view['a]() &'a string { return &chunk.text }

pub fn (chunk &Chunk) renderer_clone() ?ChunkRenderer {
	if chunk.renderers.len == 0 { return none }
	return chunk.renderers[0].clone()
}

pub fn (mut chunk Chunk) set_renderer(renderer ChunkRenderer) {
	chunk.renderers.clear()
	chunk.renderers << renderer
}
