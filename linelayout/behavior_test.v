// SPDX-License-Identifier: Apache-2.0
module linelayout

import math
import sync.arc

fn glyph_at(x f32, index int) ShapedGlyph {
	return ShapedGlyph{ position: Point{ x: x }, index: index }
}

fn make_layout(glyphs []ShapedGlyph, width f32, len int) LineLayout {
	return LineLayout{
		font_size: 16
		width:     width
		ascent:    12
		descent:   4
		runs:      [ShapedRun{ font_id: 7, glyphs: glyphs }]
		len:       len
	}
}

fn glyph_x_positions(layout &LineLayout) []f32 {
	mut positions := []f32{}
	for run in &layout.runs {
		for glyph in &run.glyphs { positions << glyph.position.x }
	}
	return positions
}

fn shape_ascii(text &string, font_size f32, runs &[]FontRun) LineLayout {
	mut shaped := []ShapedRun{}
	mut offset := 0
	for run in runs {
		mut glyphs := []ShapedGlyph{}
		for index in offset .. offset + run.len {
			glyphs << glyph_at(f32(index) * 10, index)
		}
		shaped << ShapedRun{ font_id: run.font_id, glyphs: glyphs }
		offset += run.len
	}
	assert offset == text.len
	return LineLayout{
		font_size: font_size
		width:     f32(text.len) * 10
		ascent:    12
		descent:   4
		runs:      shaped
		len:       text.len
	}
}

fn break_ascii(text &string) BreakIndices {
	mut result := [0]
	for i in 0 .. text.len {
		if (*text)[i] == ` ` || (*text)[i] == `-` || (*text)[i] == `\n` { result << i + 1 }
	}
	if result.last() != text.len { result << text.len }
	return BreakIndices{ values: result }
}

fn test_line_geometry_and_ties() {
	layout := make_layout([glyph_at(0, 0), glyph_at(10, 2), glyph_at(20, 5)], 30, 7)
	assert layout.index_for_x(-1)? == 0
	assert layout.index_for_x(10)? == 2
	assert layout.index_for_x(29)? == 5
	assert layout.index_for_x(30) == none
	assert layout.closest_index_for_x(5) == 0
	assert layout.closest_index_for_x(5.1) == 2
	assert layout.closest_index_for_x(30) == 7
	assert layout.x_for_index(1) == 10
	assert layout.x_for_index(8) == 30
	assert layout.font_id_for_index(4)? == 7
	assert layout.font_id_for_index(7) == none
	one := make_layout([glyph_at(0, 0)], 10, 1)
	assert one.closest_index_for_x(5) == 0
	assert one.closest_index_for_x(5.1) == 1
	empty := LineLayout{}
	assert empty.index_for_x(-1)? == 0
	assert empty.index_for_x(0) == none
	assert empty.closest_index_for_x(10) == 0
}

fn test_split_runs_and_independent_ownership() {
	layout := LineLayout{
		font_size: 14
		width:     50
		ascent:    10
		descent:   4
		len:       9
		runs:      [ShapedRun{ font_id: 1, glyphs: [glyph_at(0, 0), glyph_at(10, 2)] },
			ShapedRun{ font_id: 2, glyphs: [ShapedGlyph{ id: 99, position: Point{ x: 25, y: 3 }, index: 5, is_emoji: true },
				glyph_at(40, 8)] }]
	}
	prefix, suffix := layout.split_at(5)
	assert prefix.len == 5 && prefix.width == 25 && prefix.runs.len == 1
	assert suffix.len == 4 && suffix.width == 25 && suffix.runs.len == 1
	assert prefix.font_size == 14 && suffix.ascent == 10 && suffix.descent == 4
	assert suffix.runs[0].glyphs[0] == ShapedGlyph{ id: 99, position: Point{ x: 0, y: 3 }, index: 0, is_emoji: true }
	assert suffix.runs[0].glyphs[1].index == 3 && suffix.runs[0].glyphs[1].position.x == 15
	mid_left, mut mid_right := layout.split_at(2)
	assert mid_left.runs.len == 1 && mid_right.runs.len == 2
	mid_right.runs[0].glyphs[0].position.x = 888
	assert layout.runs[0].glyphs[1].position.x == 10
	zero, all := layout.split_at(0)
	assert zero.runs.len == 0 && all.len == 9
	whole, end := layout.split_at(9)
	assert whole.runs.len == 2 && end.runs.len == 0 && end.width == 0
}

