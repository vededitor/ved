// SPDX-License-Identifier: GPL-3.0-or-later
module blockmap

import modules.text.multibuffer
import sync.arc

struct TransformLocation {
	index      int
	input      int
	output     int
	input_end  int
	output_end int
}

fn transform_summary(transforms &[]Transform) TransformSummary {
	mut total := TransformSummary{}
	for transform in transforms {
		part := transform.summary()
		total.add_summary(&part)
	}
	return total
}

fn locate(transforms &[]Transform, row int, input bool, bias multibuffer.Bias) TransformLocation {
	mut in_row := 0
	mut out_row := 0
	for index, transform in transforms {
		in_end := in_row + transform.summary_data.input_rows
		out_end := out_row + transform.summary_data.output_rows
		start := if input { in_row } else { out_row }
		end := if input { in_end } else { out_end }
		if row < end || (bias == .left && row == end && (end > start || row == start)) {
			return TransformLocation{ index: index, input: in_row, output: out_row, input_end: in_end, output_end: out_end }
		}
		in_row = in_end
		out_row = out_end
	}
	return TransformLocation{ index: transforms.len, input: in_row, output: out_row, input_end: in_row, output_end: out_row }
}

fn location_at(transforms &[]Transform, index int) TransformLocation {
	mut input := 0
	mut output := 0
	for i in 0 .. min(index, transforms.len) {
		input += transforms[i].summary_data.input_rows
		output += transforms[i].summary_data.output_rows
	}
	if index < 0 || index >= transforms.len {
		return TransformLocation{ index: index, input: input, output: output, input_end: input, output_end: output }
	}
	return TransformLocation{ index: index, input: input, output: output, input_end: input + transforms[index].summary_data.input_rows, output_end: output + transforms[index].summary_data.output_rows }
}

fn push_isomorphic(mut tree []Transform, rows int, snapshot &WrapSnapshot) {
	if rows <= 0 { return }
	start := transform_summary(&tree).input_rows
	wrap := snapshot.text_summary_for_range(RowRange{ start: start, end: start + rows })
	summary := TransformSummary{ input_rows: rows, output_rows: rows, longest_row: wrap.longest_row, longest_row_chars: wrap.longest_row_chars }
	if tree.len > 0 && tree.last().block == none {
		tree[tree.len - 1].summary_data.add_summary(&summary)
	} else {
		tree << Transform{ summary_data: summary }
	}
}

fn map_patch_position(edits &[]RowEdit, position int, reverse bool, bias multibuffer.Bias) int {
	mut delta := 0
	for edit in edits {
		old := if reverse { edit.new } else { edit.old }
		new := if reverse { edit.old } else { edit.new }
		if position < old.start { break }
		if position <= old.end {
			if old.start == old.end { return if bias == .left { new.start } else { new.end } }
			if position == old.start { return new.start }
			if position == old.end { return new.end }
			return if bias == .left { new.start } else { new.end }
		}
		delta = new.end - old.end
	}
	return position + delta
}

pub fn compose_row_edits(first &[]RowEdit, second &[]RowEdit) []RowEdit {
	mut combined := []RowEdit{}
	for edit in first {
		combined << RowEdit{ old: edit.old, new: RowRange{ start: map_patch_position(second, edit.new.start, false, .left), end: map_patch_position(second, edit.new.end, false, .right) } }
	}
	for edit in second {
		combined << RowEdit{ old: RowRange{ start: map_patch_position(first, edit.old.start, true, .left), end: map_patch_position(first, edit.old.end, true, .right) }, new: edit.new }
	}
	combined.sort_with_compare(fn (a &RowEdit, b &RowEdit) int { return a.old.start - b.old.start })
	mut result := []RowEdit{}
	for edit in combined {
		if edit.old.start == edit.old.end && edit.new.start == edit.new.end { continue }
		if result.len > 0 && (edit.old.start <= result.last().old.end || edit.new.start <= result.last().new.end) {
			last := result.len - 1
			result[last].old.end = max(result[last].old.end, edit.old.end)
			result[last].new.start = min(result[last].new.start, edit.new.start)
			result[last].new.end = max(result[last].new.end, edit.new.end)
		} else {
			result << edit
		}
	}
	return result
}

