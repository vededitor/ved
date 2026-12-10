// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

// Zed's outline items for Rust, as its outline.scm captures them: structs,
// enums and their variants, impls, traits, functions and signatures,
// macro_rules definitions, modules, type aliases, associated types,
// constants, statics and named fields. Each item has the source range of its
// tree-sitter node and the context and name captures that make up its text.

struct OutlineCapture implements Copy {
	start int
	end   int
	name  bool
}

struct OutlineItem {
	start    int
	end      int
	captures []OutlineCapture
	// The range of the query pattern's root when it is not the item, such
	// as the class body around a method; a zero end means the item.
	root_start int
	root_end   int
}

struct OutlineExtent implements Copy {
	start int
	end   int
	index int
}

// OutlineSymbol is an outline item's text with its syntax highlights, in
// byte offsets of the text.
pub struct OutlineSymbol {
pub:
	text       string
	highlights []SyntaxSpan
}

enum OutlineTokenKind {
	identifier
	punctuation
	literal
	lifetime
}

struct OutlineToken implements Copy {
	start int
	end   int
	row   int
	kind  OutlineTokenKind
	// The index of the matching bracket, or -1.
	partner int = -1
}

struct OutlineScanner {
mut:
	text   &string = unsafe { nil }
	tokens []OutlineToken
	items  []OutlineItem
	// The range of the enclosing block, class body or object.
	scope_start int
	scope_end   int
}

// symbols_containing is Zed's BufferSnapshot::symbols_containing, as a
// chain from the outermost item inward. Tree-sitter's query range starts a
// match only where the pattern's root intersects the bytes before and after
// the position, so an item that ends just before it does not count; Zed then
// keeps the items that touch them.
pub fn (mut highlights SyntaxHighlights) symbols_containing(document &Document, position int) []OutlineSymbol {
	highlights.prepare_outline(document)
	start := imax(0, position - 1)
	end := imin(document.len(), position + 1)
	mut found := []OutlineExtent{}
	for index, item in highlights.outline_items {
		root_start := if item.root_end > 0 { item.root_start } else { item.start }
		root_end := if item.root_end > 0 { item.root_end } else { item.end }
		if root_end <= start || root_start >= end { continue }
		if item.end < start || item.start > end { continue }
		found << OutlineExtent{ start: item.start, end: item.end, index: index }
	}
	found.sort_with_compare(fn (a &OutlineExtent, b &OutlineExtent) int {
		if a.start != b.start { return a.start - b.start }
		return b.end - a.end
	})
	mut ends := []int{}
	mut symbols := []OutlineSymbol{}
	mut previous := -1
	for extent in found {
		for ends.len > 0 && ends.last() < extent.end { ends.pop() }
		depth := ends.len
		ends << extent.end
		if previous >= 0 && depth <= previous { continue }
		previous = depth
		symbols << highlights.outline_symbol(document, &highlights.outline_items[extent.index])
	}
	drop_owned(found)
	drop_owned(ends)
	return symbols
}

// OutlineEntry is an outline item for Zed's outline view: its source range,
// its nesting depth among the items and its highlighted text.
pub struct OutlineEntry {
pub:
	start  int
	end    int
	depth  int
	symbol OutlineSymbol
}

// outline_entries lists the document's outline items in source order, each
// one level deeper than the items whose ranges contain it.
pub fn (mut highlights SyntaxHighlights) outline_entries(document &Document) []OutlineEntry {
	highlights.prepare_outline(document)
	mut extents := []OutlineExtent{cap: highlights.outline_items.len}
	for index, item in highlights.outline_items {
		extents << OutlineExtent{ start: item.start, end: item.end, index: index }
	}
	extents.sort_with_compare(fn (a &OutlineExtent, b &OutlineExtent) int {
		if a.start != b.start { return a.start - b.start }
		return b.end - a.end
	})
	mut ends := []int{}
	mut entries := []OutlineEntry{cap: extents.len}
	for extent in extents {
		for ends.len > 0 && ends.last() <= extent.start { ends.pop() }
		entries << OutlineEntry{
			start: extent.start
			end: extent.end
			depth: ends.len
			symbol: highlights.outline_symbol(document, &highlights.outline_items[extent.index])
		}
		ends << extent.end
	}
	drop_owned(extents)
	drop_owned(ends)
	return entries
}

