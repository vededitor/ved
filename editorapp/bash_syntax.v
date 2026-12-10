// SPDX-License-Identifier: GPL-3.0-or-later
// Shell highlighting that follows Zed's Bash highlight query.
module editorapp

const bash_keywords = ['export', 'function', 'unset', 'local', 'declare', 'case', 'do', 'done', 'elif', 'else',
	'esac', 'fi', 'for', 'if', 'in', 'select', 'then', 'until', 'while']

// Keywords after which a command starts.
const bash_command_keywords = ['do', 'then', 'else', 'elif', 'if', 'while', 'until', '!']

const bash_operators = ['&&', '||', '>>', '<<', '>&', '=~', '==', '!=', '+=', '-=', '|', '>', '<', '=', '!', '&']

// BashLine collects a line's spans and tokens.
struct BashLine {
mut:
	spans  []SyntaxSpan
	tokens []SyntaxSpan
}

fn (mut b BashLine) token(start int, end int, kind SyntaxKind) {
	if end > start { b.tokens << SyntaxSpan{ start: start, end: end, kind: kind } }
}

fn (mut b BashLine) span(start int, end int, kind SyntaxKind) {
	if end > start { b.spans << SyntaxSpan{ start: start, end: end, kind: kind } }
}

fn bash_word_char(ch u8) bool {
	return ch !in [` `, `\t`, `;`, `&`, `|`, `<`, `>`, `(`, `)`, `"`, `'`, `$`, `\``, 0]
}

fn bash_name_char(ch u8) bool {
	return identifier_continue(ch)
}