pub fn new_block_map(snapshot WrapSnapshot, buffer_header_height int, excerpt_header_height int) BlockMap {
	mut block_map := BlockMap{ wrap_snapshot: snapshot.clone(), next_block_id: arc.new_atomic(u64(0)), buffer_header_height: buffer_header_height, excerpt_header_height: excerpt_header_height }
	count := snapshot.max_point().row + 1
	push_isomorphic(mut block_map.transforms, count, &snapshot)
	block_map.sync(&snapshot, [RowEdit{ old: RowRange{ end: count }, new: RowRange{ end: count } }], none)
	return block_map
}

pub fn (block_map &BlockMap) snapshot() BlockSnapshot {
	return BlockSnapshot{
		wrap_snapshot:                 block_map.wrap_snapshot.clone()
		transforms:                    block_map.transforms.clone()
		custom_blocks_by_id:           block_map.custom_blocks_by_id.clone()
		buffer_header_height:          block_map.buffer_header_height
		excerpt_header_height:         block_map.excerpt_header_height
		buffers_with_disabled_headers: block_map.buffers_with_disabled_headers.clone()
	}
}

pub fn (mut block_map BlockMap) update(snapshot WrapSnapshot, edits []RowEdit) {
	block_map.sync(&snapshot, edits, none)
	block_map.wrap_snapshot = snapshot
}

pub fn (mut block_map BlockMap) defer_edits(edits []RowEdit) {
	block_map.deferred_edits = compose_row_edits(&block_map.deferred_edits, &edits)
}

// Warning: this raw operation does not synchronize the block block_map.
pub fn (mut block_map BlockMap) insert_block_raw(properties BlockProperties, buffer &multibuffer.MultiBufferSnapshot) u64 {
	id := block_map.next_block_id.add(1)
	mut index := 0
	for index < block_map.custom_blocks.len && placement_anchor_cmp(&block_map.custom_blocks[index].get().placement, &properties.placement, buffer) < 0 {
		index++
	}
	owner := arc.new(CustomBlock{
		id:          id
		placement:   properties.placement.clone()
		height:      properties.height
		block_style: properties.style
		priority:    properties.priority
		renderer:    arc.new(RenderSlot{ state: RenderState{ renderer: properties.render } })
	})
	block_map.custom_blocks.insert(index, owner.clone())
	block_map.custom_blocks_by_id[id] = owner
	return id
}

// Warning: this raw operation does not synchronize the block block_map.
pub fn (mut block_map BlockMap) retain_blocks_raw(predicate fn (&CustomBlock) bool) {
	mut retained := []arc.Arc[CustomBlock]{}
	for block_index in 0 .. block_map.custom_blocks.len {
		owner := &block_map.custom_blocks[block_index]
		if predicate(owner.get()) {
			retained << owner.clone()
		} else {
			block_map.custom_blocks_by_id.delete(owner.get().id)
		}
	}
	block_map.custom_blocks = retained
}

// Warning: this borrowed view does not synchronize the block block_map.
pub fn (block_map &'a BlockMap) blocks_raw['a]() &'a []arc.Arc[CustomBlock] {
	return &block_map.custom_blocks
}

pub fn (mut block_map BlockMap) replace_blocks(renderers RenderReplacements) {
	mut replacements := renderers
	for block_index in 0 .. block_map.custom_blocks.len {
		owner := &block_map.custom_blocks[block_index]
		if renderer := replacements.copy_renderer(owner.get().id) {
			slot := owner.get().renderer.get()
			next := renderer
			lock slot.state {
				slot.state.renderer.resource.drop()
				slot.state.renderer = next
			}
		}
	}
	replacements.values.clear()
}

