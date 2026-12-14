// SPDX-License-Identifier: GPL-3.0-or-later
module displaymap

pub fn new_companion(rhs_id u64) Companion { return Companion{ rhs_display_map_id: rhs_id } }

pub fn companion_is_rhs(c &Companion, display_map_id u64) bool {
	return c.rhs_display_map_id == display_map_id
}

pub fn custom_block_to_balancing_block(c &Companion, id u64) map[u64]u64 {
	if companion_is_rhs(c, id) { return c.rhs_custom_block_to_balancing_block.clone() }
	return c.lhs_custom_block_to_balancing_block.clone()
}

pub fn convert_rows_to_companion(c &Companion, id u64, other &BufferSnapshot, ours &BufferSnapshot, bounds PointRange, host &Host) ![]CompanionExcerptPatch {
	request := SplitRequest{ rhs: companion_is_rhs(c, id), companion: other.clone(), ours: ours.clone(), bounds: bounds }
	return host.split_patches(&request)
}

fn edit_for_old_position(patch &[]Edit, point Point) PointRange {
	mut old_end := Point{}
	mut new_end := Point{}
	for edit in patch {
		if point_cmp(point, edit.old.start) < 0 { break }
		if point_cmp(point, edit.old.end) <= 0 { return edit.new }
		old_end = edit.old.end
		new_end = edit.new.end
	}
	mapped := point_add(new_end, point_sub(point, old_end))
	return PointRange{mapped, mapped}
}

pub fn convert_point_from_companion(c &Companion, id u64, ours &BufferSnapshot, other &BufferSnapshot, point Point, host &Host) !PointRange {
	request := SplitRequest{ rhs: !companion_is_rhs(c, id), companion: ours.clone(), ours: other.clone(), bounds: PointRange{point, point} }
	patches := host.split_patches(&request)!
	if patches.len == 0 {
		assert text_max(&ours.text) == Point{}, 'empty split patches require an empty multibuffer'
		return PointRange{Point{}, text_max(&ours.text)}
	}
	return edit_for_old_position(&patches[0].patch, point)
}

pub fn convert_point_to_companion(c &Companion, id u64, ours &BufferSnapshot, other &BufferSnapshot, point Point, host &Host) !PointRange {
	patches := convert_rows_to_companion(c, id, other, ours, PointRange{point, point}, host)!
	if patches.len == 0 { return PointRange{Point{}, text_max(&other.text)} }
	return edit_for_old_position(&patches[0].patch, point)
}

pub fn companion(dm &DisplayMap) []NativeHandle {
	if dm.companion_bindings.len == 0 { return []NativeHandle{} }
	return [dm.companion_bindings[0].resource.clone()]
}

fn defer_full_refresh(mut dm DisplayMap, old_rows int, new_rows int) ! {
	base := layer_request(&dm, .block, .defer_full_refresh)
	mut request := base.clone()
	request.edits = [Edit{ old: PointRange{Point{}, Point{ row: old_rows }}, new: PointRange{Point{}, Point{ row: new_rows }} }]
	_ := apply_layer(mut dm, &request)!
}

