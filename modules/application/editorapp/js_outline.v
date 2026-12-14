// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

// JavaScript and TypeScript outline items, as Zed's outline.scm for them
// captures: functions and generators, classes with their methods and
// fields, TypeScript interfaces, enums, type aliases and namespaces,
// `let` and `const` declarators at the top level and in blocks, object
// pairs and methods, and test calls such as `describe("name", ...)`.

enum JsScope {
	program
	block
	class_body
	object
	other
}

const js_test_functions = ['it', 'test', 'describe', 'context', 'suite']
const js_test_chains = ['each', 'skipIf', 'runIf', 'if', 'todoIf']
const js_class_modifiers = ['get', 'set', 'async', 'readonly', 'static', 'override', 'public', 'private',
	'protected', 'declare', 'abstract']

fn (outline &OutlineScanner) token_capture(index int, name bool) OutlineCapture {
	return capture(outline.tokens[index].start, outline.tokens[index].end, name)
}

fn (outline &OutlineScanner) word_in(index int, words []string) bool {
	for word in words {
		if outline.is(index, word) { return true }
	}
	return false
}

// js_statement_start reports whether a token begins a statement in a block:
// after a semicolon or a brace, or on a new row after a complete
// expression.
fn (outline &OutlineScanner) js_statement_start(index int, from int) bool {
	if index == from { return true }
	previous := outline.byte(index - 1)
	if previous in [`;`, `{`, `}`] { return true }
	if outline.tokens[index - 1].row == outline.tokens[index].row { return false }
	if previous in [`,`, `.`, `(`, `[`, `=`, `+`, `-`, `*`, `/`, `&`, `|`, `?`, `:`, `<`, `>`, `!`] { return false }
	return !(outline.tokens[index - 1].kind == .punctuation && outline.tokens[index - 1].end - outline.tokens[index - 1].start == 2)
}

// js_statement_end returns the index after a statement: at a semicolon, or
// at a new row that cannot continue it, skipping bracketed groups.
fn (outline &OutlineScanner) js_statement_end(index int, limit int) int {
	mut at := index
	for at < limit {
		ch := outline.byte(at)
		if ch == `;` { return at + 1 }
		next := if ch in [`(`, `[`, `{`] { outline.skip_group(at, limit) } else { at + 1 }
		if next >= limit { return limit }
		if outline.tokens[next].row > outline.tokens[next - 1].row && outline.js_statement_start(next, index) {
			if outline.byte(next) !in [`.`, `?`, `:`] && !outline.is(next, 'else') { return next }
		}
		at = next
	}
	return limit
}

fn (mut outline OutlineScanner) js_block(from int, to int, scope JsScope) {
	outer_start, outer_end := outline.scope_start, outline.scope_end
	if from > 0 && to < outline.tokens.len {
		outline.scope_start = outline.tokens[from - 1].start
		outline.scope_end = outline.tokens[to].end
	} else {
		outline.scope_start = 0
		outline.scope_end = outline.text.len
	}
	defer {
		outline.scope_start = outer_start
		outline.scope_end = outer_end
	}
	mut at := from
	for at < to {
		statement := scope in [.program, .block] && outline.js_statement_start(at, from)
		if statement {
			next := outline.js_statement(at, to, scope, false)
			if next > at {
				at = next
				continue
			}
		}
		if scope == .class_body {
			next := outline.js_class_member(at, to)
			if next > at {
				at = next
				continue
			}
		}
		if scope == .object {
			next := outline.js_object_member(at, to)
			if next > at {
				at = next
				continue
			}
		}
		if outline.identifier(at) && outline.word_in(at, js_test_functions) && outline.byte(at - 1) != `.` {
			outline.js_test_call(at, to)
		}
		ch := outline.byte(at)
		if ch in [`(`, `[`, `{`] {
			end := outline.skip_group(at, to)
			inner := if ch == `{` { outline.js_brace_scope(at, statement) } else { JsScope.other }
			outline.js_block(at + 1, end - 1, inner)
			at = end
			continue
		}
		at++
	}
}

// js_brace_scope tells a block from an object literal by what precedes the
// brace.
fn (outline &OutlineScanner) js_brace_scope(open int, statement bool) JsScope {
	if statement || open == 0 { return .block }
	previous := outline.byte(open - 1)
	if previous == `)` || outline.is(open - 1, '=>') || outline.word_in(open - 1, ['else', 'try', 'finally', 'do']) {
		return .block
	}
	return .object
}

