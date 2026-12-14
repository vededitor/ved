// SPDX-License-Identifier: GPL-3.0-or-later
module markdownview

import encoding.utf8

// Test-only fixture adapter. This geometry is deliberately explicit and never used
// as a production font shaper or parser. Native callbacks assert supplied identities.
fn fixture_x(_ u64, index int) f64 { return f64(index) * 10 }

fn fixture_hit(id u64, p Point) IndexHit {
	assert id > 0
	return IndexHit{ index: int(maxf(0, p.x) / 10), exact: p.x >= 0 && p.x <= 200 }
}

fn fixture_caret(id u64, index int) ?Point {
	assert id > 0
	return Point{f64(index) * 10, f64(id - 1) * 20}
}

fn fixture_layout(_ Node, requests []LineRequest) !LayoutOutput {
	mut lines := []NativeTextLayout{}
	for i, r in requests {
		lines << NativeTextLayout{ native_id: u64(i + 1), hit_test: fixture_hit, caret_position: fixture_caret, text: r.text.clone(), bounds: Bounds{ origin: Point{0, f64(i) * 20}, size: Size{f64(r.text.len) * 10, 20} }, line_height: 20, line_layouts: [WrappedLineLayout{ len: r.text.len, width: f64(r.text.len) * 10, height: 20, index_x: fixture_x }] }
	}
	return LayoutOutput{ layout_id: 99, lines: lines }
}

fn fixture_prepaint(request PrepaintRequest) !PrepaintOutput {
	mut lines := []PrepaintLine{}
	for layout in request.lines {
		lines << PrepaintLine{ layout: layout.clone(), bounds: layout.bounds, content_mask: request.content_mask }
	}
	return PrepaintOutput{ hitbox: Hitbox{ id: 71, bounds: request.bounds, hovered: request.hovered }, lines: lines }
}

fn fixture_classifier(lang Language, c rune) !int {
	if utf8.is_space(c) { return 0 }
	if utf8.is_letter(c) || utf8.is_number(c) || c == `_` || lang.word_characters.contains(c.str()) {
		return 2
	}
	return 1
}

fn fixture_highlight(_ Language, text string) !ResolvedHighlights {
	if text.len == 0 { return ResolvedHighlights{} }
	return ResolvedHighlights{ sources: [u64(7)], runs: [HighlightRun{ range: SourceRange{0, text.len}, highlight_id: 4 }] }
}

fn fixture_em(_ TextStyle, _ f64) !f64 { return 10 }

fn fixture_callback(call CallbackInvocation) !CallbackResult {
	match call.kind {
		'code_span_link' {
			assert call.text == 'cmd'
			return CallbackResult{ text: 'zed://command' }
		}
		'link_style' {
			return CallbackResult{ style: TextStyleRefinement{ color: Color{ a: 0.4 } } }
		}
		'source_click' { return CallbackResult{ blocked: call.id == 77 } }
		'url_click' {
			assert call.text == 'zed://command' || call.text == 'https://host'
			return CallbackResult{}
		}
		'url_hover' { return CallbackResult{} }
		'checkbox_toggle' {
			assert call.checked
			return CallbackResult{}
		}
		'image_resolver' {
			return CallbackResult{ image: ImageSource{ kind: 'url', resource: call.text.clone() } }
		}
		'render_mermaid_diagram' {
			return CallbackResult{ node: Node{ kind: .mermaid, text: 'actual adapter node' } }
		}
		'render_html_block' {
			return CallbackResult{ rendered_content: ExternalRenderedContent{ node: Node{ kind: .html } } }
		}
		else { return error('unexpected callback ${call.kind}') }
	}
}

fn fixture_rebalance(request SelectionRequest) !string {
	return '<balanced>' + source_slice(request.source, request.selection)! + '</balanced>'
}

fn fixture_runtime() MarkdownRuntime {
	return new_runtime(NativeAdapters{ layout: fixture_layout, prepaint: fixture_prepaint, classify: fixture_classifier, highlight: fixture_highlight, em_width: fixture_em, callback: fixture_callback, rebalance: fixture_rebalance }, ThemeSnapshot{})
}

fn paragraph_events(len int) []MarkdownEvent {
	return [MarkdownEvent{ kind: .root_start, range: SourceRange{0, len} },
		MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .paragraph }, range: SourceRange{0, len} },
		MarkdownEvent{ kind: .text, range: SourceRange{0, len} },
		MarkdownEvent{ kind: .end, tag: MarkdownTag{ kind: .paragraph }, range: SourceRange{0, len} },
		MarkdownEvent{ kind: .root_end, range: SourceRange{0, len} }]
}

fn complete_paragraph(mut rt MarkdownRuntime, request AdapterRequest) {
	rt.complete_parse(request.task_id, request.id, ParserOutput{ events: paragraph_events(request.source.len), root_block_starts: [0] }) or { panic(err) }
}

