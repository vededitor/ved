// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -W -gc none -no-parallel
module inlaymap

import sync.arc

fn rendered_text(snapshot &InlaySnapshot) string {
	highlights := Highlights{}
	mut chunks := snapshot.chunks(InlayRange{InlayOffset{}, snapshot.len()}, LanguageAwareStyling{}, &highlights)
	mut result := ''
	for {
		chunk := chunks.next() or { break }
		result += chunk.chunk.text
	}
	return result
}

fn test_passthrough_unicode_and_version_only_sync() {
	buffer := buffer_snapshot(BufferData{ text: 'aé\n𐐀z'.to_owned() })
	mut imap, initial := new_inlay_map(buffer)
	assert initial.len().value == 9
	assert initial.max_point() == new_inlay_point(1, 5)
	assert initial.text_summary().chars == 5
	assert initial.text_summary().len_utf16 == 6
	for offset in [0, 1, 3, 4, 8, 9] {
		point := initial.to_point(InlayOffset{offset})
		assert initial.to_offset(point).value == offset
		assert initial.to_buffer_offset(InlayOffset{offset}) == offset
		assert initial.to_inlay_offset(offset).value == offset
	}
	updated, edits := imap.sync(buffer_snapshot(BufferData{ text: 'aé\n𐐀z'.to_owned(), non_text_state_update_count: 1 }), []BufferEdit{})
	assert updated.version == 1 && edits.len == 0
	assert initial.version == 0 && rendered_text(&initial) == 'aé\n𐐀z'
	assert updated.clip_point(new_inlay_point(0, 2), .left) == new_inlay_point(0, 1)
	assert updated.clip_point(new_inlay_point(0, 2), .right) == new_inlay_point(0, 3)
}

fn test_splice_order_anchor_bias_and_removal_edits() {
	mut imap, before := new_inlay_map(buffer_snapshot(BufferData{ text: 'abc'.to_owned() }))
	inserted, edits := imap.splice(&[]InlayId{}, [
		text_inlay(InlayId{.hint, 1}, Anchor{ offset: 1, bias: .left }, '<'.to_owned()),
		text_inlay(InlayId{.hint, 2}, Anchor{ offset: 1, bias: .right }, '>'.to_owned()),
		text_inlay(InlayId{.hint, 3}, Anchor{ offset: 1, bias: .right }, ''.to_owned()),
	])
	assert rendered_text(&before) == 'abc'
	assert rendered_text(&inserted) == 'a<>bc'
	assert edits == [InlayEdit{InlayRange{InlayOffset{1}, InlayOffset{1}}, InlayRange{InlayOffset{1}, InlayOffset{3}}}]
	assert imap.current_inlays().len == 2
	assert inserted.to_inlay_offset(1).value == 2
	assert inserted.to_inlay_point(Point{0, 1}) == new_inlay_point(0, 2)
	mut cursor := inserted.inlay_point_cursor()
	assert cursor.map(Point{0, 1}, .right) == new_inlay_point(0, 3)
	assert inserted.clip_point(new_inlay_point(0, 1), .left) == new_inlay_point(0, 0)
	assert inserted.clip_point(new_inlay_point(0, 1), .right) == new_inlay_point(0, 2)
	assert inserted.clip_point(new_inlay_point(0, 3), .left) == new_inlay_point(0, 2)
	assert inserted.clip_point(new_inlay_point(0, 3), .right) == new_inlay_point(0, 4)
	removed, removal := imap.splice(&[InlayId{.hint, 1}, InlayId{.hint, 2}], []Inlay{})
	assert rendered_text(&removed) == 'abc'
	assert removal == [InlayEdit{InlayRange{InlayOffset{1}, InlayOffset{3}}, InlayRange{InlayOffset{1}, InlayOffset{1}}}]
	assert rendered_text(&inserted) == 'a<>bc'
}

