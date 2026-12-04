// SPDX-License-Identifier: Apache-2.0
module linelayout

import sync.arc
import sync.stdatomic

pub struct LineLayoutCache implements Owned, Drop {
mut:
	platform_text_system arc.Arc[PlatformTextSystem]
	font_generation      arc.Arc[FontGeneration]
	// Slots zero and one own the previous and current frame respectively.
	frames                 []FrameCache
	wrap_scratch           WrapScratch
	cached_font_generation u64
}

pub fn (mut cache LineLayoutCache) drop() {
	cache.frames = []FrameCache{}
	cache.wrap_scratch = WrapScratch{}
	cache.platform_text_system.drop()
	cache.font_generation.drop()
}

pub fn new_cache(platform arc.Arc[PlatformTextSystem], generation arc.Arc[FontGeneration]) LineLayoutCache {
	current := generation.get().load()
	return LineLayoutCache{
		platform_text_system:   platform
		font_generation:        generation
		cached_font_generation: current
		frames:                 [FrameCache{}, FrameCache{}]
	}
}

pub fn (mut cache LineLayoutCache) layout_index() LineLayoutIndex {
	generation := cache.clear_if_font_generation_changed()
	return LineLayoutIndex{
		font_generation:     generation
		lines_index:         cache.frames[1].used_lines.len
		wrapped_lines_index: cache.frames[1].used_wrapped_lines.len
	}
}

pub fn (mut cache LineLayoutCache) reuse_layouts(range LayoutIndexRange) {
	generation := cache.clear_if_font_generation_changed()
	if range.start.font_generation != generation || range.end.font_generation != generation {
		return
	}
	assert range.start.lines_index >= 0 && range.start.lines_index <= range.end.lines_index
	assert range.end.lines_index <= cache.frames[0].used_lines.len
	assert range.start.wrapped_lines_index >= 0 && range.start.wrapped_lines_index <= range.end.wrapped_lines_index
	assert range.end.wrapped_lines_index <= cache.frames[0].used_wrapped_lines.len
	mut keys := []arc.Arc[CacheKey]{}
	for index in range.start.lines_index .. range.end.lines_index {
		keys << cache.frames[0].used_lines[index].clone()
	}
	for key in &keys {
		index := cache.frames[0].lines.index_for_key(key)
		if index >= 0 {
			entry := cache.frames[0].lines.take_at(index)
			cache.frames[1].lines.insert(entry.key, entry.layout)
		}
		cache.frames[1].used_lines << key.clone()
	}
	drop_owned(keys)
	mut wrapped_keys := []arc.Arc[CacheKey]{}
	for index in range.start.wrapped_lines_index .. range.end.wrapped_lines_index {
		wrapped_keys << cache.frames[0].used_wrapped_lines[index].clone()
	}
	for key in &wrapped_keys {
		index := cache.frames[0].wrapped_lines.index_for_key(key)
		if index >= 0 {
			entry := cache.frames[0].wrapped_lines.take_at(index)
			cache.frames[1].wrapped_lines.insert(entry.key, entry.layout)
		}
		cache.frames[1].used_wrapped_lines << key.clone()
	}
	drop_owned(wrapped_keys)
}

pub fn (mut cache LineLayoutCache) truncate_layouts(index LineLayoutIndex) {
	generation := cache.clear_if_font_generation_changed()
	if index.font_generation != generation { return }
	assert index.lines_index >= 0 && index.wrapped_lines_index >= 0
	for cache.frames[1].used_lines.len > index.lines_index {
		key := cache.frames[1].used_lines.pop()
		drop_owned(key)
	}
	for cache.frames[1].used_wrapped_lines.len > index.wrapped_lines_index {
		key := cache.frames[1].used_wrapped_lines.pop()
		drop_owned(key)
	}
}

pub fn (mut cache LineLayoutCache) finish_frame() {
	cache.clear_if_font_generation_changed()
	previous := cache.frames.pop()
	mut current := cache.frames.pop()
	// Text that kept its measurement isn't shaped again, so the layouts it holds must
	// stay cached. Wrapped lines go first, since they hold their unwrapped lines.
	previous_wrapped, current_wrapped := keep_held_layouts(previous.wrapped_lines, current.wrapped_lines)
	previous_lines, current_lines := keep_held_layouts(previous.lines, current.lines)
	current.used_lines.clear()
	current.used_wrapped_lines.clear()
	cache.frames << FrameCache{
		lines:              previous_lines
		wrapped_lines:      previous_wrapped
		used_lines:         previous.used_lines
		used_wrapped_lines: previous.used_wrapped_lines
	}
	cache.frames << FrameCache{
		lines:              current_lines
		wrapped_lines:      current_wrapped
		used_lines:         current.used_lines
		used_wrapped_lines: current.used_wrapped_lines
	}
}