fn fixture_line(text string, mappings []SourceMapping, source_end int) RenderedLine {
	return RenderedLine{ layout: NativeTextLayout{ native_id: 1, hit_test: fixture_hit, caret_position: fixture_caret, text: text.clone(), bounds: Bounds{ size: Size{f64(text.len) * 10, 20} }, line_height: 20, line_layouts: [WrappedLineLayout{ len: text.len, width: f64(text.len) * 10, height: 20, index_x: fixture_x }] }, source_mappings: mappings, source_end: source_end }
}

fn node_ids(node Node) []string {
	mut out := [node.id.clone()]
	for c in node.children { out << node_ids(c) }
	return out
}

fn find_node(node Node, kind NodeKind) ?Node {
	if node.kind == kind { return node.clone() }
	for c in node.children { if n := find_node(c, kind) { return n } }
	return none
}

fn test_escape_unicode_whitespace_and_exact_output_lengths() {
	assert markdown_escape('hello world') == 'hello world'
	assert markdown_escape(' \t hello') == '\u00a0'.repeat(6) + 'hello'
	assert markdown_escape('  a\n\tb|c') == '\u00a0\u00a0a\n\n' + '\u00a0'.repeat(4) + 'b\\|c'
	assert markdown_escape('Привет, *мир*') == 'Привет\\, \\*мир\\*'
	for text in ['', 'plain', 'a\nb', '\t emoji 😀 *ok*', 'العربيّة [link]'] {
		mut escaper := markdown_escaper_new()
		mut length := 0
		for c in text.runes() { length += escaper.next(c).output_len(c) }
		assert length == markdown_escape(text.clone()).len
	}
}

fn test_deferred_parse_coalescing_stale_cancellation_and_heading_precedence() {
	mut rt := fixture_runtime()
	md := markdown_new_deferred('old', none, mut rt)
	md.append(' text', mut rt) or { panic(err) }
	md.scroll_to_heading_when_parsed('goal', mut rt) or { panic(err) }
	md.request_autoscroll_to_source_index(4, mut rt) or { panic(err) }
	assert rt.requests.len == 0
	assert !md.is_parsing(&rt)
	md.ensure_parsed(mut rt) or { panic(err) }
	first := rt.take_requests()[0].clone()
	assert first.source == 'old text'
	md.append('!', mut rt) or { panic(err) }
	complete_paragraph(mut rt, first)
	second := rt.take_requests()[0].clone()
	assert second.source == 'old text!'
	assert md.is_parsing(&rt)
	rt.complete_parse(second.task_id, second.id, ParserOutput{
		events:            paragraph_events(9)
		root_block_starts: [0]
		heading_slugs:     {
			'goal': 3
		}
	}) or { panic(err) }
	state := rt.state(md) or { panic(err) }
	assert state.autoscroll_request == ?int(3)
	assert state.pending_autoscroll == none
	assert state.pending_heading_scroll == none
	for _ in 0 .. 2 {
		assert md.scroll_to_heading('goal', mut rt) == ?int(3)
	}
	md.replace('replacement', mut rt) or { panic(err) }
	cancelled := rt.take_requests()[0].clone()
	md.reset('new', mut rt) or { panic(err) }
	rt.complete_parse(cancelled.task_id, cancelled.id, ParserOutput{}) or {
		assert err.msg().contains('cancelled')
		return
	}
	assert false
}

fn test_language_resolution_waits_retries_full_name_and_preserves_original_key() {
	mut rt := fixture_runtime()
	md := markdown_new('abcdef', u64(9), 'fallback', mut rt)
	request := rt.take_requests()[0].clone()
	rt.complete_parse(request.task_id, request.id, ParserOutput{ language_names: ['Rust extra'], language_paths: ['file.rs'], has_untagged_code_block: true }) or { panic(err) }
	names := rt.take_requests()
	assert names.len == 1
	assert names[0].name == 'Rust extra'
	assert md.is_parsing(&rt)
	rt.complete_language(request.task_id, names[0].id, none, 'missing full name') or { panic(err) }
	retry := rt.take_requests()[0].clone()
	assert retry.name == 'Rust'
	rt.complete_language(request.task_id, retry.id, Language{ id: 1, name: 'Rust' }, none) or { panic(err) }
	path := rt.take_requests()[0].clone()
	assert path.kind == .language_path
	assert path.name == 'file.rs'
	rt.complete_language(request.task_id, path.id, Language{ id: 2, name: 'Rust file' }, none) or { panic(err) }
	fallback := rt.take_requests()[0].clone()
	assert fallback.kind == .language_fallback
	rt.complete_language(request.task_id, fallback.id, Language{ id: 3, name: 'fallback' }, none) or { panic(err) }
	assert !md.is_parsing(&rt)
	for _ in 0 .. 2 {
		state := rt.state(md) or { panic(err) }
		assert state.parsed_markdown.languages_by_name['Rust extra'].id == 1
		assert state.parsed_markdown.languages_by_path['file.rs'].id == 2
		assert state.parsed_markdown.fallback_code_block_language or { panic('fallback') }.id == 3
	}
}

