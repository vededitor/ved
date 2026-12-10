// SPDX-License-Identifier: GPL-3.0-or-later
// go.mod and go.work highlighting that follows Zed's Go Mod and Go Work
// highlight queries.
module editorapp

const gomod_keywords = ['require', 'replace', 'go', 'toolchain', 'tool', 'exclude', 'retract', 'module', 'ignore',
	'use']

// gomod_line returns a go.mod line's lexical spans and appends its tokens:
// directives are keywords, versions strings and `=>` an operator.
fn gomod_line(line &string, mut tokens []SyntaxSpan) []SyntaxSpan {
	mut spans := []SyntaxSpan{}
	mut end := line.len
	for end > 0 && ((*line)[end - 1] == `\r` || (*line)[end - 1] == `\n`) { end-- }
	mut at := 0
	mut first := true
	mut after_go := false
	for at < end {
		ch := (*line)[at]
		if ch in [` `, `\t`] {
			at++
			continue
		}
		if ch == `/` && at + 1 < end && (*line)[at + 1] == `/` {
			spans << SyntaxSpan{ start: at, end: end, kind: .comment }
			break
		}
		if ch == `=` && at + 1 < end && (*line)[at + 1] == `>` {
			tokens << SyntaxSpan{ start: at, end: at + 2, kind: .operator }
			at += 2
			first = false
			continue
		}
		mut word_end := at
		for word_end < end && (*line)[word_end] !in [` `, `\t`] {
			if word_end + 1 < end && (*line)[word_end] == `/` && (*line)[word_end + 1] == `/` { break }
			word_end++
		}
		if word_end == at {
			at++
			continue
		}
		if ch in [`(`, `)`] && word_end == at + 1 {
			at = word_end
			continue
		}
		if first && word_in(line, at, word_end, gomod_keywords) {
			spans << SyntaxSpan{ start: at, end: word_end, kind: .keyword }
			after_go = word_is(line, at, word_end, 'go') || word_is(line, at, word_end, 'toolchain')
		} else if (ch == `v` && at + 1 < word_end && decimal_digit((*line)[at + 1])) || (after_go && decimal_digit(ch))
			|| (after_go && ch == `g`) {
			// A module version, or the Go version.
			spans << SyntaxSpan{ start: at, end: word_end, kind: .string_literal }
		}
		first = false
		at = word_end
	}
	return spans
}
