// SPDX-License-Identifier: GPL-3.0-or-later
module bracketranges

fn query_pair(open ByteRange, close ByteRange, pattern int, depth int) QueryMatch {
	return QueryMatch{
		pattern_index: pattern
		depth:         depth
		captures:      [Capture{ index: 0, range: open, kind: 10 },
			Capture{ index: 1, range: close, kind: 20 }]
		scope:         ByteRange{ start: open.start, end: close.end }
	}
}

fn single_pair(open int, close int, pattern int) QueryMatch {
	return query_pair(ByteRange{ start: open, end: open + 1 }, ByteRange{ start: close, end: close + 1 }, pattern, 0)
}

fn fixture(text &string, patterns []Pattern, matches []QueryMatch, layers []SyntaxLayer) BufferSnapshot {
	mut last_row := u32(0)
	for byte in *text { if byte == `\n` { last_row++ } }
	return new_snapshot(SnapshotData{
		text:                 text.clone()
		language_has_grammar: true
		grammars:             [Grammar{ id: 1, brackets_config: BracketsConfig{ open_capture_ix: 0, close_capture_ix: 1, patterns: patterns } }]
		layers:               layers
		query_matches:        matches
		chunks:               [RowChunk{ id: 0, rows: RowRange{ end: last_row }, anchors: ByteRange{ end: text.len } }]
	})
}

fn pairs(matches &BracketMatches) []RangePair {
	mut result := []RangePair{}
	for i in 0 .. matches.entries.len {
		value := &matches.entries[i]
		result << RangePair{ open: value.open_range, close: value.close_range }
	}
	return result
}

fn p(open int, close int) RangePair {
	return RangePair{ open: ByteRange{ start: open, end: open + 1 }, close: ByteRange{ start: close, end: close + 1 } }
}

fn test_query_duplicates_and_cache_are_independent_owners() {
	text := '(\n)\n[x]'
	snapshot := new_snapshot(SnapshotData{
		text:                 text.clone()
		language_has_grammar: true
		grammars:             [Grammar{ id: 1, brackets_config: BracketsConfig{ close_capture_ix: 1, patterns: [Pattern{}] } }]
		query_matches:        [single_pair(0, 2, 0), single_pair(0, 2, 0), single_pair(4, 6, 0)]
		chunks:               [
			RowChunk{ id: 0, rows: RowRange{ end: 1 }, anchors: ByteRange{ end: 2 } },
			RowChunk{ id: 1, rows: RowRange{ start: 1, end: 2 }, anchors: ByteRange{ start: 2, end: 7 } },
		]
	})
	first := snapshot.fetch_bracket_ranges(ByteRange{ start: 2, end: 2 }, none)
	assert first.entries.len == 2
	assert snapshot.cached_chunk_count() == 2
	assert first.entries[0].brackets.entries.len == 1
	assert first.entries[1].brackets.entries.len == 2
	known := KnownChunks{ rows: [RowRange{ end: 1 }] }
	filtered := snapshot.fetch_bracket_ranges(ByteRange{ start: 2, end: 2 }, &known)
	assert filtered.entries.len == 1 && filtered.entries[0].rows.start == 1
	mut result := snapshot.all_bracket_ranges(ByteRange{ end: text.len })
	result.entries[0].color_index = 99
	again := snapshot.fetch_bracket_ranges(ByteRange{ end: text.len }, none)
	assert (again.entries[0].brackets.entries[0].color_index or { -1 }) == 0
}

fn forbidden_query(_ &SnapshotData, _ ByteRange, _ QueryOptions) QueryBatch {
	panic('query must be skipped')
}

fn test_missing_grammar_and_known_chunks_skip_query_work() {
	missing := new_snapshot(SnapshotData{
		text:           '()'
		query_provider: forbidden_query
		chunks:         [RowChunk{ anchors: ByteRange{ end: 2 } }]
	})
	assert missing.fetch_bracket_ranges(ByteRange{ end: 2 }, none).entries.len == 0
	assert missing.cached_chunk_count() == 0
	known := KnownChunks{ rows: [RowRange{}] }
	snapshot := new_snapshot(SnapshotData{
		text:                 '()'
		language_has_grammar: true
		query_provider:       forbidden_query
		chunks:               [RowChunk{ anchors: ByteRange{ end: 2 } }]
	})
	assert snapshot.fetch_bracket_ranges(ByteRange{ end: 2 }, &known).entries.len == 0
	assert snapshot.cached_chunk_count() == 0
}

