// SPDX-License-Identifier: GPL-3.0-or-later
module displaymap

import sync.arc

pub struct DisplayConfig implements IClone {
pub:
	font                     string
	font_size                f32
	wrap_width               ?f32
	buffer_header_height     int
	excerpt_header_height    int
	fold_placeholder         FoldPlaceholder
	diagnostics_max_severity Severity
}

pub fn new_display_map(entity NativeHandle, buffer NativeHandle, config DisplayConfig, host Host) !DisplayMap {
	// Snapshot BEFORE subscribing: snapshot can publish edits; the inlay map must
	// not observe those already-applied edits again through its subscription.
	source := host.buffer_snapshot(buffer.id)!
	subscription := host.subscribe(buffer.id)!
	mut dm := DisplayMap{ entity: entity, buffer: buffer, subscription: subscription, host: host, pipeline: Pipeline{ buffer: source }, fold_placeholder: config.fold_placeholder.clone(), diagnostics_max_severity: config.diagnostics_max_severity, text_highlights: empty_highlights(), semantic_token_highlights: empty_semantic() }
	_ := advance(mut dm, .crease, .create, []Edit{})!
	for kind in [LayerKind.inlay, .fold, .tab, .wrap, .block] {
		base := layer_request(&dm, kind, .create)
		mut request := base.clone()
		request.font = config.font.clone()
		request.font_size = config.font_size
		request.wrap_width = config.wrap_width
		request.buffer_header_height = config.buffer_header_height
		request.excerpt_header_height = config.excerpt_header_height
		_ := apply_layer(mut dm, &request)!
	}
	host.observe_wrap(dm.entity.id, dm.entity.id)!
	return dm
}

fn layer_request(dm &DisplayMap, kind LayerKind, operation LayerOperation) LayerRequest {
	input := match kind {
		.inlay, .crease { LayerSnapshot{ text: dm.pipeline.buffer.text.clone() } }
		.fold { dm.pipeline.inlay.clone() }
		.tab { dm.pipeline.fold.clone() }
		.wrap { dm.pipeline.tab.clone() }
		.block { dm.pipeline.wrap.clone() }
	}
	return LayerRequest{ display_map_id: dm.entity.id, buffer_id: dm.buffer.id, kind: kind, operation: operation, input: input, buffer: dm.pipeline.buffer.clone(), tab_size: tab_size(&dm.pipeline.buffer) }
}

fn apply_layer(mut dm DisplayMap, request &LayerRequest) !LayerReply {
	reply := dm.host.layer(request)!
	if reply.companion_state.len > 0 && dm.companion_bindings.len > 0 {
		dm.host.update_companion(&dm.companion_bindings[0].resource, reply.companion_state[0].clone())!
		dm.companion_bindings[0].state = reply.companion_state[0].clone()
	}
	match request.kind {
		.inlay { dm.pipeline.inlay = reply.snapshot.clone() }
		.fold { dm.pipeline.fold = reply.snapshot.clone() }
		.tab { dm.pipeline.tab = reply.snapshot.clone() }
		.wrap { dm.pipeline.wrap = reply.snapshot.clone() }
		.block { dm.pipeline.block = reply.snapshot.clone() }
		.crease {}
	}
	return reply
}

fn advance(mut dm DisplayMap, kind LayerKind, operation LayerOperation, edits []Edit) !LayerReply {
	base := layer_request(&dm, kind, operation)
	mut request := base.clone()
	request.edits = edits
	return apply_layer(mut dm, &request)
}

pub fn tab_size(buffer &BufferSnapshot) int {
	return max(1, if buffer.singleton { buffer.singleton_tab_size } else { buffer.default_tab_size })
}

pub fn sync_through_wrap(mut dm DisplayMap) !LayerReply {
	dm.pipeline.buffer = dm.host.buffer_snapshot(dm.buffer.id)!
	changes := dm.host.consume_edits(&dm.subscription)!
	a := advance(mut dm, .inlay, .sync, changes)!
	b := advance(mut dm, .fold, .read, a.edits.clone())!
	c := advance(mut dm, .tab, .sync, b.edits.clone())!
	return advance(mut dm, .wrap, .sync, c.edits.clone())
}