fn (mut block_map BlockMap) sync['a](snapshot &WrapSnapshot, incoming []RowEdit, companion ?CompanionView['a]) {
	mut edits := compose_row_edits(&block_map.deferred_edits, &incoming)
	block_map.deferred_edits = []RowEdit{}
	max_point := snapshot.max_point()
	// Rebuild the last row when an empty trailing excerpt changes identity.
	if snapshot.buffer.trailing_excerpt_update_count() != block_map.wrap_snapshot.buffer.trailing_excerpt_update_count() {
		start := snapshot.prev_row_boundary(max_point)
		additional := [RowEdit{ old: RowRange{ start: start, end: max_point.row + 1 }, new: RowRange{ start: start, end: max_point.row + 1 } }]
		edits = compose_row_edits(&edits, &additional)
	}
	// Companion edits also invalidate local spacers, including empty EOF edits.
	if view := companion {
		mut projected := []RowEdit{}
		for edit in view.companion_wrap_edits {
			their_start := view.companion_wrap_snapshot.to_point(WrapPoint{ row: edit.new.start }, .left)
			their_end := view.companion_wrap_snapshot.to_point(WrapPoint{ row: edit.new.end }, .left)
			start := view.companion.convert_from(view.companion.context_id, view.display_map_id, &snapshot.buffer, &view.companion_wrap_snapshot.buffer, their_start).start
			end := view.companion.convert_from(view.companion.context_id, view.display_map_id, &snapshot.buffer, &view.companion_wrap_snapshot.buffer, their_end).end
			mut a := snapshot.make_wrap_point(start, .left)
			mut b := snapshot.make_wrap_point(end, .left)
			// TODO(split-diff): use trailing_excerpt_update_count for the EOF case.
			if b.column > 0 || b == max_point {
				b.row++
				b.column = 0
			}
			if a.row == b.row {
				if b.row <= max_point.row {
					b.row++
					b.column = 0
				} else if a.row > 0 {
					a.row++
					a.column = 0
				}
			}
			projected << RowEdit{ old: RowRange{ start: a.row, end: b.row }, new: RowRange{ start: a.row, end: b.row } }
		}
		projected.sort_with_compare(fn (a &RowEdit, b &RowEdit) int {
			return a.old.start - b.old.start
		})
		mut merged := []RowEdit{}
		for edit in projected {
			if merged.len > 0 && edit.old.start <= merged.last().old.end {
				merged[merged.len - 1].old.end = max(merged.last().old.end, edit.old.end)
				merged[merged.len - 1].new.end = max(merged.last().new.end, edit.new.end)
			} else {
				merged << edit
			}
		}
		edits = compose_row_edits(&edits, &merged)
	}
	if edits.len == 0 { return }
	mut result := []Transform{}
	mut cursor := 0
	mut edit_index := 0
	mut last_block_index := 0
	for edit_index < edits.len {
		edit := edits[edit_index]
		edit_index++
		mut old_start := edit.old.start
		mut new_start := edit.new.start
		left := locate(&block_map.transforms, old_start, true, .left)
		for cursor < left.index {
			result << block_map.transforms[cursor].clone()
			cursor++
		}
		mut location := location_at(&block_map.transforms, cursor)
		// Preserve preceding text and below blocks, but rebuild a replacement at the boundary.
		if cursor < block_map.transforms.len && block_map.transforms[cursor].summary_data.input_rows > 0 && location.input_end == old_start {
			mut replacement := false
			if block := block_map.transforms[cursor].block_copy() {
				replacement = block.is_replacement()
			}
			if !replacement {
				result << block_map.transforms[cursor].clone()
				cursor++
				for cursor < block_map.transforms.len {
					block := block_map.transforms[cursor].block_copy() or { break }
					if !block.place_below() { break }
					result << block_map.transforms[cursor].clone()
					cursor++
				}
			}
		}
		location = location_at(&block_map.transforms, cursor)
		before := old_start - location.input
		if before > 0 && cursor < block_map.transforms.len {
			if block_map.transforms[cursor].block == none {
				push_isomorphic(mut result, before, snapshot)
			} else {
				old_start -= before
				new_start -= before
			}
		}
		mut old_end := edit.old.end
		mut new_end := edit.new.end
		for {
			end_location := locate(&block_map.transforms, old_end, true, .left)
			cursor = min(block_map.transforms.len, end_location.index + 1)
			location = location_at(&block_map.transforms, cursor)
			after := location.input - old_end
			old_end += after
			new_end += after
			for edit_index < edits.len && edits[edit_index].old.start <= location.input {
				next := edits[edit_index]
				edit_index++
				old_end = next.old.end
				new_end = next.new.end
				cursor = min(block_map.transforms.len, locate(&block_map.transforms, old_end, true, .left).index + 1)
				location = location_at(&block_map.transforms, cursor)
			}
			if location.input == old_end { break }
		}
		// These below/spacer blocks depend on the edited end boundary.
		for cursor < block_map.transforms.len {
			block := block_map.transforms[cursor].block_copy() or { break }
			if !block.place_below() && block.kind != .spacer { break }
			cursor++
		}
		buffer_start := snapshot.to_point(WrapPoint{ row: new_start }, .left)
		mut start_index := last_block_index
		for start_index < block_map.custom_blocks.len && point_cmp(block_map.custom_blocks[start_index].get().start().to_point(&snapshot.buffer), buffer_start) < 0 {
			start_index++
		}
		mut buffer_end := ?multibuffer.Point(none)
		mut end_index := block_map.custom_blocks.len
		if new_end <= max_point.row {
			end := snapshot.to_point(WrapPoint{ row: new_end }, .left)
			buffer_end = end
			end_index = start_index
			for end_index < block_map.custom_blocks.len && point_cmp(block_map.custom_blocks[end_index].get().start().to_point(&snapshot.buffer), end) < 0 {
				end_index++
			}
		}
		last_block_index = end_index
		mut blocks := []PlacedBlock{}
		for index in start_index .. end_index {
			owner := &block_map.custom_blocks[index]
			block := owner.get()
			placement := placement_to_wrap_row(&block.placement, snapshot) or { continue }
			point := block.start().to_point(&snapshot.buffer)
			if placement.kind != .replace && snapshot.intersects_fold(multibuffer.Point{ row: point.row }) {
				continue
			}
			if placement.kind == .above && placement.first < new_start { continue }
			blocks << PlacedBlock{ placement: placement, block: Block{ kind: .custom, custom: owner.clone() } }
		}
		blocks << block_map.header_and_footer_blocks(snapshot, buffer_start, buffer_end)
		if view := companion {
			blocks << block_map.spacer_blocks(snapshot, view.companion_wrap_snapshot, view.companion, view.display_map_id, buffer_start, buffer_end)
		}
		sort_blocks(mut blocks)
		for placed_index in 0 .. blocks.len {
			placed := blocks[placed_index].clone()
			input_rows := transform_summary(&result).input_rows
			position := placed.placement.first + if placed.placement.kind in [.near, .below] {
				1
			} else {
				0
			}
			if position < input_rows { continue }
			push_isomorphic(mut result, position - input_rows, snapshot)
			summary := TransformSummary{ input_rows: if placed.placement.kind == .replace {
				placed.placement.last - placed.placement.first + 1
			} else {
				0
			}, output_rows: placed.block.height() }
			result << Transform{ summary_data: summary, block: placed.block.clone() }
		}
		push_isomorphic(mut result, max(0, new_end - transform_summary(&result).input_rows), snapshot)
	}
	for cursor < block_map.transforms.len {
		result << block_map.transforms[cursor].clone()
		cursor++
	}
	assert transform_summary(&result).input_rows == max_point.row + 1
	block_map.transforms = result
}

