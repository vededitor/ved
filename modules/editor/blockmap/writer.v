// SPDX-License-Identifier: GPL-3.0-or-later
module blockmap

import modules.text.multibuffer
import sync.arc

pub struct CompanionViewMut['a] implements IClone {
pub:
	display_map_id           u64
	companion_display_map_id u64
	companion_wrap_snapshot  &'a WrapSnapshot
	companion_wrap_edits     &'a []RowEdit
	companion_multibuffer    multibuffer.MultiBufferSnapshot
pub mut:
	companion_block_map &'a BlockMap
	companion           &'a Companion
}

pub fn companion_view_mut['a](display_map_id u64, companion_display_map_id u64, snapshot &'a WrapSnapshot, edits &'a []RowEdit,
	buffer &'a multibuffer.MultiBufferSnapshot, mut companion 'a Companion, mut block_map 'a BlockMap) CompanionViewMut['a] {
	return CompanionViewMut['a]{
		display_map_id:           display_map_id
		companion_display_map_id: companion_display_map_id
		companion_wrap_snapshot:  snapshot
		companion_wrap_edits:     edits
		companion_multibuffer:    buffer.clone()
		companion:                companion
		companion_block_map:      block_map
	}
}

pub fn (view &CompanionViewMut['a]) as_ref['a]() CompanionView['a] {
	return companion_view(view.display_map_id, view.companion_wrap_snapshot, view.companion_wrap_edits, view.companion)
}

pub fn (view CompanionViewMut['a]) into_view['a]() CompanionView['a] { return view.as_ref() }

pub struct BlockMapWriter['a] {
mut:
	block_map    &'a BlockMap
	companion    ?CompanionViewMut['a]
	inverse_view ?CompanionView['a]
}

pub fn (mut block_map 'a BlockMap) read['a](snapshot WrapSnapshot, edits []RowEdit, companion ?CompanionView['a]) BlockMapReader['a] {
	block_map.sync(&snapshot, edits, companion)
	block_map.wrap_snapshot = snapshot
	return BlockMapReader['a]{ blocks: &block_map.custom_blocks, snapshot: block_map.snapshot() }
}

pub fn (mut block_map 'a BlockMap) write['a](snapshot WrapSnapshot, edits []RowEdit, companion ?CompanionViewMut['a]) BlockMapWriter['a] {
	view := optional_companion_view(&companion)
	block_map.sync(&snapshot, edits.clone(), view)
	block_map.wrap_snapshot = snapshot.clone()
	if mut other := companion {
		sync_inverse_companion(mut other, &snapshot, &edits)
		return BlockMapWriter['a]{ block_map: block_map, companion: other }
	}
	return BlockMapWriter['a]{ block_map: block_map }
}

fn block_edit_range(snapshot &WrapSnapshot, placement &BlockPlacement[multibuffer.Anchor]) RowRange {
	start := placement.first.to_point(&snapshot.buffer)
	end := placement.end().to_point(&snapshot.buffer)
	a := snapshot.make_wrap_point(multibuffer.Point{ row: start.row }, .left).row
	b := snapshot.make_wrap_point(multibuffer.Point{ row: end.row }, .left).row
	return RowRange{ start: snapshot.prev_row_boundary(WrapPoint{ row: a }), end: snapshot.next_row_boundary(WrapPoint{ row: b }) or { snapshot.max_point().row + 1 } }
}

pub fn (mut writer BlockMapWriter['a]) insert['a](properties []BlockProperties) []u64 {
	wrap := writer.block_map.wrap_snapshot.clone()
	mut ids := []u64{}
	mut edits := []RowEdit{}
	mut companion_blocks := []BlockProperties{}
	mut previous := ?RowRange(none)
	for block in properties {
		if block.placement.kind == .replace {
			assert (block.height or { panic('replacement height missing') }) > 0
		}
		ids << writer.block_map.insert_block_raw(block.clone(), &wrap.buffer)
		start := block.placement.first.to_point(&wrap.buffer)
		end := block.placement.end().to_point(&wrap.buffer)
		a := wrap.make_wrap_point(multibuffer.Point{ row: start.row }, .left).row
		b := wrap.make_wrap_point(multibuffer.Point{ row: end.row }, .left).row
		if range := previous {
			if !row_range_contains(range, a) || !row_range_contains(range, b) { previous = none }
		}
		range := previous or { block_edit_range(&wrap, &block.placement) }
		previous = range
		if view := writer.companion_copy() {
			if balancing := balancing_block(&block, &wrap.buffer, &view.companion_wrap_snapshot.buffer, view.display_map_id, view.companion) {
				companion_blocks << balancing
			}
		}
		edits = compose_row_edits(&edits, &[RowEdit{ old: range, new: range }])
	}
	if mut view := writer.companion_copy() {
		empty := []RowEdit{}
		writer.block_map.sync(&wrap, edits, companion_view(view.display_map_id, view.companion_wrap_snapshot, &empty, view.companion))
		other_ids := insert_inverse_companion(mut view, &wrap, companion_blocks)
		for index in 0 .. min(ids.len, other_ids.len) {
			view.companion.balancing_blocks['${view.display_map_id}:${ids[index]}'] = other_ids[index]
		}
	} else {
		writer.block_map.sync(&wrap, edits, writer.inverse_view)
	}
	return ids
}

pub fn (mut writer BlockMapWriter['a]) resize['a](heights map[u64]int) {
	wrap := writer.block_map.wrap_snapshot.clone()
	mut edits := []RowEdit{}
	mut previous_end := ?int(none)
	mut other_heights := map[u64]int{}
	for index in 0 .. writer.block_map.custom_blocks.len {
		owner := writer.block_map.custom_blocks[index].clone()
		block := owner.get()
		new_height := heights[block.id] or { continue }
		if block.placement.kind == .replace {
			assert new_height > 0
		}
		if block.height == ?int(new_height) { continue }
		id := block.id
		placement := block.placement.clone()
		new_block := arc.new(CustomBlock{
			id:          id
			placement:   placement.clone()
			height:      new_height
			block_style: block.block_style
			renderer:    block.renderer.clone()
			priority:    block.priority
		})
		writer.block_map.custom_blocks[index] = new_block.clone()
		writer.block_map.custom_blocks_by_id[id] = new_block
		if view := writer.companion_copy() {
			if other_id := view.companion.balancing_blocks['${view.display_map_id}:${id}'] {
				other_heights[other_id] = new_height
			}
		}
		end_row := placement.end().to_point(&wrap.buffer).row
		if previous_end != ?int(end_row) {
			previous_end = end_row
			range := block_edit_range(&wrap, &placement)
			edits << RowEdit{ old: range, new: range }
		}
	}
	edits = compose_row_edits(&[]RowEdit{}, &edits)
	if mut view := writer.companion_copy() {
		empty := []RowEdit{}
		writer.block_map.sync(&wrap, edits, companion_view(view.display_map_id, view.companion_wrap_snapshot, &empty, view.companion))
		mut inverse := BlockMapWriter['a]{ block_map: view.companion_block_map, inverse_view: companion_view(view.companion_display_map_id, &wrap, &empty, view.companion) }
		inverse.resize(other_heights)
	} else {
		writer.block_map.sync(&wrap, edits, writer.inverse_view)
	}
}

pub fn (mut writer BlockMapWriter['a]) remove['a](ids []u64) {
	wrap := writer.block_map.wrap_snapshot.clone()
	mut edits := []RowEdit{}
	mut previous_end := ?int(none)
	mut previous := ?RowRange(none)
	mut retained := []arc.Arc[CustomBlock]{}
	mut other_ids := []u64{}
	for block_index in 0 .. writer.block_map.custom_blocks.len {
		owner := &writer.block_map.custom_blocks[block_index]
		block := owner.get()
		if block.id !in ids {
			retained << owner.clone()
			continue
		}
		end := block.end().to_point(&wrap.buffer)
		if previous_end != ?int(end.row) {
			previous_end = end.row
			start := block.start().to_point(&wrap.buffer)
			a := wrap.make_wrap_point(multibuffer.Point{ row: start.row }, .left).row
			b := wrap.make_wrap_point(multibuffer.Point{ row: end.row }, .left).row
			if range := previous {
				if !row_range_contains(range, a) || !row_range_contains(range, b) {
					previous = none
				}
			}
			range := previous or { block_edit_range(&wrap, &block.placement) }
			previous = range
			edits << RowEdit{ old: range, new: range }
		}
		if view := writer.companion_copy() {
			if id := view.companion.balancing_blocks['${view.display_map_id}:${block.id}'] {
				other_ids << id
			}
		}
		writer.block_map.custom_blocks_by_id.delete(block.id)
	}
	writer.block_map.custom_blocks = retained
	edits = compose_row_edits(&[]RowEdit{}, &edits)
	if mut view := writer.companion_copy() {
		empty := []RowEdit{}
		writer.block_map.sync(&wrap, edits, companion_view(view.display_map_id, view.companion_wrap_snapshot, &empty, view.companion))
		for id in ids { view.companion.balancing_blocks.delete('${view.display_map_id}:${id}') }
		mut inverse := BlockMapWriter['a]{ block_map: view.companion_block_map, inverse_view: companion_view(view.companion_display_map_id, &wrap, &empty, view.companion) }
		inverse.remove(other_ids)
	} else {
		writer.block_map.sync(&wrap, edits, writer.inverse_view)
	}
}

pub fn (writer &'a BlockMapWriter['b]) blocks_intersecting_buffer_range['a, 'b](range multibuffer.OffsetRange, inclusive bool) &'a []arc.Arc[CustomBlock] {
	if range.start == range.end && !inclusive { return &writer.block_map.custom_blocks[..0] }
	buffer := &writer.block_map.wrap_snapshot.buffer
	mut low := 0
	mut high := writer.block_map.custom_blocks.len
	for low < high {
		middle := low + (high - low) / 2
		if writer.block_map.custom_blocks[middle].get().end().to_offset(buffer) < range.start {
			low = middle + 1
		} else {
			high = middle
		}
	}
	start := low
	high = writer.block_map.custom_blocks.len
	for low < high {
		middle := low + (high - low) / 2
		position := writer.block_map.custom_blocks[middle].get().start().to_offset(buffer)
		if position < range.end || (inclusive && position == range.end) {
			low = middle + 1
		} else {
			high = middle
		}
	}
	return &writer.block_map.custom_blocks[start..low]
}

pub fn (mut writer BlockMapWriter['a]) remove_intersecting_replace_blocks['a](ranges []multibuffer.OffsetRange, inclusive bool) {
	mut ids := []u64{}
	for range in ranges {
		for owner in writer.blocks_intersecting_buffer_range(range, inclusive) {
			id := owner.get().id
			if owner.get().placement.kind == .replace && id !in ids { ids << id }
		}
	}
	writer.remove(ids)
}

pub fn (mut writer BlockMapWriter['a]) disable_header_for_buffer['a](id u64) {
	writer.block_map.buffers_with_disabled_headers[id] = true
}

pub fn (mut writer BlockMapWriter['a]) fold_buffers['a](ids []u64, buffer &multibuffer.MultiBufferSnapshot) {
	writer.fold_or_unfold_buffers(true, ids, buffer)
}

pub fn (mut writer BlockMapWriter['a]) unfold_buffers['a](ids []u64, buffer &multibuffer.MultiBufferSnapshot) {
	writer.fold_or_unfold_buffers(false, ids, buffer)
}

pub fn (mut writer BlockMapWriter['a]) fold_or_unfold_buffers['a](fold bool, ids []u64, buffer &multibuffer.MultiBufferSnapshot) {
	mut ranges := []multibuffer.PointRange{}
	mut other_ids := []u64{}
	for id in ids {
		if fold {
			writer.block_map.folded_buffers[id] = true
		} else {
			writer.block_map.folded_buffers.delete(id)
		}
		if range := buffer.range_for_buffer(id) { ranges << range }
		if view := writer.companion_copy() {
			if other_id := view.companion.counterpart_buffer(view.companion.context_id, view.display_map_id, id, buffer) {
				if other_id !in other_ids { other_ids << other_id }
			}
		}
	}
	ranges.sort_with_compare(fn (a &multibuffer.PointRange, b &multibuffer.PointRange) int {
		return point_cmp(a.start, b.start)
	})
	wrap := writer.block_map.wrap_snapshot.clone()
	mut edits := []RowEdit{}
	for range in ranges {
		end := min(wrap.make_wrap_point(range.end, .right).row + 1, wrap.max_point().row) + 1
		r := RowRange{ start: wrap.make_wrap_point(range.start, .left).row, end: end }
		edits << RowEdit{ old: r, new: r }
	}
	edits = compose_row_edits(&[]RowEdit{}, &edits)
	if mut view := writer.companion_copy() {
		empty := []RowEdit{}
		writer.block_map.sync(&wrap, edits, companion_view(view.display_map_id, view.companion_wrap_snapshot, &empty, view.companion))
		mut inverse := BlockMapWriter['a]{ block_map: view.companion_block_map, inverse_view: companion_view(view.companion_display_map_id, &wrap, &empty, view.companion) }
		inverse.fold_or_unfold_buffers(fold, other_ids, &view.companion_multibuffer)
	} else {
		writer.block_map.sync(&wrap, edits, writer.inverse_view)
	}
}

fn optional_companion_view['a](value ?&CompanionViewMut['a]) ?CompanionView['a] {
	if view := value { return view.as_ref() }
	return none
}

fn (writer &BlockMapWriter['a]) companion_copy['a]() ?CompanionViewMut['a] {
	if view := writer.companion { return view.clone() }
	return none
}

fn sync_inverse_companion['a](mut view CompanionViewMut['a], snapshot &WrapSnapshot, edits &[]RowEdit) {
	inverse := companion_view(view.companion_display_map_id, snapshot, edits, view.companion)
	view.companion_block_map.sync(view.companion_wrap_snapshot, (*view.companion_wrap_edits).clone(), inverse)
	view.companion_block_map.wrap_snapshot = view.companion_wrap_snapshot.clone()
}

fn insert_inverse_companion['a](mut view CompanionViewMut['a], snapshot &WrapSnapshot, blocks []BlockProperties) []u64 {
	empty := []RowEdit{}
	mut inverse := BlockMapWriter['a]{ block_map: view.companion_block_map, inverse_view: companion_view(view.companion_display_map_id, snapshot, &empty, view.companion) }
	return inverse.insert(blocks)
}