fn test_highlight_splitting_and_mermaid_exclusion() {
	mut rt := fixture_runtime()
	parsed := ParsedMarkdown{
		source_text:       'abcdef'
		event_stream:      [
			MarkdownEvent{ kind: .start, range: SourceRange{0, 6}, tag: MarkdownTag{ kind: .code_block, code_kind: CodeBlockKind{ kind: .fenced_lang, name: 'V' } } },
			MarkdownEvent{ kind: .text, range: SourceRange{0, 2} },
			MarkdownEvent{ kind: .substituted_text, range: SourceRange{2, 6}, text: 'cdef' },
			MarkdownEvent{ kind: .end, tag: MarkdownTag{ kind: .code_block }, range: SourceRange{0, 6} },
		]
		languages_by_name: {
			'V': Language{ id: 1 }
		}
	}
	result := compute_code_block_highlights(parsed.clone(), rt.adapters) or { panic(err) }
	assert result[1].runs == [HighlightRun{ range: SourceRange{0, 2}, highlight_id: 4 }]
	assert result[2].runs == [HighlightRun{ range: SourceRange{0, 4}, highlight_id: 4 }]
	mut mermaid := parsed.clone()
	mermaid.mermaid_diagrams[0] = MermaidDiagram{ contents: 'a->b' }
	assert (compute_code_block_highlights(mermaid, rt.adapters) or { panic(err) }).len == 0
}

fn test_non_rendered_nested_image_and_reference_spans_remain_disjoint() {
	p := ParsedMarkdown{
		source_text:           '[a![alt](img)b](target) ref'
		event_stream:          [
			MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .link }, range: SourceRange{0, 23} },
			MarkdownEvent{ kind: .text, range: SourceRange{1, 2} },
			MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .image }, range: SourceRange{2, 13} },
			MarkdownEvent{ kind: .text, range: SourceRange{4, 7} },
			MarkdownEvent{ kind: .end, tag: MarkdownTag{ kind: .image }, range: SourceRange{2, 13} },
			MarkdownEvent{ kind: .text, range: SourceRange{13, 14} },
			MarkdownEvent{ kind: .end, tag: MarkdownTag{ kind: .link }, range: SourceRange{0, 23} },
		]
		link_definition_spans: [SourceRange{22, 25}]
	}
	assert p.non_rendered_source_ranges() == [SourceRange{0, 1}, SourceRange{2, 13},
		SourceRange{14, 25}]
	assert ParsedMarkdown{ root_starts: [4, 10, 20] }.root_block_for_source_index(1) == ?int(0)
	assert ParsedMarkdown{ root_starts: [4, 10, 20] }.root_block_for_source_index(10) == ?int(1)
}

fn test_escaped_substitution_mapping_and_hidden_delimiter_selection() {
	mut b := markdown_element_builder_new(StyleRefinement{}, TextStyle{}, map[int]TextStyleRefinement{}, MarkdownHighlights{}, 0)
	b.push_text('——', SourceRange{0, 3}, NativeAdapters{}) or { panic(err) }
	assert b.pending_line.source_mappings == [SourceMapping{0, 0}, SourceMapping{3, 1}]
	assert b.source_range_for_rendered(SourceRange{3, 6}) == ?SourceRange(SourceRange{1, 4})
	line := fixture_line('one cmd two', [SourceMapping{0, 0}, SourceMapping{4, 5}, SourceMapping{7, 9}], 13)
	assert line.rendered_index_for_source_index(4) == 4
	assert line.source_index_for_exclusive_rendered_end(7) == 8
	text := RenderedText{ lines: [line] }
	rt := fixture_runtime()
	assert text.surrounding_word_range(6, rt.adapters) or { panic(err) } == SourceRange{5, 8}
}

fn test_utf16_surrogates_rendered_text_and_live_clipping_cell() {
	mut rt := fixture_runtime()
	line := fixture_line('A😀B', [SourceMapping{0, 2}], 8)
	mut text := RenderedText{ lines: [line] }
	text.lines[0].visible_bounds_cell = 88
	copy := text.clone()
	rt.visible_bounds[88] = Bounds{ origin: Point{10, 0}, size: Size{10, 20} }
	assert copy.source_index_for_visible_position(Point{0, 0}, &rt) == none
	assert copy.source_index_for_visible_position(Point{10, 0}, &rt) == ?int(3)
	result := text.text_for_utf16_range(SourceRange{2, 3})
	assert result.text == '😀'
	assert result.adjusted_range == ?SourceRange(SourceRange{1, 3})
	assert text.source_index_for_utf16_index(2) == 3
	assert text.source_index_for_utf16_index(3) == 7
	mut handler := markdown_input_handler_new(markdown_new_deferred('**A😀B', none, mut rt), text.clone(), mut rt) or { panic(err) }
	assert !handler.accepts_text_input()
	assert handler.marked_text_range() == none
	assert handler.character_index_for_point(Point{0, 0}, &rt) == none
	handler.release(mut rt)
}

