// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module displaymap

__global (
	allocated     int
	fixture_order []string
	fixture_text  string
	released      int
	next_crease   u64
)

fn fixture_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	allocated++
	return new_native_handle(id, kind, release)
}

fn fixture_release(_ NativeKind, _ u64) { released++ }

fn fixture_point(_ &LayerSnapshot, p Point, _ Bias) Point { return p }

fn fixture_clip(s &LayerSnapshot, p Point, bias Bias) Point { return text_clip(&s.text, p, bias) }

fn fixture_isomorphic(s &LayerSnapshot, r OffsetRange) []PointRange {
	return [PointRange{offset_to_point(&s.text, r.start), offset_to_point(&s.text, r.end)}]
}

fn fixture_snapshot(text &string) LayerSnapshot {
	return LayerSnapshot{ text: text.clone(), input_text: text.clone(), forward: fixture_point, backward: fixture_point, clip: fixture_clip, isomorphic: fixture_isomorphic }
}

fn fixture_buffer(_ u64) !BufferSnapshot {
	fixture_order << 'snapshot'
	return BufferSnapshot{ text: fixture_text.clone() }
}

fn fixture_subscribe(_ u64) !NativeHandle {
	fixture_order << 'subscribe'
	return fixture_handle(3, .subscription, fixture_release)
}

fn fixture_edits(_ &NativeHandle) ![]Edit {
	fixture_order << 'consume'
	return []Edit{}
}

fn fixture_observe(_ u64, _ u64) ! { fixture_order << 'observe' }

fn fixture_layer(request &LayerRequest) !LayerReply {
	fixture_order << '${request.kind}.${request.operation}'
	mut ids := []u64{}
	if request.operation == .insert_creases {
		for _ in request.creases {
			next_crease++
			ids << next_crease
		}
	}
	content := if request.kind == .inlay {
		request.buffer.text.clone()
	} else {
		request.input.text.clone()
	}
	return LayerReply{ snapshot: fixture_snapshot(&content), ids: ids }
}

fn fixture_anchor(_ &BufferSnapshot, range AnchorRange) ?AnchorRange {
	if range.start.valid && range.end.valid { return range }
	return none
}

fn fixture_query(creases &[]Crease, buffer &BufferSnapshot, row int) ![]Crease {
	for c in creases {
		if offset_to_point(&buffer.text, c.range.start.offset).row == row { return [c.clone()] }
	}
	return []Crease{}
}

fn fixture_invisible(r rune) bool { return r == 0x200b }

fn fixture_replacement(r rune) ?string {
	if r == 0x200b { return '<ZWSP>' }
	return none
}

fn fixture_standalone(_ &string, _ int, _ int) bool { return true }

fn fixture_first(text &string) ?string {
	runes := text.runes()
	if runes.len == 0 { return none }
	return runes[0].str()
}

fn fixture_chunks(r &ChunkRequest) ![]Chunk {
	t := &r.snapshot.block.text
	start := point_to_offset(t, Point{ row: r.rows.start })
	end := if r.rows.end > text_max(t).row {
		t.len
	} else {
		point_to_offset(t, Point{ row: r.rows.end })
	}
	return [Chunk{ text: (*t)[start..end].clone() }]
}

fn fixture_host() Host {
	return Host{ buffer_snapshot: fixture_buffer, subscribe: fixture_subscribe, consume_edits: fixture_edits, layer: fixture_layer, observe_wrap: fixture_observe, map_anchor_range: fixture_anchor, query_crease: fixture_query, chunks: fixture_chunks, invisible: fixture_invisible, replacement: fixture_replacement, standalone_grapheme: fixture_standalone, first_grapheme: fixture_first }
}

fn fixture_map() DisplayMap {
	return new_display_map(fixture_handle(1, .display_map, fixture_release), fixture_handle(2, .buffer, fixture_release), DisplayConfig{}, fixture_host()) or { panic(err) }
}

fn fixture_display(text string) DisplaySnapshot {
	layer := fixture_snapshot(&text)
	return DisplaySnapshot{ pipeline: Pipeline{ buffer: BufferSnapshot{ text: text }, inlay: layer.clone(), fold: layer.clone(), tab: layer.clone(), wrap: layer.clone(), block: layer.clone() }, text_highlights: empty_highlights(), semantic_token_highlights: empty_semantic(), host: fixture_host(), diagnostics_max_severity: .hint }
}