pub fn (mut cache LineLayoutCache) layout_line(text arc.Arc[SharedText], font_size f32,
	runs &[]FontRun, force_width ?f32) arc.Arc[LineLayout] {
	cache.clear_if_font_generation_changed()
	current_index := cache.frames[1].lines.index_for_text(&text, font_size, runs, none, none, force_width)
	if current_index >= 0 {
		result := cache.frames[1].lines.get_at(current_index)
		drop_owned(text)
		return result
	}
	previous_index := cache.frames[0].lines.index_for_text(&text, font_size, runs, none, none, force_width)
	if previous_index >= 0 {
		entry := cache.frames[0].lines.take_at(previous_index)
		layout := entry.layout
		cache.frames[1].lines.insert(entry.key.clone(), layout.clone())
		cache.frames[1].used_lines << entry.key
		drop_owned(text)
		return layout
	}
	mut shaped := cache.platform_text_system.get().shape(&text.get().text, font_size, runs)
	if width := force_width { apply_force_width_to_layout(mut shaped, width) }
	key := arc.new(CacheKey{ text: text, font_size: font_size, runs: runs.clone(), force_width: force_width })
	layout := arc.new(shaped)
	cache.frames[1].lines.insert(key.clone(), layout.clone())
	cache.frames[1].used_lines << key
	return layout
}

pub fn (mut cache LineLayoutCache) layout_wrapped_line(text arc.Arc[SharedText], font_size f32,
	runs &[]FontRun, wrap_width ?f32, max_lines ?int) arc.Arc[WrappedLineLayout] {
	cache.clear_if_font_generation_changed()
	current_index := cache.frames[1].wrapped_lines.index_for_text(&text, font_size, runs, wrap_width, max_lines, none)
	if current_index >= 0 {
		result := cache.frames[1].wrapped_lines.get_at(current_index)
		drop_owned(text)
		return result
	}
	previous_index := cache.frames[0].wrapped_lines.index_for_text(&text, font_size, runs, wrap_width, max_lines, none)
	if previous_index >= 0 {
		entry := cache.frames[0].wrapped_lines.take_at(previous_index)
		layout := entry.layout
		cache.frames[1].wrapped_lines.insert(entry.key.clone(), layout.clone())
		cache.frames[1].used_wrapped_lines << entry.key
		drop_owned(text)
		return layout
	}
	unwrapped := cache.layout_line(text.clone(), font_size, runs, none)
	mut boundaries := []WrapBoundary{}
	if width := wrap_width {
		breaks := cache.platform_text_system.get().line_breaks(&text.get().text)
		result := unwrapped.get().compute_wrap_boundaries(&text.get().text, width,
			max_lines, mut cache.wrap_scratch, &breaks.values)
		boundaries = result.values
		drop_owned(breaks)
	}
	layout := arc.new(WrappedLineLayout{
		unwrapped_layout: unwrapped
		boundaries:       boundaries
		wrap_width:       wrap_width
	})
	key := arc.new(CacheKey{
		text:       text
		font_size:  font_size
		runs:       runs.clone()
		wrap_width: wrap_width
		max_lines:  max_lines
	})
	cache.frames[1].wrapped_lines.insert(key.clone(), layout.clone())
	cache.frames[1].used_wrapped_lines << key
	return layout
}

fn (mut cache LineLayoutCache) clear_if_font_generation_changed() u64 {
	generation := cache.font_generation.get().load()
	if stdatomic.load_u64(&cache.cached_font_generation) == generation { return generation }
	// The exclusive V receiver is the RefCell mutable-borrow boundary. Keep the
	// second atomic check inside it, matching the source's invalidation sequence.
	if stdatomic.load_u64(&cache.cached_font_generation) == generation { return generation }
	for cache.frames.len > 0 {
		frame := cache.frames.pop()
		drop_owned(frame)
	}
	cache.frames << FrameCache{}
	cache.frames << FrameCache{}
	stdatomic.store_u64(&cache.cached_font_generation, generation)
	return generation
}
