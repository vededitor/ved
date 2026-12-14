// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module vimobject

import modules.vim.vimmotion

fn plain(text string) Snapshot {
	return new_snapshot(text, SnapshotOptions{display: vimmotion.SnapshotOptions{clip_at_line_ends: false}})
}

fn chosen(snapshot &Snapshot, object Object, offset int, around bool, count ?int) string {
	point := snapshot.from_offset(offset)
	range := object.range(snapshot, Selection{start: point, end: point}, around, count) or { return '<none>' }
	a := snapshot.to_offset(range.start, .left)
	b := snapshot.to_offset(range.end, .right)
	return snapshot.display.text[a..b].clone()
}

fn test_word_utf8_and_punctuation_units() {
	snapshot := plain('zero café-two fin'.to_owned())
	assert chosen(&snapshot, Object{kind: .word}, 7, false, none) == 'café'
	assert chosen(&snapshot, Object{kind: .word}, 7, false, 2) == ' café-'
	assert chosen(&snapshot, Object{kind: .word, ignore_punctuation: true}, 7, false, none) == 'café-two'
	assert chosen(&snapshot, Object{kind: .word}, 4, false, none) == ' '
}

fn test_word_counts_and_whitespace_cross_lines() {
	snapshot := plain('one\ntwo three'.to_owned())
	assert chosen(&snapshot, Object{kind: .word}, 1, false, 2) == 'one\ntwo '
	assert chosen(&snapshot, Object{kind: .word}, 1, true, 2) == 'one\ntwo '
	last := plain('left  tail'.to_owned())
	assert chosen(&last, Object{kind: .word}, 8, true, none) == '  tail'
	indented := plain('  tail'.to_owned())
	assert chosen(&indented, Object{kind: .word}, 3, true, none) == 'tail'
	spaces := plain('x   y z'.to_owned())
	assert chosen(&spaces, Object{kind: .word}, 2, true, none) == '   y'
}

fn test_subword_unicode_case_and_separators() {
	snapshot := plain('αΒ_one.two'.to_owned())
	assert chosen(&snapshot, Object{kind: .subword}, 0, false, none) == 'α'
	assert chosen(&snapshot, Object{kind: .subword}, 2, false, none) == 'Β'
	assert chosen(&snapshot, Object{kind: .subword}, 5, false, none) == 'one'
	assert chosen(&snapshot, Object{kind: .subword}, 9, false, none) == 'two'
}

fn test_classifier_is_frozen_at_initial_cursor() {
	snapshot := new_snapshot('ab#cd xx#yy'.to_owned(), SnapshotOptions{display: vimmotion.SnapshotOptions{
		clip_at_line_ends: false
		classifiers: [vimmotion.ClassifierSpan{range: vimmotion.OffsetRange{end: 5}, word_characters: '#_'.to_owned()}]
	}})
	assert chosen(&snapshot, Object{kind: .word}, 1, false, 2) == 'ab#cd xx#yy'
	assert chosen(&snapshot, Object{kind: .word}, 7, false, none) == 'xx'
}

fn test_markers_nesting_multiline_trim_and_empty_body() {
	snapshot := plain('(a [β])\n{\n  value\n}\n(\n \n)'.to_owned())
	assert chosen(&snapshot, Object{kind: .parentheses}, 5, false, none) == 'a [β]'
	assert chosen(&snapshot, Object{kind: .square_brackets}, 5, true, none) == '[β]'
	assert chosen(&snapshot, Object{kind: .curly_brackets}, 12, false, none) == 'value'
	assert chosen(&snapshot, Object{kind: .parentheses}, 24, false, none) == '\n \n'
}

fn test_quotes_escaping_nearest_and_around_whitespace() {
	snapshot := plain('a "b\\"c"  d'.to_owned())
	assert chosen(&snapshot, Object{kind: .double_quotes}, 4, false, none) == 'b\\"c'
	assert chosen(&snapshot, Object{kind: .double_quotes}, 4, true, none) == '"b\\"c"  '
	nearest := plain('q "red" then \'blue\''.to_owned())
	assert chosen(&nearest, Object{kind: .any_quotes}, 0, false, none) == 'red'
	assert chosen(&nearest, Object{kind: .any_quotes}, 15, false, none) == 'blue'
}

fn test_any_brackets_prefers_smallest_enclosing_range() {
	snapshot := plain('(a [value] z) <next>'.to_owned())
	assert chosen(&snapshot, Object{kind: .any_brackets}, 5, false, none) == 'value'
	assert chosen(&snapshot, Object{kind: .any_brackets}, 14, true, none) == '<next>'
}