fn test_snapshot_before_subscription_and_exact_layer_order() {
	fixture_order = []string{}
	fixture_text = 'hello\nworld'
	mut dm := fixture_map()
	assert fixture_order == ['snapshot', 'subscribe', 'crease.create', 'inlay.create', 'fold.create',
		'tab.create', 'wrap.create', 'block.create', 'observe']
	fixture_order = []string{}
	snap := snapshot_simple(mut dm) or { panic(err) }
	assert fixture_order == ['snapshot', 'consume', 'inlay.sync', 'fold.read', 'tab.sync', 'wrap.sync',
		'block.read']
	assert line_len(&snap, DisplayRow{1}) == 5
	assert text(&snap) or { panic(err) } == 'hello\nworld'
}

fn test_utf8_coordinates_ranges_and_converter_overlap() {
	snap := fixture_display('aéz\nnext')
	assert MultiBufferOffset{3}.to_display_point(&snap) == DisplayPoint{0, 3}
	assert MultiBufferOffsetUtf16{2}.to_display_point(&snap) == DisplayPoint{0, 3}
	assert DisplayPoint{0, 3}.to_offset(&snap, .left) == 3
	mut converter := display_point_converter(&snap)
	assert converter_map(mut converter, &snap, OffsetRange{0, 3}) == [DisplayRange{DisplayPoint{}, DisplayPoint{0, 3}}]
	_ = converter_map(mut converter, &snap, OffsetRange{1, 4})
	assert converter.reset_count == 1
	range := contiguous_display_point_range_for_buffer_range(&snap, OffsetRange{1, 3}) or { panic('missing range') }
	assert range == DisplayRange{DisplayPoint{0, 1}, DisplayPoint{0, 3}}
	assert contiguous_display_point_range_for_buffer_range(&snap, OffsetRange{2, 2}) == none
}

fn test_copy_on_write_highlight_ranges_and_source_merge_priority() {
	fixture_text = 'abcdef'
	mut dm := fixture_map()
	red := HighlightStyle{ color: Color{ r: 1 } }
	blue := HighlightStyle{ color: Color{ b: 1 } }
	key := HighlightKey{ kind: .hover_state }
	highlight_text(mut dm, key, [AnchorRange{Anchor{ offset: 2 }, Anchor{ offset: 3 }}], red, false)
	old := snapshot_simple(mut dm) or { panic(err) }
	highlight_text(mut dm, key, [AnchorRange{Anchor{ offset: 0 }, Anchor{ offset: 1 }}], blue, true)
	values := text_highlights(&dm, key)
	assert values[0].ranges[0].start.offset == 0
	assert values[0].ranges.len == 2
	assert values[0].style == blue
	assert old.text_highlights.value.get().entries[0].value.get().ranges.len == 1
	assert old.text_highlights.value.get().entries[0].value.get().style == red
	assert clear_highlights(mut dm, key)
	assert !clear_highlights(mut dm, key)
}

fn test_lsp_crease_replacement_and_empty_ranges_clear_old_ids() {
	fixture_text = 'first\n  nested\nend'
	next_crease = 0
	mut dm := fixture_map()
	ranges := [LspFoldingRange{ range: AnchorRange{Anchor{ offset: 5 }, Anchor{ offset: 14 }}, collapsed_text: ['folded'] }]
	set_lsp_folding_ranges(mut dm, 77, ranges) or { panic(err) }
	assert has_lsp_folding_ranges(&dm)
	assert dm.creases.len == 1
	assert !dm.creases[0].placeholder.constrain_width
	set_lsp_folding_ranges(mut dm, 77, []LspFoldingRange{}) or { panic(err) }
	assert !has_lsp_folding_ranges(&dm)
	assert dm.creases.len == 0
}

fn test_indentation_folds_skip_embedded_comment_and_include_closing_delimiter() {
	text := 'open {\n  item\ncomment body\n  item\n}\ntail'
	layer := fixture_snapshot(&text)
	snap := DisplaySnapshot{
		pipeline:                  Pipeline{
			buffer: BufferSnapshot{
				text:          text.clone()
				language_rows: [
					LanguageRow{ row: 0, syntax_ancestor_end: 34 },
					LanguageRow{ row: 2, scope: 'comment' },
					LanguageRow{ row: 4, closing_brackets: ['}'] },
				]
			}
			inlay:  layer.clone()
			fold:   layer.clone()
			tab:    layer.clone()
			wrap:   layer.clone()
			block:  layer.clone()
		}
		text_highlights:           empty_highlights()
		semantic_token_highlights: empty_semantic()
		host:                      fixture_host()
	}
	assert starts_indent(&snap, 0)
	creases := crease_for_buffer_row(&snap, 0) or { panic(err) }
	assert creases.len == 1
	assert creases[0].range.start == Point{0, 6}
	assert creases[0].range.end == Point{4, 0}
}