fn (block_map &BlockMap) header_and_footer_blocks(snapshot &WrapSnapshot, start multibuffer.Point, end ?multibuffer.Point) []PlacedBlock {
	bounds := multibuffer.ExcerptBounds{ start: snapshot.buffer.point_to_offset(start), end: if point := end {
		?int(snapshot.buffer.point_to_offset(point))
	} else {
		none
	} }
	boundaries := snapshot.buffer.excerpt_boundaries_in_range(bounds)
	mut result := []PlacedBlock{}
	mut index := 0
	for index < boundaries.len {
		boundary := boundaries[index]
		index++
		row := snapshot.make_wrap_point(multibuffer.Point{ row: boundary.row }, .left).row
		starts_new := if previous := boundary.prev {
			previous.buffer_id() != boundary.next.buffer_id()
		} else {
			true
		}
		if starts_new {
			buffer_id := boundary.next.buffer_id()
			if buffer_id in block_map.buffers_with_disabled_headers { continue }
			if buffer_id in block_map.folded_buffers && snapshot.buffer.show_headers() {
				mut last_end := boundary.next.end_row
				for index < boundaries.len && boundaries[index].next.buffer_id() == buffer_id {
					last_end = boundaries[index].next.end_row
					index++
				}
				end_row := snapshot.make_wrap_point(multibuffer.Point{ row: last_end, column: snapshot.buffer.line_len(last_end) }, .right).row
				result << PlacedBlock{ placement: BlockPlacement[int]{ kind: .replace, first: row, last: end_row }, block: Block{ kind: .folded_buffer, excerpt: boundary.next, block_height: block_map.buffer_header_height } }
				continue
			}
		}
		if starts_new && snapshot.buffer.show_headers() {
			result << PlacedBlock{ placement: BlockPlacement[int]{ kind: .above, first: row }, block: Block{ kind: .buffer_header, excerpt: boundary.next, block_height: block_map.buffer_header_height } }
		} else if boundary.prev != none {
			result << PlacedBlock{ placement: BlockPlacement[int]{ kind: .above, first: row }, block: Block{ kind: .excerpt_boundary, excerpt: boundary.next, block_height: block_map.excerpt_header_height } }
		}
	}
	return result
}

