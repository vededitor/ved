// vtest vflags: -ownership
module callhierarchy

import sync.arc

fn fixture_buffer() arc.Arc[Buffer] {
	return buffer(Buffer{ remote_id: 7, text: 'first line\nsecond line\nthird line\n'.repeat(2), files: [File{ full_path: 'project/src/main.rs'.to_owned(), absolute_path: '/home/person/project/src/main.rs'.to_owned(), local: true, visible_project: true }], language: 'Rust'.to_owned(), lsp_adapter: 'rust-lsp'.to_owned() })
}

fn fixture_item(name string, detail ?string) CallHierarchyItem {
	return CallHierarchyItem{ buffer: fixture_buffer(), name: name, detail: detail, selection_range: ByteRange{ start: 0, end: 5 }, kind: 12 }
}

fn fixture_prepare(request PrepareRequest) ![]CallHierarchyItem {
	assert request.position == 1
	return [CallHierarchyItem{ buffer: request.buffer.clone(), name: 'root'.to_owned(), selection_range: ByteRange{ start: 0, end: 5 } }]
}

fn fixture_fetch(request CallsRequest) ![]RawCall {
	if request.item.name == 'root' {
		return [
			RawCall{
				item:  fixture_item('child'.to_owned(), 'fn child(x: i32) -> bool')
				sites: [
					Location{ buffer: request.item.buffer.clone(), range: ByteRange{ start: 24, end: 28 } },
					Location{ buffer: request.item.buffer.clone(), range: ByteRange{ start: 12, end: 16 } },
				]
			},
			RawCall{ item: fixture_item('other'.to_owned(), none) },
		]
	}
	return [RawCall{ item: fixture_item('leaf'.to_owned(), none) }]
}

fn fixture_labels(request LabelsRequest) ![]LabelResult {
	assert request.language == 'Rust' && request.adapter == 'rust-lsp'
	mut labels := []LabelResult{}
	for symbol in request.symbols {
		labels << LabelResult{ labels: [CodeLabel{ text: symbol.name + '()', filter_range: ByteRange{ end: symbol.name.len }, runs: [SyntaxRun{ range: ByteRange{ end: symbol.name.len }, syntax_id: 'function'.to_owned() }] }] }
	}
	return labels
}

fn fixture_highlight(request HighlightRequest) ![]SyntaxRun {
	assert request.source.ends_with(' {}')
	return [SyntaxRun{ range: request.range, syntax_id: 'function'.to_owned() }]
}

fn fixture_shape(request ShapeRequest) !f64 {
	assert request.byte_len == request.text.len
	assert request.color == 'hsla_default'
	return f64(request.text.runes().len) * request.font_size * 0.5
}

fn fixture_width(request WidthRequest) !f64 {
	return if request.configured_kind == 'pixels' {
		request.configured_value
	} else {
		request.base_pixels
	}
}

fn fixture_search(request SearchRequest) ![]StringMatch {
	assert request.smart_case && request.use_positions && request.limit == 100 && !request.cancelled
	mut result := []StringMatch{}
	for candidate in request.candidates {
		if start := candidate.text.index(request.query) {
			result << StringMatch{ candidate_id: candidate.id, positions: [start], string: candidate.text.clone(), score: 1 }
		}
	}
	return result
}

fn fixture_open(request OpenRequest) ! {
	assert request.focus && request.activate && request.allow_preview && request.navigation && request.center_autoscroll
}

fn fixture_backend() arc.Arc[Backend] {
	return backend(Backend{ prepare: fixture_prepare, fetch: fixture_fetch, labels: fixture_labels, highlight: fixture_highlight, search: fixture_search, shape: fixture_shape, modal_width: fixture_width, open_target: fixture_open })
}

fn fixture_runtime() Runtime {
	return Runtime{ anchors: [EditorAnchor{ buffer: fixture_buffer(), offset: 1 }], editor_buffer_id: 7, scroll: ScrollPosition{ x: 3, y: 9 }, home: '/home/person'.to_owned() }
}