fn test_search_highlights_paint_order_and_code_chip_outset() {
	red := Color{ h: 0.1, a: 1 }
	green := Color{ h: 0.4, a: 1 }
	blue := Color{ h: 0.7, a: 1 }
	mut highlights := MarkdownHighlights{ search_highlights: [SourceRange{0, 2}, SourceRange{2, 4}], active_search_highlight: 1, search_match_color: red, active_search_match_color: green, selection: ColoredRange{ range: SourceRange{1, 3}, color: blue } }
	ranges := highlights.highlights_for_line(SourceRange{1, 4})
	assert ranges == [ColoredRange{ range: SourceRange{1, 2}, color: red },
		ColoredRange{ range: SourceRange{2, 4}, color: green },
		ColoredRange{ range: SourceRange{1, 3}, color: blue }]
	mut line := fixture_line('abcd', [SourceMapping{}], 4)
	line.highlights = ranges
	line.code_chips = [ColoredRange{ range: SourceRange{1, 3}, color: red }]
	mut rt := fixture_runtime()
	RenderedLineElement{ line_index: 0 }.paint(RenderedText{ lines: [line] }, mut rt) or { panic(err) }
	assert rt.effects[0].kind == .paint_quad
	assert rt.effects[0].bounds == Bounds{ origin: Point{9, 2}, size: Size{22, 16} }
	assert rt.effects[1].kind == .text_background
	assert rt.effects.last().kind == .text_foreground
	assert rt.effects.filter(it.kind == .paint_quad).len == 4
}

fn test_table_headers_task_markers_and_checkbox_source_mapping() {
	mut table := TableState{}
	assert table.current_cell_alignment() == none
	table.start([.left, .right])
	table.start_head()
	assert table.current_cell_alignment() == ?Alignment(.center)
	table.end_head()
	table.start_cell()
	assert table.in_cell
	table.end_cell()
	assert table.current_cell_alignment() == ?Alignment(.right)
	table.end()
	assert !table.in_cell
	marker := task_list_marker_for_item([
		MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .item } },
		MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .paragraph } },
		MarkdownEvent{ kind: .task_list_marker, range: SourceRange{2, 5}, checked: true },
	], 0) or { panic('marker') }
	assert marker.checked
	assert marker.range == SourceRange{2, 5}
	mut b := markdown_element_builder_new(StyleRefinement{}, TextStyle{}, map[int]TextStyleRefinement{}, MarkdownHighlights{}, 0)
	b.push_text(' ', SourceRange{3, 4}, NativeAdapters{}) or { panic(err) }
	b.push_text('[', SourceRange{4, 5}, NativeAdapters{}) or { panic(err) }
	b.push_text(' ]', SourceRange{5, 7}, NativeAdapters{}) or { panic(err) }
	b.replace_pending_checkbox(5, Markdown{}) or { panic(err) }
	assert b.pending_line.text == ''
	mut rendered := b.build() or { panic(err) }
	checkbox := find_node(rendered.element, .checkbox) or { panic('checkbox') }
	assert checkbox.actions[0].source_range == SourceRange{4, 7}
	assert checkbox.actions[0].checked
}

fn test_layout_links_code_chips_and_action_ownership() {
	mut rt := fixture_runtime()
	md := markdown_new('`cmd`', none, none, mut rt)
	request := rt.take_requests()[0].clone()
	rt.complete_parse(request.task_id, request.id, ParserOutput{
		events: [
			MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .paragraph }, range: SourceRange{0, 5} },
			MarkdownEvent{ kind: .code, range: SourceRange{1, 4} },
			MarkdownEvent{ kind: .end, tag: MarkdownTag{ kind: .paragraph }, range: SourceRange{0, 5} },
		]
	}) or { panic(err) }
	mut e := markdown_element_new(md, MarkdownStyle{ inline_code: TextStyleRefinement{ background_color: Color{ a: 0.2 } } }, mut rt) or { panic(err) }
	e.on_code_span_link(1)
	e.on_url_click(2)
	mut frame := e.request_layout(mut rt) or { panic(err) }
	assert frame.text.text_for_range(SourceRange{0, 5}) == 'cmd'
	assert frame.text.links[0].destination_url == 'zed://command'
	assert frame.text.lines[0].code_chips[0].range == SourceRange{0, 3}
	hitbox := e.prepaint(Bounds{ size: Size{100, 20} }, Bounds{ size: Size{100, 20} }, true, mut frame, mut rt) or { panic(err) }
	e.paint(mut frame, hitbox, Point{10, 5}, mut rt) or { panic(err) }
	md_refs := rt.state(md) or { panic(err) }
	assert md_refs.strong_count == 4
	rt.release(md)
	e.release(mut rt)
	assert (rt.state(md) or { panic(err) }).strong_count == 2
	listener := rt.mouse_handlers.last().id
	rt.dispatch_mouse(listener, MouseEvent{ kind: .down, phase: .bubble, position: Point{10, 5}, hitbox_hovered: true }) or { panic(err) }
	rt.dispatch_mouse(listener, MouseEvent{ kind: .up, phase: .bubble, position: Point{10, 5} }) or { panic(err) }
	frame.release(mut rt)
	rt.state(md) or {
		assert err.msg().contains('released')
		return
	}
	assert false
}