fn test_wrap_preserves_clusters_across_runs() {
	text := '你好'
	breaks := [0, 3, 6]
	mut scratch := WrapScratch{}
	layout := make_layout([glyph_at(0, 0), glyph_at(5, 0), glyph_at(10, 3), glyph_at(15, 3)], 20, text.len)
	boundaries := layout.compute_wrap_boundaries(&text, 15, none, mut scratch, &breaks)
	assert boundaries.values == [WrapBoundary{ glyph_ix: 2 }]
	a := 'a'
	single := make_layout([glyph_at(0, 0), glyph_at(10, 0)], 20, 1)
	no_wrap := single.compute_wrap_boundaries(&a, 10, none, mut scratch, &[0, 1])
	assert no_wrap.values.len == 0
	split_runs := LineLayout{
		width: 20
		len:   text.len
		runs:  [ShapedRun{ glyphs: [glyph_at(0, 0)] },
			ShapedRun{ glyphs: [glyph_at(5, 0), glyph_at(10, 3), glyph_at(15, 3)] }]
	}
	cross := split_runs.compute_wrap_boundaries(&text, 15, none, mut scratch, &breaks)
	assert cross.values == [WrapBoundary{ run_ix: 1, glyph_ix: 1 }]
}

fn test_wrap_right_to_left_and_cluster_break_filter() {
	mut scratch := WrapScratch{}
	hebrew := 'אבג דהו'
	mut glyphs := []ShapedGlyph{}
	for i, index in [11, 9, 7, 6, 4, 2, 0] { glyphs << glyph_at(f32(i) * 10, index) }
	rtl := make_layout(glyphs, 70, hebrew.len)
	result := rtl.compute_wrap_boundaries(&hebrew, 40, none, mut scratch, &[0, 7, 13])
	assert result.values == [WrapBoundary{ glyph_ix: 4 }]
	mixed := 'a אבג b'
	mut mixed_glyphs := []ShapedGlyph{}
	for i, index in [0, 1, 6, 4, 2, 8, 9] { mixed_glyphs << glyph_at(f32(i) * 10, index) }
	mixed_layout := make_layout(mixed_glyphs, 70, mixed.len)
	mixed_result := mixed_layout.compute_wrap_boundaries(&mixed, 40, none, mut scratch, &[
		0,
		2,
		9,
		10,
	])
	assert mixed_result.values == [WrapBoundary{ glyph_ix: 2 }, WrapBoundary{ glyph_ix: 6 }]
	text := 'x a-bcde'
	mut clustered_glyphs := []ShapedGlyph{}
	for index in [0, 1, 2, 5, 6, 7] { clustered_glyphs << glyph_at(f32(index) * 10, index) }
	clustered := make_layout(clustered_glyphs, 80, text.len)
	filtered := clustered.compute_wrap_boundaries(&text, 60, none, mut scratch, &[0, 2, 4, 8])
	assert filtered.values == [WrapBoundary{ glyph_ix: 2 }]
}