fn queried_pairs() Snapshot {
	return new_snapshot('(a [b])'.to_owned(), SnapshotOptions{
		display: vimmotion.SnapshotOptions{clip_at_line_ends: false}
		syntax: BufferOptions{brackets: [
			DelimiterRange{open: OffsetRange{end: 1}, close: OffsetRange{start: 6, end: 7}},
			DelimiterRange{open: OffsetRange{start: 3, end: 4}, close: OffsetRange{start: 5, end: 6}},
		]}
	})
}

fn test_query_pair_expansion_forms_and_no_query_fallback() {
	snapshot := queried_pairs()
	assert chosen(&snapshot, Object{kind: .any_pair}, 4, false, none) == 'b'
	inside := Range{start: snapshot.from_offset(4), end: snapshot.from_offset(5)}
	to_around := innermost_surrounding_pair_for_text_object(&snapshot, inside, true) or { panic('pair') }
	assert to_around.open.start == 3
	expanded := innermost_surrounding_pair_for_text_object(&snapshot, inside, false) or { panic('outer pair') }
	assert expanded.open.start == 0
	already_around := Range{start: snapshot.from_offset(3), end: snapshot.from_offset(6)}
	outer := innermost_surrounding_pair_for_text_object(&snapshot, already_around, true) or { panic('outer') }
	assert outer.close.end == 7
	plain_map := plain('(abc)'.to_owned())
	assert chosen(&plain_map, Object{kind: .any_pair}, 2, false, none) == '<none>'
}

fn test_mini_brackets_cover_then_next_then_outer() {
	snapshot := queried_pairs()
	assert chosen(&snapshot, Object{kind: .mini_brackets}, 4, false, none) == 'b'
	assert chosen(&snapshot, Object{kind: .mini_brackets}, 1, false, none) == 'a [b]'
	map2 := new_snapshot('x [a]'.to_owned(), SnapshotOptions{
		display: vimmotion.SnapshotOptions{clip_at_line_ends: false}
		syntax: BufferOptions{brackets: [DelimiterRange{open: OffsetRange{start: 2, end: 3}, close: OffsetRange{start: 4, end: 5}}]}
	})
	assert chosen(&map2, Object{kind: .mini_brackets}, 0, false, none) == 'a'
}

fn test_sentence_fillers_spaces_and_double_newlines() {
	snapshot := plain('First.)  Second!\n\nThird'.to_owned())
	assert chosen(&snapshot, Object{kind: .sentence}, 2, false, none) == 'First.)'
	assert chosen(&snapshot, Object{kind: .sentence}, 2, true, none) == 'First.)  '
	assert chosen(&snapshot, Object{kind: .sentence}, 7, false, none) == '  '
	assert is_sentence_end(&snapshot, 7)
	assert is_sentence_end(&snapshot, 16)
	non_ascii_space := plain('A.\u00a0B'.to_owned())
	assert !is_sentence_end(&non_ascii_space, 2)
}

fn test_paragraph_blank_blocks_and_eof() {
	snapshot := plain('a\nb\n \n\nc'.to_owned())
	assert chosen(&snapshot, Object{kind: .paragraph}, 0, false, none) == 'a\nb'
	assert chosen(&snapshot, Object{kind: .paragraph}, 0, true, none) == 'a\nb\n \n'
	assert chosen(&snapshot, Object{kind: .paragraph}, 8, true, none) == ' \n\nc'
	blank_tail := plain('a\n\n'.to_owned())
	assert chosen(&blank_tail, Object{kind: .paragraph}, 2, true, none) == '<none>'
}

fn test_indent_blank_lines_and_include_below() {
	snapshot := plain('head\n  a\n\n  b\ntail'.to_owned())
	assert chosen(&snapshot, Object{kind: .indent_obj}, 7, false, none) == '  a\n\n  b'
	assert chosen(&snapshot, Object{kind: .indent_obj}, 7, true, none) == 'head\n  a\n\n  b'
	assert chosen(&snapshot, Object{kind: .indent_obj, include_below: true}, 7, true, none) == 'head\n  a\n\n  b\ntail'
}

fn test_text_object_inside_falls_back_to_outer_or_first_inner() {
	snapshot := new_snapshot('fn name { body }'.to_owned(), SnapshotOptions{
		display: vimmotion.SnapshotOptions{clip_at_line_ends: false}
		syntax: BufferOptions{objects: [
			TextObjectCapture{range: OffsetRange{end: 16}, kind: .around_function},
			TextObjectCapture{range: OffsetRange{start: 10, end: 14}, kind: .inside_function},
		]}
	})
	assert chosen(&snapshot, Object{kind: .method}, 1, false, none) == 'body'
	assert chosen(&snapshot, Object{kind: .method}, 12, true, none) == 'fn name { body }'
}