fn sync_fold_mutation(mut dm DisplayMap) ! {
	dm.pipeline.buffer = dm.host.buffer_snapshot(dm.buffer.id)!
	changes := dm.host.consume_edits(&dm.subscription)!
	a := advance(mut dm, .inlay, .sync, changes)!
	b := advance(mut dm, .fold, .write, a.edits.clone())!
	c := advance(mut dm, .tab, .sync, b.edits.clone())!
	d := advance(mut dm, .wrap, .sync, c.edits.clone())!
	_ := advance(mut dm, .block, .read, d.edits.clone())!
}

fn finish_fold_mutation(mut dm DisplayMap, reply &LayerReply, block_operation LayerOperation) !LayerReply {
	c := advance(mut dm, .tab, .sync, reply.edits.clone())!
	d := advance(mut dm, .wrap, .sync, c.edits.clone())!
	_ := advance(mut dm, .block, block_operation, d.edits.clone())!
	return d
}

pub fn with_synced_companion_mut(dm &DisplayMap) ![]CompanionView {
	if dm.companion_bindings.len == 0 { return []CompanionView{} }
	binding := &dm.companion_bindings[0]
	current_state := dm.host.companion_state(&binding.resource)!
	mut targets := weak_upgrade(&binding.target)
	if targets.len == 0 { return []CompanionView{} }
	target := targets.pop()
	id := target.id
	request := CompanionRequest{ operation: .sync_through_wrap, target: target, display_map_id: dm.entity.id, state: current_state }
	reply := dm.host.companion(&request)!
	return [CompanionView{ display_map_id: dm.entity.id, target_id: id, snapshot: reply.pipeline.clone(), edits: reply.edits.clone(), state: reply.state.clone() }]
}

fn read_blocks(mut dm DisplayMap, edits []Edit, views []CompanionView) !LayerReply {
	base := layer_request(&dm, .block, .read)
	mut request := base.clone()
	request.edits = edits
	request.companion = views.clone()
	return apply_layer(mut dm, &request)
}

fn sync_other_blocks(dm &DisplayMap, views &[]CompanionView, ours &LayerReply) ! {
	if views.len == 0 || dm.companion_bindings.len == 0 { return }
	mut targets := weak_upgrade(&dm.companion_bindings[0].target)
	if targets.len == 0 { return }
	request := CompanionRequest{ operation: .sync_blocks, target: targets.pop(), display_map_id: dm.entity.id, target_wrap_snapshot: views[0].snapshot.wrap.clone(), target_edits: views[0].edits.clone(), wrap_snapshot: ours.snapshot.clone(), edits: ours.edits.clone(), state: dm.companion_bindings[0].state.clone() }
	_ := dm.host.companion(&request)!
}

fn capture_snapshot(dm &DisplayMap, companions []arc.Arc[DisplaySnapshot]) DisplaySnapshot {
	return DisplaySnapshot{ display_map_id: dm.entity.id, companion_display_snapshot: companions, pipeline: dm.pipeline.clone(), crease_snapshot: dm.creases.clone(), text_highlights: dm.text_highlights.clone(), inlay_highlights: dm.inlay_highlights.clone(), semantic_token_highlights: dm.semantic_token_highlights.clone(), clip_at_line_ends: dm.clip_at_line_ends, masked: dm.masked, diagnostics_max_severity: dm.diagnostics_max_severity, fold_placeholder: dm.fold_placeholder.clone(), use_lsp_folding_ranges: dm.lsp_folding_crease_ids.len > 0, host: dm.host }
}

pub fn snapshot(mut dm DisplayMap) !DisplaySnapshot {
	ours := sync_through_wrap(mut dm)!
	views := with_synced_companion_mut(&dm)!
	_ := read_blocks(mut dm, ours.edits.clone(), views.clone())!
	sync_other_blocks(&dm, &views, &ours)!
	mut companions := []arc.Arc[DisplaySnapshot]{}
	if dm.companion_bindings.len > 0 {
		mut targets := weak_upgrade(&dm.companion_bindings[0].target)
		if targets.len > 0 {
			request := CompanionRequest{ operation: .snapshot_simple, target: targets.pop(), display_map_id: dm.entity.id, state: dm.companion_bindings[0].state.clone() }
			reply := dm.host.companion(&request)!
			if reply.snapshot.len > 0 { companions << arc.new(reply.snapshot[0].clone()) }
		}
	}
	return capture_snapshot(&dm, companions)
}