fn test_multiline_rows_ranges_and_forward_cursor_reset() {
	mut imap, initial := new_inlay_map(buffer_snapshot(BufferData{ text: 'ab\ncd'.to_owned() }))
	assert initial.version == 0
	snapshot, snapshot_edits := imap.splice(&[]InlayId{}, [text_inlay(InlayId{.hint, 8}, Anchor{ offset: 1, bias: .right }, 'X\nY'.to_owned())])
	assert snapshot_edits.len == 1
	assert rendered_text(&snapshot) == 'aX\nYb\ncd'
	assert snapshot.max_point() == new_inlay_point(2, 2)
	for row in 0 .. 3 {
		assert snapshot.line_len(row) == 2
	}
	mut rows := snapshot.row_infos(0)
	assert (rows.next() or { panic('row 0') }).buffer_row == ?int(0)
	assert (rows.next() or { panic('row 1') }).buffer_row == none
	assert (rows.next() or { panic('row 2') }).buffer_row == ?int(1)
	assert rows.next() == none
	rows.seek(1)
	assert (rows.next() or { panic('row 1 again') }).buffer_row == none
	mut ranges := snapshot.buffer_offset_to_inlay_ranges(OffsetRange{0, 5})
	assert ranges.next() or { panic('first') } == InlayRange{InlayOffset{0}, InlayOffset{1}}
	assert ranges.next() or { panic('second') } == InlayRange{InlayOffset{4}, InlayOffset{8}}
	assert ranges.next() == none
	mut points := snapshot.buffer_offset_to_inlay_point_cursor()
	first := points.map(OffsetRange{0, 2})
	assert first == [InlayPointRange{new_inlay_point(0, 0), new_inlay_point(0, 1)},
		InlayPointRange{new_inlay_point(1, 1), new_inlay_point(1, 2)}]
	second := points.map(OffsetRange{2, 5})
	assert second == [InlayPointRange{new_inlay_point(1, 2), new_inlay_point(2, 2)}]
	points.reset()
	assert points.map(OffsetRange{0, 1}) == [InlayPointRange{new_inlay_point(0, 0), new_inlay_point(0, 1)}]
	expected_text := 'X\nY'
	assert snapshot.text_summary_for_range(InlayRange{InlayOffset{1}, InlayOffset{4}}) == summarize(&expected_text)
}

fn test_sync_multiple_edits_in_same_transform_and_invalid_anchor() {
	mut imap, initial := new_inlay_map(buffer_snapshot(BufferData{
		text:    'abcdef'.to_owned()
		anchors: {
			u64(10): ResolvedAnchor{5, true}
		}
	}))
	assert initial.version == 0
	old, old_edits := imap.splice(&[]InlayId{}, [text_inlay(InlayId{.hint, 10}, Anchor{ id: 10 }, '!'.to_owned())])
	assert old_edits.len == 1
	assert rendered_text(&old) == 'abcde!f'
	updated, edits := imap.sync(buffer_snapshot(BufferData{
		text:       'aBcDDef'.to_owned()
		edit_count: 1
		anchors:    {
			u64(10): ResolvedAnchor{6, true}
		}
	}), [BufferEdit{OffsetRange{1, 2}, OffsetRange{1, 2}},
		BufferEdit{OffsetRange{3, 4}, OffsetRange{3, 5}}])
	assert rendered_text(&updated) == 'aBcDDe!f'
	assert edits == [
		InlayEdit{InlayRange{InlayOffset{1}, InlayOffset{2}}, InlayRange{InlayOffset{1}, InlayOffset{2}}},
		InlayEdit{InlayRange{InlayOffset{3}, InlayOffset{4}}, InlayRange{InlayOffset{3}, InlayOffset{5}}},
	]
	assert rendered_text(&old) == 'abcde!f'
	invalid, invalid_edits := imap.sync(buffer_snapshot(BufferData{
		text:       'xyz'.to_owned()
		edit_count: 2
		anchors:    {
			u64(10): ResolvedAnchor{2, false}
		}
	}), [BufferEdit{OffsetRange{0, 7}, OffsetRange{0, 3}}])
	assert rendered_text(&invalid) == 'xyz'
	assert invalid_edits.len == 1
	assert invalid_edits[0].old.end.value == 8
}

fn test_empty_buffer_trailing_excerpt_and_noop_splices() {
	mut imap, empty := new_inlay_map(buffer_snapshot(BufferData{ text: ''.to_owned() }))
	assert empty.len().value == 0
	assert empty.clip_point(new_inlay_point(0, 0), .left) == new_inlay_point(0, 0)
	empty_again, no_edits := imap.splice(&[]InlayId{}, [text_inlay(InlayId{}, Anchor{}, ''.to_owned())])
	assert no_edits.len == 0 && empty_again.version == 0
	trailing, edits := imap.sync(buffer_snapshot(BufferData{ text: ''.to_owned(), trailing_excerpt_update_count: 1 }), []BufferEdit{})
	assert trailing.version == 1 && edits.len == 0
	with_inlay, insertion := imap.splice(&[]InlayId{}, [text_inlay(InlayId{.hint, 1}, Anchor{ bias: .right }, 'abc'.to_owned())])
	assert insertion.len == 1 && rendered_text(&with_inlay) == 'abc'
	assert with_inlay.clip_point(new_inlay_point(0, 2), .right) == new_inlay_point(0, 0)
	assert with_inlay.clip_point(new_inlay_point(0, 2), .left) == new_inlay_point(0, 0)
}

