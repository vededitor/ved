// SPDX-License-Identifier: GPL-3.0-or-later
module pythonlang

pub fn semantic_token_rules(host &Host) !Json {
	// The grammar asset loader and comment-tolerant settings parser are siblings.
	result := call(host, &Request{ op: .semantic_rules, path: 'python/semantic_token_rules.json' })!
	if !result.present { return error('missing python/semantic_token_rules.json') }
	return result.value.clone()
}

pub fn process_pyright_completions(mut items []Completion) {
	for mut item in items {
		named := item.label.ends_with('=')
		dunder := item.label.starts_with('__') && item.label.ends_with('__')
		visibility := if dunder {
			'3'
		} else if item.label.starts_with('__') {
			'2'
		} else if item.label.starts_with('_') {
			'1'
		} else {
			'0'
		}
		source := if item.detail.present && item.detail.value == 'Auto-import' { '1' } else { '0' }
		// Kind priority is below argument, source and visibility priority.
		kind := if !item.has_kind {
			'z'
		} else {
			match item.kind {
				.keyword { '0' }
				.enum_member { '1' }
				.field { '2' }
				.property { '3' }
				.variable { '4' }
				.constant { '5' }
				.method, .function { '6' }
				.class { '7' }
				.module { '8' }
				else { 'z' }
			}
		}
		argument := if named { '0' } else { '1' }
		item.sort_text = Text{ present: true, value: argument + source + visibility + kind + item.label }
	}
}

pub fn (adapter &Adapter) process_completions(mut items []Completion) {
	if adapter.kind in [.pyright, .basedpyright] {
		process_pyright_completions(mut items)
	} else if adapter.kind == .pylsp {
		for mut item in items {
			priority := if item.label.ends_with('=') { '0' } else { '1' }
			old := if item.sort_text.present {
				item.sort_text.value.clone()
			} else {
				item.label.clone()
			}
			item.sort_text = Text{ present: true, value: priority + old }
		}
	}
	// Pyrefly's source implementation intentionally leaves completions unchanged.
}

pub fn highlight_id_for_completion(kind CompletionKind, grammar &Grammar) HighlightId {
	name := match kind {
		.method { 'function.method.call' }
		.function { 'function.call' }
		.class { 'type' }
		.constant { 'constant' }
		.variable { 'variable' }
		else { return HighlightId{} }
	}
	if name in grammar.highlights {
		return HighlightId{ supported: true, present: true, id: grammar.highlights[name] }
	}
	return HighlightId{ supported: true }
}

fn filtered_label(host &Host, item &Completion, text string, highlights &[]HighlightRun) !Label {
	result := call(host, &Request{ op: .filtered_label, text: text.clone(), depth: item.label.len, filter: item.filter_text.clone(), highlights: highlights.clone() })!
	return result.label.clone()
}

pub fn label_for_pyright_completion(item &Completion, grammar &Grammar, host &Host) !Label {
	if !grammar.present || !item.has_kind { return Label{} }
	id := highlight_id_for_completion(item.kind, grammar)
	if !id.supported { return Label{} }
	mut text := item.label.clone()
	if item.label_description.present { text += ' ' + item.label_description.value }
	mut runs := []HighlightRun{}
	if id.present { runs << HighlightRun{ range: Range{ end: item.label.len }, id: id.id } }
	return filtered_label(host, item, text.clone(), &runs)
}

pub fn (adapter &Adapter) label_for_completion(item &Completion, grammar &Grammar) !Label {
	if adapter.kind in [.pyright, .basedpyright] {
		return label_for_pyright_completion(item, grammar, &adapter.host)
	}
	if !grammar.present || !item.has_kind { return Label{} }
	mut id := highlight_id_for_completion(item.kind, grammar)
	if adapter.kind == .pyrefly {
		name := match item.kind {
			.method { 'function.method' }
			.function { 'function' }
			.class { 'type' }
			.constant { 'constant' }
			else { return Label{} }
		}
		if name !in grammar.highlights { return Label{} }
		id = HighlightId{ supported: true, present: true, id: grammar.highlights[name] }
	}
	if !id.supported || (!id.present && adapter.kind in [.pylsp, .pyrefly]) { return Label{} }
	mut text := item.label.clone()
	if adapter.kind == .ty && item.label_detail.present { text += ' ' + item.label_detail.value }
	mut runs := []HighlightRun{}
	if id.present { runs << HighlightRun{ range: Range{ end: item.label.len }, id: id.id } }
	return filtered_label(&adapter.host, item, text.clone(), &runs)
}

pub fn label_for_python_symbol(symbol &Symbol, host &Host) !Label {
	mut text := ''
	mut start := 0
	match symbol.kind {
		.method, .function {
			text = 'def ' + symbol.name + '():\n'
			start = 4
		}
		.class {
			text = 'class ' + symbol.name + ':'
			start = 6
		}
		.constant { text = symbol.name + ' = 0' }
		else { return Label{} }
	}
	end := start + symbol.name.len
	highlighted := call(host, &Request{ op: .highlight, text: text.clone(), range: Range{ end: end } })!
	return Label{ present: true, text: text[..end], filter_range: Range{ start: start, end: end }, highlights: highlighted.highlights.clone() }
}

pub fn (adapter &Adapter) label_for_symbol(symbol &Symbol) !Label {
	return label_for_python_symbol(symbol, &adapter.host)
}
