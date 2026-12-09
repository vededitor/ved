// vtest vflags: -ownership -gc none
module editreindent

fn test_spaces_tabs_clamping_and_blank_lines() {
	mut spaces := with_deltas(IndentDelta{count: 2}, IndentDelta{count: 2})
	chunk := '    abc\n   \n  def\n      ghi'
	assert spaces.push(&chunk) == '      abc\n   \n    def\n        ghi'
	assert spaces.finish() == ''
	mut tabs := with_deltas(IndentDelta{kind: .tabs, count: -2}, IndentDelta{kind: .tabs, count: -2})
	other := '\t\t\tabc\n\tdef\n \tghi'
	assert tabs.push(&other) == '\tabc\ndef\n \tghi'
	assert tabs.finish() == ''
}

fn test_incremental_leading_whitespace_and_partial_text() {
	mut reindenter := with_deltas(IndentDelta{count: 2}, IndentDelta{count: 2})
	one := '  '
	two := ' ab'
	three := 'c\n  '
	assert reindenter.push(&one) == ''
	assert reindenter.push(&two) == '     ab'
	assert reindenter.push(&three) == 'c\n'
	assert reindenter.finish() == '  '
	assert reindenter.finish() == ''
}

fn test_distinct_first_and_remaining_delta_and_utf8() {
	mut reindenter := with_deltas(IndentDelta{count: 8}, IndentDelta{count: 0})
	chunks := ['α = ', '"after"\n    ', '    β = "after"\n', '\n        γ = "after"']
	mut output := ''
	for chunk in chunks { output += reindenter.push(&chunk) }
	output += reindenter.finish()
	assert output == '        α = "after"\n        β = "after"\n\n        γ = "after"'
}

fn test_rest_delta_consensus_ignores_blank_and_falls_back() {
	first := IndentDelta{count: 8}
	pair := IndentPair{buffer: LineIndent{spaces: 8}, query: LineIndent{spaces: 4}}
	blank := IndentPair{buffer: LineIndent{line_blank: true}, query: LineIndent{}}
	assert compute_rest_indent_delta(first, [pair, blank, pair]) == IndentDelta{count: 4}
	assert compute_rest_indent_delta(first, [pair, IndentPair{}]) == first
	assert compute_rest_indent_delta(first, [blank]) == first
	assert compute_rest_indent_delta(first, []IndentPair{}) == first
	tab := compute_indent_delta(LineIndent{tabs: 2, spaces: 8}, LineIndent{tabs: 3, spaces: 1})
	assert tab.character() == `\t` && tab.len() == -1
	assert compute_indent_delta(LineIndent{spaces: 2}, LineIndent{tabs: 3, spaces: 4}).len() == -2
}