// js_statement parses a declaration at index and returns the index after
// it, or index when the statement is not one.
fn (mut outline OutlineScanner) js_statement(index int, limit int, scope JsScope, exported bool) int {
	mut at := index
	if outline.is(at, 'export') {
		at++
		if outline.is(at, 'default') { at++ }
		next := outline.js_statement(at, limit, scope, true)
		return if next > at { next } else { index }
	}
	if outline.is(at, 'declare') { at++ }
	if outline.is(at, 'async') && outline.is(at + 1, 'function') { return outline.js_function(at, limit) }
	if outline.is(at, 'function') { return outline.js_function(at, limit) }
	if outline.is(at, 'class') || (outline.is(at, 'abstract') && outline.is(at + 1, 'class')) {
		return outline.js_class(at, limit)
	}
	if outline.word_in(at, ['interface', 'enum', 'namespace', 'type']) || (outline.is(at, 'const')
		&& outline.is(at + 1, 'enum')) {
		keyword := if outline.is(at, 'const') { at + 1 } else { at }
		name := keyword + 1
		if !outline.identifier(name) { return index }
		if outline.is(keyword, 'type') && outline.byte(name + 1) !in [`=`, `<`] { return index }
		end := outline.js_statement_end(name, limit)
		mut last := end - 1
		if outline.byte(last) == `;` && last > name { last-- }
		outline.items << OutlineItem{ start: outline.tokens[at].start, end: outline.tokens[last].end, captures: [
			outline.token_capture(keyword, false), outline.token_capture(name, true)] }
		if outline.is(keyword, 'namespace') {
			for open in name + 1 .. end {
				if outline.byte(open) == `{` {
					outline.js_block(open + 1, outline.skip_group(open, limit) - 1, .block)
					break
				}
			}
		}
		return end
	}
	if outline.is(at, 'let') || outline.is(at, 'const') {
		// `let` and `const` count at the top level, in blocks, and in exports.
		if scope != .program && scope != .block { return index }
		return outline.js_declaration(at, limit)
	}
	return index
}

fn (mut outline OutlineScanner) js_function(index int, limit int) int {
	mut captures := []OutlineCapture{}
	mut at := index
	if outline.is(at, 'async') {
		captures << outline.token_capture(at, false)
		at++
	}
	captures << outline.token_capture(at, false)
	at++
	if outline.byte(at) == `*` {
		captures << outline.token_capture(at, false)
		at++
	}
	if !outline.identifier(at) { return index }
	captures << outline.token_capture(at, true)
	mut open := at + 1
	if outline.byte(open) == `<` { open = outline.skip_angles(open, limit) }
	if outline.byte(open) != `(` { return index }
	close := outline.skip_group(open, limit) - 1
	captures << outline.token_capture(open, false)
	captures << outline.token_capture(close, false)
	body := outline.find(close + 1, limit, '{;')
	mut end := imin(body + 1, limit)
	if outline.byte(body) == `{` {
		end = outline.skip_group(body, limit)
		outline.js_block(body + 1, end - 1, .block)
	}
	outline.js_block(open + 1, close, .other)
	outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[end - 1].end, captures: captures }
	return end
}

fn (mut outline OutlineScanner) js_class(index int, limit int) int {
	mut captures := []OutlineCapture{}
	mut at := index
	if outline.is(at, 'abstract') {
		captures << outline.token_capture(at, false)
		at++
	}
	captures << outline.token_capture(at, false)
	name := at + 1
	if !outline.identifier(name) || outline.is(name, 'extends') || outline.is(name, 'implements') { return index }
	captures << outline.token_capture(name, true)
	body := outline.find(name + 1, limit, '{')
	if body >= limit { return index }
	end := outline.skip_group(body, limit)
	outline.js_block(body + 1, end - 1, .class_body)
	outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[end - 1].end, captures: captures }
	return end
}

// js_member_name returns the index after a property name: an identifier,
// a string, a number, a private name or a computed name.
fn (outline &OutlineScanner) js_member_name(index int, limit int) int {
	if index >= limit { return index }
	if outline.byte(index) == `#` && outline.identifier(index + 1) { return index + 2 }
	if outline.byte(index) == `[` { return outline.skip_group(index, limit) }
	token := outline.tokens[index]
	if token.kind in [.identifier, .literal] { return index + 1 }
	return index
}