fn test_source_click_block_and_character_drag_primary_selection() {
	mut rt := fixture_runtime()
	rt.primary_selection_platform = true
	md := markdown_new_deferred('abcd', none, mut rt)
	text := RenderedText{ lines: [fixture_line('abcd', [SourceMapping{}], 4)] }
	blocked := MouseListener{ id: 1, markdown: md, rendered_text: text.clone(), source_click: 77 }
	blocked.handle(MouseEvent{ kind: .down, phase: .bubble, position: Point{10, 5}, hitbox_hovered: true }, mut rt) or { panic(err) }
	assert !(rt.state(md) or { panic(err) }).selection.pending
	listener := MouseListener{ id: 2, markdown: md, rendered_text: text.clone() }
	listener.handle(MouseEvent{ kind: .down, phase: .bubble, position: Point{10, 5}, hitbox_hovered: true }, mut rt) or { panic(err) }
	listener.handle(MouseEvent{ kind: .move, phase: .bubble, position: Point{30, 5} }, mut rt) or { panic(err) }
	listener.handle(MouseEvent{ kind: .up, phase: .capture, position: Point{30, 5} }, mut rt) or { panic(err) }
	s := rt.state(md) or { panic(err) }
	assert s.selection.start == 1 && s.selection.end == 3 && !s.selection.pending
	assert rt.effects.filter(it.kind == .primary_clipboard).last().text == 'bc'
}

fn test_mermaid_fit_zoom_debounce_stale_raster_and_weak_timer() {
	mut rt := fixture_runtime()
	md := markdown_new_deferred('diagram', none, mut rt)
	mut s := rt.state(md) or { panic(err) }
	s.parsed_markdown.mermaid_diagrams[0] = MermaidDiagram{ contents: 'a->b', content_range: SourceRange{0, 7} }
	s.mermaid_state['a->b'] = MermaidRaster{ contents: 'a->b', natural_size: Size{400, 200} }
	rt.states[md.id] = s
	handle := md.mermaid_scroll_handle(0, mut rt) or { panic(err) }
	rt.update_scroll(handle, ScrollState{ bounds: Bounds{ size: Size{200, 100} } }) or { panic(err) }
	md.set_mermaid_zoom_level(0, 0.1, mut rt) or { panic(err) }
	assert md.mermaid_zoom_level(0, &rt) == 0.5
	md.set_mermaid_zoom_level(0, 0.2, mut rt) or { panic(err) }
	rt.advance_time(299) or { panic(err) }
	assert rt.requests.len == 0
	rt.advance_time(300) or { panic(err) }
	assert rt.requests.len == 1
	assert rt.requests[0].zoom == 0.5
	request := rt.take_requests()[0].clone()
	rt.complete_mermaid(md, 'a->b', request.generation + 1, Size{1, 1}, none, none) or { panic(err) }
	assert md.has_pending_render(&rt)
	rt.complete_mermaid(md, 'a->b', request.generation, Size{400, 200}, ImageSource{ kind: 'raster' }, none) or { panic(err) }
	rt.update_scroll(handle, ScrollState{ bounds: Bounds{ size: Size{100, 100} } }) or { panic(err) }
	assert md.effective_mermaid_zoom_level(0, mut rt) or { panic(err) } == 0.25
	md.set_mermaid_zoom_level(0, 1, mut rt) or { panic(err) }
	rt.release(md)
	rt.advance_time(1000) or { panic(err) }
	assert rt.requests.len == 0
}

fn test_snapshot_clones_do_not_move_live_state_and_strict_data_images() {
	mut rt := fixture_runtime()
	md := markdown_new('![a](data:image/png;base64,YWJj)', none, none, mut rt)
	request := rt.take_requests()[0].clone()
	rt.complete_parse(request.task_id, request.id, ParserOutput{
		events: [
			MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .image, destination: 'data:image/png;base64,YWJj' }, range: SourceRange{0, 32} },
			MarkdownEvent{ kind: .end, tag: MarkdownTag{ kind: .image }, range: SourceRange{0, 32} },
		]
	}) or { panic(err) }
	for _ in 0 .. 2 {
		state := rt.state(md) or { panic(err) }
		assert state.images_by_source_offset[0].bytes == [u8(97), 98, 99]
		assert state.source.len == 32
	}
	assert decode_base64_strict('YQ==') or { panic('base64') } == [u8(97)]
	assert decode_base64_strict('YR==') == none
	assert decode_base64_strict('Y===') == none
	assert decode_base64_strict('YQ= ') == none
}

fn test_unavailable_adapters_never_report_success() {
	mut rt := new_runtime(NativeAdapters{}, ThemeSnapshot{})
	md := markdown_new('hello', none, none, mut rt)
	assert md.is_parsing(&rt)
	assert rt.requests.len == 1
	request := rt.take_requests()[0].clone()
	complete_paragraph(mut rt, request)
	mut e := markdown_element_new(md, MarkdownStyle{}, mut rt) or { panic(err) }
	e.request_layout(mut rt) or {
		assert err.msg().contains('layout adapter')
		return
	}
	assert false
}