fn test_bogus_cross_product_repaired_and_clean_patterns_retained() {
	text := '.....................'
	snapshot := fixture(&text, [Pattern{}, Pattern{ newline_only: true }],
		[single_pair(2, 7, 0), single_pair(2, 10, 0), single_pair(5, 7, 0), single_pair(5, 10, 0),
			single_pair(0, 20, 1)], [])
	result := snapshot.chunk_bracket_matches(ByteRange{ end: text.len })
	assert pairs(&result) == [p(0, 20), p(2, 10), p(5, 7)]
	assert result.entries[0].newline_only
	assert (result.entries[0].color_index or { -1 }) == 0
	assert (result.entries[1].color_index or { -1 }) == 1
	assert (result.entries[2].color_index or { -1 }) == 2
}

fn test_unmatched_close_infers_expected_open_width_and_depth() {
	text := '............'
	snapshot := fixture(&text, [Pattern{ newline_only: true, rainbow_exclude: true }],
		[query_pair(ByteRange{ start: 1, end: 3 }, ByteRange{ start: 5, end: 6 }, 0, 4),
			query_pair(ByteRange{ start: 1, end: 3 }, ByteRange{ start: 8, end: 9 }, 0, 7)], [])
	result := snapshot.chunk_bracket_matches(ByteRange{ end: text.len })
	assert result.entries.len == 2
	assert result.entries[1].open_range == ByteRange{ start: 6, end: 8 }
	assert result.entries[1].close_range == ByteRange{ start: 8, end: 9 }
	assert result.entries[1].syntax_layer_depth == 7
	assert result.entries[1].newline_only && result.entries[1].color_index == none
	short := fixture(&text, [Pattern{}],
		[query_pair(ByteRange{ start: 2, end: 7 }, ByteRange{ end: 1 }, 0, 0),
			query_pair(ByteRange{ start: 2, end: 7 }, ByteRange{ start: 1, end: 2 }, 0, 0)], [])
	assert short.chunk_bracket_matches(ByteRange{ end: text.len }).entries.len == 0
}

fn test_unique_cross_chunk_pairs_survive_without_false_inferred_opens() {
	text := '.'.repeat(45)
	snapshot := fixture(&text, [Pattern{}], [single_pair(13, 17, 0), single_pair(13, 20, 0),
		single_pair(2, 11, 0), single_pair(25, 35, 0), single_pair(1, 40, 0)], [])
	result := snapshot.chunk_bracket_matches(ByteRange{ start: 10, end: 30 })
	assert pairs(&result) == [p(1, 40), p(2, 11), p(13, 17), p(19, 20), p(25, 35)]
	for value in pairs(&result) {
		assert value.open.start != 10
	}
}

fn error_layer(opens []int, closes []int, depth int) SyntaxLayer {
	mut nodes := [
		SyntaxNode{ range: ByteRange{ end: 100 }, has_error: true, children: [1] },
		SyntaxNode{ range: ByteRange{ end: 100 }, is_error: true, has_error: true },
	]
	mut children := []int{}
	for open in opens {
		children << nodes.len
		nodes << SyntaxNode{ range: ByteRange{ start: open, end: open + 1 }, kind: 10 }
	}
	for close in closes {
		children << nodes.len
		nodes << SyntaxNode{ range: ByteRange{ start: close, end: close + 1 }, kind: 20 }
	}
	// Build a new parent so the supplied external syntax records remain immutable.
	nodes[1] = SyntaxNode{ range: ByteRange{ end: 100 }, is_error: true, has_error: true, children: children }
	return SyntaxLayer{ grammar_index: 0, depth: depth, nodes: nodes }
}

fn test_balanced_error_leaves_restore_omitted_pairs_and_drop_missing_nodes() {
	text := '(())'
	snapshot := fixture(&text, [Pattern{}],
		[query_pair(ByteRange{ end: 1 }, ByteRange{ start: 3, end: 4 }, 0, 1),
			query_pair(ByteRange{ end: 1 }, ByteRange{ start: 2, end: 2 }, 0, 1)],
		[error_layer([0, 1], [2, 3], 7)])
	result := snapshot.chunk_bracket_matches(ByteRange{ end: 4 })
	assert pairs(&result) == [p(0, 3), p(1, 2)]
	assert result.entries[0].syntax_layer_depth == 1
	assert result.entries[1].syntax_layer_depth == 7
	assert (result.entries[1].color_index or { -1 }) == 1
}

