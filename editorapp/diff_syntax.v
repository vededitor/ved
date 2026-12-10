// SPDX-License-Identifier: GPL-3.0-or-later
// Diff highlighting that follows Zed's Diff highlight query.
module editorapp

const diff_labels = ['similarity index', 'dissimilarity index', 'rename from', 'rename to', 'copy from', 'copy to',
	'new file mode', 'deleted file mode', 'old mode', 'new mode', 'Binary files']

// diff_line appends a diff line's color tokens. Added and removed lines take
// Zed's `diff.plus` and `diff.minus` after their markers.
fn diff_line(line &string, mut tokens []SyntaxSpan) []SyntaxSpan {
	mut end := line.len
	for end > 0 && ((*line)[end - 1] == `\r` || (*line)[end - 1] == `\n`) { end-- }
	if end == 0 { return []SyntaxSpan{} }
	first := (*line)[0]
	if end >= 3 && (bytes_at(line, 0, &diff_old_file) || bytes_at(line, 0, &diff_new_file))
		&& (end == 3 || (*line)[3] == ` `) {
		tokens << SyntaxSpan{ start: 0, end: 3, kind: .punctuation_special }
		if end > 4 {
			tokens << SyntaxSpan{ start: 4, end: end, kind: if first == `+` { SyntaxKind.diff_plus } else { SyntaxKind.diff_minus } }
		}
		return []SyntaxSpan{}
	}
	if end >= 2 && (*line)[0] == `@` && (*line)[1] == `@` {
		tokens << SyntaxSpan{ start: 0, end: end, kind: .attribute }
		return []SyntaxSpan{}
	}
	if first == `+` || first == `-` {
		tokens << SyntaxSpan{ start: 0, end: 1, kind: .punctuation_special }
		if end > 1 {
			tokens << SyntaxSpan{ start: 1, end: end, kind: if first == `+` { SyntaxKind.diff_plus } else { SyntaxKind.diff_minus } }
		}
		return []SyntaxSpan{}
	}
	if first == `#` { return [SyntaxSpan{ start: 0, end: end, kind: .comment }] }
	if bytes_at(line, 0, &diff_command) {
		tokens << SyntaxSpan{ start: 0, end: 4, kind: .function }
		mut at := 4
		for at < end {
			for at < end && (*line)[at] == ` ` { at++ }
			mut word_end := at
			for word_end < end && (*line)[word_end] != ` ` { word_end++ }
			if word_end > at && (*line)[at] == `-` { tokens << SyntaxSpan{ start: at, end: word_end, kind: .property } }
			at = word_end
		}
		return []SyntaxSpan{}
	}
	if bytes_at(line, 0, &diff_index) {
		// `index abc..def mode`: commits, the range and a mode.
		mut spans := [SyntaxSpan{ start: 0, end: 5, kind: .keyword }]
		mut at := 6
		mut range_end := at
		for range_end < end && (*line)[range_end] != ` ` { range_end++ }
		mut dots := at
		for dots + 1 < range_end && !((*line)[dots] == `.` && (*line)[dots + 1] == `.`) { dots++ }
		if dots + 1 < range_end {
			tokens << SyntaxSpan{ start: at, end: dots, kind: .constant }
			tokens << SyntaxSpan{ start: dots, end: dots + 2, kind: .punctuation_special }
			tokens << SyntaxSpan{ start: dots + 2, end: range_end, kind: .constant }
		}
		at = range_end
		for at < end && (*line)[at] == ` ` { at++ }
		if at < end { spans << SyntaxSpan{ start: at, end: end, kind: .number } }
		return spans
	}
	for label in diff_labels {
		if bytes_at(line, 0, &label) {
			// A trailing mode or score is a number.
			mut number := end
			for number > 0 && ((*line)[number - 1].is_digit() || (*line)[number - 1] == `%`) { number-- }
			if label.ends_with('mode') || label.ends_with('index') {
				tokens << SyntaxSpan{ start: 0, end: number, kind: .attribute }
				if number < end { tokens << SyntaxSpan{ start: number, end: end, kind: .number } }
			} else {
				tokens << SyntaxSpan{ start: 0, end: end, kind: .attribute }
			}
			return []SyntaxSpan{}
		}
	}
	return []SyntaxSpan{}
}

const diff_old_file = '---'
const diff_new_file = '+++'
const diff_command = 'diff '
const diff_index = 'index '