fn test_completed_cancelled_and_failed_tasks_drop_captures() {
	mut rt := fixture_runtime()
	md := markdown_new('old', none, none, mut rt)
	request := rt.take_requests()[0].clone()
	complete_paragraph(mut rt, request)
	assert rt.tasks.len == 0
	md.replace('pending', mut rt) or { panic(err) }
	assert rt.tasks.len == 1
	md.reset('', mut rt) or { panic(err) }
	assert rt.tasks.len == 0
	assert rt.requests.len == 0
	md.replace('failure', mut rt) or { panic(err) }
	failed := rt.take_requests()[0].clone()
	rt.fail_parse(failed.task_id, failed.id, 'parser unavailable') or { panic(err) }
	assert rt.tasks.len == 0
	assert !md.is_parsing(&rt)
	rt.release(md)
	assert rt.states.len == 0
	assert rt.tasks.len == 0
	assert rt.scrolls.len == 0
}

fn test_scroll_cells_are_retained_by_frames_then_released() {
	mut rt := fixture_runtime()
	source := '```\nabc\n```'
	md := markdown_new(source.clone(), none, none, mut rt)
	request := rt.take_requests()[0].clone()
	rt.complete_parse(request.task_id, request.id, ParserOutput{
		events: [
			MarkdownEvent{ kind: .start, range: SourceRange{0, source.len}, tag: MarkdownTag{ kind: .code_block, code_kind: CodeBlockKind{ kind: .fenced } } },
			MarkdownEvent{ kind: .text, range: SourceRange{4, 8} },
			MarkdownEvent{ kind: .end, range: SourceRange{0, source.len}, tag: MarkdownTag{ kind: .code_block } },
		]
	}) or { panic(err) }
	mut e := markdown_element_new(md, MarkdownStyle{ code_block_overflow_x_scroll: true }, mut rt) or { panic(err) }
	mut frame := e.request_layout(mut rt) or { panic(err) }
	assert rt.scrolls.len == 1
	assert frame.retained_scrolls.len == 1
	handle := frame.retained_scrolls[0]
	md.clear_code_block_scroll_handles(mut rt) or { panic(err) }
	assert rt.scrolls.len == 1
	assert rt.scroll_refs[handle] == 1
	rt.release(md)
	e.release(mut rt)
	assert rt.states.len == 1
	frame.release(mut rt)
	assert rt.scrolls.len == 0
	assert rt.states.len == 0
	assert rt.visible_bounds.len == 0
	assert rt.image_bounds.len == 0
}

fn test_timers_release_capture_after_copy_and_cancelled_zoom() {
	mut rt := fixture_runtime()
	md := markdown_new_deferred('code', none, mut rt)
	rt.invoke_element_action(ElementAction{ kind: .copy_code, markdown: md, id: 4, text: 'code' }) or { panic(err) }
	assert rt.timers.len == 1
	rt.advance_time(2000) or { panic(err) }
	assert rt.timers.len == 0
	assert (rt.state(md) or { panic(err) }).copied_code_blocks.len == 0
	md.set_mermaid_zoom_level(0, 1, mut rt) or { panic(err) }
	md.set_mermaid_zoom_level(0, 2, mut rt) or { panic(err) }
	assert rt.timers.len == 1
	rt.release(md)
	assert rt.timers.len == 0
	assert rt.scrolls.len == 0
	assert rt.states.len == 0
}

fn test_context_menu_capture_is_snapshot_and_copy_consumes_only_markdown() {
	mut rt := fixture_runtime()
	md := markdown_new('abc', none, none, mut rt)
	request := rt.take_requests()[0].clone()
	complete_paragraph(mut rt, request)
	mut state := rt.state(md) or { panic(err) }
	state.selection = Selection{ start: 0, end: 2 }
	rt.states[md.id] = state
	text := RenderedText{ lines: [fixture_line('ABC', [SourceMapping{}], 3)] }
	md.capture_for_context_menu('https://host', text, mut rt) or { panic(err) }
	assert md.context_menu_selected_text(&rt) == ?string('AB')
	assert md.context_menu_selected_markdown(&rt) == ?string('<balanced>ab</balanced>')
	md.copy_as_markdown(mut rt) or { panic(err) }
	assert md.context_menu_selected_markdown(&rt) == none
	assert md.context_menu_selected_text(&rt) == ?string('AB')
	assert rt.effects.filter(it.kind == .clipboard).last().text == '<balanced>ab</balanced>'
}

fn test_preview_styles_preserve_font_sources_and_heading_sizes() {
	colors := ThemeColors{ text: Color{ a: 1 }, text_muted: Color{ a: 0.5 }, border_variant: Color{ a: 0.2 } }
	theme := ThemeSnapshot{ colors: colors, settings: ThemeSettings{ preview_font_family: 'Body', preview_code_font_family: 'Code', preview_font_size: 18, preview_heading_font_weight: 800 }, window_text_style: TextStyle{ font_size: Length{ value: 99 } } }
	preview := markdown_style_themed(.preview, theme)
	assert preview.base_text_style.font_family == 'Body'
	assert preview.base_text_style.font_size == Length{ value: 1, unit: .rem }
	assert !preview.rounded_images
	assert preview.paragraph_spacing == 16
	assert preview.table_cell_padding == Point{10, 4}
	assert preview.link.background_color == none
	h1 := heading_level_style(1, preview.heading_level_styles) or { panic('heading') }
	assert h1.font_size == ?Length(Length{ value: 1.75, unit: .rem })
	assert h1.font_weight == ?int(800)
	h6 := heading_level_style(6, preview.heading_level_styles) or { panic('heading') }
	assert h6.color == ?Color(colors.text_muted)
}

