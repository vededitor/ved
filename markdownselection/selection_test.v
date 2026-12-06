// vtest vflags: -ownership
module markdownselection

fn bold_events() []Event {
	return [Event{ range: Range{0, 13}, kind: .start, tag: .strong }, Event{ range: Range{2, 11} },
		Event{ range: Range{0, 13}, kind: .end, tag: .strong }]
}

fn test_rebalanced_partial_bold_and_delimiters() {
	s := '**bold text**'
	events := bold_events()
	starts := []int{}
	assert rebalanced_markdown_for_selection(&s, &events, &starts, Range{3, 9}) == '**old te**'
	assert rebalanced_markdown_for_selection(&s, &events, &starts, Range{1, 12}) == s
	assert rebalanced_markdown_for_selection(&s, &events, &starts, Range{0, 1}) == ''
}

fn test_nested_span_order_and_links() {
	s := '**bold _italic_**'
	spans := [InlineSpan{ range: Range{0, 17}, content: Range{2, 15} },
		InlineSpan{ range: Range{7, 15}, content: Range{8, 14} }]
	assert rebalance_delimiters(&s, &spans, Range{10, 14}) == '**_alic_**'
	link := '[label](https://example.org)'
	linkspan := [InlineSpan{ range: Range{0, link.len}, content: Range{1, 6} }]
	assert rebalance_delimiters(&link, &linkspan, Range{2, 5}) == '[abe](https://example.org)'
}

fn test_code_delimiters_and_substituted_code() {
	s := '``a`b``'
	events := [Event{ range: Range{2, 5}, kind: .substituted_code }]
	starts := []int{}
	assert rebalanced_markdown_for_selection(&s, &events, &starts, Range{3, 5}) == '`b'
	assert inline_code_full_range(&s, Range{2, 5}) == Range{0, 7}
}

fn test_utf8_and_invalid_ranges() {
	s := 'aé中z'
	assert snap_to_char_boundaries(&s, Range{2, 4})? == Range{1, 6}
	assert snap_to_char_boundaries(&s, Range{20, 30}) == none
	bad := InlineSpan{ range: Range{1, 2}, content: Range{2, 2} }
	owner := new_source(s.clone())
	assert *owner.opening(bad) == ''
}

fn test_root_boundary_lookup_and_fallback() {
	events := [Event{ range: Range{0, 2} }, Event{ range: Range{2, 4} }, Event{ range: Range{6, 9} }]
	starts := [0, 6]
	a, b := boundary_block_events(&events, &starts, Range{1, 8})
	assert a == Range{0, 2}
	assert b == Range{2, 3}
	assert root_block_index(&starts, -1) == 0
	assert root_block_events(&events, &starts, 99) == Range{0, 3}
}