// outline_symbol joins an item's captures like Zed's next_outline_item: a
// space between separate captures, each cut at the end of its first line.
// Names that no other highlight covers are Zed's `variable`, which the
// highlights mark as plain; spaces have none.
fn (highlights &SyntaxHighlights) outline_symbol(document &Document, item &OutlineItem) OutlineSymbol {
	source := &document.buffer.snapshot_value.visible_text
	mut text := []u8{}
	mut kinds := []int{}
	mut last_end := 0
	// Languages whose highlights capture every identifier as `variable`.
	variables := highlights.language in [.rust, .golang, .python, .javascript, .typescript, .tsx, .c, .cpp]
	for capture in item.captures {
		row := document.position(capture.start).row
		end := imin(capture.end, document.line_end(row))
		if end <= capture.start { continue }
		if text.len > 0 && capture.start > last_end {
			text << ` `
			kinds << -1
		}
		line_start := document.line_start(row)
		first := kinds.len
		for index in capture.start .. end {
			text << (*source)[index]
			kinds << if variables && identifier_continue((*source)[index]) { int(SyntaxKind.plain) } else { -1 }
		}
		line := highlights.display_line(row)
		for span in line {
			from := imax(span.start + line_start, capture.start)
			to := imin(span.end + line_start, end)
			for index in from .. to { kinds[first + index - capture.start] = int(span.kind) }
		}
		drop_owned(line)
		last_end = capture.end
	}
	mut spans := []SyntaxSpan{}
	mut start := 0
	for index in 1 .. kinds.len + 1 {
		if index < kinds.len && kinds[index] == kinds[start] { continue }
		if kinds[start] >= 0 {
			spans << SyntaxSpan{ start: start, end: index, kind: unsafe { SyntaxKind(kinds[start]) } }
		}
		start = index
	}
	drop_owned(kinds)
	return OutlineSymbol{ text: text.bytestr(), highlights: spans }
}

// outline_tokens splits the code into tokens, skipping comments and keeping
// each string or character literal whole.
fn (highlights &SyntaxHighlights) outline_tokens(document &Document) []OutlineToken {
	return highlights.outline_tokens_rows(document, 0, document.line_count())
}