fn test_error_recovery_requires_balanced_unambiguous_delimiter_roles() {
	text := '(())'
	for close_positions in [[3], []int{}] {
		snapshot := fixture(&text, [Pattern{}], [single_pair(0, 3, 0)], [error_layer([
			0,
			1,
		], close_positions, 7)])
		result := snapshot.chunk_bracket_matches(ByteRange{ end: 4 })
		assert pairs(&result) == [p(0, 3)]
	}
	for open_kind in [u16(20), u16(30)] {
		mut matches := [single_pair(0, 3, 0)]
		if open_kind == 20 { matches.clear() }
		matches << QueryMatch{
			captures: [Capture{ range: ByteRange{ end: 1 }, kind: open_kind },
				Capture{ index: 1, range: ByteRange{ start: 3, end: 4 }, kind: 20 }]
			scope:    ByteRange{ end: 4 }
		}
		snapshot := fixture(&text, [Pattern{}], matches, [error_layer([0, 1], [2, 3], 7)])
		result := snapshot.chunk_bracket_matches(ByteRange{ end: 4 })
		assert pairs(&result) == [p(0, 3)]
	}
}

fn reordered_queries(_ &SnapshotData, _ ByteRange, options QueryOptions) QueryBatch {
	if _ := options.max_bytes_to_query {
		return QueryBatch{ grammar_indices: [1, 0], matches: [single_pair(0, 3, 0)] }
	}
	return QueryBatch{
		grammar_indices: [0, 1]
		matches:         [QueryMatch{
			grammar_index: 1
			captures:      [Capture{ range: ByteRange{ end: 1 }, kind: 10 },
				Capture{ index: 1, range: ByteRange{ start: 3, end: 4 }, kind: 20 }]
			scope:         ByteRange{ end: 4 }
		}]
	}
}

fn test_query_grammar_order_and_first_physical_pair_win() {
	snapshot := new_snapshot(SnapshotData{
		text:                 '(())'
		language_has_grammar: true
		grammars:             [
			Grammar{ id: 5, brackets_config: BracketsConfig{ close_capture_ix: 1, patterns: [Pattern{ rainbow_exclude: true }] } },
			Grammar{ id: 9, brackets_config: BracketsConfig{ close_capture_ix: 1, patterns: [Pattern{}] } },
		]
		query_provider:       reordered_queries
	})
	result := snapshot.chunk_bracket_matches(ByteRange{ end: 4 })
	assert result.entries.len == 1 && (result.entries[0].color_index or { -1 }) == 0
	text := '()'
	first := fixture(&text, [Pattern{ rainbow_exclude: true }, Pattern{}],
		[single_pair(0, 1, 0), single_pair(0, 1, 1)], [])
	first_result := first.chunk_bracket_matches(ByteRange{ end: 2 })
	assert first_result.entries.len == 1 && first_result.entries[0].color_index == none
}

fn boundary_queries(_ &SnapshotData, range ByteRange, options QueryOptions) QueryBatch {
	if maximum := options.max_bytes_to_query {
		assert maximum == 16 * 1024 && range == ByteRange{ start: 2, end: 5 }
		return QueryBatch{ grammar_indices: [0], matches: [single_pair(2, 4, 0)] }
	}
	if range.start == 0 {
		assert range == ByteRange{ end: 3 }
		return QueryBatch{ grammar_indices: [0], matches: [query_pair(ByteRange{ end: 2 }, ByteRange{ start: 4, end: 5 }, 1, 0)] }
	}
	assert range == ByteRange{ start: 4, end: 9 }
	return QueryBatch{ grammar_indices: [0], matches: [query_pair(ByteRange{ start: 2, end: 3 }, ByteRange{ start: 5, end: 9 }, 2, 0)] }
}

fn test_bounded_and_both_utf8_clipped_edge_queries_recover_long_spans() {
	snapshot := new_snapshot(SnapshotData{
		text:                 'é(x)😀'
		language_has_grammar: true
		grammars:             [Grammar{ brackets_config: BracketsConfig{ close_capture_ix: 1, patterns: [
			Pattern{},
			Pattern{},
			Pattern{},
		] } }]
		query_provider:       boundary_queries
	})
	assert snapshot.chunk_bracket_matches(ByteRange{ start: 2, end: 5 }).entries.len == 3
	text := '.'.repeat(20000)
	long := fixture(&text, [Pattern{}], [single_pair(0, 19999, 0)], [])
	result := long.chunk_bracket_matches(ByteRange{ start: 9000, end: 11000 })
	assert pairs(&result) == [p(0, 19999)]
}