// bash_line returns a shell line's lexical spans and appends its color tokens.
fn bash_line(line &string, line_start int, row int, mut state LineSyntaxState, mut quoted_ranges []QuotedRange,
	mut tokens []SyntaxSpan) []SyntaxSpan {
	mut end := line.len
	for end > 0 && ((*line)[end - 1] == `\r` || (*line)[end - 1] == `\n`) { end-- }
	mut b := BashLine{}
	// A heredoc body runs until its delimiter alone on a line.
	if state.bash_heredoc_len > 0 {
		mut first := 0
		if state.bash_heredoc_tabs { for first < end && (*line)[first] == `\t` { first++ } }
		mut closes := end - first == state.bash_heredoc_len
		for index in 0 .. state.bash_heredoc_len {
			if !closes { break }
			closes = (*line)[first + index] == state.bash_heredoc[index]
		}
		if closes {
			b.span(first, end, .string_literal)
			state.bash_heredoc_len = 0
		} else {
			b.span(0, end, .string_literal)
		}
		tokens << b.tokens
		return b.spans
	}
	if row == 0 && end > 2 && (*line)[0] == `#` && (*line)[1] == `!` {
		// The shebang uses Zed's keyword.directive.
		b.span(0, end, .comment)
		b.token(0, end, .keyword)
		tokens << b.tokens
		return b.spans
	}
	mut at := 0
	if state.bash_quote != 0 {
		at = bash_double_string(line, line_start, 0, end, mut b, mut state, mut quoted_ranges)
	}
	mut command := state.bash_quote == 0 && !state.bash_continued
	state.bash_continued = false
	mut in_test := false
	for at < end {
		ch := (*line)[at]
		if ch == ` ` || ch == `\t` {
			at++
			continue
		}
		start := at
		next := if at + 1 < end { (*line)[at + 1] } else { u8(0) }
		if ch == `#` && (at == 0 || (*line)[at - 1] in [` `, `\t`, `;`]) {
			b.span(at, end, .comment)
			break
		}
		if ch == `\\` && at + 1 == end {
			state.bash_continued = true
			break
		}
		if ch == `"` {
			state.bash_quote = `"`
			state.bash_string_start = line_start + at
			at = bash_double_string(line, line_start, at + 1, end, mut b, mut state, mut quoted_ranges)
			bash_open_span(mut b, start)
			command = false
			continue
		}
		if ch == `'` || (ch == `$` && next == `'`) {
			quote_at := if ch == `$` { at + 1 } else { at }
			mut close := quote_at + 1
			for close < end && (*line)[close] != `'` {
				if ch == `$` && (*line)[close] == `\\` { close++ }
				close++
			}
			close = imin(close + 1, end)
			b.span(at, close, .string_literal)
			quoted_ranges << QuotedRange{
				start: line_start + quote_at
				end: line_start + close
				content: SelectionRange{ start: line_start + quote_at + 1, end: line_start + imax(quote_at + 1, close - 1) }
			}
			at = close
			command = false
			continue
		}
		if ch == `$` {
			at = bash_expansion(line, at, end, mut b, mut state)
			command = false
			continue
		}
		if ch == `<` && next == `<` && at + 2 < end && (*line)[at + 2] != `<` {
			// A heredoc: its delimiter word, perhaps quoted.
			mut pos := at + 2
			tabs := pos < end && (*line)[pos] == `-`
			if tabs { pos++ }
			b.token(at, pos, .operator)
			for pos < end && (*line)[pos] == ` ` { pos++ }
			word_start := pos
			mut word_end := pos
			for (word_end < end && bash_word_char((*line)[word_end])) || (word_end < end && (*line)[word_end] in [`"`, `'`]) {
				word_end++
			}
			b.span(word_start, word_end, .string_literal)
			mut length := 0
			for index in word_start .. word_end {
				if (*line)[index] in [`"`, `'`] || length >= 32 { continue }
				state.bash_heredoc[length] = (*line)[index]
				length++
			}
			state.bash_heredoc_len = length
			state.bash_heredoc_tabs = tabs
			at = word_end
			continue
		}
		if ch in [`(`, `)`, `{`, `}`, `[`, `]`] {
			if ch == `[` && next == `[` {
				b.token(at, at + 2, .punctuation)
				at += 2
				in_test = true
				command = false
				continue
			}
			if ch == `]` && next == `]` {
				b.token(at, at + 2, .punctuation)
				at += 2
				in_test = false
				continue
			}
			if ch == `(` && next == `(` {
				b.token(at, at + 2, .punctuation)
				at += 2
				continue
			}
			if ch == `[` { in_test = true }
			if ch == `]` { in_test = false }
			b.token(at, at + 1, .punctuation)
			at++
			command = ch in [`(`, `{`]
			if ch == `)` && state.bash_case > 0 { command = true }
			continue
		}
		if ch == `;` {
			if next == `;` {
				// Zed leaves a case item's `;;` uncolored.
				at += 2
			} else {
				b.token(at, at + 1, .punctuation)
				at++
			}
			command = true
			continue
		}
		mut operator := 0
		for candidate in bash_operators {
			if candidate.len <= end - at && bytes_at(line, at, &candidate) {
				operator = candidate.len
				break
			}
		}
		if operator > 0 && !(ch == `=` && !in_test) {
			b.token(at, at + operator, .operator)
			at += operator
			command = bytes_at(line, start, &bash_and) || bytes_at(line, start, &bash_or) || (operator == 1 && ch in [`|`, `&`, `!`])
			continue
		}
		if !bash_word_char(ch) {
			at++
			continue
		}
		if state.bash_case > 0 && command {
			// A case pattern such as `a|b)`.
			mut close := at
			for (close < end && (*line)[close] != `)` && (*line)[close] != ` `) || (close < end && (*line)[close] == ` `
				&& close + 1 < end && (*line)[close + 1] == `|`) {
				close++
			}
			if close < end && (*line)[close] == `)` && !word_is(line, at, close, 'esac') {
				mut pos := at
				for pos < close {
					if (*line)[pos] == `|` {
						b.token(pos, pos + 1, .operator)
						pos++
						continue
					}
					mut piece_end := pos
					for piece_end < close && (*line)[piece_end] != `|` { piece_end++ }
					b.token(pos, piece_end, .number)
					pos = piece_end
				}
				b.token(close, close + 1, .punctuation)
				at = close + 1
				command = true
				continue
			}
		}
		// A word: keyword, assignment, command name or argument.
		mut word_end := at
		for word_end < end && bash_word_char((*line)[word_end]) {
			if (*line)[word_end] == `\\` { word_end++ }
			word_end++
		}
		word_end = imin(word_end, end)
		is_name := bash_is_name(line, at, word_end)
		if command && word_in(line, at, word_end, bash_keywords) {
			b.span(at, word_end, .keyword)
			if word_is(line, at, word_end, 'case') { state.bash_case++ }
			if word_is(line, at, word_end, 'esac') && state.bash_case > 0 { state.bash_case-- }
			if word_is(line, at, word_end, 'function') {
				// `function name`.
				name := bash_skip(line, word_end, end)
				mut name_end := name
				for name_end < end && bash_word_char((*line)[name_end]) { name_end++ }
				b.token(name, name_end, .function)
				at = name_end
				command = false
				continue
			}
			command = word_in(line, at, word_end, bash_command_keywords)
			if word_in(line, at, word_end, ['for', 'select']) {
				// The loop variable.
				variable := bash_skip(line, word_end, end)
				mut variable_end := variable
				for variable_end < end && bash_name_char((*line)[variable_end]) { variable_end++ }
				at = variable_end
				continue
			}
			at = word_end
			continue
		}
		if word_in(line, at, word_end, ['in', 'do', 'then']) && !command && state.bash_case >= 0 {
			if word_in(line, at, word_end, ['in', 'do', 'then']) {
				b.span(at, word_end, .keyword)
				at = word_end
				command = !word_is(line, at - 2, at, 'in')
				continue
			}
		}
		// An assignment `name=value`.
		mut equals := at
		for equals < word_end && bash_name_char((*line)[equals]) { equals++ }
		if equals > at && equals < word_end && ((*line)[equals] == `=` || ((*line)[equals] == `+`
			&& equals + 1 < word_end && (*line)[equals + 1] == `=`)) {
			op_end := if (*line)[equals] == `+` { equals + 2 } else { equals + 1 }
			b.token(equals, op_end, .operator)
			if op_end < word_end { b.span(op_end, word_end, bash_word_kind(line, op_end, word_end)) }
			at = word_end
			continue
		}
		after := bash_skip(line, word_end, end)
		if is_name && after + 1 < end && (*line)[after] == `(` && (*line)[after + 1] == `)` {
			// A function definition `name() { ... }`.
			b.token(at, word_end, .function)
			at = word_end
			command = false
			continue
		}
		if command {
			b.token(at, word_end, .function)
			command = false
		} else if in_test && (*line)[at] == `-` && word_end - at >= 2 {
			b.span(at, word_end, .keyword)
		} else if (*line)[at] == `-` {
			b.span(at, word_end, .string_literal)
			b.token(at, word_end, .constant)
		} else {
			b.span(at, word_end, bash_word_kind(line, at, word_end))
		}
		at = word_end
	}
	tokens << b.tokens
	return b.spans
}