fn test_styled_chunks_utf8_splits_bitmaps_and_first_matching_layer() {
	mut imap, initial := new_inlay_map(buffer_snapshot(BufferData{ text: 'a\tb'.to_owned(), styled_spans: [StyledSpan{ range: OffsetRange{0, 3}, style: Style{4}, syntax_id: 8, diagnostic_severity: 2 }] }))
	assert initial.version == 0
	snapshot, snapshot_edits := imap.splice(&[]InlayId{}, [text_inlay(InlayId{.hint, 4}, Anchor{ offset: 1 }, 'éZ'.to_owned())])
	assert snapshot_edits.len == 1
	highlights := Highlights{
		styles:           HighlightStyles{ inlay_hint: Style{1} }
		inlay_highlights: [
			InlayHighlightLayer{ entries: [InlayHighlight{ id: InlayId{.hint, 4}, style: Style{2}, range: OffsetRange{0, 2} }] },
			InlayHighlightLayer{ entries: [InlayHighlight{ id: InlayId{.hint, 4}, style: Style{3}, range: OffsetRange{0, 3} }] },
		]
	}
	mut chunks := snapshot.chunks(InlayRange{InlayOffset{}, snapshot.len()}, LanguageAwareStyling{true, true}, &highlights)
	first := chunks.next() or { panic('buffer') }
	assert first.chunk.text == 'a' && first.chunk.syntax_id == 8 && first.chunk.diagnostic_severity == 2
	assert first.chunk.style_layers == [Style{4}]
	accent := chunks.next() or { panic('inlay accent') }
	assert accent.chunk.text == 'é' && accent.chunk.style_layers == [Style{1}, Style{2}]
	assert accent.chunk.chars.has(0) && !accent.chunk.chars.has(1)
	last_inlay := chunks.next() or { panic('inlay last') }
	assert last_inlay.chunk.text == 'Z' && last_inlay.chunk.style_layers == [Style{1}]
	last := chunks.next() or { panic('last buffer') }
	assert last.chunk.text == '\tb' && last.chunk.tabs.has(0)
	assert chunks.next() == none
	chunks.seek(InlayRange{InlayOffset{1}, InlayOffset{3}})
	assert chunks.offset().value == 1
	assert (chunks.next() or { panic('seek') }).chunk.text == 'é'
	assert chunks.next() == none
}

fn test_renderers_retain_captures_and_unicode_whitespace_style() {
	mut imap, initial := new_inlay_map(buffer_snapshot(BufferData{ text: 'x'.to_owned() }))
	assert initial.version == 0
	snapshot, snapshot_edits := imap.splice(&[]InlayId{}, [
		text_inlay(InlayId{.repl_result, 1}, Anchor{}, ' \u00a0answer\u3000 '.to_owned()),
		color_inlay(2, Anchor{}, Color{ h: 0.5, s: 1, l: 0.5 }),
		text_inlay(InlayId{.edit_prediction, 3}, Anchor{}, '\u00a0\t'.to_owned()),
	])
	highlights := Highlights{ styles: HighlightStyles{ inlay_hint: Style{1}, edit_prediction: EditPredictionStyle{Style{2}, Style{3}} } }
	mut chunks := snapshot.chunks(InlayRange{InlayOffset{}, snapshot.len()}, LanguageAwareStyling{}, &highlights)
	first := chunks.next() or { panic('repl') }
	renderer := (first.renderer or { panic('renderer') }).clone()
	copy := renderer.clone()
	assert copy.capture.strong_count() >= 2
	plan := copy.render(Theme{})
	assert plan.kind == .repl_result && plan.text == 'answer' && plan.flex_row && plan.spacer_width == 4
	color := chunks.next() or { panic('color') }
	color_renderer := (color.renderer or { panic('color renderer') }).clone()
	light := color_renderer.render(Theme{ is_light: true })
	dark := color_renderer.render(Theme{ is_light: false })
	assert light.kind == .color_swatch && light.container_size == 3.5 && light.border_color.l == 0 && light.border_color.a == 0.5
	assert dark.border_color.l == 1
	whitespace := chunks.next() or { panic('prediction') }
	assert whitespace.chunk.style_layers == [Style{3}]
	assert snapshot_edits.len == 1
	if _ := MissingUiHost{}.draw(&plan) {
		assert false
	}
}