fn test_wrap_clamps_and_scratch_reuse() {
	text := 'a b c d'
	runs := [FontRun{ len: text.len, font_id: 1 }]
	layout := shape_ascii(&text, 16, &runs)
	breaks := break_ascii(&text)
	mut scratch := WrapScratch{}
	full := layout.compute_wrap_boundaries(&text, 25, none, mut scratch, &breaks.values)
	assert full.values.len == 3
	zero := layout.compute_wrap_boundaries(&text, 25, ?int(0), mut scratch, &breaks.values)
	one := layout.compute_wrap_boundaries(&text, 25, ?int(1), mut scratch, &breaks.values)
	two := layout.compute_wrap_boundaries(&text, 25, ?int(2), mut scratch, &breaks.values)
	assert zero.values.len == 0 && one.values.len == 0 && two.values.len == 1
	newline := '\n'
	newline_layout := make_layout([glyph_at(0, 0)], 20, 1)
	skipped := newline_layout.compute_wrap_boundaries(&newline, 0, none, mut scratch, &[
		0,
		1,
	])
	assert skipped.values.len == 0
	assert scratch.glyph_indices.len == 1 && 6 !in scratch.glyph_indices
}

fn test_wrapped_geometry_and_result_boundaries() {
	unwrapped := arc.new(make_layout([glyph_at(0, 0), glyph_at(10, 1), glyph_at(20, 2),
		glyph_at(30, 3)], 40, 4))
	wrapped := WrappedLineLayout{ unwrapped_layout: unwrapped, boundaries: [WrapBoundary{ glyph_ix: 2 }], wrap_width: ?f32(20) }
	assert wrapped.len() == 4 && wrapped.width() == 20
	assert wrapped.size(15) == Size{ width: 20, height: 30 }
	assert wrapped.ascent() == 12 && wrapped.descent() == 4 && wrapped.font_size() == 16
	assert wrapped.runs().len == 1 && wrapped.wrap_boundaries().len == 1
	assert wrapped.index_for_position(Point{ x: 11, y: 0 }, 15) == IndexResult{ inside: true, index: 1 }
	assert wrapped.index_for_position(Point{ x: 1, y: 15 }, 15) == IndexResult{ inside: true, index: 2 }
	assert wrapped.index_for_position(Point{ x: -1, y: 15 }, 15) == IndexResult{ index: 2 }
	assert wrapped.index_for_position(Point{ x: 20, y: 0 }, 15) == IndexResult{ index: 2 }
	assert wrapped.index_for_position(Point{ x: 20, y: 15 }, 15) == IndexResult{ index: 4 }
	assert wrapped.index_for_position(Point{ y: 30 }, 15) == IndexResult{}
	assert wrapped.closest_index_for_position(Point{ x: 6, y: 15 }, 15) == IndexResult{ inside: true, index: 3 }
	assert wrapped.position_for_index(2, 15)? == Point{ x: 20, y: 0 }
	assert wrapped.position_for_index(3, 15)? == Point{ x: 10, y: 15 }
	assert wrapped.position_for_index(4, 15)? == Point{ x: 20, y: 15 }
	assert wrapped.position_for_index(5, 15) == none
	assert wrapped.index_for_position(Point{ x: 1, y: -2 }, 15).index == 0
	assert wrapped.index_for_position(Point{ x: 1, y: f32(math.nan()) }, 15).inside
	assert wrapped.index_for_position(Point{ x: 1, y: f32(math.inf(1)) }, 15) == IndexResult{}
	empty := default_wrapped_layout()
	assert empty.len() == 0 && empty.size(10) == Size{ height: 10 }
}

fn test_trailing_glyph_and_pixel_total_order_adapter() {
	wrapped := WrappedLineLayout{ unwrapped_layout: arc.new(make_layout([
		glyph_at(0, 0),
		glyph_at(11, 1),
	], 10, 2)), boundaries: [WrapBoundary{ glyph_ix: 1 }] }
	assert wrapped.index_for_position(Point{ x: 10.5 }, 10) == IndexResult{ index: 1 }
	positive_nan := math.f32_from_bits(u32(0x7fc00000))
	negative_nan := math.f32_from_bits(u32(0xffc00000))
	assert pixel_cmp(positive_nan, 1) > 0 && pixel_cmp(negative_nan, -1) < 0
	assert pixel_cmp(f32(0), f32(-0.0)) == 0
	assert wrapped.index_for_position(Point{ x: positive_nan }, 10) == IndexResult{ index: 1 }
	nan_wrap := WrappedLineLayout{ unwrapped_layout: arc.new(LineLayout{ width: 10 }), wrap_width: ?f32(negative_nan) }
	assert math.f32_bits(nan_wrap.width()) == math.f32_bits(negative_nan)
}