pub fn snapshot_simple(mut dm DisplayMap) !DisplaySnapshot {
	ours := sync_through_wrap(mut dm)!
	_ := read_blocks(mut dm, ours.edits.clone(), []CompanionView{})!
	return capture_snapshot(&dm, []arc.Arc[DisplaySnapshot]{})
}

pub fn crease_snapshot(dm &DisplayMap) []Crease { return dm.creases.clone() }

pub fn set_state(mut dm DisplayMap, other &DisplaySnapshot) ! {
	mut creases := []Crease{}
	for f in other.pipeline.fold.folds {
		creases << Crease{ range: f.range, placeholder: f.placeholder.clone() }
	}
	fold(mut dm, creases)!
	for id in other.pipeline.block.disabled_headers { disable_header_for_buffer(mut dm, id)! }
}

pub fn fold(mut dm DisplayMap, creases []Crease) ! {
	if dm.companion_bindings.len > 0 { return }
	sync_fold_mutation(mut dm)!
	mut inline := []Crease{}
	mut blocks := []BlockProperties{}
	for crease in creases {
		if crease.kind == .inline {
			inline << crease.clone()
		} else {
			blocks << BlockProperties{ placement: .replace, range: AnchorRange{Anchor{ ...crease.range.start, bias: .left }, Anchor{ ...crease.range.end, bias: .right }}, height: crease.block_height, style: crease.block_style.clone(), priority: crease.block_priority, renderer: crease.render_block.clone() }
		}
	}
	base := layer_request(&dm, .fold, .fold)
	mut request := base.clone()
	request.creases = inline
	changed := apply_layer(mut dm, &request)!
	c := advance(mut dm, .tab, .sync, changed.edits.clone())!
	d := advance(mut dm, .wrap, .sync, c.edits.clone())!
	block_base := layer_request(&dm, .block, .insert_blocks)
	mut block_request := block_base.clone()
	block_request.edits = d.edits.clone()
	block_request.blocks = blocks
	_ := apply_layer(mut dm, &block_request)!
}

pub fn remove_folds_with_type(mut dm DisplayMap, ranges []OffsetRange, type_tag u64) ! {
	sync_fold_mutation(mut dm)!
	base := layer_request(&dm, .fold, .remove_folds)
	mut request := base.clone()
	request.ranges = ranges
	request.type_tag = type_tag
	reply := apply_layer(mut dm, &request)!
	_ := finish_fold_mutation(mut dm, &reply, .write)!
}

pub fn unfold_intersecting(mut dm DisplayMap, ranges []OffsetRange, inclusive bool) !LayerSnapshot {
	sync_fold_mutation(mut dm)!
	base := layer_request(&dm, .fold, .unfold_intersecting)
	mut request := base.clone()
	request.ranges = ranges.clone()
	request.inclusive = inclusive
	reply := apply_layer(mut dm, &request)!
	result := finish_fold_mutation(mut dm, &reply, .write)!
	block_base := layer_request(&dm, .block, .unfold_intersecting)
	mut block_request := block_base.clone()
	block_request.ranges = ranges
	block_request.inclusive = inclusive
	_ := apply_layer(mut dm, &block_request)!
	return result.snapshot.clone()
}

pub fn disable_header_for_buffer(mut dm DisplayMap, id u64) ! {
	reply := sync_through_wrap(mut dm)!
	base := layer_request(&dm, .block, .disable_header)
	mut request := base.clone()
	request.edits = reply.edits.clone()
	request.ids = [id]
	_ := apply_layer(mut dm, &request)!
}

fn block_operation(mut dm DisplayMap, operation LayerOperation, ids []u64, blocks &BlockBatch, heights map[u64]int) !LayerReply {
	ours := sync_through_wrap(mut dm)!
	views := with_synced_companion_mut(&dm)!
	base := layer_request(&dm, .block, operation)
	mut request := base.clone()
	request.edits = ours.edits.clone()
	request.ids = ids
	// The public insertion call owns the batch. The layer request acquires its
	// own entries while this helper only borrows the enclosing owner.
	request.blocks = blocks.values.clone()
	request.heights = heights
	request.companion = views.clone()
	return apply_layer(mut dm, &request)
}