fn tagged_snapshot() Snapshot {
	return new_snapshot('<a><b>x</b></a>'.to_owned(), SnapshotOptions{
		display: vimmotion.SnapshotOptions{clip_at_line_ends: false}
		syntax: BufferOptions{
			layers: [SyntaxLayer{range: OffsetRange{end: 15}, root: 0}]
			nodes: [
				SyntaxNode{kind: 'element', range: OffsetRange{end: 15}, children: [1, 2, 3]},
				SyntaxNode{kind: 'start_tag', range: OffsetRange{end: 3}, parent: 0},
				SyntaxNode{kind: 'element', range: OffsetRange{start: 3, end: 11}, parent: 0, children: [4, 5, 6]},
				SyntaxNode{kind: 'end_tag', range: OffsetRange{start: 11, end: 15}, parent: 0},
				SyntaxNode{kind: 'start_tag', range: OffsetRange{start: 3, end: 6}, parent: 2},
				SyntaxNode{kind: 'text', range: OffsetRange{start: 6, end: 7}, parent: 2},
				SyntaxNode{kind: 'end_tag', range: OffsetRange{start: 7, end: 11}, parent: 2},
			]
		}
	})
}

fn test_html_traversal_and_selection_expansion() {
	snapshot := tagged_snapshot()
	assert chosen(&snapshot, Object{kind: .tag}, 6, false, none) == 'x'
	assert chosen(&snapshot, Object{kind: .tag}, 6, true, none) == '<b>x</b>'
	range := surrounding_html_tag(&snapshot, snapshot.from_offset(11), Range{start: snapshot.from_offset(3), end: snapshot.from_offset(11)}, true) or { panic('outer tag') }
	assert snapshot.to_offset(range.start, .left) == 0
	assert snapshot.to_offset(range.end, .right) == 15
	no_syntax := plain('<a>x</a>'.to_owned())
	assert chosen(&no_syntax, Object{kind: .tag}, 3, false, none) == '<none>'
}

fn arguments_snapshot() Snapshot {
	return new_snapshot('f(a, bb, c)'.to_owned(), SnapshotOptions{
		display: vimmotion.SnapshotOptions{clip_at_line_ends: false}
		syntax: BufferOptions{
			brackets: [DelimiterRange{open: OffsetRange{start: 1, end: 2}, close: OffsetRange{start: 10, end: 11}}]
			layers: [SyntaxLayer{range: OffsetRange{end: 11}, root: 0}]
			nodes: [
				SyntaxNode{kind: 'call', range: OffsetRange{end: 11}, children: [1, 2]},
				SyntaxNode{kind: 'identifier', range: OffsetRange{end: 1}, parent: 0},
				SyntaxNode{kind: 'arguments', range: OffsetRange{start: 1, end: 11}, parent: 0, children: [3, 4, 5, 6, 7, 8, 9]},
				SyntaxNode{kind: '(', range: OffsetRange{start: 1, end: 2}, parent: 2},
				SyntaxNode{kind: 'identifier', range: OffsetRange{start: 2, end: 3}, parent: 2},
				SyntaxNode{kind: ',', range: OffsetRange{start: 3, end: 4}, parent: 2},
				SyntaxNode{kind: 'identifier', range: OffsetRange{start: 5, end: 7}, parent: 2},
				SyntaxNode{kind: ',', range: OffsetRange{start: 7, end: 8}, parent: 2},
				SyntaxNode{kind: 'identifier', range: OffsetRange{start: 9, end: 10}, parent: 2},
				SyntaxNode{kind: ')', range: OffsetRange{start: 10, end: 11}, parent: 2},
			]
		}
	})
}

fn test_argument_cursor_siblings_and_comma_ownership() {
	snapshot := arguments_snapshot()
	assert chosen(&snapshot, Object{kind: .argument}, 2, false, none) == 'a'
	assert chosen(&snapshot, Object{kind: .argument}, 2, true, none) == 'a, '
	assert chosen(&snapshot, Object{kind: .argument}, 5, false, none) == 'bb'
	assert chosen(&snapshot, Object{kind: .argument}, 5, true, none) == ', bb'
	assert chosen(&snapshot, Object{kind: .argument}, 10, true, none) == ', c'
	assert chosen(&snapshot, Object{kind: .argument}, 1, false, none) == '<none>'
}

fn test_selection_metadata_and_modes() {
	snapshot := plain('one two'.to_owned())
	mut selection := Selection{start: vimmotion.Point{column: 1}, end: vimmotion.Point{column: 2}, reversed: true}
	assert Object{kind: .word}.expand_selection(&snapshot, mut selection, false, none)
	assert selection.start.column == 0 && selection.end.column == 3 && selection.reversed
	assert Object{kind: .word}.target_visual_mode(.visual_block, false) == .visual_block
	assert Object{kind: .method}.target_visual_mode(.normal, true) == .visual_line
	assert Object{kind: .vertical_bars}.target_visual_mode(.visual_block, false) == .visual
	assert !Object{kind: .word}.is_multiline()
	assert Object{kind: .any_pair}.always_expands_both_ways()
}