fn shifted_caret(id u64, index int) ?Point {
	assert id == 1
	return Point{f64(index) * 10, 80}
}

fn shifted_prepaint(request PrepaintRequest) !PrepaintOutput {
	assert request.focus_handle > 0 && request.view_id > 0 && request.frame_id > 0
	mut lines := []PrepaintLine{}
	for old in request.lines {
		layout := NativeTextLayout{ native_id: old.native_id, text: old.text.clone(), bounds: Bounds{ origin: Point{0, 80}, size: old.bounds.size }, line_height: 20, line_layouts: old.line_layouts.clone(), hit_test: fixture_hit, caret_position: shifted_caret }
		lines << PrepaintLine{ layout: layout, bounds: Bounds{ origin: Point{0, 80}, size: Size{30, 20} }, content_mask: request.content_mask }
	}
	return PrepaintOutput{ hitbox: Hitbox{ id: 100, bounds: request.bounds }, lines: lines }
}

fn test_prepaint_finishes_before_autoscroll_uses_actual_position() {
	mut rt := new_runtime(NativeAdapters{ layout: fixture_layout, prepaint: shifted_prepaint }, ThemeSnapshot{})
	md := markdown_new('abc', none, none, mut rt)
	request := rt.take_requests()[0].clone()
	complete_paragraph(mut rt, request)
	md.request_autoscroll_to_source_index(1, mut rt) or { panic(err) }
	handle := rt.new_scroll_handle()
	rt.update_scroll(handle, ScrollState{ bounds: Bounds{ size: Size{100, 100} }, offset: Point{0, -40}, max_offset: Point{0, 200} }) or { panic(err) }
	mut e := markdown_element_new(md, MarkdownStyle{}, mut rt) or { panic(err) }
	e.scroll_handle(handle, mut rt) or { panic(err) }
	mut frame := e.request_layout(mut rt) or { panic(err) }
	e.prepaint(Bounds{ size: Size{100, 100} }, Bounds{ size: Size{100, 100} }, false, mut frame, mut rt) or { panic(err) }
	assert (rt.scroll_state(handle) or { panic('scroll') }).offset.y == -100
	assert frame.text.lines[0].layout.bounds.origin.y == 80
	frame.release(mut rt)
	e.release(mut rt)
	rt.release(md)
	assert rt.scroll_refs[handle] == 1
	rt.release_scroll(handle)
	assert rt.scrolls.len == 0
}

fn aligned_hit(id u64, p Point) IndexHit {
	assert id == 44
	assert p == Point{13, 35}
	return IndexHit{ index: 1, exact: true }
}

fn aligned_caret(id u64, index int) ?Point {
	assert id == 44
	assert index == 2
	return Point{55, 40}
}

fn test_wrapped_alignment_uses_exact_native_callbacks_and_rows() {
	line := RenderedLine{ layout: NativeTextLayout{ native_id: 44, text: 'abcd', bounds: Bounds{ origin: Point{10, 30}, size: Size{100, 20} }, line_height: 10, line_layouts: [WrappedLineLayout{ len: 4, width: 40, height: 20, wrap_boundaries: [WrapBoundary{ index: 2, x: 20 }], index_x: fixture_x }], hit_test: aligned_hit, caret_position: aligned_caret }, source_mappings: [SourceMapping{ source_index: 10 }], source_end: 14, text_align: .center }
	assert line.source_index_for_position(Point{53, 35}) == IndexHit{ index: 11, exact: true }
	bounds := line.for_each_bounds_in_source_range(line.wrapped_line_segments(), SourceRange{10, 14})
	assert bounds == [Bounds{ origin: Point{50, 30}, size: Size{20, 10} },
		Bounds{ origin: Point{50, 40}, size: Size{20, 10} }]
	text := RenderedText{ lines: [line] }
	assert (text.position_for_source_index(12) or { panic('caret') }).position == Point{55, 40}
}

fn wrong_line_layout(_ Node, _ []LineRequest) !LayoutOutput {
	return LayoutOutput{ layout_id: 123 }
}

fn test_invalid_native_layout_is_released_before_returning_error() {
	mut rt := new_runtime(NativeAdapters{ layout: wrong_line_layout }, ThemeSnapshot{})
	md := markdown_new('abc', none, none, mut rt)
	request := rt.take_requests()[0].clone()
	complete_paragraph(mut rt, request)
	mut e := markdown_element_new(md, MarkdownStyle{}, mut rt) or { panic(err) }
	e.request_layout(mut rt) or {
		assert err.msg().contains('line count')
		assert rt.effects.filter(it.kind == .release_layout).last().id == 123
		e.release(mut rt)
		rt.release(md)
		assert rt.states.len == 0
		return
	}
	assert false
}

