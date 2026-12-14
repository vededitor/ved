// SPDX-License-Identifier: Apache-2.0
module linelayout

import sync.arc

struct LayoutEntry[T] implements Owned {
	key    arc.Arc[CacheKey]
	layout arc.Arc[T]
	hash   u64
}

struct LayoutMap[T] implements Owned {
mut:
	entries []LayoutEntry[T]
}

fn (table &LayoutMap[T]) index_for[T, 'a](key &CacheKeyRef['a]) int {
	hash := key_ref_hash(key)
	for i, entry in &table.entries {
		if entry.hash != hash { continue }
		view := entry.key.get().as_cache_key_ref()
		if eq_cache_key_refs(&view, key) { return i }
	}
	return -1
}

fn (table &LayoutMap[T]) index_for_text[T, 'a](text &'a arc.Arc[SharedText], font_size f32,
	runs &'a []FontRun, wrap_width ?f32, max_lines ?int, force_width ?f32) int {
	key := CacheKeyRef['a]{
		text:        &text.get().text
		font_size:   font_size
		runs:        runs
		wrap_width:  wrap_width
		max_lines:   max_lines
		force_width: force_width
	}
	return table.index_for(&key)
}

fn (table &LayoutMap[T]) index_for_key[T](key &arc.Arc[CacheKey]) int {
	view := key.get().as_cache_key_ref()
	return table.index_for(&view)
}

fn (table &LayoutMap[T]) get_at[T](index int) arc.Arc[T] {
	return table.entries[index].layout.clone()
}

fn clone_entry[T](entry &LayoutEntry[T]) LayoutEntry[T] {
	return LayoutEntry[T]{ key: entry.key.clone(), layout: entry.layout.clone(), hash: entry.hash }
}

fn (mut table LayoutMap[T]) take_at[T](index int) LayoutEntry[T] {
	result := clone_entry(&table.entries[index])
	table.entries.delete(index)
	return result
}

fn (mut table LayoutMap[T]) insert[T](key arc.Arc[CacheKey], layout arc.Arc[T]) {
	index := table.index_for_key(&key)
	mut hasher := CacheHasher{}
	key.get().hash(mut hasher)
	entry := LayoutEntry[T]{ key: key, layout: layout, hash: hasher.value }
	if index >= 0 { table.entries[index] = entry } else { table.entries << entry }
}

// Moves the layouts in `unused` that are held outside the cache into `cache`, and drops
// the rest. The two never share a key, so only the smaller map's entries are moved.
fn keep_held_layouts[T](cache LayoutMap[T], unused LayoutMap[T]) (LayoutMap[T], LayoutMap[T]) {
	mut maps := [cache, unused]
	mut index := 0
	for index < maps[1].entries.len {
		if maps[1].entries[index].layout.strong_count() > 1 {
			index++
		} else {
			maps[1].entries.delete(index)
		}
	}
	if maps[1].entries.len > maps[0].entries.len { maps.reverse_in_place() }
	for maps[1].entries.len > 0 {
		entry := maps[1].entries.pop()
		maps[0].entries << entry
	}
	spare := maps.pop()
	held := maps.pop()
	drop_owned(maps)
	return held, spare
}

struct FrameCache implements Owned {
mut:
	lines              LayoutMap[LineLayout]
	wrapped_lines      LayoutMap[WrappedLineLayout]
	used_lines         []arc.Arc[CacheKey]
	used_wrapped_lines []arc.Arc[CacheKey]
}

pub struct LineLayoutIndex implements Copy {
pub:
	font_generation     u64
	lines_index         int
	wrapped_lines_index int
}

pub struct LayoutIndexRange implements Copy {
pub:
	start LineLayoutIndex
	end   LineLayoutIndex
}