fn (mut outline OutlineScanner) js_class_member(index int, limit int) int {
	if outline.byte(index) in [`;`, `,`, `}`] { return index }
	if index > 0 && outline.byte(index - 1) !in [`;`, `{`, `}`] && outline.tokens[index - 1].row == outline.tokens[index].row {
		return index
	}
	mut at := index
	mut captures := []OutlineCapture{}
	for (outline.word_in(at, js_class_modifiers) || outline.byte(at) == `*`)
		&& outline.byte(at + 1) !in [`(`, `=`, `:`, `;`, `?`, `!`, `<`] {
		captures << outline.token_capture(at, false)
		at++
	}
	name_end := outline.js_member_name(at, limit)
	if name_end == at { return index }
	captures << capture(outline.tokens[at].start, outline.tokens[name_end - 1].end, true)
	mut open := name_end
	if outline.byte(open) in [`?`, `!`] { open++ }
	if outline.byte(open) == `<` { open = outline.skip_angles(open, limit) }
	if outline.byte(open) == `(` {
		close := outline.skip_group(open, limit) - 1
		captures << outline.token_capture(open, false)
		captures << outline.token_capture(close, false)
		body := outline.find(close + 1, limit, '{;}')
		mut end := imin(body + 1, limit)
		if outline.byte(body) == `{` {
			end = outline.skip_group(body, limit)
			outline.js_block(body + 1, end - 1, .block)
		} else if outline.byte(body) == `}` {
			end = body
		}
		mut last := end - 1
		if outline.byte(last) == `;` && last > close { last-- }
		outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[last].end, captures: captures,
			root_start: outline.scope_start, root_end: outline.scope_end }
		return end
	}
	// A field runs to its semicolon or the end of its row.
	end := outline.js_statement_end(name_end, limit)
	mut last := end - 1
	if outline.byte(last) == `;` && last >= name_end { last-- }
	// An arrow function value is still a field.
	field := outline.byte(name_end) in [`=`, `:`, `;`, `?`, `!`] || end == name_end
		|| outline.tokens[name_end].row > outline.tokens[name_end - 1].row
	if !field {
		drop_owned(captures)
		return index
	}
	if last < at { last = name_end - 1 }
	outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[last].end, captures: captures }
	for value in name_end .. end {
		if outline.byte(value) in [`(`, `[`, `{`] {
			group_end := outline.skip_group(value, end)
			scope := if outline.byte(value) == `{` { outline.js_brace_scope(value, false) } else { JsScope.other }
			outline.js_block(value + 1, group_end - 1, scope)
		}
	}
	return end
}

// js_object_member parses a pair or a method in an object literal.
fn (mut outline OutlineScanner) js_object_member(index int, limit int) int {
	if index > 0 && outline.byte(index - 1) !in [`{`, `,`] { return index }
	mut at := index
	mut captures := []OutlineCapture{}
	for outline.word_in(at, ['get', 'set', 'async']) || outline.byte(at) == `*` {
		if outline.byte(at + 1) in [`(`, `:`, `,`, `}`] { break }
		captures << outline.token_capture(at, false)
		at++
	}
	name_end := outline.js_member_name(at, limit)
	if name_end == at || outline.byte(at) == `#` {
		drop_owned(captures)
		return index
	}
	// The value runs to the next comma.
	mut end := name_end
	for end < limit && outline.byte(end) != `,` {
		end = if outline.byte(end) in [`(`, `[`, `{`] { outline.skip_group(end, limit) } else { end + 1 }
	}
	if outline.byte(name_end) == `:` && captures.len == 0 {
		name := outline.tokens[at]
		key := if name.kind == .literal && (*outline.text)[name.start] in [`"`, `'`] {
			capture(name.start + 1, name.end - 1, true)
		} else {
			capture(name.start, outline.tokens[name_end - 1].end, true)
		}
		drop_owned(captures)
		if key.end > key.start {
			outline.items << OutlineItem{ start: name.start, end: outline.tokens[end - 1].end, captures: [key] }
		}
		outline.js_block(name_end + 1, end, .other)
		return end
	}
	if outline.byte(name_end) == `(` {
		close := outline.skip_group(name_end, limit) - 1
		captures << capture(outline.tokens[at].start, outline.tokens[name_end - 1].end, true)
		captures << outline.token_capture(name_end, false)
		captures << outline.token_capture(close, false)
		outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[end - 1].end, captures: captures,
			root_start: outline.scope_start, root_end: outline.scope_end }
		outline.js_block(name_end, end, .other)
		return end
	}
	drop_owned(captures)
	return index
}

