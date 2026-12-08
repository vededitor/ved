// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

pub struct FileSymbol implements Copy {
pub:
	name    SelectionRange
	keyword SelectionRange
	row     int
}

struct SymbolToken implements Copy {
	offset int
	row    int
}

pub fn (d &Document) supports_file_symbols() bool {
	return source_language(&d.path) in [.vlang, .rust]
}

pub fn (mut highlights SyntaxHighlights) file_symbols(document &Document) []FileSymbol {
	highlights.prepare_file_symbols(document)
	return highlights.file_symbol_cache.clone()
}

pub fn (mut highlights SyntaxHighlights) file_symbols_matching_word(document &Document, word SelectionRange) []FileSymbol {
	if word.start < 0 || word.start >= word.end || word.end > document.len() || !document.supports_file_symbols() {
		return []FileSymbol{}
	}
	text := &document.buffer.snapshot_value.visible_text
	if !identifier_start(syntax_byte(text, word.start)) { return []FileSymbol{} }
	row := document.position(word.start).row
	line_start := document.line_start(row)
	highlights.prepare(document, row + 1)
	column := word.start - line_start
	span := highlights.first_overlapping_span(row, column)
	if span < highlights.lines[row].len && highlights.lines[row][span].start <= column { return []FileSymbol{} }
	if highlights.language == .rust && word.start > line_start && (*text)[word.start - 1] == `'` { return []FileSymbol{} }

	highlights.prepare_file_symbols(document)
	if highlights.language == .vlang {
		if qualified := qualified_symbol_word(text, word, line_start) {
			matches := highlights.file_symbols_named(text, qualified)
			if matches.len > 0 { return matches }
			drop_owned(matches)
		}
	}
	name := if highlights.language == .rust && word.end == word.start + 1 && (*text)[word.start] == `r`
		&& syntax_byte(text, word.end) == `#` && identifier_start(syntax_byte(text, word.end + 1)) {
		SelectionRange{ start: word.end + 1, end: identifier_end(text, word.end + 1) }
	} else {
		word
	}
	return highlights.file_symbols_named(text, name)
}

fn qualified_symbol_word(text &string, word SelectionRange, line_start int) ?SelectionRange {
	if word.start < line_start + 2 || (*text)[word.start - 1] != `.` { return none }
	dot := word.start - 1
	mut start := dot
	for start > line_start && identifier_continue((*text)[start - 1]) { start-- }
	if start == dot || !identifier_start((*text)[start]) { return none }
	return SelectionRange{ start: start, end: word.end }
}

fn (highlights &SyntaxHighlights) file_symbols_named(text &string, name SelectionRange) []FileSymbol {
	query := (*text)[name.start..name.end]
	defer { drop_owned(query) }
	mut matches := []FileSymbol{}
	for symbol in highlights.file_symbol_cache {
		mut start := symbol.name.start
		if highlights.language == .rust && (*text)[start] == `r` && syntax_byte(text, start + 1) == `#` { start += 2 }
		if symbol.name.end - start != query.len { continue }
		spelling := (*text)[start..symbol.name.end]
		defer { drop_owned(spelling) }
		if spelling == query { matches << symbol }
	}
	return matches
}

pub fn (mut highlights SyntaxHighlights) adjacent_file_symbol(document &Document, forward bool) ?int {
	highlights.prepare_file_symbols(document)
	cursor := document.cursor
	limit := if forward { cursor + 1 } else { cursor }
	mut first := 0
	mut last := highlights.file_symbol_cache.len
	for first < last {
		middle := (first + last) / 2
		if highlights.file_symbol_cache[middle].name.start < limit {
			first = middle + 1
		} else {
			last = middle
		}
	}
	if forward {
		if first < highlights.file_symbol_cache.len { return highlights.file_symbol_cache[first].name.start }
		return none
	}
	for index := first - 1; index >= 0; index-- {
		name := highlights.file_symbol_cache[index].name
		if name.end <= cursor { return name.start }
	}
	return none
}

