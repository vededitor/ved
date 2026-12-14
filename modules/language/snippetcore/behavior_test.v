// vtest vflags: -ownership -gc none
module snippetcore

fn parse_test(source string) Snippet { return parse(&source) or { panic(err) } }

fn test_sorted_repeated_nested_and_final_tabstops() {
	snippet := parse_test(r'for (${1:var ${2:i} = 0; ${2:i} < ${3:${4:array}.length}; ${2:i}++}) {$0}')
	assert snippet.text == 'for (var i = 0; i < array.length; i++) {}'
	assert snippet.tabstops.len == 5
	assert snippet.tabstops[0].ranges == [Range{5, 37}]
	assert snippet.tabstops[1].ranges == [Range{9, 10}, Range{16, 17}, Range{34, 35}]
	assert snippet.tabstops[2].ranges == [Range{20, 32}]
	assert snippet.tabstops[3].ranges == [Range{20, 25}]
	assert snippet.tabstops[4].ranges == [Range{40, 40}]
	assert parse_test(r'foo.$1').tabstops.len == 1
	plain := parse_test('αβ')
	assert plain.tabstops[0].ranges == [Range{4, 4}]
	ordered := parse_test(r'a$123-$99-z')
	assert ordered.tabstops[0].ranges == [Range{2, 2}]
	assert ordered.tabstops[1].ranges == [Range{1, 1}]
}

fn test_choices_escapes_and_first_definition_wins() {
	snippet := parse_test(r'${1|\β,b\,c,three\\3|} ${1|x,y|} ${2:é}')
	assert snippet.text == 'β x é'
	assert (snippet.tabstops[0].choices or { panic('choices') }) == ['β', 'b,c', r'three\3']
	assert snippet.tabstops[0].ranges == [Range{0, 2}, Range{3, 4}]
	assert snippet.tabstops[1].ranges == [Range{5, 7}]
	escaped := parse_test(r'a\b\\\$\}}')
	assert escaped.text == r'a\b\$}}'
	assert parse_test('tail\\').text == 'tail\\'
	assert parse_test(r'${1||}').tabstops.len == 2
	assert (parse_test(r'${1||}').tabstops[0].choices or { panic('empty choice') }) == ['']
}

fn test_malformed_integer_brace_and_choice_errors() {
	for source in [r'$', r'${x}', r'$18446744073709551616', r'${1', r'${1|a}', r'${1|', r'${1|a,'] {
		mut failed := false
		parse(&source) or { failed = err.msg().starts_with('failed to parse snippet:') }
		assert failed, source
	}
	maximum := parse_test(r'$18446744073709551615')
	assert maximum.tabstops.len == 1
}

fn independent_snapshot() Snippet {
	source := r'${1:owned}'.to_owned()
	return parse(&source) or { panic(err) }
}

fn test_owned_result_survives_input_and_clone_is_independent() {
	first := independent_snapshot()
	second := first.clone()
	assert first.text == 'owned' && second.tabstops[0].ranges == [Range{0, 5}]
	assert first.text.str != second.text.str
}