fn compare_placed(a &PlacedBlock, b &PlacedBlock) int {
	if a.placement.first != b.placement.first { return a.placement.first - b.placement.first }
	end_a := *a.placement.end()
	end_b := *b.placement.end()
	if end_a != end_b { return end_b - end_a }
	if a.placement.tie_break() != b.placement.tie_break() {
		return a.placement.tie_break() - b.placement.tie_break()
	}
	if a.block.is_header() != b.block.is_header() {
		return if a.block.is_header() { -1 } else { 1 }
	}
	if a.block.kind in [.excerpt_boundary, .buffer_header] && b.block.kind in [
		.excerpt_boundary,
		.buffer_header,
	] {
		a_id := a.block.excerpt.start_text_anchor()
		b_id := b.block.excerpt.start_text_anchor()
		if a_id.buffer_id != b_id.buffer_id {
			return if a_id.buffer_id < b_id.buffer_id { -1 } else { 1 }
		}
		return a_id.offset - b_id.offset
	}
	if a.block.kind == .spacer && b.block.kind == .custom { return -1 }
	if a.block.kind == .custom && b.block.kind == .spacer { return 1 }
	if a_owner := a.block.custom {
		if b_owner := b.block.custom {
			a_block := a_owner.get()
			b_block := b_owner.get()
			if a_block.priority != b_block.priority {
				return if a_block.priority < b_block.priority { -1 } else { 1 }
			}
			return if a_block.id < b_block.id {
				-1
			} else if a_block.id > b_block.id {
				1
			} else {
				0
			}
		}
	}
	return 0
}

fn sort_blocks(mut blocks []PlacedBlock) {
	blocks.sort_with_compare(compare_placed)
	mut dedup := []PlacedBlock{}
	for block_index in 0 .. blocks.len {
		block := blocks[block_index].clone()
		if dedup.len > 0 && dedup.last().placement.kind == .replace {
			last := dedup.len - 1
			range := dedup[last].placement
			if block.placement.kind == .replace {
				if range.last >= block.placement.first && range.first <= block.placement.last {
					dedup[last].placement = BlockPlacement[int]{ kind: .replace, first: range.first, last: max(range.last, block.placement.last) }
					continue
				}
			} else if block.placement.first >= range.first && block.placement.first <= range.last {
				continue
			}
		}
		dedup << block.clone()
	}
	blocks.clear()
	for index in 0 .. dedup.len { blocks << dedup[index].clone() }
}