// js_declaration parses `let` or `const` declarators, each an item, or each
// name in a destructuring pattern.
fn (mut outline OutlineScanner) js_declaration(index int, limit int) int {
	keyword := outline.token_capture(index, false)
	end := outline.js_statement_end(index + 1, limit)
	mut at := index + 1
	for at < end {
		// A declarator runs to the next comma.
		mut stop := at
		for stop < end && outline.byte(stop) !in [`,`, `;`] {
			stop = if outline.byte(stop) in [`(`, `[`, `{`] { outline.skip_group(stop, end) } else { stop + 1 }
		}
		if outline.identifier(at) {
			outline.items << OutlineItem{ start: outline.tokens[at].start, end: outline.tokens[stop - 1].end,
				captures: [keyword, outline.token_capture(at, true)], root_start: outline.scope_start, root_end: outline.scope_end }
		} else if outline.byte(at) in [`{`, `[`] {
			outline.js_pattern(at, keyword)
		}
		mut value := if outline.byte(at) in [`{`, `[`] { outline.skip_group(at, stop) } else { at + 1 }
		for value < stop {
			if outline.byte(value) in [`(`, `[`, `{`] {
				group_end := outline.skip_group(value, stop)
				scope := if outline.byte(value) == `{` { outline.js_brace_scope(value, false) } else { JsScope.other }
				outline.js_block(value + 1, group_end - 1, scope)
				value = group_end
				continue
			}
			if outline.identifier(value) && outline.word_in(value, js_test_functions) && outline.byte(value - 1) != `.` {
				outline.js_test_call(value, stop)
			}
			value++
		}
		at = stop + 1
	}
	return end
}

// js_pattern adds each name a destructuring pattern binds.
fn (mut outline OutlineScanner) js_pattern(open int, keyword OutlineCapture) {
	close := outline.skip_group(open, outline.tokens.len) - 1
	object := outline.byte(open) == `{`
	mut at := open + 1
	for at < close {
		mut stop := at
		for stop < close && outline.byte(stop) != `,` {
			stop = if outline.byte(stop) in [`(`, `[`, `{`] { outline.skip_group(stop, close) } else { stop + 1 }
		}
		mut name := at
		if outline.byte(name) == `.` && outline.byte(name + 1) == `.` && outline.byte(name + 2) == `.` { name += 3 }
		if object && outline.identifier(name) && outline.byte(name + 1) == `:` { name += 2 }
		if outline.identifier(name) && name < stop {
			outline.items << OutlineItem{ start: outline.tokens[name].start, end: outline.tokens[name].end,
				captures: [keyword, outline.token_capture(name, true)], root_start: outline.scope_start, root_end: outline.scope_end }
		}
		at = stop + 1
	}
}

// js_test_call adds a test call named by its first argument.
fn (mut outline OutlineScanner) js_test_call(index int, limit int) {
	mut at := index + 1
	for outline.byte(at) == `.` && outline.identifier(at + 1) && at + 2 < limit { at += 2 }
	if outline.byte(at) != `(` { return }
	mut context := true
	mut open := at
	if at > index + 1 && outline.word_in(at - 1, js_test_chains) {
		// `it.each(table)("name", ...)` names the second call.
		open = outline.skip_group(at, limit)
		if outline.byte(open) != `(` { return }
		context = false
	}
	close := outline.skip_group(open, limit) - 1
	argument := open + 1
	if argument >= close { return }
	token := outline.tokens[argument]
	name := if token.kind == .literal && (*outline.text)[token.start] in [`"`, `'`] {
		capture(token.start + 1, token.end - 1, true)
	} else if token.kind == .identifier {
		capture(token.start, token.end, true)
	} else {
		return
	}
	if name.end <= name.start { return }
	mut captures := []OutlineCapture{}
	if context { captures << capture(outline.tokens[index].start, outline.tokens[at - 1].end, false) }
	captures << name
	outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[close].end, captures: captures }
}