fn test_color_order_is_stable_at_equal_close_ends_and_accepts_one_short_side() {
	text := '.'.repeat(14)
	for reverse in [false, true] {
		mut matches := []QueryMatch{}
		if reverse {
			matches << single_pair(2, 9, 1)
			matches << single_pair(0, 9, 0)
		} else {
			matches << single_pair(0, 9, 0)
			matches << single_pair(2, 9, 1)
		}
		snapshot := fixture(&text, [Pattern{}, Pattern{}], matches, [])
		result := snapshot.chunk_bracket_matches(ByteRange{ end: text.len })
		assert pairs(&result) == [p(0, 9), p(2, 9)]
		assert (result.entries[0].color_index or { -1 }) == if reverse { 0 } else { -1 }
		assert (result.entries[1].color_index or { -1 }) == 1
	}
	tags := fixture(&text, [Pattern{}],
		[query_pair(ByteRange{ end: 2 }, ByteRange{ start: 10, end: 12 }, 0, 0),
			query_pair(ByteRange{ start: 2, end: 4 }, ByteRange{ start: 8, end: 9 }, 0, 0)], [])
	result := tags.chunk_bracket_matches(ByteRange{ end: text.len })
	assert result.entries[0].color_index == none
	assert (result.entries[1].color_index or { -1 }) == 0
}

fn test_byte_range_filters_include_utf8_adjacency_and_skip_newline_only() {
	text := 'é(x)😀'
	snapshot := fixture(&text, [Pattern{}, Pattern{ newline_only: true }],
		[single_pair(2, 4, 0), query_pair(ByteRange{ end: 2 }, ByteRange{ start: 5, end: 9 }, 1, 0)], [])
	strict := snapshot.all_bracket_ranges(ByteRange{ start: 5, end: 9 })
	assert strict.entries.len == 1 && strict.entries[0].newline_only
	adjacent := snapshot.bracket_ranges(ByteRange{ start: 5, end: 5 })
	assert pairs(&adjacent) == [p(2, 4)]
	inside := snapshot.enclosing_bracket_ranges(ByteRange{ start: 3, end: 4 })
	assert pairs(&inside) == [p(2, 4)]
}

fn only_first_close(_ ByteRange, close ByteRange) bool { return close.start == 8 }

fn test_enclosing_depth_precedes_containment_and_innermost_ties_choose_later() {
	text := '.'.repeat(11)
	depth := fixture(&text, [Pattern{}], [single_pair(0, 9, 0),
		query_pair(ByteRange{ start: 4, end: 5 }, ByteRange{ start: 6, end: 7 }, 0, 2)], [])
	assert depth.enclosing_bracket_ranges(ByteRange{ start: 3, end: 6 }).entries.len == 0
	ties := fixture(&text, [Pattern{}, Pattern{}], [single_pair(0, 9, 0),
		query_pair(ByteRange{ end: 1 }, ByteRange{ start: 8, end: 10 }, 1, 0)], [])
	last := ties.innermost_enclosing_bracket_ranges(ByteRange{ start: 2, end: 3 }, none) or { panic('missing pair') }
	assert last.close.start == 8
	filtered := ties.innermost_enclosing_bracket_ranges(ByteRange{ start: 2, end: 3 }, only_first_close) or { panic('missing filtered pair') }
	assert filtered.close.start == 8
}

fn retained_results() BracketMatches {
	text := '(x)'
	snapshot := fixture(&text, [Pattern{}], [single_pair(0, 2, 0)], [])
	return snapshot.all_bracket_ranges(ByteRange{ end: 3 })
}

fn test_returned_matches_survive_snapshot_and_consuming_match_returns_values() {
	for _ in 0 .. 20 {
		retained := retained_results()
		assert pairs(&retained) == [p(0, 2)]
		value := retained.entries[0].clone()
		assert value.bracket_ranges() == p(0, 2)
	}
}

fn test_repair_matches_reference_stack_for_balanced_utf8_documents() {
	mut seed := u32(0x8128)
	for count in 2 .. 10 {
		for _ in 0 .. 6 {
			mut text := ''.to_owned()
			mut opens := []int{}
			mut closes := []int{}
			mut stack := []int{}
			mut expected := []RangePair{}
			for opens.len < count || closes.len < count {
				seed = seed * u32(1664525) + u32(1013904223)
				if seed & 4 != 0 { text += 'é' }
				if opens.len < count && (stack.len == 0 || seed & 1 == 0) {
					opens << text.len
					stack << text.len
					text += '('
				} else {
					close := text.len
					closes << close
					expected << p(stack.pop(), close)
					text += ')'
				}
			}
			mut matches := []QueryMatch{}
			for open in opens {
				for close in closes { if open < close { matches << single_pair(open, close, 0) } }
			}
			expected.sort(a.open.start < b.open.start)
			snapshot := fixture(&text, [Pattern{}], matches, [])
			result := snapshot.chunk_bracket_matches(ByteRange{ end: text.len })
			assert pairs(&result) == expected
		}
	}
}