fn test_diagnostic_visibility_underlines_and_invisible_replacement() {
	snap := fixture_display('hello')
	editor := EditorStyle{ show_underlines: true, status: StatusColors{ error: Color{ r: 1 }, hint: Color{ g: 1 } } }
	assert diagnostic_underline_style(&snap, .hint, true, true, &editor) == none
	assert diagnostic_underline_style(&snap, .warning, true, true, &editor) != none
	chunk := HighlightedChunk{ text: 'a\u200bb', is_tab: true, diagnostic_underline_severity: .error }
	chunks := highlight_invisibles(chunk, &editor, &snap.host)
	assert chunks.len == 3
	assert chunks[0].text == 'a'
	assert chunks[1].text == '\u200b'
	assert chunks[1].replacement.has_text
	assert chunks[1].replacement.text == '<ZWSP>'
	assert !chunks[1].is_tab
	assert chunks[1].diagnostic_underline_severity == none
	assert chunks[2].text == 'b'
}

fn make_expiring_weak() WeakHandle {
	handle := fixture_handle(90, .renderer, fixture_release)
	copy := handle.clone()
	assert handle.strong_count() == 2
	assert copy.strong_count() == 2
	return handle.downgrade()
}

fn test_arc_clones_release_and_weak_handles_expire() {
	before := released
	weak := make_expiring_weak()
	assert weak_upgrade(&weak).len == 0
	assert released == before + 1
}

fn test_missing_adapters_fail_explicitly() {
	if _ := new_display_map(fixture_handle(1, .display_map, fixture_release), fixture_handle(2, .buffer, fixture_release), DisplayConfig{}, Host{}) {
		assert false, 'missing buffer must fail'
	}
}

fn fixture_split_inlays(_ &LayerSnapshot, range OffsetRange) []PointRange {
	mut ranges := []PointRange{}
	if range.start < 1 && range.end > 0 { ranges << PointRange{Point{0, 1}, Point{0, 2}} }
	if range.start < 2 && range.end > 1 { ranges << PointRange{Point{0, 3}, Point{0, 4}} }
	return ranges
}

fn test_contiguous_selection_includes_interior_inlays_and_excludes_boundaries() {
	inlay := LayerSnapshot{ text: 'XaYbZ', input_text: 'ab', forward: fixture_point, backward: fixture_point, clip: fixture_clip, isomorphic: fixture_split_inlays }
	upper := fixture_snapshot(&inlay.text)
	snap := DisplaySnapshot{ pipeline: Pipeline{ buffer: BufferSnapshot{ text: 'ab' }, inlay: inlay, fold: upper.clone(), tab: upper.clone(), wrap: upper.clone(), block: upper.clone() }, text_highlights: empty_highlights(), semantic_token_highlights: empty_semantic() }
	ranges := isomorphic_display_point_ranges_for_buffer_range(&snap, OffsetRange{0, 2})
	assert ranges == [DisplayRange{DisplayPoint{0, 1}, DisplayPoint{0, 2}},
		DisplayRange{DisplayPoint{0, 3}, DisplayPoint{0, 4}}]
	contiguous := contiguous_display_point_range_for_buffer_range(&snap, OffsetRange{0, 2}) or { panic('missing contiguous range') }
	assert contiguous == DisplayRange{DisplayPoint{0, 1}, DisplayPoint{0, 4}}
}

fn fixture_diagnostic_chunks(_ &ChunkRequest) ![]Chunk {
	return [Chunk{ text: 'a', diagnostic_severity: .error, underline: true },
		Chunk{ text: 'i', is_inlay: true, highlight_style: HighlightStyle{ color: Color{ r: 1, a: 0.5 } } },
		Chunk{ text: 'x' }]
}

