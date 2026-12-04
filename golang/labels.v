// SPDX-License-Identifier: GPL-3.0-or-later
module golang

import encoding.utf8

pub fn adjust_runs(delta int, runs &[]Run) []Run {
	mut result := []Run{}
	for run in runs {
		result << Run{ range: Range{ start: run.range.start + delta, end: run.range.end + delta }, id: run.id.clone() }
	}
	return result
}

fn filter_range(text &string, label_len int, filter &Text) Range {
	if filter.present {
		if start := text.index(filter.value) {
			return Range{ start: start, end: start + filter.value.len }
		}
	}
	return Range{ end: label_len }
}

pub fn (a &Adapter) label_for_completion(item &Completion) ?CodeLabel {
	// Gopls returns nested fields and methods as completions.
	// To syntax highlight these, combine their final component
	// with their detail.
	if !item.detail.present { return none }
	name_offset := item.label.last_index('.') or { 0 }
	mut text := ''
	mut source := ''
	mut offset := 0
	mut shift := name_offset
	match item.kind {
		.module_ {
			text = '${item.label} ${item.detail.value}'
			source = 'import ${text}'
			offset = 7
			shift = 0
		}
		.constant, .variable {
			text = '${item.label} ${item.detail.value}'
			source = 'var ${text[name_offset..]} ${item.detail.value}'
			offset = 4
		}
		.struct_ {
			text = '${item.label} struct {}'
			source = 'type ${text[name_offset..]}'
			offset = 5
		}
		.interface_ {
			text = '${item.label} interface {}'
			source = 'type ${text[name_offset..]}'
			offset = 5
		}
		.field {
			text = '${item.label} ${item.detail.value}'
			source = 'type T struct { ${text[name_offset..]} }'
			offset = 16
		}
		.function, .method {
			if !item.detail.value.starts_with('func') { return none }
			text = item.label + item.detail.value[4..]
			source = 'func ${text[name_offset..]} {}'
			offset = 5
		}
		else { return none }
	}
	reply := call(&a.host, &Request{ op: .highlight, text: source.clone(), range: Range{ start: offset, end: offset + text.len - name_offset } }) or { return none }
	return CodeLabel{ text: text.clone(), filter_range: filter_range(&text, item.label.len, &item.filter_text), runs: adjust_runs(shift, &reply.runs) }
}

pub fn (a &Adapter) label_for_symbol(symbol &Symbol) ?CodeLabel {
	mut text := ''
	mut start := 0
	mut full := false
	match symbol.kind {
		.method, .function {
			text = 'func ${symbol.name} () {}'
			start = 5
		}
		.struct_ {
			text = 'type ${symbol.name} struct {}'
			start = 5
			full = true
		}
		.interface_ {
			text = 'type ${symbol.name} interface {}'
			start = 5
			full = true
		}
		.class {
			text = 'type ${symbol.name} T'
			start = 5
		}
		.constant {
			text = 'const ${symbol.name} = nil'
			start = 6
		}
		.variable {
			text = 'var ${symbol.name} = nil'
			start = 4
		}
		.module_ {
			text = 'package ${symbol.name}'
			start = 8
		}
		else { return none }
	}
	end := if full { text.len } else { start + symbol.name.len }
	runs := call(&a.host, &Request{ op: .highlight, text: text.clone(), range: Range{ end: end } }) or { return none }
	return CodeLabel{ text: text[..end], filter_range: Range{ start: start, end: start + symbol.name.len }, runs: runs.runs.clone() }
}

pub fn (a &Adapter) diagnostic_message_to_markdown(message &string) string {
	mut result := ''
	chars := message.runes()
	mut i := 0
	for i < chars.len {
		if chars[i] == `\n` {
			result += '\n\n'
			i++
			for i < chars.len && utf8.is_space(chars[i]) { i++ }
		} else {
			result += chars[i].str()
			i++
		}
	}
	return result
}