// outline_tokens_rows tokenizes the rows from `first` up to `end`, such as
// a Markdown fence's Rust code.
fn (highlights &SyntaxHighlights) outline_tokens_rows(document &Document, first int, end_row int) []OutlineToken {
	text := &document.buffer.snapshot_value.visible_text
	mut tokens := []OutlineToken{}
	for row in first .. imin(end_row, imin(document.line_count(), highlights.lines.len)) {
		line_start := document.line_start(row)
		line_end := document.line_end(row)
		spans := &highlights.lines[row]
		mut span := 0
		mut at := line_start
		for at < line_end {
			ch := (*text)[at]
			if ch in [` `, `\t`, `\r`, `\v`, `\f`] {
				at++
				continue
			}
			column := at - line_start
			for span < spans.len && (*spans)[span].end <= column { span++ }
			if span < spans.len && (*spans)[span].start <= column
				&& (*spans)[span].kind in [.comment, .string_literal, .string_escape] {
				mut end := (*spans)[span].end
				// A literal's escapes are spans of their own.
				for span + 1 < spans.len && (*spans)[span + 1].start == end
					&& (*spans)[span + 1].kind in [.string_literal, .string_escape] {
					span++
					end = (*spans)[span].end
				}
				if (*spans)[span].kind != .comment {
					tokens << OutlineToken{ start: at, end: line_start + end, row: row, kind: .literal }
				}
				at = line_start + end
				continue
			}
			if ch == `'` && identifier_start(syntax_byte(text, at + 1)) {
				end := identifier_end(text, at + 1)
				tokens << OutlineToken{ start: at, end: end, row: row, kind: .lifetime }
				at = end
				continue
			}
			if identifier_start(ch) {
				mut end := identifier_end(text, at)
				if end == at + 1 && ch == `r` && syntax_byte(text, end) == `#` && identifier_start(syntax_byte(text, end + 1)) {
					end = identifier_end(text, end + 1)
				}
				tokens << OutlineToken{ start: at, end: end, row: row, kind: .identifier }
				at = end
				continue
			}
			if decimal_digit(ch) {
				mut end := at + 1
				for end < line_end && (identifier_continue((*text)[end]) || (*text)[end] == `.`) { end++ }
				tokens << OutlineToken{ start: at, end: end, row: row, kind: .literal }
				at = end
				continue
			}
			next := syntax_byte(text, at + 1)
			width := if (ch == `-` && next == `>`) || (ch == `=` && next == `>`) || (ch == `:` && next == `:`) { 2 } else { 1 }
			tokens << OutlineToken{ start: at, end: at + width, row: row, kind: .punctuation }
			at += width
		}
	}
	return tokens
}

fn (mut outline OutlineScanner) match_brackets() {
	mut open := []int{}
	for index in 0 .. outline.tokens.len {
		ch := outline.byte(index)
		if ch in [`(`, `[`, `{`] {
			open << index
		} else if ch in [`)`, `]`, `}`] {
			// Unbalanced closers stay unmatched.
			for open.len > 0 {
				first := open.pop()
				if closing_bracket(outline.byte(first)) == ch {
					outline.tokens[first] = OutlineToken{ ...outline.tokens[first], partner: index }
					outline.tokens[index] = OutlineToken{ ...outline.tokens[index], partner: first }
					break
				}
			}
		}
	}
	drop_owned(open)
}

// byte is a punctuation token's character, or 0.
fn (outline &OutlineScanner) byte(index int) u8 {
	if index < 0 || index >= outline.tokens.len { return 0 }
	token := outline.tokens[index]
	if token.kind != .punctuation || token.end != token.start + 1 { return 0 }
	return (*outline.text)[token.start]
}

fn (outline &OutlineScanner) is(index int, word string) bool {
	if index < 0 || index >= outline.tokens.len { return false }
	token := outline.tokens[index]
	if token.end - token.start != word.len { return false }
	for offset in 0 .. word.len {
		if (*outline.text)[token.start + offset] != word[offset] { return false }
	}
	return true
}

fn (outline &OutlineScanner) identifier(index int) bool {
	return index >= 0 && index < outline.tokens.len && outline.tokens[index].kind == .identifier
}

// skip_group returns the index after a bracketed group that starts at index.
fn (outline &OutlineScanner) skip_group(index int, limit int) int {
	partner := outline.tokens[index].partner
	return if partner > index && partner < limit { partner + 1 } else { limit }
}

// skip_attributes returns the index after any `#[...]` and `#![...]`.
fn (outline &OutlineScanner) skip_attributes(index int, limit int) int {
	mut at := index
	for at < limit && outline.byte(at) == `#` {
		bracket := if outline.byte(at + 1) == `!` { at + 2 } else { at + 1 }
		if outline.byte(bracket) != `[` { break }
		at = outline.skip_group(bracket, limit)
	}
	return at
}

// find returns the first of the given characters at this nesting level,
// skipping bracketed groups other than the ones looked for.
fn (outline &OutlineScanner) find(index int, limit int, wanted string) int {
	mut at := index
	for at < limit {
		ch := outline.byte(at)
		if ch != 0 && wanted.index_u8(ch) >= 0 { return at }
		if ch in [`(`, `[`, `{`] {
			at = outline.skip_group(at, limit)
			continue
		}
		at++
	}
	return limit
}