fn test_unicode_boundaries_and_multiline_signatures() {
	text := 'fn compute(\n    first: i32,\n    second: i32,\n) -> bool,\n'
	assert collapse_whitespace(&text) == 'fn compute(first: i32, second: i32) -> bool'
	unicode_space := '\u2003fn\u00a0name\u2003'
	assert collapse_whitespace(&unicode_space) == 'fn name'
	carriage := 'a\rb'
	assert collapse_whitespace(&carriage) == 'a b'
	name := 'run'
	candidates := 'runner _run αrun runβ run()'
	assert find_symbol_name(&candidates, &name)? == candidates.len - 5
	assert is_word(`א`) && is_word(`٣`) && is_word(`\u0345`) && !is_word(`-`)
	assert is_word(`_`)
	// Both codepoints are Alphabetic in the pinned Rust Unicode 18 table and
	// were missed by the former installed PCRE2 Unicode 16 classifier.
	for character in [rune(0x16ea0), rune(0x3d000)] {
		assert is_word(character)
		newer_candidates := '${character}run run${character} run()'
		assert find_symbol_name(&newer_candidates, &name)? == newer_candidates.len - 5
		indented := '${character}\n    next'
		assert collapse_whitespace(&indented) == '${character} next'
	}
	assert !is_word(rune(0x10ffff)) && !is_word(rune(-1))
	bad := CodeLabel{ text: 'α(x)', filter_range: ByteRange{ end: 1 } }
	assert detail_from_label_suffix(&bad) == none
	good := CodeLabel{ text: 'α(x)', filter_range: ByteRange{ end: 2 } }
	assert detail_from_label_suffix(&good)? == '(x)'
	matches := StringMatch{ positions: [0, 2, 3], string: 'αbc' }
	assert match_ranges(&matches) == [ByteRange{ start: 0, end: 4 }]
}

fn test_fetch_sort_sites_labels_and_display() {
	owner := fixture_backend()
	root := fixture_item('root'.to_owned(), none)
	mut runtime := fixture_runtime()
	calls := fetch_calls(&root, &owner, .incoming, mut runtime)
	assert calls.len == 2
	assert calls[0].item.name == 'other' && calls[0].site_count == 1
	assert calls[0].target.range == calls[0].item.selection_range
	assert calls[1].target.range.start == 12 && calls[1].site_count == 2
	assert calls[1].display.path? == 'project/src/main.rs:2 (2 calls)'
	assert calls[1].display.detail? == '(x: i32) -> bool'
	assert calls[1].display.full_signature == 'child (x: i32) -> bool'
	assert calls[1].labels.len == 1 && calls[1].label_includes_detail
	assert calls[0].display.label_text? == 'other()'
	assert runtime.errors.len == 0
	local := Buffer{ files: [File{ local: true, absolute_path: '/home/person/outside.rs' }] }
	assert call_display_path(&local, &runtime)? == '~/outside.rs'
	other_home := Buffer{ files: [File{ local: true, absolute_path: '/home/person2/outside.rs' }] }
	assert call_display_path(&other_home, &runtime)? == '/home/person2/outside.rs'
}

fn test_navigation_preview_restore_and_confirm() {
	mut runtime := fixture_runtime()
	mut view := new_view(fixture_backend(), .incoming, mut runtime) or { panic(err) }
	assert view.delegate.state == .loaded && view.delegate.match_count() == 2
	view.delegate.set_selected_index(1, mut runtime)
	assert runtime.row_highlights == [ByteRange{ start: 12, end: 16 }]
	assert runtime.preview_autoscroll && runtime.autoscroll_center
	assert view.delegate.expand_selected(mut runtime)
	assert view.delegate.root_items[0].name == 'child' && view.delegate.root_stack.len == 1
	assert view.delegate.collapse_to_parent(mut runtime)
	assert view.delegate.root_items[0].name == 'root' && view.delegate.selected_call()?.item.name == 'child'
	runtime.scroll = ScrollPosition{ x: 100, y: 200 }
	assert view.on_before_dismiss(mut runtime)
	assert runtime.scroll == ScrollPosition{ x: 3, y: 9 } && runtime.row_highlights.len == 0
	runtime.scroll = ScrollPosition{ x: 30, y: 90 }
	view.delegate.confirm(true, mut runtime)
	assert runtime.open_requests.len == 1 && runtime.open_requests[0].secondary
	assert runtime.open_requests[0].position == Point{ row: 1, column: 1 }
	assert runtime.scroll == ScrollPosition{ x: 30, y: 90 } && runtime.dismiss_events == 1
}

