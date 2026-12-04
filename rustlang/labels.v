// SPDX-License-Identifier: GPL-3.0-or-later
module rustlang

fn rust_whitespace(r rune) bool {
	return r in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680,
		0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008,
		0x2009, 0x200a, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000]
}
fn trim_rust(value &string) string {
	runes := value.runes()
	mut first := 0
	mut last := runes.len
	for first < last && rust_whitespace(runes[first]) { first++ }
	for last > first && rust_whitespace(runes[last - 1]) { last-- }
	return runes[first..last].string()
}
pub fn sanitize_diagnostic(message &string) string {
	mut result := ''
	mut pos := 0
	for pos < message.len {
		if message[pos] == `\`` {
			mut end := pos + 1
			for end < message.len && message[end] != `\`` { end++ }
			if end > pos + 2 && end < message.len && message[end - 1] == `\n`
				&& (end + 1 == message.len || message[end + 1] == `\n`) {
				result += message[pos..end - 1] + '`'
				pos = end + 1
				continue
			}
		}
		result += message[pos..pos + 1]
		pos++
	}
	return result
}
pub fn process_diagnostics(mut diagnostics []Diagnostic) {
	for mut diagnostic in diagnostics {
		for i in 0 .. diagnostic.related_messages.len {
			diagnostic.related_messages[i] = sanitize_diagnostic(&diagnostic.related_messages[i])
		}
		if !diagnostic.is_markup {
			diagnostic.message = sanitize_diagnostic(&diagnostic.message)
		}
	}
}
pub fn diagnostic_message_to_markdown(message &string) string {
	mut result := ''
	mut pos := 0
	for pos < message.len {
		if message[pos] == `\n` {
			result += '\n\n'
			pos++
			for pos < message.len && message[pos] == ` ` { pos++ }
		} else {
			result += message[pos..pos + 1]
			pos++
		}
	}
	return result
}
fn highlights(host &Host, source &string, range Range) ?[]HighlightRun {
	reply := call(host, &Request{op: .highlight, text: source.clone(), range: range}) or {
		return none
	}
	if !reply.present { return none }
	return reply.runs.clone()
}
fn mk_label(completion &Completion, text string, fallback Range, runs []HighlightRun) CodeLabel {
	mut filter_range := fallback
	mut found := false
	if completion.filter_text.present {
		if ix := text.index(completion.filter_text.value) {
			filter_range = Range{ix, ix + completion.filter_text.value.len}
			found = true
		}
	}
	if !found {
		if ix := text.index(completion.label) {
			filter_range = Range{ix, ix + completion.label.len}
		}
	}
	return CodeLabel{text: text, filter_range: filter_range, runs: runs}
}
fn full_signature_name(signature &string) ?Range {
	mut start := 0
	for start + 3 < signature.len {
		if signature[start..].starts_with('fn ') {
			mut end := start + 3
			for end < signature.len && signature[end] != `(` && signature[end] != `\n` {
				end++
			}
			if end > start + 3 && end < signature.len && signature[end] == `(` {
				return Range{start + 3, end}
			}
		}
		start++
	}
	return none
}
struct OpenPlaceholder {
	snippet_text_end int
	label_run_start int
}
pub fn snippet_label(snippet &Snippet) CodeLabel {
	mut label := ''
	mut runs := []HighlightRun{}
	mut text_pos := 0
	mut ranges := []Range{}
	// We never display the final tabstop.
	for stop in snippet.tabstops[..snippet.tabstops.len - 1] {
		ranges << stop.ranges
	}
	ranges.sort_with_compare(fn (a &Range, b &Range) int {
		if a.start != b.start { return a.start - b.start }
		return b.end - a.end
	})
	// Placeholders may nest, e.g. $2 inside the first quoted placeholder.
	mut open := []OpenPlaceholder{}
	for range in ranges {
		for open.len > 0 {
			last := open[open.len - 1]
			if last.snippet_text_end > range.start { break }
			label += snippet.text[text_pos..last.snippet_text_end]
			text_pos = last.snippet_text_end
			runs << HighlightRun{Range{last.label_run_start, label.len}, 'tabstop_replace'}
			open.delete_last()
		}
		label += snippet.text[text_pos..range.start]
		text_pos = range.start
		if range.start == range.end {
			start := label.len
			label += '…'
			runs << HighlightRun{Range{start, label.len}, 'tabstop_insert'}
		} else {
			open << OpenPlaceholder{range.end, label.len}
		}
	}
	for open.len > 0 {
		last := open.pop()
		label += snippet.text[text_pos..last.snippet_text_end]
		text_pos = last.snippet_text_end
		runs << HighlightRun{Range{last.label_run_start, label.len}, 'tabstop_replace'}
	}
	label += snippet.text[text_pos..]
	runs.sort_with_compare(fn (a &HighlightRun, b &HighlightRun) int {
		if a.range.start != b.range.start { return a.range.start - b.range.start }
		return b.range.end - a.range.end
	})
	return CodeLabel{text: label, runs: runs}
}
pub fn (adapter &Adapter) label_for_completion(completion &Completion) ?CodeLabel {
	// rust-analyzer names these detail left/right by their expected rendering side.
	// The right detail normally contains the completed item's signature.
	right := if completion.label_description.present {
		completion.label_description.clone()
	} else { completion.detail.clone() }
	signature := trim_rust(&right.value)
	// The left detail normally contains alias and import information.
	mut left := completion.label_detail.clone()
	mut label := CodeLabel{}
	if right.present && completion.kind == .field {
		text := completion.label + ': ' + signature
		prefix := 'struct S { '
		source := prefix + text + ' }'
		runs := highlights(&adapter.host, &source, Range{prefix.len, prefix.len + text.len})?
		label = mk_label(completion, text.clone(), Range{0, completion.label.len}, runs)
	} else if right.present && completion.kind in [.constant, .variable] && !completion.is_snippet {
		text := completion.label + ': ' + signature
		prefix := 'let '
		source := prefix + text + ' = ();'
		runs := highlights(&adapter.host, &source, Range{prefix.len, prefix.len + text.len})?
		label = mk_label(completion, text.clone(), Range{0, completion.label.len}, runs)
	} else if completion.kind in [.function, .method] {
		mut prefix := Text{}
		for value in ['async fn', 'async unsafe fn', 'const fn', 'const unsafe fn', 'unsafe fn', 'fn'] {
			if right.present && signature.starts_with(value) {
				prefix = Text{present: true, value: value.clone()}
				break
			}
		}
		name := if completion.label.ends_with('(…)') {
			completion.label[..completion.label.len - '(…)'.len]
		} else if completion.label.ends_with('()') {
			completion.label[..completion.label.len - 2]
		} else { completion.label.clone() }
		match_range := full_signature_name(&signature)
		if matched := match_range {
			if right.present && signature.contains(name) {
				runs := highlights(&adapter.host, &signature, Range{0, signature.len})?
				label = mk_label(completion, signature.clone(), matched, runs)
			} else if prefix.present {
				text := name + signature[prefix.value.len..]
				source := prefix.value + ' ' + text + ' {}'
				start := prefix.value.len + 1
				runs := highlights(&adapter.host, &source, Range{start, start + text.len})?
				label = mk_label(completion, text.clone(), Range{0, name.len}, runs)
			} else if !left.present { return none }
			else { label = mk_label(completion, completion.label.clone(), Range{0, completion.label.len}, []) }
		} else if prefix.present {
			text := name + signature[prefix.value.len..]
			source := prefix.value + ' ' + text + ' {}'
			start := prefix.value.len + 1
			runs := highlights(&adapter.host, &source, Range{start, start + text.len})?
			label = mk_label(completion, text.clone(), Range{0, name.len}, runs)
		} else if right.present && signature.starts_with('macro_rules! ') {
			runs := highlights(&adapter.host, &completion.label, Range{0, completion.label.len})?
			label = mk_label(completion, completion.label.clone(), Range{0, completion.label.len}, runs)
		} else if !left.present { return none }
		else { label = mk_label(completion, completion.label.clone(), Range{0, completion.label.len}, []) }
	} else {
		mut used_snippet := false
		if completion.is_snippet && completion.text_edit.present {
			if reply := call(&adapter.host, &Request{op: .parse_snippet, text: completion.text_edit.value.clone()}) {
				if reply.present && reply.snippet.tabstops.len > 1 {
					mut rendered := snippet_label(&reply.snippet)
					// Include the left detail only when it does not repeat the snippet.
					if left.present && left.value == completion.text_edit.value { left = Text{} }
					runs := highlights(&adapter.host, &rendered.text, Range{0, rendered.text.len})?
					rendered.runs << runs
					label = mk_label(completion, rendered.text.clone(), Range{0, rendered.text.len}, rendered.runs.clone())
					used_snippet = true
				}
			}
		}
		if !used_snippet {
			highlight := match completion.kind {
				.struct_, .interface_, .enum_ { 'type' }
				.enum_member { 'variant' }
				.keyword { 'keyword' }
				.value, .constant { 'constant' }
				else { '' }
			}
			mut runs := []HighlightRun{}
			if highlight.len > 0 {
				reply := call(&adapter.host, &Request{op: .highlight_id, text: highlight}) or { return none }
				if !reply.present { return none }
				end := completion.label.last_index('(') or { completion.label.len }
				runs << HighlightRun{Range{0, end}, reply.text.clone()}
			} else if !left.present && completion.kind != .snippet { return none }
			label = mk_label(completion, completion.label.clone(), Range{0, completion.label.len}, runs)
		}
	}
	if left.present {
		label.text += ' '
		if !left.value.starts_with('(') { label.text += '(' }
		label.text += left.value
		if !left.value.ends_with(')') { label.text += ')' }
	}
	return label
}
pub fn (adapter &Adapter) label_for_symbol(symbol &Symbol) ?CodeLabel {
	mut prefix := ''
	mut suffix := ''
	match symbol.kind {
		.method, .function { prefix = 'fn '; suffix = '();' }
		.struct_ { prefix = 'struct '; suffix = ';' }
		.enum_ { prefix = 'enum '; suffix = '{}' }
		.interface_ { prefix = 'trait '; suffix = '{}' }
		.constant { prefix = 'const '; suffix = ':()=();' }
		.module_ { prefix = 'mod '; suffix = ';' }
		.package { prefix = 'extern crate '; suffix = ';' }
		.type_parameter { prefix = 'type '; suffix = '=();' }
		.enum_member {
			prefix = 'enum E {'
			source := prefix + symbol.name + '}'
			runs := highlights(&adapter.host, &source, Range{prefix.len, prefix.len + symbol.name.len})?
			return CodeLabel{text: symbol.name.clone(), filter_range: Range{0, symbol.name.len}, runs: runs}
		}
		.unknown { return none }
	}
	filter := Range{prefix.len, prefix.len + symbol.name.len}
	text := prefix + symbol.name
	source := text + suffix
	runs := highlights(&adapter.host, &source, Range{0, filter.end})?
	return CodeLabel{text: text, filter_range: filter, runs: runs}
}