// block finds the items among statements and nested blocks.
fn (mut outline OutlineScanner) block(from int, to int, statements bool) {
	mut at := from
	mut start := statements
	for at < to {
		if start {
			attributes := outline.skip_attributes(at, to)
			if attributes != at {
				at = attributes
				continue
			}
			next := outline.item(at, to)
			if next > at {
				at = next
				continue
			}
		}
		ch := outline.byte(at)
		if ch == `{` {
			end := outline.skip_group(at, to)
			outline.block(at + 1, end - 1, true)
			at = end
			start = true
			continue
		}
		if ch in [`(`, `[`] {
			end := outline.skip_group(at, to)
			outline.block(at + 1, end - 1, false)
			at = end
			start = false
			continue
		}
		// Macro invocations hold token trees, not items.
		if outline.identifier(at) && outline.byte(at + 1) == `!` && outline.byte(at + 2) in [`(`, `[`, `{`] {
			at = outline.skip_group(at + 2, to)
			start = false
			continue
		}
		start = ch == `;`
		at++
	}
}

// item parses an item at index and returns the index after it, or index
// when the tokens there do not start an item.
fn (mut outline OutlineScanner) item(index int, limit int) int {
	mut at := index
	mut captures := []OutlineCapture{}
	if outline.is(at, 'pub') {
		end := if outline.byte(at + 1) == `(` { outline.skip_group(at + 1, limit) } else { at + 1 }
		captures << OutlineCapture{ start: outline.tokens[at].start, end: outline.tokens[end - 1].end }
		at = end
	}
	// Zed's function_modifiers is one node.
	modifiers := at
	for at < limit {
		if outline.is(at, 'async') || outline.is(at, 'unsafe') || outline.is(at, 'default') {
			at++
		} else if outline.is(at, 'const') && (outline.is(at + 1, 'fn') || outline.is(at + 1, 'async')
			|| outline.is(at + 1, 'unsafe') || outline.is(at + 1, 'extern')) {
			at++
		} else if outline.is(at, 'extern') && !outline.is(at + 1, 'crate') {
			at++
			if at < limit && outline.tokens[at].kind == .literal { at++ }
		} else {
			break
		}
	}
	if outline.is(at, 'fn') {
		if at > modifiers {
			captures << OutlineCapture{ start: outline.tokens[modifiers].start, end: outline.tokens[at - 1].end }
		}
		return outline.function(index, at, limit, mut captures)
	}
	if at > modifiers && outline.byte(at) == `{` && outline.is(modifiers, 'extern') {
		// A foreign block holds signatures.
		end := outline.skip_group(at, limit)
		outline.block(at + 1, end - 1, true)
		return end
	}
	keyword := at
	if outline.is(at, 'struct') || outline.is(at, 'union') || outline.is(at, 'enum') || outline.is(at, 'trait')
		|| outline.is(at, 'mod') || outline.is(at, 'type') || outline.is(at, 'static')
		|| (outline.is(at, 'const') && !outline.is(at + 1, '{')) {
		mut name := at + 1
		if outline.is(at, 'static') && outline.is(name, 'mut') { name++ }
		if !outline.identifier(name) { return index }
		captures << OutlineCapture{ start: outline.tokens[keyword].start, end: outline.tokens[keyword].end }
		captures << OutlineCapture{ start: outline.tokens[name].start, end: outline.tokens[name].end, name: true }
		end := outline.item_body(keyword, name + 1, limit)
		if !outline.is(keyword, 'union') {
			outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[end - 1].end, captures: captures }
		}
		return end
	}
	if outline.is(at, 'impl') {
		return outline.implementation(index, at, limit)
	}
	if outline.is(at, 'macro_rules') && outline.byte(at + 1) == `!` && outline.identifier(at + 2) {
		mut end := at + 3
		if outline.byte(end) in [`(`, `[`, `{`] {
			curly := outline.byte(end) == `{`
			end = outline.skip_group(end, limit)
			if !curly && outline.byte(end) == `;` { end++ }
		}
		outline.items << OutlineItem{
			start:    outline.tokens[index].start
			end:      outline.tokens[end - 1].end
			captures: [OutlineCapture{ start: outline.tokens[at].start, end: outline.tokens[at + 1].end },
				OutlineCapture{ start: outline.tokens[at + 2].start, end: outline.tokens[at + 2].end, name: true }]
		}
		return end
	}
	return index
}