fn test_mode_actions_registration_retry_and_liveness() {
	mut runtime := Runtime{ settings: CallHierarchySettings{ modal_width_kind: 'pixels', modal_max_width: 400 } }
	init(mut runtime)
	register(mut runtime)
	assert runtime.observing_editors && runtime.registrations == ['ShowIncomingCalls',
		'ShowOutgoingCalls']
	mut view := new_view(fixture_backend(), .incoming, mut runtime) or { panic(err) }
	assert view.delegate.state == .no_symbol && view.width_rems == 25
	assert view.delegate.no_matches_text() == 'No callable symbol under the cursor'
	runtime.anchors = [EditorAnchor{ buffer: fixture_buffer(), offset: 1 }]
	view.language_server_work_end(mut runtime)
	assert view.delegate.root_items.len == 0
	view.retry_empty_hierarchy(true, mut runtime)
	assert view.delegate.root_items.len == 1
	assert view.delegate.placeholder_text() == 'Search calls to `root`...'
	view.set_mode(.outgoing, mut runtime)
	assert view.delegate.placeholder_text() == 'Search calls from `root`...'
	view.set_mode(.outgoing, mut runtime)
	assert runtime.dismiss_events == 1
	runtime.editor_singleton = false
	view.delegate.set_selected_index(0, mut runtime)
	assert runtime.row_highlights.len == 0
	view.delegate.set_selected_index(999, mut runtime)
	assert view.delegate.selected_call() == none
}

fn test_search_tooltip_measurement_and_highlights() {
	mut runtime := fixture_runtime()
	runtime.settings = CallHierarchySettings{ modal_width_kind: 'pixels', modal_max_width: 80 }
	mut view := new_view(fixture_backend(), .incoming, mut runtime) or { panic(err) }
	assert view.delegate.calls[0].display.needs_tooltip
	assert view.delegate.calls[1].display.label_text? == 'fn child(x: i32) -> bool'
	view.delegate.update_matches('child'.to_owned(), mut runtime) or { panic(err) }
	assert view.delegate.match_count() == 1
	rendered := view.delegate.render_match(0, true, &runtime) or { panic('missing item') }
	assert rendered.node.selected && rendered.tooltips.len == 1
	assert rendered.tooltips[0].render_tooltip(&runtime).properties['max_width'] == '80.0'
	rendered_name := &rendered.node.children[0].children[0].texts[0]
	assert rendered_name.highlights.last().range == ByteRange{ start: 3, end: 4 }
	assert rendered_name.highlights.last().alpha == 0.3
	assert view.delegate.render_footer()?.children.len == 2
	notifications := runtime.notifications
	view.delegate.update_matches(''.to_owned(), mut runtime) or { panic(err) }
	assert view.delegate.match_count() == 2 && runtime.notifications == notifications
	assert view.render_view().properties['key_context'] == 'CallHierarchyPicker'
}

fn test_missing_services_and_owned_sharing() {
	mut runtime := fixture_runtime()
	mut delegate := new_delegate(backend(Backend{}), .incoming, runtime.scroll, 'focus'.to_owned())
	delegate.fetch_root(mut runtime)
	assert runtime.errors[0].contains('prepare_call_hierarchy adapter unavailable')
	assert runtime.workspace_errors.len == 1 && runtime.dismiss_events == 1
	runtime.workspace_alive = false
	assert toggle_call_hierarchy(fixture_backend(), .incoming, mut runtime) or { panic(err) }.len == 0
	owner := fixture_backend()
	first := fixture_item('heap'.repeat(2), none)
	second := first.clone()
	assert *first.buffer_text() == *second.buffer_text()
	if _ := new_view(backend(Backend{}), .incoming, mut runtime) {
		assert false
	}
	query := 'anything'.to_owned()
	if _ := delegate.update_matches(query, mut runtime) {
		assert false
	}
	assert owner.get().prepare == fixture_prepare
}