pub fn fold_buffers(mut dm DisplayMap, ids []u64) ! {
	_ := block_operation(mut dm, .fold_buffers, ids, &BlockBatch{}, map[u64]int{})!
}

pub fn unfold_buffers(mut dm DisplayMap, ids []u64) ! {
	_ := block_operation(mut dm, .unfold_buffers, ids, &BlockBatch{}, map[u64]int{})!
}

pub fn is_buffer_folded(dm &DisplayMap, id u64) bool {
	return id in dm.pipeline.block.folded_buffers
}

pub fn folded_buffers(dm &DisplayMap) []u64 { return dm.pipeline.block.folded_buffers.clone() }

pub fn insert_blocks(mut dm DisplayMap, blocks BlockBatch) ![]u64 {
	reply := block_operation(mut dm, .insert_blocks, []u64{}, &blocks, map[u64]int{})!
	return reply.ids.clone()
}

pub fn resize_blocks(mut dm DisplayMap, heights map[u64]int) ! {
	_ := block_operation(mut dm, .resize_blocks, []u64{}, &BlockBatch{}, heights)!
}

pub fn replace_blocks(mut dm DisplayMap, renderers map[u64][]NativeHandle) ! {
	base := layer_request(&dm, .block, .replace_blocks)
	mut request := base.clone()
	request.renderers = renderers
	_ := apply_layer(mut dm, &request)!
}

pub fn remove_blocks(mut dm DisplayMap, ids []u64) ! {
	_ := block_operation(mut dm, .remove_blocks, ids, &BlockBatch{}, map[u64]int{})!
}

pub fn row_for_block(mut dm DisplayMap, id u64) ![]DisplayRow {
	ours := sync_through_wrap(mut dm)!
	views := with_synced_companion_mut(&dm)!
	_ := read_blocks(mut dm, ours.edits.clone(), views.clone())!
	mut row := ?DisplayRow(none)
	for block in dm.pipeline.block.blocks {
		if block.properties.id == id {
			row = DisplayRow{block.row}
			break
		}
	}
	if row == none { return []DisplayRow{} }
	sync_other_blocks(&dm, &views, &ours)!
	return [row]
}

pub fn insert_creases(mut dm DisplayMap, creases []Crease) ![]u64 {
	dm.pipeline.buffer = dm.host.buffer_snapshot(dm.buffer.id)!
	base := layer_request(&dm, .crease, .insert_creases)
	mut request := base.clone()
	request.creases = creases.clone()
	reply := dm.host.layer(&request)!
	if reply.ids.len != creases.len {
		return error('CreaseMap returned an incorrect number of IDs')
	}
	for i, c in creases {
		dm.creases << Crease{ id: reply.ids[i], kind: c.kind, range: c.range, placeholder: c.placeholder.clone(), block_height: c.block_height, block_style: c.block_style.clone(), block_priority: c.block_priority, render_block: c.render_block.clone(), render_toggle: c.render_toggle.clone(), render_trailer: c.render_trailer.clone(), metadata: c.metadata.clone() }
	}
	return reply.ids.clone()
}

pub fn remove_creases(mut dm DisplayMap, ids []u64) ![]RemovedCrease {
	dm.pipeline.buffer = dm.host.buffer_snapshot(dm.buffer.id)!
	base := layer_request(&dm, .crease, .remove_creases)
	mut request := base.clone()
	request.ids = ids.clone()
	reply := dm.host.layer(&request)!
	mut retained := []Crease{}
	for c in dm.creases { if c.id !in ids { retained << c.clone() } }
	dm.creases = retained
	return reply.removed.clone()
}