fn (mut outline OutlineScanner) function(index int, keyword int, limit int, mut captures []OutlineCapture) int {
	name := keyword + 1
	if !outline.identifier(name) { return index }
	captures << OutlineCapture{ start: outline.tokens[keyword].start, end: outline.tokens[keyword].end }
	captures << OutlineCapture{ start: outline.tokens[name].start, end: outline.tokens[name].end, name: true }
	stop := outline.find(name + 1, limit, '{;')
	mut end := imin(stop + 1, limit)
	if outline.byte(stop) == `{` {
		end = outline.skip_group(stop, limit)
		outline.block(stop + 1, end - 1, true)
	}
	if end <= index { return index }
	outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[end - 1].end, captures: captures }
	return end
}

// item_body returns the index after a struct, union, enum, trait, module,
// type alias, constant or static, and finds the items inside it.
fn (mut outline OutlineScanner) item_body(keyword int, from int, limit int) int {
	if outline.is(keyword, 'type') || outline.is(keyword, 'const') || outline.is(keyword, 'static') {
		// Their values may hold blocks with items.
		stop := outline.find(from, limit, ';')
		outline.block(from, stop, false)
		return imin(stop + 1, limit)
	}
	stop := outline.find(from, limit, if outline.is(keyword, 'struct') || outline.is(keyword, 'union') { '{(;' } else { '{;' })
	if stop >= limit { return limit }
	match outline.byte(stop) {
		`{` {
			end := outline.skip_group(stop, limit)
			if outline.is(keyword, 'enum') {
				outline.variants(stop + 1, end - 1)
			} else if outline.is(keyword, 'struct') || outline.is(keyword, 'union') {
				outline.fields(stop + 1, end - 1)
			} else {
				outline.block(stop + 1, end - 1, true)
			}
			return end
		}
		`(` {
			// A tuple struct ends at its semicolon.
			return imin(outline.find(stop, limit, ';') + 1, limit)
		}
		else {
			return stop + 1
		}
	}
}

// split returns the ends of the comma-separated entries in a list, where
// commas inside generic arguments do not separate.
fn (outline &OutlineScanner) split(from int, to int) []int {
	mut ends := []int{}
	mut angles := 0
	mut at := from
	for at < to {
		ch := outline.byte(at)
		if ch in [`(`, `[`, `{`] {
			at = outline.skip_group(at, to)
			continue
		}
		if ch == `<` { angles++ }
		if ch == `>` && angles > 0 { angles-- }
		if ch == `,` && angles == 0 { ends << at }
		at++
	}
	ends << to
	return ends
}

fn (mut outline OutlineScanner) fields(from int, to int) {
	ends := outline.split(from, to)
	mut start := from
	for end in ends {
		mut at := outline.skip_attributes(start, end)
		first := at
		mut captures := []OutlineCapture{}
		if outline.is(at, 'pub') {
			vis_end := if outline.byte(at + 1) == `(` { outline.skip_group(at + 1, end) } else { at + 1 }
			captures << OutlineCapture{ start: outline.tokens[at].start, end: outline.tokens[vis_end - 1].end }
			at = vis_end
		}
		if at < end && outline.identifier(at) && outline.byte(at + 1) == `:` {
			captures << OutlineCapture{ start: outline.tokens[at].start, end: outline.tokens[at].end, name: true }
			outline.items << OutlineItem{ start: outline.tokens[first].start, end: outline.tokens[end - 1].end, captures: captures }
		} else {
			drop_owned(captures)
		}
		start = end + 1
	}
	drop_owned(ends)
}

