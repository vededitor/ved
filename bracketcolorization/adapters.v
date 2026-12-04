// SPDX-License-Identifier: GPL-3.0-or-later
module bracketcolorization

// These functions belong to sibling modules in Rust. A native host supplies
// tree-sitter snapshots, anchor ordering, color conversion and GPUI scheduling.
pub struct Host {
pub:
	snapshot            fn (&Editor) MultiBufferSnapshot                              = missing_snapshot
	visible_excerpts    fn (&Editor) []VisibleExcerpt                                 = missing_excerpts
	eligible_buffer     fn (&BufferSnapshot) bool                                     = missing_eligible
	context_offsets     fn (&BufferSnapshot, AnchorRange) OffsetRange                 = missing_context
	fetch_brackets      fn (&BufferSnapshot, OffsetRange, &[]RowRange) []BracketChunk = missing_fetch
	anchor_range_inside fn (&BufferSnapshot, OffsetRange) AnchorRange                 = missing_inside
	anchor_in_buffer    fn (&MultiBufferSnapshot, Anchor) ?Anchor                     = missing_anchor
	compare_anchor      fn (&MultiBufferSnapshot, Anchor, Anchor) int                 = missing_compare
	schedule            fn (ColorizeJob, &Host) NativeResource                        = missing_schedule
	clear_highlights    fn (mut Editor) = clear_highlights
	highlight           fn (mut Editor, int, []AnchorRange, Hsla) = store_highlight
	blend               fn (Hsla, Hsla) Hsla                      = missing_blend
	hsla_to_oklab       fn (Hsla) Oklab      = missing_oklab
	hsla_to_oklch       fn (Hsla) Oklch      = missing_oklch
	oklch_to_hsla       fn (Oklch, f32) Hsla = missing_hsla
	apca_contrast       fn (Hsla, Hsla) f32  = missing_apca
}

fn missing_snapshot(_ &Editor) MultiBufferSnapshot {
	panic('bracketcolorization: implement Host.snapshot')
}

fn missing_excerpts(_ &Editor) []VisibleExcerpt {
	panic('bracketcolorization: implement Host.visible_excerpts')
}

fn missing_eligible(_ &BufferSnapshot) bool {
	panic('bracketcolorization: implement language grammar/settings lookup')
}

fn missing_context(_ &BufferSnapshot, _ AnchorRange) OffsetRange {
	panic('bracketcolorization: implement anchor-to-offset conversion')
}

fn missing_fetch(_ &BufferSnapshot, _ OffsetRange, _ &[]RowRange) []BracketChunk {
	panic('bracketcolorization: implement tree-sitter bracket query')
}

fn missing_inside(_ &BufferSnapshot, _ OffsetRange) AnchorRange {
	panic('bracketcolorization: implement BufferSnapshot.anchor_range_inside')
}

fn missing_anchor(_ &MultiBufferSnapshot, _ Anchor) ?Anchor {
	panic('bracketcolorization: implement MultiBufferSnapshot.anchor_in_buffer')
}

fn missing_compare(_ &MultiBufferSnapshot, _ Anchor, _ Anchor) int {
	panic('bracketcolorization: implement multi-buffer anchor ordering')
}

fn missing_schedule(_ ColorizeJob, _ &Host) NativeResource {
	panic('bracketcolorization: implement cancellable background scheduling')
}

fn missing_blend(_ Hsla, _ Hsla) Hsla { panic('bracketcolorization: implement theme Hsla.blend') }

fn missing_oklab(_ Hsla) Oklab { panic('bracketcolorization: implement theme.hsla_to_oklab') }

fn missing_oklch(_ Hsla) Oklch { panic('bracketcolorization: implement theme.hsla_to_oklch') }

fn missing_hsla(_ Oklch, _ f32) Hsla { panic('bracketcolorization: implement theme.oklch_to_hsla') }

fn missing_apca(_ Hsla, _ Hsla) f32 { panic('bracketcolorization: implement ui.apca_contrast') }

fn clear_highlights(mut editor Editor) { editor.highlights.clear() }

fn store_highlight(mut editor Editor, accent int, ranges []AnchorRange, color Hsla) {
	editor.highlights[accent] = Highlight{ ranges: ranges, color: color }
}