pub fn set_lsp_folding_ranges(mut dm DisplayMap, buffer_id u64, ranges []LspFoldingRange) ! {
	dm.pipeline.buffer = dm.host.buffer_snapshot(dm.buffer.id)!
	if buffer_id in dm.lsp_folding_crease_ids {
		old := dm.lsp_folding_crease_ids[buffer_id].clone()
		dm.lsp_folding_crease_ids.delete(buffer_id)
		_ := remove_creases(mut dm, old)!
	}
	if ranges.len == 0 { return }
	mut creases := []Crease{}
	for range in ranges {
		mapped := dm.host.map_anchor_range(&dm.pipeline.buffer, range.range) or { continue }
		mut placeholder := dm.fold_placeholder.clone()
		if range.collapsed_text.len > 0 {
			label := range.collapsed_text[0].clone()
			placeholder = FoldPlaceholder{ collapsed_text: [label], constrain_width: false, merge_adjacent: dm.fold_placeholder.merge_adjacent, type_tag: dm.fold_placeholder.type_tag }
		}
		creases << Crease{ range: mapped, placeholder: placeholder }
	}
	ids := insert_creases(mut dm, creases)!
	if ids.len > 0 { dm.lsp_folding_crease_ids[buffer_id] = ids }
}

pub fn clear_lsp_folding_ranges(mut dm DisplayMap, buffer_id u64) ! {
	if buffer_id in dm.lsp_folding_crease_ids {
		ids := dm.lsp_folding_crease_ids[buffer_id].clone()
		dm.lsp_folding_crease_ids.delete(buffer_id)
		_ := remove_creases(mut dm, ids)!
	}
}

pub fn has_lsp_folding_ranges(dm &DisplayMap) bool { return dm.lsp_folding_crease_ids.len > 0 }

pub fn set_font(mut dm DisplayMap, font string, size f32) !bool {
	base := layer_request(&dm, .wrap, .set_font)
	mut request := base.clone()
	request.font = font
	request.font_size = size
	reply := apply_layer(mut dm, &request)!
	return reply.changed
}

pub fn set_wrap_width(mut dm DisplayMap, width ?f32) !bool {
	base := layer_request(&dm, .wrap, .set_wrap_width)
	mut request := base.clone()
	request.wrap_width = width
	reply := apply_layer(mut dm, &request)!
	return reply.changed
}

pub fn set_soft_wrap_indent(mut dm DisplayMap, indent int) !bool {
	base := layer_request(&dm, .wrap, .set_soft_wrap_indent)
	mut request := base.clone()
	request.soft_wrap_indent = indent
	reply := apply_layer(mut dm, &request)!
	return reply.changed
}

pub fn update_fold_widths(mut dm DisplayMap, widths map[u64]f32) !bool {
	sync_fold_mutation(mut dm)!
	base := layer_request(&dm, .fold, .update_widths)
	mut request := base.clone()
	request.widths = widths
	reply := apply_layer(mut dm, &request)!
	changed := reply.edits.len > 0
	_ := finish_fold_mutation(mut dm, &reply, .read)!
	return changed
}

pub fn current_inlays(dm &DisplayMap) []Inlay { return dm.pipeline.inlay.inlays.clone() }

pub fn splice_inlays(mut dm DisplayMap, remove []u64, insert []Inlay) ! {
	if remove.len == 0 && insert.len == 0 { return }
	dm.pipeline.buffer = dm.host.buffer_snapshot(dm.buffer.id)!
	edits := dm.host.consume_edits(&dm.subscription)!
	views := with_synced_companion_mut(&dm)!
	a := advance(mut dm, .inlay, .sync, edits)!
	b := advance(mut dm, .fold, .read, a.edits.clone())!
	c := advance(mut dm, .tab, .sync, b.edits.clone())!
	d := advance(mut dm, .wrap, .sync, c.edits.clone())!
	_ := read_blocks(mut dm, d.edits.clone(), views.clone())!
	base := layer_request(&dm, .inlay, .splice)
	mut request := base.clone()
	request.ids = remove
	request.inlays = insert
	changed := apply_layer(mut dm, &request)!
	e := advance(mut dm, .fold, .read, changed.edits.clone())!
	f := advance(mut dm, .tab, .sync, e.edits.clone())!
	g := advance(mut dm, .wrap, .sync, f.edits.clone())!
	_ := read_blocks(mut dm, g.edits.clone(), views.clone())!
	sync_other_blocks(&dm, &views, &g)!
}

pub fn is_rewrapping(dm &DisplayMap) bool { return dm.pipeline.wrap.rewrapping }