fn test_force_width_latin_combining_drift_and_cross_run() {
	mut latin := make_layout([glyph_at(0, 0), glyph_at(8, 1), glyph_at(16, 2)], 24, 3)
	apply_force_width_to_layout(mut latin, 8)
	assert glyph_x_positions(&latin) == [f32(0), 8, 16]
	mut combining := make_layout([glyph_at(0, 0), glyph_at(0, 3), glyph_at(0, 6), glyph_at(8, 9)], 16, 10)
	apply_force_width_to_layout(mut combining, 8)
	assert glyph_x_positions(&combining) == [f32(0), 0, 0, 8]
	mut drift := make_layout([glyph_at(0.5, 0), glyph_at(10.2, 1), glyph_at(19.8, 2)], 30, 3)
	apply_force_width_to_layout(mut drift, 8)
	assert glyph_x_positions(&drift) == [f32(0.5), 8, 16]
	mut tolerance := make_layout([glyph_at(0.5, 0), glyph_at(0.5, 3)], 10, 6)
	apply_force_width_to_layout(mut tolerance, 8)
	assert glyph_x_positions(&tolerance) == [f32(0.5), 0.5]
	mut cross := LineLayout{ runs: [ShapedRun{ glyphs: [glyph_at(2, 0)] },
		ShapedRun{ glyphs: [glyph_at(3, 1), glyph_at(12, 2)] }] }
	apply_force_width_to_layout(mut cross, 8)
	assert glyph_x_positions(&cross) == [f32(0), 1, 8]
}

fn cache_for_tests() LineLayoutCache {
	return new_cache(arc.new(PlatformTextSystem{ shape: shape_ascii, line_breaks: break_ascii }), font_generation(0))
}

fn test_cache_current_hit_shared_text_and_reference_counts() {
	mut cache := cache_for_tests()
	text := shared_text('let value = compute_something(argument_one, argument_two);')
	runs := [FontRun{ len: text.get().text.len, font_id: 1 }]
	first := cache.layout_line(text.clone(), 14, &runs, none)
	assert first.strong_count() == 2
	assert text.strong_count() == 2
	assert arc.ptr_eq(&cache.frames[1].lines.entries[0].key.get().text, &text)
	again := cache.layout_line(text.clone(), 14, &runs, none)
	assert arc.ptr_eq(&first, &again)
	assert first.strong_count() == 3 && text.strong_count() == 2
	assert cache.layout_index().lines_index == 1
	drop_owned(again)
	assert first.strong_count() == 2
	forced := cache.layout_line(text.clone(), 14, &runs, ?f32(8))
	assert !arc.ptr_eq(&first, &forced) && forced.get().runs[0].glyphs[1].position.x == 8
	different_font := [FontRun{ len: text.get().text.len, font_id: 2 }]
	by_font := cache.layout_line(text.clone(), 14, &different_font, none)
	by_size := cache.layout_line(text.clone(), 16, &runs, none)
	assert !arc.ptr_eq(&first, &by_font) && !arc.ptr_eq(&first, &by_size)
	assert cache.layout_index().lines_index == 4
}

fn test_cache_previous_frame_promotion_and_truncation() {
	mut cache := cache_for_tests()
	runs := [FontRun{ len: 2, font_id: 1 }]
	line := cache.layout_line(shared_text('ab'), 14, &runs, none)
	cache.finish_frame()
	assert cache.frames[0].lines.entries.len == 1 && cache.frames[1].lines.entries.len == 0
	assert line.strong_count() == 2
	promoted := cache.layout_line(shared_text('ab'), 14, &runs, none)
	assert arc.ptr_eq(&line, &promoted) && line.strong_count() == 3
	assert cache.frames[0].lines.entries.len == 0 && cache.layout_index().lines_index == 1
	cache.truncate_layouts(LineLayoutIndex{})
	assert cache.layout_index().lines_index == 0 && cache.frames[1].lines.entries.len == 1
	cache.truncate_layouts(LineLayoutIndex{ lines_index: 900, wrapped_lines_index: 900 })
	assert cache.layout_index().lines_index == 0
}

