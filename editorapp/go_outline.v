// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

// Go's outline items, as Zed's Go outline.scm captures them: type specs,
// functions, methods with their receivers, constant specs, package-level
// variables, interface methods and struct fields. Like the query, a
// variable or a field is only its name.

// starts_line reports whether a token begins a statement: the first token
// of its row, or one after a semicolon or an opening brace.
fn (outline &OutlineScanner) starts_line(index int, from int) bool {
	if index == from { return true }
	previous := outline.tokens[index - 1]
	return previous.row < outline.tokens[index].row || outline.byte(index - 1) in [`;`, `{`, `(`]
}

// line_end returns the index after the statement starting at index: it
// ends with its row, after any bracketed groups, or at a semicolon.
fn (outline &OutlineScanner) line_end(index int, limit int) int {
	mut at := index
	for at < limit {
		ch := outline.byte(at)
		if ch == `;` { return at }
		if ch in [`)`, `]`, `}`] && outline.tokens[at].partner < index { return at }
		next := if ch in [`(`, `[`, `{`] { outline.skip_group(at, limit) } else { at + 1 }
		if next >= limit { return limit }
		if outline.tokens[next].row > outline.tokens[next - 1].row { return next }
		at = next
	}
	return limit
}

fn (mut outline OutlineScanner) go_block(from int, to int, top bool) {
	mut at := from
	for at < to {
		if outline.starts_line(at, from) {
			next := if outline.is(at, 'func') {
				outline.go_function(at, to)
			} else if outline.is(at, 'type') || outline.is(at, 'const') || (top && outline.is(at, 'var')) {
				outline.go_declaration(at, to)
			} else {
				at
			}
			if next > at {
				at = next
				continue
			}
		}
		if outline.byte(at) in [`(`, `[`, `{`] {
			end := outline.skip_group(at, to)
			outline.go_block(at + 1, end - 1, false)
			at = end
			continue
		}
		at++
	}
}

fn (mut outline OutlineScanner) go_function(index int, limit int) int {
	mut captures := [capture(outline.tokens[index].start, outline.tokens[index].end, false)]
	mut name := index + 1
	if outline.byte(name) == `(` {
		close := outline.skip_group(name, limit) - 1
		if close <= name + 1 { return index }
		captures << capture(outline.tokens[name].start, outline.tokens[name].end, false)
		mut type_start := name + 1
		if outline.identifier(type_start) && type_start + 1 < close {
			captures << capture(outline.tokens[type_start].start, outline.tokens[type_start].end, false)
			type_start++
		}
		captures << capture(outline.tokens[type_start].start, outline.tokens[close - 1].end, false)
		captures << capture(outline.tokens[close].start, outline.tokens[close].end, false)
		name = close + 1
	}
	if !outline.identifier(name) { return index }
	captures << capture(outline.tokens[name].start, outline.tokens[name].end, true)
	end := outline.line_end(index, limit)
	outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[end - 1].end, captures: captures }
	// The body may declare types and constants.
	for at in name + 1 .. end {
		if outline.byte(at) == `{` && outline.tokens[at].partner == end - 1 {
			outline.go_block(at + 1, end - 1, false)
			break
		}
	}
	return end
}

// go_declaration parses a type, constant or variable declaration, alone or
// as a parenthesized group of specs.
fn (mut outline OutlineScanner) go_declaration(index int, limit int) int {
	keyword := capture(outline.tokens[index].start, outline.tokens[index].end, false)
	if outline.byte(index + 1) == `(` {
		end := outline.skip_group(index + 1, limit)
		mut at := index + 2
		for at < end - 1 {
			spec_end := outline.line_end(at, end - 1)
			outline.go_spec(index, end, keyword, at, spec_end)
			at = if spec_end < end - 1 && outline.byte(spec_end) == `;` { spec_end + 1 } else { imax(spec_end, at + 1) }
		}
		return end
	}
	end := outline.line_end(index + 1, limit)
	outline.go_spec(index, end, keyword, index + 1, end)
	return end
}

// go_spec adds a spec's items. The query's root is the declaration, or for
// a variable the whole file.
fn (mut outline OutlineScanner) go_spec(declaration int, declaration_end int, keyword OutlineCapture, from int, to int) {
	root_start := outline.tokens[declaration].start
	root_end := outline.tokens[declaration_end - 1].end
	if from >= to || !outline.identifier(from) { return }
	name := capture(outline.tokens[from].start, outline.tokens[from].end, true)
	if outline.is(declaration, 'var') {
		// Each variable is its own item.
		mut at := from
		for outline.identifier(at) && at < to {
			outline.items << OutlineItem{ start: outline.tokens[at].start, end: outline.tokens[at].end,
				captures: [keyword, capture(outline.tokens[at].start, outline.tokens[at].end, true)], root_start: 0,
				root_end: outline.text.len }
			if outline.byte(at + 1) != `,` { break }
			at += 2
		}
		return
	}
	outline.items << OutlineItem{ start: outline.tokens[from].start, end: outline.tokens[to - 1].end, captures: [keyword, name],
		root_start: root_start, root_end: root_end }
	if outline.is(declaration, 'type') { outline.go_type(from + 1, to) }
}

// go_type finds the fields and interface methods in a type.
fn (mut outline OutlineScanner) go_type(from int, to int) {
	mut at := from
	for at < to {
		if outline.byte(at) != `{` {
			at++
			continue
		}
		end := outline.skip_group(at, to)
		if at > from && outline.is(at - 1, 'struct') {
			outline.go_fields(at + 1, end - 1)
		} else if at > from && outline.is(at - 1, 'interface') {
			outline.go_methods(at + 1, end - 1)
		}
		at = end
	}
}

fn (mut outline OutlineScanner) go_fields(from int, to int) {
	mut at := from
	for at < to {
		end := outline.line_end(at, to)
		// Names come before the type; an embedded field is only a type.
		mut names := []int{}
		mut cursor := at
		for outline.identifier(cursor) && cursor < end {
			names << cursor
			if outline.byte(cursor + 1) != `,` { break }
			cursor += 2
		}
		after := if names.len > 0 { names.last() + 1 } else { end }
		if names.len > 0 && after < end && outline.byte(after) != `.` && outline.tokens[after].kind != .literal {
			for name in names {
				outline.items << OutlineItem{ start: outline.tokens[name].start, end: outline.tokens[name].end,
					captures: [capture(outline.tokens[name].start, outline.tokens[name].end, true)],
					root_start: outline.tokens[at].start, root_end: outline.tokens[end - 1].end }
			}
			outline.go_type(after, end)
		}
		drop_owned(names)
		at = if end < to && outline.byte(end) == `;` { end + 1 } else { imax(end, at + 1) }
	}
}

fn (mut outline OutlineScanner) go_methods(from int, to int) {
	mut at := from
	for at < to {
		end := outline.line_end(at, to)
		if outline.identifier(at) && outline.byte(at + 1) == `(` {
			close := outline.skip_group(at + 1, end) - 1
			outline.items << OutlineItem{
				start:    outline.tokens[at].start
				end:      outline.tokens[end - 1].end
				captures: [capture(outline.tokens[at].start, outline.tokens[at].end, true),
					capture(outline.tokens[at + 1].start, outline.tokens[at + 1].end, false),
					capture(outline.tokens[close].start, outline.tokens[close].end, false)]
			}
		}
		at = if end < to && outline.byte(end) == `;` { end + 1 } else { imax(end, at + 1) }
	}
}