// The desktop lexer supplies declaration keywords while excluding comments,
// string literals, and substrings of identifiers.
fn (mut highlights SyntaxHighlights) prepare_file_symbols(document &Document) {
	highlights.prepare(document, 0)
	if highlights.file_symbols_ready || highlights.language !in [.vlang, .rust] { return }
	highlights.extend_lines(document, document.line_count())
	text := &document.buffer.snapshot_value.visible_text
	for row in 0 .. highlights.lines.len {
		line_start := document.line_start(row)
		for index in 0 .. highlights.lines[row].len {
			span := highlights.lines[row][index]
			if span.kind != .keyword { continue }
			keyword := SelectionRange{ start: line_start + span.start, end: line_start + span.end }
			word := (*text)[keyword.start..keyword.end]
			defer { drop_owned(word) }
			if word !in ['fn', 'struct', 'enum', 'interface', 'trait', 'union', 'type', 'mod'] { continue }
			if symbol := highlights.symbol_declaration(document, keyword, row, word == 'fn') {
				highlights.file_symbol_cache << symbol
			}
		}
	}
	highlights.file_symbol_cache.sort_with_compare(fn (a &FileSymbol, b &FileSymbol) int {
		return a.name.start - b.name.start
	})
	highlights.file_symbols_ready = true
}

fn (mut highlights SyntaxHighlights) symbol_declaration(document &Document, keyword SelectionRange, row int,
	function bool) ?FileSymbol {
	text := &document.buffer.snapshot_value.visible_text
	mut name := highlights.symbol_token_after(document, keyword.end, row)
	if function && highlights.language == .vlang && syntax_byte(text, name.offset) == `(` {
		name = highlights.v_method_name(document, name)?
	}
	if name.offset == text.len || !highlights.is_code(name.row, name.offset - document.line_start(name.row)) { return none }
	start := if highlights.language == .rust && syntax_byte(text, name.offset) == `r`
		&& syntax_byte(text, name.offset + 1) == `#` { name.offset + 2 } else { name.offset }
	if !identifier_start(syntax_byte(text, start)) { return none }
	mut end := identifier_end(text, start)
	if start == name.offset {
		word := (*text)[start..end]
		defer { drop_owned(word) }
		if is_keyword(&word, highlights.language) { return none }
	}
	if function {
		if highlights.language == .vlang && syntax_byte(text, end) == `.` && identifier_start(syntax_byte(text, end + 1)) {
			end = identifier_end(text, end + 1)
		}
		next := highlights.symbol_token_after(document, end, name.row)
		generic := if highlights.language == .vlang { `[` } else { `<` }
		if syntax_byte(text, next.offset) !in [`(`, generic] { return none }
	}
	return FileSymbol{ name: SelectionRange{ start: name.offset, end: end }, keyword: keyword, row: name.row }
}

fn (mut highlights SyntaxHighlights) v_method_name(document &Document, receiver SymbolToken) ?SymbolToken {
	pair := highlights.bracket_pair(document, receiver.offset)?
	text := &document.buffer.snapshot_value.visible_text
	mut variable := highlights.symbol_token_after(document, receiver.offset + 1, receiver.row)
	if !identifier_start(syntax_byte(text, variable.offset)) { return none }
	end := identifier_end(text, variable.offset)
	first := (*text)[variable.offset..end]
	defer { drop_owned(first) }
	if first == 'mut' { variable = highlights.symbol_token_after(document, end, variable.row) }
	if !identifier_start(syntax_byte(text, variable.offset)) { return none }
	typ := highlights.symbol_token_after(document, identifier_end(text, variable.offset), variable.row)
	// A receiver has a name and a type. A function type can start with a
	// parenthesized list of types or an empty parameter list.
	if typ.offset >= pair.target || syntax_byte(text, typ.offset) == `,` { return none }
	return highlights.symbol_token_after(document, pair.target + 1, document.position(pair.target).row)
}

fn (highlights &SyntaxHighlights) symbol_token_after(document &Document, offset int, row int) SymbolToken {
	text := &document.buffer.snapshot_value.visible_text
	mut at := offset
	for current_row in row .. document.line_count() {
		line_start := document.line_start(current_row)
		line_end := document.line_end(current_row)
		for at < line_end {
			if (*text)[at] in [` `, `\t`, `\v`, `\f`] {
				at++
				continue
			}
			column := at - line_start
			spans := &highlights.lines[current_row]
			index := highlights.first_overlapping_span(current_row, column)
			if index < spans.len && (*spans)[index].start <= column && (*spans)[index].kind == .comment {
				at = line_start + (*spans)[index].end
				continue
			}
			return SymbolToken{ offset: at, row: current_row }
		}
		at = document.line_start(current_row + 1)
	}
	return SymbolToken{ offset: text.len, row: document.line_count() - 1 }
}