pub fn set_companion(mut dm DisplayMap, bindings []CompanionBinding) ! {
	if bindings.len == 0 {
		if dm.companion_bindings.len == 0 { return }
		mut previous := dm.companion_bindings.pop()
		previous.state = dm.host.companion_state(&previous.resource)!
		assert dm.entity.id == previous.state.rhs_display_map_id
		old_rows := text_max(&dm.pipeline.block.input_text).row + 1
		result := sync_through_wrap(mut dm)!
		defer_full_refresh(mut dm, old_rows, text_max(&result.snapshot.text).row + 1)!
		base := layer_request(&dm, .block, .retain_except)
		mut request := base.clone()
		request.ids = previous.state.lhs_custom_block_to_balancing_block.values()
		_ := apply_layer(mut dm, &request)!
		return
	}
	assert bindings.len == 1
	binding := bindings[0].clone()
	assert dm.entity.id == binding.state.rhs_display_map_id
	// Clear folds and replacing blocks before installing the companion. Spacer
	// computation is deferred until first render, so these wrap edits are discarded.
	dm.pipeline.buffer = dm.host.buffer_snapshot(dm.buffer.id)!
	changes := dm.host.consume_edits(&dm.subscription)!
	a := advance(mut dm, .inlay, .sync, changes)!
	b := advance(mut dm, .fold, .write, a.edits.clone())!
	c := advance(mut dm, .tab, .sync, b.edits.clone())!
	_ := advance(mut dm, .wrap, .sync, c.edits.clone())!
	base := layer_request(&dm, .fold, .unfold_intersecting)
	mut request := base.clone()
	request.ranges = [OffsetRange{0, dm.pipeline.buffer.text.len}]
	request.inclusive = true
	unfolded := apply_layer(mut dm, &request)!
	d := advance(mut dm, .tab, .sync, unfolded.edits.clone())!
	result := advance(mut dm, .wrap, .sync, d.edits.clone())!
	_ := advance(mut dm, .block, .retain_nonreplacement, []Edit{})!
	mut targets := weak_upgrade(&binding.target)
	if targets.len == 0 { return error('companion entity expired while being installed') }
	target := targets.pop()
	other_request := CompanionRequest{ operation: .sync_through_wrap, target: target.clone(), display_map_id: dm.entity.id, state: binding.state.clone() }
	other := dm.host.companion(&other_request)!
	defer_full_refresh(mut dm, text_max(&dm.pipeline.block.input_text).row + 1, text_max(&result.snapshot.text).row + 1)!
	mut their_buffers := []u64{}
	mut stale := []u64{}
	for id in dm.pipeline.block.folded_buffers {
		if id in dm.pipeline.buffer.companion_buffer_ids {
			their_buffers << dm.pipeline.buffer.companion_buffer_ids[id]
		} else {
			stale << id
		}
	}
	if stale.len > 0 {
		stale_base := layer_request(&dm, .block, .unfold_buffers)
		mut stale_request := stale_base.clone()
		stale_request.ids = stale
		_ := apply_layer(mut dm, &stale_request)!
	}
	mut blocks := []BlockProperties{}
	for block in dm.pipeline.block.blocks { blocks << block.properties.clone() }
	bind := CompanionRequest{ operation: .bind, target: target, display_map_id: dm.entity.id, wrap_snapshot: dm.pipeline.wrap.clone(), state: binding.state.clone(), buffer_ids: their_buffers, blocks: blocks, self_target: [dm.entity.downgrade()], companion_resource: [binding.resource.clone()], source_buffer: dm.pipeline.buffer.clone(), target_buffer: other.pipeline.buffer.clone() }
	reply := dm.host.companion(&bind)!
	dm.host.update_companion(&binding.resource, reply.state.clone())!
	dm.companion_bindings = [CompanionBinding{ target: binding.target.clone(), resource: binding.resource.clone(), state: reply.state.clone() }]
}

// The GPUI host dispatches to this function while exclusively borrowing the
// requested entity. DisplayMap's closure bodies remain translated in V.
pub fn apply_companion_request(mut target DisplayMap, request &CompanionRequest) !CompanionReply {
	match request.operation {
		.sync_through_wrap {
			reply := sync_through_wrap(mut target)!
			return CompanionReply{ pipeline: target.pipeline.clone(), edits: reply.edits.clone(), state: request.state.clone() }
		}
		.snapshot_simple {
			snap := snapshot_simple(mut target)!
			return CompanionReply{ snapshot: [snap], state: request.state.clone() }
		}
		.sync_blocks {
			target.pipeline.wrap = request.target_wrap_snapshot.clone()
			view := CompanionView{ display_map_id: target.entity.id, target_id: request.display_map_id, snapshot: Pipeline{ wrap: request.wrap_snapshot.clone() }, edits: request.edits.clone(), state: request.state.clone() }
			_ := read_blocks(mut target, request.target_edits.clone(), [view])!
			return CompanionReply{ pipeline: target.pipeline.clone(), state: request.state.clone() }
		}
		.bind {
			mut state := request.state.clone()
			mut ids := []u64{}
			folded_base := layer_request(&target, .block, .fold_buffers)
			mut folded_request := folded_base.clone()
			folded_request.ids = request.buffer_ids.clone()
			_ := apply_layer(mut target, &folded_request)!
			for block in request.blocks {
				balancing := target.host.balancing_block(&block, &request.source_buffer, &request.target_buffer, request.display_map_id, &state)!
				if balancing.len == 0 { continue }
				block_base := layer_request(&target, .block, .insert_blocks)
				mut block_request := block_base.clone()
				block_request.blocks = balancing
				reply := apply_layer(mut target, &block_request)!
				if reply.ids.len > 0 {
					id := reply.ids[0]
					ids << id
					if companion_is_rhs(&state, request.display_map_id) {
						state.rhs_custom_block_to_balancing_block[block.id] = id
					} else {
						state.lhs_custom_block_to_balancing_block[block.id] = id
					}
				}
			}
			defer_full_refresh(mut target, text_max(&target.pipeline.block.input_text).row + 1, text_max(&target.pipeline.wrap.text).row + 1)!
			if request.self_target.len > 0 && request.companion_resource.len > 0 {
				target.companion_bindings = [CompanionBinding{ target: request.self_target[0].clone(), resource: request.companion_resource[0].clone(), state: state.clone() }]
			}
			return CompanionReply{ pipeline: target.pipeline.clone(), block_ids: ids, state: state }
		}
		.balance_block, .fold_buffers {
			return error('unsupported direct native companion operation')
		}
	}
}