fn test_metadata_table_and_html_comment_start_dispatch() {
	mut rt := fixture_runtime()
	source := '---\nname: Zed\n---'
	md := markdown_new_with_options(source.clone(), none, none, MarkdownOptions{ render_metadata_blocks: true }, mut rt)
	request := rt.take_requests()[0].clone()
	rt.complete_parse(request.task_id, request.id, ParserOutput{
		events:          [
			MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .metadata_block }, range: SourceRange{0, source.len} },
			MarkdownEvent{ kind: .text, range: SourceRange{4, 14} },
			MarkdownEvent{ kind: .end, tag: MarkdownTag{ kind: .metadata_block }, range: SourceRange{0, source.len} },
		]
		metadata_blocks: {
			0: ParsedMetadataBlock{ content_range: SourceRange{4, 14}, rows: [MetadataRow{ key: SourceRange{4, 8}, value: SourceRange{10, 13} }] }
		}
	}) or { panic(err) }
	mut e := markdown_element_new(md, MarkdownStyle{}, mut rt) or { panic(err) }
	mut frame := e.request_layout(mut rt) or { panic(err) }
	assert frame.text.text_for_range(SourceRange{0, source.len}) == 'name\nZed'
	frame.release(mut rt)
	e.release(mut rt)
	rt.release(md)
	parsed := ParsedMarkdown{
		source_text:  '<!--x-->\n\nhello'
		event_stream: [
			MarkdownEvent{ kind: .root_start },
			MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .html_block }, range: SourceRange{0, 8} },
			MarkdownEvent{ kind: .html, range: SourceRange{0, 8} },
			MarkdownEvent{ kind: .end, tag: MarkdownTag{ kind: .html_block }, range: SourceRange{0, 8} },
			MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .paragraph }, range: SourceRange{10, 15} },
		]
	}
	assert parsed.first_rendered_block_start() == 10
}

fn test_invisible_mermaid_source_anchor_never_becomes_platform_hit_target() {
	mut rt := fixture_runtime()
	md := markdown_new_with_options('diagram', none, none, MarkdownOptions{ render_mermaid_diagrams: true }, mut rt)
	request := rt.take_requests()[0].clone()
	rt.complete_parse(request.task_id, request.id, ParserOutput{
		events:                      [
			MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .code_block }, range: SourceRange{0, 7} },
			MarkdownEvent{ kind: .text, range: SourceRange{0, 7} },
			MarkdownEvent{ kind: .end, tag: MarkdownTag{ kind: .code_block }, range: SourceRange{0, 7} },
		]
		mermaid_extraction_complete: true
		mermaid_diagrams:            {
			0: MermaidDiagram{ contents: 'diagram', content_range: SourceRange{0, 7} }
		}
	}) or { panic(err) }
	mut e := markdown_element_new(md, MarkdownStyle{}, mut rt) or { panic(err) }
	mut frame := e.request_layout(mut rt) or { panic(err) }
	assert frame.text.lines.len == 1
	assert frame.text.lines[0].invisible_anchor
	hitbox := e.prepaint(Bounds{ size: Size{200, 100} }, Bounds{ size: Size{200, 100} }, true, mut frame, mut rt) or { panic(err) }
	assert frame.text.source_index_for_visible_position(Point{10, 5}, &rt) == none
	e.paint(mut frame, hitbox, Point{10, 5}, mut rt) or { panic(err) }
	assert rt.effects.filter(it.kind == .text_background || it.kind == .text_foreground).len == 0
	frame.release(mut rt)
	e.release(mut rt)
	rt.release(md)
	assert rt.requests.len == 0
}

fn test_unicode_whitespace_checkbox_detection_and_invalid_base64_logging() {
	mut b := markdown_element_builder_new(StyleRefinement{}, TextStyle{}, map[int]TextStyleRefinement{}, MarkdownHighlights{}, 0)
	b.push_text('\u00a0[ ]\u2003', SourceRange{0, 8}, NativeAdapters{}) or { panic(err) }
	b.replace_pending_checkbox(7, Markdown{}) or { panic(err) }
	mut frame := b.build() or { panic(err) }
	checkbox := find_node(frame.element, .checkbox) or { panic('checkbox') }
	assert checkbox.actions[0].source_range == SourceRange{2, 5}
	mut rt := fixture_runtime()
	md := markdown_new('x', none, none, mut rt)
	request := rt.take_requests()[0].clone()
	rt.complete_parse(request.task_id, request.id, ParserOutput{ events: [MarkdownEvent{ kind: .start, tag: MarkdownTag{ kind: .image, destination: 'data:image/png;base64,YR==' }, range: SourceRange{0, 1} }] }) or { panic(err) }
	assert rt.effects.filter(it.kind == .log).len == 1
	assert (rt.state(md) or { panic(err) }).images_by_source_offset.len == 0
}