fn test_cache_reuse_layout_ranges_and_duplicate_used_keys() {
	mut cache := cache_for_tests()
	runs := [FontRun{ len: 3, font_id: 1 }]
	start := cache.layout_index()
	line := cache.layout_line(shared_text('abc'), 14, &runs, none)
	wrapped := cache.layout_wrapped_line(shared_text('a b'), 14, &runs, ?f32(15), none)
	end := cache.layout_index()
	assert end.lines_index == 2 && end.wrapped_lines_index == 1
	cache.finish_frame()
	cache.reuse_layouts(LayoutIndexRange{ start: start, end: end })
	assert cache.layout_index() == end
	assert cache.frames[0].lines.entries.len == 0 && cache.frames[0].wrapped_lines.entries.len == 0
	cache.reuse_layouts(LayoutIndexRange{ start: start, end: end })
	assert cache.layout_index().lines_index == 4 && cache.layout_index().wrapped_lines_index == 2
	assert cache.frames[1].lines.entries.len == 2 && cache.frames[1].wrapped_lines.entries.len == 1
	hit := cache.layout_line(shared_text('abc'), 14, &runs, none)
	wrapped_hit := cache.layout_wrapped_line(shared_text('a b'), 14, &runs, ?f32(15), none)
	assert arc.ptr_eq(&line, &hit) && arc.ptr_eq(&wrapped, &wrapped_hit)
	assert line.strong_count() == 3 && wrapped.strong_count() == 3
}

fn test_held_layout_retention_and_wrapped_first_eviction() {
	mut cache := cache_for_tests()
	runs := [FontRun{ len: 4, font_id: 1 }]
	held := cache.layout_wrapped_line(shared_text('held'), 14, &runs, ?f32(25), none)
	dropped := cache.layout_wrapped_line(shared_text('gone'), 14, &runs, ?f32(25), none)
	weak := dropped.get().unwrapped_layout.downgrade()
	dropped_weak := dropped.downgrade()
	drop_owned(dropped)
	for _ in 0 .. 3 { cache.finish_frame() }
	assert weak.upgrade() == none && dropped_weak.upgrade() == none
	assert held.strong_count() == 2 && held.get().unwrapped_layout.strong_count() == 2
	again := cache.layout_wrapped_line(shared_text('held'), 14, &runs, ?f32(25), none)
	assert arc.ptr_eq(&held, &again) && held.strong_count() == 3
	assert cache.frames[1].wrapped_lines.entries.len == 1
	assert cache.frames[0].lines.entries.len == 1
}

fn test_retention_merges_smaller_current_map_with_larger_held_map() {
	mut cache := cache_for_tests()
	runs := [FontRun{ len: 1, font_id: 1 }]
	one := cache.layout_line(shared_text('a'), 14, &runs, none)
	two := cache.layout_line(shared_text('b'), 14, &runs, none)
	three := cache.layout_line(shared_text('c'), 14, &runs, none)
	cache.finish_frame()
	four := cache.layout_line(shared_text('d'), 14, &runs, none)
	cache.finish_frame()
	assert cache.frames[0].lines.entries.len == 4 && cache.frames[1].lines.entries.len == 0
	assert one.strong_count() == 2 && two.strong_count() == 2
	assert three.strong_count() == 2 && four.strong_count() == 2
	again := cache.layout_line(shared_text('a'), 14, &runs, none)
	assert arc.ptr_eq(&one, &again)
}