const bash_and = '&&'
const bash_or = '||'

fn bash_skip(line &string, at int, end int) int {
	mut next := at
	for next < end && (*line)[next] in [` `, `\t`] { next++ }
	return next
}

fn bash_is_name(line &string, start int, end int) bool {
	if start >= end || !identifier_start((*line)[start]) { return false }
	for index in start .. end {
		if !bash_name_char((*line)[index]) && (*line)[index] != `-` { return false }
	}
	return true
}

// bash_word_kind colors an argument: digits are numbers, other words strings.
fn bash_word_kind(line &string, start int, end int) SyntaxKind {
	for index in start .. end {
		if !decimal_digit((*line)[index]) { return .string_literal }
	}
	return .number
}

// bash_open_span extends the last string span to start at its opening quote.
fn bash_open_span(mut b BashLine, start int) {
	for index := b.spans.len - 1; index >= 0; index-- {
		if b.spans[index].kind == .string_literal && b.spans[index].start <= start + 1 {
			b.spans[index] = SyntaxSpan{ start: start, end: b.spans[index].end, kind: .string_literal }
			return
		}
	}
}

// bash_expansion highlights `$name`, `${...}`, `$(...)` and `$((...))`.
fn bash_expansion(line &string, at int, end int, mut b BashLine, mut state LineSyntaxState) int {
	next := if at + 1 < end { (*line)[at + 1] } else { u8(0) }
	if next == `{` {
		b.token(at, at + 2, .punctuation_special)
		mut close := at + 2
		for close < end && (*line)[close] != `}` { close++ }
		mut name_end := at + 2
		if name_end < end && (*line)[name_end] == `#` { name_end++ }
		for name_end < close && bash_name_char((*line)[name_end]) { name_end++ }
		// The rest of the expansion: an operator such as `:-`, then a word.
		mut word := name_end
		for word < close && (*line)[word] in [`:`, `-`, `=`, `+`, `?`, `#`, `%`, `/`, `^`, `,`] { word++ }
		// The operator is uncaptured inside Zed's embedded expansion.
		b.token(name_end, word, .embedded)
		if word < close { b.token(word, close, .string_literal) }
		if close < end {
			b.token(close, close + 1, .punctuation_special)
			return close + 1
		}
		return close
	}
	if next == `(` {
		arithmetic := at + 2 < end && (*line)[at + 2] == `(`
		open_end := if arithmetic { at + 3 } else { at + 2 }
		b.token(at, open_end, .punctuation_special)
		if arithmetic {
			// Arithmetic: names, numbers and operators.
			mut pos := open_end
			for pos < end && !((*line)[pos] == `)` && pos + 1 < end && (*line)[pos + 1] == `)`) {
				ch := (*line)[pos]
				if decimal_digit(ch) {
					mut digits_end := pos
					for digits_end < end && decimal_digit((*line)[digits_end]) { digits_end++ }
					b.token(pos, digits_end, .number)
					pos = digits_end
				} else if bash_name_char(ch) {
					for pos < end && bash_name_char((*line)[pos]) { pos++ }
				} else if ch in [`+`, `-`, `*`, `/`, `%`, `<`, `>`, `=`, `!`, `&`, `|`, `^`, `~`, `?`, `:`] {
					b.token(pos, pos + 1, .operator)
					pos++
				} else if ch in [`(`, `)`] {
					b.token(pos, pos + 1, .punctuation)
					pos++
				} else {
					pos++
				}
			}
			if pos + 1 < end {
				b.token(pos, pos + 2, .punctuation_special)
				return pos + 2
			}
			return end
		}
		// The substitution's commands are highlighted as code; its closing
		// parenthesis is special.
		mut depth := 0
		mut close := open_end
		for close < end {
			if (*line)[close] == `(` { depth++ }
			if (*line)[close] == `)` {
				if depth == 0 { break }
				depth--
			}
			close++
		}
		if close < end {
			inner := (*line)[open_end..close]
			mut sub := LineSyntaxState{}
			mut sub_ranges := []QuotedRange{}
			mut sub_tokens := []SyntaxSpan{}
			sub_spans := bash_line(&inner, 0, 1, mut sub, mut sub_ranges, mut sub_tokens)
			for span in sub_spans { b.span(open_end + span.start, open_end + span.end, span.kind) }
			for token in sub_tokens { b.token(open_end + token.start, open_end + token.end, token.kind) }
			close_end := if arithmetic && close + 1 < end && (*line)[close + 1] == `)` { close + 2 } else { close + 1 }
			b.token(close, close_end, .punctuation_special)
			return close_end
		}
		return end
	}
	if decimal_digit(next) {
		// A positional parameter is a plain variable name.
		b.token(at, at + 1, .punctuation_special)
		return at + 2
	}
	if next in [`?`, `@`, `*`, `#`, `$`, `!`, `-`] {
		b.token(at, at + 1, .punctuation_special)
		b.token(at + 1, at + 2, .number)
		return at + 2
	}
	if identifier_start(next) {
		b.token(at, at + 1, .punctuation_special)
		mut name_end := at + 1
		for name_end < end && bash_name_char((*line)[name_end]) { name_end++ }
		return name_end
	}
	b.token(at, at + 1, .operator)
	return at + 1
}

// bash_double_string scans a double-quoted string with its expansions.
fn bash_double_string(line &string, line_start int, from int, end int, mut b BashLine, mut state LineSyntaxState,
	mut quoted_ranges []QuotedRange) int {
	mut piece := if from == 0 { 0 } else { from - 1 }
	mut at := from
	for at < end {
		ch := (*line)[at]
		if ch == `\\` && at + 1 < end {
			at += 2
			continue
		}
		if ch == `$` && at + 1 < end && (identifier_start((*line)[at + 1]) || (*line)[at + 1] in [`{`, `(`, `?`, `@`, `#`]
			|| decimal_digit((*line)[at + 1])) {
			b.span(piece, at, .string_literal)
			at = bash_expansion(line, at, end, mut b, mut state)
			piece = at
			continue
		}
		at++
		if ch == `"` {
			state.bash_quote = 0
			b.span(piece, at, .string_literal)
			quoted_ranges << QuotedRange{
				start: state.bash_string_start
				end: line_start + at
				content: SelectionRange{ start: state.bash_string_start + 1, end: line_start + at - 1 }
			}
			return at
		}
	}
	b.span(piece, at, .string_literal)
	return at
}
