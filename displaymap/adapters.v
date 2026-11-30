// SPDX-License-Identifier: GPL-3.0-or-later
module displaymap

// Missing sibling/native modules fail explicitly at their typed call boundary.
fn missing_projection(_ &LayerSnapshot, _ Point, _ Bias) Point {
	panic('missing display layer point projection')
}

fn missing_isomorphic(_ &LayerSnapshot, _ OffsetRange) []PointRange {
	panic('missing InlaySnapshot range cursor adapter')
}

fn missing_buffer(_ u64) !BufferSnapshot { return error('missing MultiBuffer::snapshot adapter') }

fn missing_subscription(_ u64) !NativeHandle {
	return error('missing MultiBuffer::subscribe adapter')
}

fn missing_edits(_ &NativeHandle) ![]Edit {
	return error('missing BufferSubscription::consume adapter')
}

fn missing_layer(_ &LayerRequest) !LayerReply { return error('missing sibling map adapter') }

fn missing_companion(_ &CompanionRequest) !CompanionReply {
	return error('missing GPUI companion entity update adapter')
}

fn missing_split(_ &SplitRequest) ![]CompanionExcerptPatch {
	return error('missing editor::split patch adapter')
}

fn missing_anchor_range(_ &BufferSnapshot, _ AnchorRange) ?AnchorRange {
	panic('missing MultiBuffer anchor-range adapter')
}

fn missing_chunks(_ &ChunkRequest) ![]Chunk {
	return error('missing BlockSnapshot/custom_highlights chunk adapter')
}

fn missing_layout(_ &string, _ f32, _ &[]TextRun) !LineLayout {
	return error('missing GPUI TextSystem::layout_line adapter')
}

fn missing_grapheme_boundary(_ &string, _ int, _ int) bool {
	panic('missing Unicode standalone-grapheme adapter')
}

fn missing_first_grapheme(_ &string) ?string {
	panic('missing Unicode grapheme-segmentation adapter')
}

fn missing_invisible(_ rune) bool { panic('missing display_map::invisibles::is_invisible adapter') }

fn missing_replacement(_ rune) ?string {
	panic('missing display_map::invisibles::replacement adapter')
}

fn missing_notify(_ u64) { panic('missing GPUI Context::notify adapter') }

fn missing_observe(_ u64, _ u64) ! { return error('missing GPUI wrap-map observation adapter') }

fn missing_balancing_block(_ &BlockProperties, _ &BufferSnapshot, _ &BufferSnapshot, _ u64, _ &Companion) ![]BlockProperties {
	return error('missing block_map::balancing_block adapter')
}

fn missing_sticky_header(_ &LayerSnapshot, _ f64) ![]StickyHeaderExcerpt {
	return error('missing BlockSnapshot::sticky_header_excerpt adapter')
}

fn missing_query_crease(_ &[]Crease, _ &BufferSnapshot, _ int) ![]Crease {
	return error('missing CreaseSnapshot::query_row adapter')
}

fn missing_companion_state(_ &NativeHandle) !Companion {
	return error('missing shared Companion entity read adapter')
}

fn missing_update_companion(_ &NativeHandle, _ Companion) ! {
	return error('missing shared Companion entity update adapter')
}