fn (mut outline OutlineScanner) variants(from int, to int) {
	ends := outline.split(from, to)
	mut start := from
	for end in ends {
		mut at := outline.skip_attributes(start, end)
		first := at
		mut captures := []OutlineCapture{}
		if outline.is(at, 'pub') {
			vis_end := if outline.byte(at + 1) == `(` { outline.skip_group(at + 1, end) } else { at + 1 }
			captures << OutlineCapture{ start: outline.tokens[at].start, end: outline.tokens[vis_end - 1].end }
			at = vis_end
		}
		if at < end && outline.identifier(at) {
			captures << OutlineCapture{ start: outline.tokens[at].start, end: outline.tokens[at].end, name: true }
			outline.items << OutlineItem{ start: outline.tokens[first].start, end: outline.tokens[end - 1].end, captures: captures }
			if outline.byte(at + 1) == `{` {
				fields_end := outline.skip_group(at + 1, end)
				outline.fields(at + 2, fields_end - 1)
			}
		} else {
			drop_owned(captures)
		}
		start = end + 1
	}
	drop_owned(ends)
}

// implementation parses `impl<...> Trait for Type { ... }`, whose name
// captures are the trait and the type.
fn (mut outline OutlineScanner) implementation(index int, keyword int, limit int) int {
	mut at := keyword + 1
	if outline.byte(at) == `<` { at = outline.skip_angles(at, limit) }
	if outline.byte(at) == `!` { at++ }
	first := at
	mut angles := 0
	mut for_at := -1
	for at < limit {
		ch := outline.byte(at)
		if angles == 0 && (ch in [`{`, `;`] || outline.is(at, 'where')) { break }
		if angles == 0 && outline.is(at, 'for') && for_at < 0 && at > first {
			for_at = at
			at++
			continue
		}
		if ch in [`(`, `[`] {
			at = outline.skip_group(at, limit)
			continue
		}
		if ch == `<` { angles++ }
		if ch == `>` && angles > 0 { angles-- }
		at++
	}
	type_end := at
	if type_end <= first { return index }
	mut captures := [OutlineCapture{ start: outline.tokens[keyword].start, end: outline.tokens[keyword].end }]
	if for_at > first && for_at + 1 < type_end {
		captures << OutlineCapture{ start: outline.tokens[first].start, end: outline.tokens[for_at - 1].end, name: true }
		captures << OutlineCapture{ start: outline.tokens[for_at].start, end: outline.tokens[for_at].end }
		captures << OutlineCapture{ start: outline.tokens[for_at + 1].start, end: outline.tokens[type_end - 1].end, name: true }
	} else {
		captures << OutlineCapture{ start: outline.tokens[first].start, end: outline.tokens[type_end - 1].end, name: true }
	}
	stop := outline.find(type_end, limit, '{;')
	mut end := imin(stop + 1, limit)
	if outline.byte(stop) == `{` {
		end = outline.skip_group(stop, limit)
		outline.block(stop + 1, end - 1, true)
		outline.items << OutlineItem{ start: outline.tokens[index].start, end: outline.tokens[end - 1].end, captures: captures }
	} else {
		drop_owned(captures)
	}
	return end
}

fn (outline &OutlineScanner) skip_angles(index int, limit int) int {
	mut depth := 0
	mut at := index
	for at < limit {
		ch := outline.byte(at)
		if ch in [`(`, `[`, `{`] {
			at = outline.skip_group(at, limit)
			continue
		}
		if ch == `<` { depth++ }
		if ch == `>` {
			depth--
			if depth == 0 { return at + 1 }
		}
		at++
	}
	return limit
}
