// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

pub fn symbol_kind_to_lsp(kind SymbolKind) u32 { return u32(kind) + 1 }

pub fn lsp_to_symbol_kind(kind u32) SymbolKind {
	if kind < 1 || kind > 26 { return .null_kind }
	return unsafe { SymbolKind(kind - 1) }
}

pub fn point_to_lsp(point PointUtf16) LspPosition {
	return LspPosition{ line: point.row, character: point.column }
}

pub fn point_from_lsp(point LspPosition) UnclippedPoint {
	return UnclippedPoint{ point: PointUtf16{ row: point.line, column: point.character } }
}

fn point_before_or_equal(a PointUtf16, b PointUtf16) bool {
	return a.row < b.row || (a.row == b.row && a.column <= b.column)
}

pub fn range_to_lsp(range PointRange) !LspRange {
	if !point_before_or_equal(range.start, range.end) {
		return error('Inverted range provided to an LSP request: ${range.start}-${range.end}')
	}
	return LspRange{ start: point_to_lsp(range.start), end: point_to_lsp(range.end) }
}

pub fn range_from_lsp(range LspRange) UnclippedRange {
	mut start := point_from_lsp(range.start)
	mut end := point_from_lsp(range.end)
	if !point_before_or_equal(start.point, end.point) {
		// Debug logging is opt-in; no warning or synchronous file write occurs.
		$if debug {
			eprintln('range_from_lsp called with inverted range ${start}-${end}')
		}
		start, end = end, start
	}
	return UnclippedRange{ start: start, end: end }
}

fn (value &Grammar) highlight_id_for_name(name string) ?u32 {
	if value.highlights.len == 0 { return none }
	mut guard := value.highlight_map.lock()
	defer { guard.drop() }
	for index, capture in value.highlights[0].query.get().capture_names {
		if capture == name {
			if u32(index) !in guard.get().ids { return none }
			return guard.get().ids[u32(index)]
		}
	}
	return none
}

fn (value &Grammar) highlight_id_or(primary string, fallback string) ?u32 {
	if id := value.highlight_id_for_name(primary) { return id }
	return value.highlight_id_for_name(fallback)
}

pub interface CodeLabelExt {
	fallback_for_completion(item &CompletionItem, language ?&Language) CodeLabel
}

pub fn code_label_fallback(extension &CodeLabelExt, item &CompletionItem, language ?&Language) CodeLabel {
	return extension.fallback_for_completion(item, language)
}

pub struct DefaultCodeLabel {}

pub fn (_ &DefaultCodeLabel) fallback_for_completion(item &CompletionItem, language ?&Language) CodeLabel {
	mut highlight := ?u32(none)
	if kind := item.kind {
		if value := language {
			if owner := value.grammar() {
				grammar := owner.get()
				highlight = match kind {
					7, 8, 22 { grammar.highlight_id_for_name('type') }
					21 { grammar.highlight_id_for_name('constant') }
					4 { grammar.highlight_id_for_name('constructor') }
					13 { grammar.highlight_id_or('enum', 'type') }
					20 { grammar.highlight_id_or('variant', 'property') }
					5, 10 { grammar.highlight_id_for_name('property') }
					3 { grammar.highlight_id_for_name('function') }
					2 { grammar.highlight_id_or('function.method', 'function') }
					24 { grammar.highlight_id_for_name('operator') }
					6 { grammar.highlight_id_for_name('variable') }
					14 { grammar.highlight_id_for_name('keyword') }
					else { none }
				}
			}
		}
	}
	mut runs := []HighlightRun{}
	if id := highlight { runs << HighlightRun{ range: ByteRange{ end: item.label.len }, id: id } }
	mut text := item.label.clone()
	mut detail_used := false
	if detail := item.detail {
		if detail != item.label {
			text = '${item.label} ${detail}'
			detail_used = true
		}
	}
	if !detail_used {
		if details := item.label_details {
			if description := details.description {
				if description != item.label { text = '${item.label} ${description}' }
			}
		}
	}
	mut range := ByteRange{ end: item.label.len }
	if filter := item.filter_text {
		if index := text.index(filter) {
			range = ByteRange{ start: index, end: index + filter.len }
		}
	}
	return CodeLabel{ text: text, runs: runs, filter_range: range }
}