fn test_inlays_inherit_diagnostic_underlines_and_blend_transparency() {
	host := Host{ chunks: fixture_diagnostic_chunks, invisible: fixture_invisible, replacement: fixture_replacement, standalone_grapheme: fixture_standalone }
	snap := DisplaySnapshot{ text_highlights: empty_highlights(), semantic_token_highlights: empty_semantic(), diagnostics_max_severity: .hint, host: host }
	style := EditorStyle{ background: Color{ b: 1 }, status: StatusColors{ error: Color{ g: 1 } } }
	chunks := highlighted_chunks(&snap, RowRange{0, 1}, true, true, &style) or { panic(err) }
	assert chunks.len == 3
	assert (chunks[0].diagnostic_underline_severity or { panic('missing diagnostic') }) == Severity.error
	assert (chunks[1].diagnostic_underline_severity or { panic('missing diagnostic') }) == Severity.error
	assert chunks[2].diagnostic_underline_severity == none
	inlay_style := chunks[1].style or { panic('missing style') }
	assert inlay_style.underline != none
	color := inlay_style.color or { panic('missing color') }
	assert color.r == 0.5 && color.b == 0.5 && color.a == 1
}

fn test_unique_highlight_merge_retains_style_and_predicate_return_matches_source() {
	fixture_text = 'abcd'
	mut dm := fixture_map()
	key := HighlightKey{ kind: .hover_state }
	red := HighlightStyle{ color: Color{ r: 1 } }
	blue := HighlightStyle{ color: Color{ b: 1 } }
	highlight_text(mut dm, key, [AnchorRange{Anchor{ offset: 1 }, Anchor{ offset: 2 }}], red, false)
	assert dm.text_highlights.value.strong_count() == 1
	assert dm.text_highlights.value.get().entries[0].value.strong_count() == 1
	highlight_text(mut dm, key, [AnchorRange{Anchor{ offset: 2 }, Anchor{ offset: 3 }}], blue, true)
	values := text_highlights(&dm, key)
	assert values[0].style == red
	assert values[0].ranges.len == 2
	assert clear_highlights_with(mut dm, fn (_ HighlightKey) bool { return false })
	assert !clear_highlights_with(mut dm, fn (_ HighlightKey) bool { return true })
	assert text_highlights(&dm, key).len == 0
}

fn test_converter_resets_all_stages_when_snapshot_changes() {
	first := fixture_display('abc')
	second := fixture_display('uvwxyz')
	mut converter := display_point_converter(&first)
	_ = converter_map(mut converter, &first, OffsetRange{0, 2})
	converter.fold_cursor.index = 99
	converter.tab_cursor.index = 98
	converter.wrap_cursor.index = 97
	converter.block_cursor.index = 96
	result := converter_map(mut converter, &second, OffsetRange{2, 4})
	assert result == [DisplayRange{DisplayPoint{0, 2}, DisplayPoint{0, 4}}]
	assert converter.reset_count == 1
	assert converter.fold_cursor.index == 0
	assert converter.tab_cursor.index == 0
	assert converter.wrap_cursor.index == 0
	assert converter.block_cursor.index == 0
	assert converter.inlay_cursor.index == 4
}

fn fixture_owned_block_layer(request &LayerRequest) !LayerReply {
	if request.operation == .insert_blocks {
		assert request.blocks.len == 1
		block := &request.blocks[0]
		assert block.style == 'owned block'
		assert block.renderer.len == 1
		assert block.renderer[0].id == 91
		return LayerReply{ snapshot: fixture_snapshot(&request.input.text), ids: [u64(91)] }
	}
	return fixture_layer(request)
}

fn fixture_insert_owned_block() {
	fixture_text = 'abc'
	base_host := fixture_host()
	host := Host{ ...base_host, layer: fixture_owned_block_layer }
	mut dm := new_display_map(fixture_handle(1, .display_map, fixture_release), fixture_handle(2, .buffer, fixture_release), DisplayConfig{}, host) or { panic(err) }
	blocks := BlockBatch{ values: [BlockProperties{ style: 'owned block'.clone(), renderer: [fixture_handle(91, .renderer, fixture_release)] }] }
	ids := insert_blocks(mut dm, blocks) or { panic(err) }
	assert ids == [u64(91)]
}

fn test_owned_block_insertion_forwards_and_releases_renderers() {
	before_allocated := allocated
	before_released := released
	fixture_insert_owned_block()
	assert allocated - before_allocated == 4
	assert released - before_released == 4
}

fn test_zzz_all_native_resources_released_after_suite() {
	assert allocated == released, 'native owners allocated=${allocated}, released=${released}'
}