fn test_generation_invalidation_atomic_and_stale_indices() {
	generation := font_generation(7)
	backend := arc.new(PlatformTextSystem{ shape: shape_ascii, line_breaks: break_ascii })
	mut cache := new_cache(backend.clone(), generation.clone())
	assert generation.strong_count() == 2 && backend.strong_count() == 2
	runs := [FontRun{ len: 2, font_id: 1 }]
	start := cache.layout_index()
	old := cache.layout_line(shared_text('ab'), 14, &runs, none)
	end := cache.layout_index()
	cache.finish_frame()
	assert generation.get().advance() == 8 && generation.get().load() == 8
	cache.reuse_layouts(LayoutIndexRange{ start: start, end: end })
	assert cache.layout_index() == LineLayoutIndex{ font_generation: 8 }
	assert old.strong_count() == 1 && old.get().len == 2
	new := cache.layout_line(shared_text('ab'), 14, &runs, none)
	assert !arc.ptr_eq(&old, &new)
	cache.truncate_layouts(start)
	assert cache.layout_index().lines_index == 1
	assert cache.frames[0].lines.entries.len == 0
}

fn test_cache_key_equality_hash_and_wrapping_options() {
	mut cache := cache_for_tests()
	runs := [FontRun{ len: 2, font_id: 1 }]
	negative := cache.layout_wrapped_line(shared_text('ab'), 0, &runs, ?f32(-0.0), none)
	positive := cache.layout_wrapped_line(shared_text('ab'), 0, &runs, ?f32(0), none)
	assert arc.ptr_eq(&negative, &positive)
	assert cache.layout_index().wrapped_lines_index == 1
	a := CacheKey{ text: shared_text('ab'), runs: runs.clone(), wrap_width: ?f32(-0.0) }
	b := CacheKey{ text: shared_text('ab'), runs: runs.clone(), wrap_width: ?f32(0) }
	assert a.equals(&b)
	mut a_hash := CacheHasher{}
	mut b_hash := CacheHasher{}
	a.hash(mut a_hash)
	b.hash(mut b_hash)
	assert a_hash.value == b_hash.value
	view := a.as_cache_key_ref()
	view_again := view.as_cache_key_ref()
	assert eq_cache_key_refs(&view, &view_again)
	key_arc := arc.new(CacheKey{ text: shared_text('borrow'), runs: []FontRun{} })
	key_borrow := borrow_cache_key(&key_arc)
	assert key_borrow.text.get().text == 'borrow'
	text := 'one two three four five six'
	long_runs := [FontRun{ len: text.len, font_id: 1 }]
	full := cache.layout_wrapped_line(shared_text(text), 14, &long_runs, ?f32(50), none)
	clamped := cache.layout_wrapped_line(shared_text('one two three four five six'), 14, &long_runs, ?f32(50), ?int(1))
	no_wrap := cache.layout_wrapped_line(shared_text('one two three four five six'), 14, &long_runs, none, none)
	assert full.get().boundaries.len > 1 && clamped.get().boundaries.len == 0 && no_wrap.get().boundaries.len == 0
	assert !arc.ptr_eq(&full, &clamped) && !arc.ptr_eq(&clamped, &no_wrap)
}

fn create_cache_scope_and_return_weaks() (arc.Weak[PlatformTextSystem], arc.Weak[FontGeneration], arc.Weak[SharedText], arc.Weak[LineLayout]) {
	backend := arc.new(PlatformTextSystem{ shape: shape_ascii, line_breaks: break_ascii })
	generation := font_generation(0)
	text := shared_text('ab')
	backend_weak := backend.downgrade()
	generation_weak := generation.downgrade()
	text_weak := text.downgrade()
	mut cache := new_cache(backend, generation)
	runs := [FontRun{ len: 2, font_id: 1 }]
	layout := cache.layout_line(text, 14, &runs, none)
	layout_weak := layout.downgrade()
	return backend_weak, generation_weak, text_weak, layout_weak
}

fn test_cache_scope_releases_owned_graph() {
	backend, generation, text, layout := create_cache_scope_and_return_weaks()
	assert backend.upgrade() == none && generation.upgrade() == none
	assert text.upgrade() == none && layout.upgrade() == none
}