__global command_calls int
__global last_command NativeCommand
__global registration_count int
__global duplicate_backquotes bool

fn capture_command(_ u64, command NativeCommand) ! { command_calls++; last_command = command }

fn capture_registration(_ u64, registry ActionRegistry) ! {
	registration_count = registry.descriptors.len
	duplicate_backquotes = registry.descriptors[6].name == registry.descriptors[12].name
}

fn test_action_registration_modes_comment_and_count() {
	command_calls = 0
	host := Host{command: capture_command, register_actions: capture_registration}
	register(&host) or { panic(err) }
	assert registration_count == 25 && duplicate_backquotes
	mut vim := Vim{mode: .normal, count: 3}
	vim.dispatch_action(ActionInput{kind: .parentheses, opening: true}, &host) or { panic(err) }
	assert command_calls == 1 && last_command.kind == .normal_object && last_command.opening
	assert last_command.count or { 0 } == 3
	assert vim.count == none
	vim.mode = .visual_block
	vim.dispatch_action(ActionInput{kind: .comment}, &host) or { panic(err) }
	assert command_calls == 3 && last_command.kind == .visual_object
	assert vim.operators.len == 1 && vim.operators[0].around
	vim.dispatch_action(ActionInput{kind: .comment}, &host) or { panic(err) }
	assert command_calls == 4
	vim.mode = .insert
	vim.count = 8
	vim.object(Object{kind: .word}, &host) or { panic(err) }
	assert command_calls == 4 && vim.count == none
}

fn test_missing_adapter_is_not_success() {
	host := Host{}
	mut failed := false
	register(&host) or { failed = true }
	assert failed
	mut vim := Vim{}
	failed = false
	vim.object(Object{kind: .word}, &host) or { failed = true }
	assert failed
}

fn test_owned_clone_and_derived_contracts() {
	snapshot := tagged_snapshot()
	copy := snapshot.clone()
	assert chosen(&copy, Object{kind: .tag}, 6, false, none) == 'x'
	assert snapshot.display.text == copy.display.text
	assert object_equal(Object{kind: .word}, Object{kind: .word, include_below: true})
	assert !object_equal(Object{kind: .word}, Object{kind: .word, ignore_punctuation: true})
	assert object_debug(Object{kind: .indent_obj, include_below: true}) == 'IndentObj { include_below: true }'
	action := decode_action_fields(.parentheses, []BooleanField{}) or { panic(err) }
	assert !action.opening
	object := decode_object_fields('word', [BooleanField{name: 'ignore_punctuation', value: true}]) or { panic(err) }
	assert object.ignore_punctuation
	mut failed := false
	decode_object_fields('word', []BooleanField{}) or { failed = true }
	assert failed
	failed = false
	decode_action_fields(.word, [BooleanField{name: 'unexpected', value: true}]) or { failed = true }
	assert failed
}

fn test_excerpt_mapping_and_utf8_query_boundary() {
	first := new_syntax_buffer('(a)'.to_owned(), BufferOptions{brackets: [DelimiterRange{open: OffsetRange{end: 1}, close: OffsetRange{start: 2, end: 3}}]})
	second := new_syntax_buffer('[b]'.to_owned(), BufferOptions{brackets: [DelimiterRange{open: OffsetRange{end: 1}, close: OffsetRange{start: 2, end: 3}}]})
	snapshot := Snapshot{
		display: vimmotion.new_snapshot('(a)\n[b]'.to_owned(), vimmotion.SnapshotOptions{clip_at_line_ends: false})
		buffers: [first, second]
		excerpts: [Excerpt{global_range: OffsetRange{end: 3}, buffer_range: OffsetRange{end: 3}},
			Excerpt{buffer: 1, global_range: OffsetRange{start: 4, end: 7}, buffer_range: OffsetRange{end: 3}}]
	}
	assert chosen(&snapshot, Object{kind: .any_pair}, 5, false, none) == 'b'
	assert innermost_surrounding_pair(&snapshot, Range{start: snapshot.from_offset(1), end: snapshot.from_offset(5)}) == none
	unicode_snapshot := new_snapshot('αβ'.to_owned(), SnapshotOptions{
		display: vimmotion.SnapshotOptions{clip_at_line_ends: false}
		syntax: BufferOptions{objects: [TextObjectCapture{range: OffsetRange{end: 2}, kind: .inside_function}]}
	})
	assert chosen(&unicode_snapshot, Object{kind: .method}, 2, false, none) == 'α'
}