fn test_snapshot_and_owned_hint_identity() {
	mut imap, initial := new_inlay_map(buffer_snapshot(BufferData{ text: 'a'.to_owned() }))
	assert initial.version == 0
	snapshot, snapshot_edits := imap.splice(&[]InlayId{}, [text_inlay(InlayId{.hint, 42}, Anchor{}, 'hint'.to_owned())])
	assert snapshot_edits.len == 1
	cloned := snapshot.clone()
	assert snapshot.tree.strong_count() == 3
	assert snapshot.inlay_offset_range(InlayId{.hint, 42}, Anchor{}) or { panic('range') } == InlayRange{InlayOffset{0}, InlayOffset{4}}
	hint := cloned.inlay_hint_at_offset(InlayOffset{2}) or { panic('hint') }
	assert hint.inlay.id.value == 42 && hint.offset == 2
	assert cloned.inlay_hint_at_offset(InlayOffset{4}) == none
	assert cloned.inlay_bias_at_point(new_inlay_point(0, 1)) == ?Bias(.left)
}

fn released_tree() arc.Weak[TransformTree] {
	mut imap, snapshot := new_inlay_map(buffer_snapshot(BufferData{ text: 'owned'.to_owned() }))
	assert imap.current_inlays().len == 0
	copy := snapshot.clone()
	assert copy.tree.strong_count() == 3
	return snapshot.tree.downgrade()
}

fn retained_renderer_chunk() InlayChunk {
	mut imap, initial := new_inlay_map(buffer_snapshot(BufferData{ text: ''.to_owned() }))
	assert initial.version == 0
	snapshot, snapshot_edits := imap.splice(&[]InlayId{}, [text_inlay(InlayId{.repl_result, 1}, Anchor{}, ' captured '.to_owned())])
	assert snapshot_edits.len == 1
	highlights := Highlights{}
	mut chunks := snapshot.chunks(InlayRange{InlayOffset{}, snapshot.len()}, LanguageAwareStyling{}, &highlights)
	return chunks.next() or { panic('missing chunk') }
}

fn released_renderer() arc.Weak[RendererCapture] {
	chunk := retained_renderer_chunk()
	renderer := (chunk.renderer or { panic('missing renderer') }).clone()
	assert chunk.chunk.text == ' captured '
	assert renderer.render(Theme{}).text == 'captured'
	return renderer.capture.downgrade()
}

fn test_shared_snapshots_and_renderer_captures_drop_after_last_owner() {
	weak_tree := released_tree()
	assert weak_tree.upgrade() == none
	weak_renderer := released_renderer()
	assert weak_renderer.upgrade() == none
}

fn retained_point_cursor() InlayPointCursor {
	imap, snapshot := new_inlay_map(buffer_snapshot(BufferData{ text: 'persist\nnext'.to_owned() }))
	assert imap.current_inlays().len == 0
	return snapshot.inlay_point_cursor()
}

fn retained_chunks() InlayChunks {
	imap, snapshot := new_inlay_map(buffer_snapshot(BufferData{ text: 'retained'.to_owned() }))
	assert imap.current_inlays().len == 0
	highlights := Highlights{ text_highlights: [StyledSpan{ range: OffsetRange{0, 8}, style: Style{17} }] }
	return snapshot.chunks(InlayRange{InlayOffset{}, snapshot.len()}, LanguageAwareStyling{}, &highlights)
}

fn released_cursor() arc.Weak[TransformTree] {
	mut cursor := retained_point_cursor()
	assert cursor.map(Point{1, 2}, .left) == new_inlay_point(1, 2)
	return cursor.snapshot.tree.downgrade()
}

fn test_retained_iterators_remain_valid_after_source_scope_and_release_owners() {
	weak := released_cursor()
	assert weak.upgrade() == none
	mut chunks := retained_chunks()
	chunk := chunks.next() or { panic('retained chunk') }
	assert chunk.chunk.text == 'retained'
	assert chunk.chunk.style_layers == [Style{17}]
	assert chunks.next() == none
}
