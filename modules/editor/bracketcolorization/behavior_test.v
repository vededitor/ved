// vtest vflags: -ownership
module bracketcolorization

import sync.arc

fn mock_blend(_ Hsla, foreground Hsla) Hsla { return foreground }

fn mock_lab(color Hsla) Oklab { return Oklab{ l: color.l, a: color.h, b: color.s } }

fn mock_lch(color Hsla) Oklch { return Oklch{ l: color.l, chroma: color.s, hue: color.h } }

fn mock_hsla(color Oklch, alpha f32) Hsla {
	return Hsla{ h: color.hue, s: color.chroma, l: color.l, a: alpha }
}

fn mock_contrast(foreground Hsla, background Hsla) f32 {
	return (foreground.l - background.l) * 100
}

fn test_color_adjustment_preserves_alpha_and_nearest_valid_lightness() {
	host := Host{ blend: mock_blend, hsla_to_oklab: mock_lab, hsla_to_oklch: mock_lch, oklch_to_hsla: mock_hsla, apca_contrast: mock_contrast }
	color := Hsla{ h: 0.2, s: 0.3, l: 0.5, a: 0.7 }
	background := Hsla{ l: 0.5 }
	adjusted := adjust_color_for_background(color, background, 20, &host)
	assert adjusted.a == color.a
	assert background_contrast(adjusted, background, &host) >= 20
	// The 128-step lighter search first crosses the threshold closer to 0.5.
	assert adjusted.l > color.l
	assert adjusted_lightness_candidate(color, background, 100, 0.92, &host) == none
	assert oklab_distance(Oklab{}, Oklab{ l: 3, a: 4 }) == 5
}

fn test_reorder_uses_swap_remove_and_last_equal_candidate() {
	host := Host{ blend: mock_blend, hsla_to_oklab: mock_lab, hsla_to_oklch: mock_lch, oklch_to_hsla: mock_hsla, apca_contrast: mock_contrast }
	colors := [Hsla{ l: 0.1 }, Hsla{ l: 0.2 }, Hsla{ l: 0.9 }, Hsla{ l: 0.8 }]
	ordered := maximize_adjacent_separation(&colors, Hsla{}, &host)
	assert ordered == [colors[0], colors[2], colors[1], colors[3]]
	assert min_adjacent_oklab_distance(&[]Hsla{}, Hsla{}, &host) > 1e30
	owned := bracket_colorization_accents(&colors, .dark, Hsla{}, &host)
	shared := owned.clone()
	assert arc.ptr_eq(&owned, &shared)
	assert owned.get().colors.len == colors.len
}

fn mock_context(_ &BufferSnapshot, _ AnchorRange) OffsetRange {
	return OffsetRange{ start: 10, end: 30 }
}

fn mock_chunks(_ &BufferSnapshot, _ OffsetRange, _ &[]RowRange) []BracketChunk {
	return [BracketChunk{
		range: RowRange{ start: 0, end: 10 }
		pairs: [
			BracketPair{ color_index: u64(4), open_range: OffsetRange{ start: 12, end: 13 }, close_range: OffsetRange{ start: 28, end: 29 } },
			BracketPair{ color_index: u64(1), open_range: OffsetRange{ start: 1, end: 2 }, close_range: OffsetRange{ start: 20, end: 21 } },
			BracketPair{ color_index: u64(2), open_range: OffsetRange{ start: 15, end: 16 }, close_range: OffsetRange{ start: 25, end: 26 } },
			BracketPair{ open_range: OffsetRange{ start: 17, end: 18 }, close_range: OffsetRange{ start: 22, end: 23 } },
		]
	}]
}

fn mock_inside(_ &BufferSnapshot, range OffsetRange) AnchorRange {
	return AnchorRange{ start: Anchor{ buffer_id: 1, value: range.start }, end: Anchor{ buffer_id: 1, value: range.end } }
}

fn mock_anchor(_ &MultiBufferSnapshot, anchor Anchor) ?Anchor {
	if anchor.value == 25 { return none }
	return anchor
}

fn test_bracket_ranges_clip_context_skip_failed_pair_and_cache_chunks() {
	host := Host{ context_offsets: mock_context, fetch_brackets: mock_chunks, anchor_range_inside: mock_inside, anchor_in_buffer: mock_anchor }
	snapshot := MultiBufferSnapshot{ owner: arc.new(NativeResource{ id: 1 }) }
	buffer := BufferSnapshot{ owner: arc.new(NativeResource{ id: 2 }), buffer_id: 1 }
	mut chunks := []RowRange{}
	groups := compute_bracket_ranges(&snapshot, &buffer, OffsetRange{}, ExcerptRange{}, mut chunks, 3, &host)
	assert groups.len == 2
	assert groups[0].accent == 1
	assert groups[0].ranges.len == 2
	assert groups[1].ranges.len == 1
	assert groups[1].ranges[0].start.value == 20
	assert chunks.len == 1
	second := compute_bracket_ranges(&snapshot, &buffer, OffsetRange{}, ExcerptRange{}, mut chunks, 3, &host)
	assert second.len == 0
}

fn mock_snapshot(_ &Editor) MultiBufferSnapshot {
	return MultiBufferSnapshot{ owner: arc.new(NativeResource{}) }
}

fn mock_visible(_ &Editor) []VisibleExcerpt { return []VisibleExcerpt{} }

fn test_repeated_prepare_preserves_editors_shared_palette() {
	palette := arc.new(AccentColors{ colors: [Hsla{ l: 0.4 }] })
	mut editor := Editor{ accent_data: [palette.clone()] }
	host := Host{ snapshot: mock_snapshot, visible_excerpts: mock_visible }
	assert palette.strong_count() == 2
	mut first := editor.prepare_colorize_brackets(true, &host) or { panic('first preparation missing') }
	assert palette.strong_count() == 2
	mut second := editor.prepare_colorize_brackets(true, &host) or { panic('second preparation missing') }
	assert palette.strong_count() == 2
	assert first.accents == second.accents
	first_result := run_colorize_job(mut first, &host)
	second_result := run_colorize_job(mut second, &host)
	editor.apply_colorize_result(first_result, &host)
	editor.apply_colorize_result(second_result, &host)
	assert palette.strong_count() == 2
	assert palette.get().colors.len == 1
}
