// SPDX-License-Identifier: GPL-3.0-or-later
module extensionlspadapter

import json2

pub struct Range implements Copy { pub: start int end int }
pub struct HighlightRun implements Copy { pub: range Range id u32 }
pub enum SpanKind { code_range literal }
pub struct CodeLabelSpan implements IClone {
pub:
	kind SpanKind
	range Range
	text string
	highlight_name ?string
}
pub struct ExtensionCodeLabel implements IClone {
pub:
	code string
	spans []CodeLabelSpan
	filter_range Range
}
pub struct OptionalLabel { pub: value ?ExtensionCodeLabel }
pub struct CodeLabel {
pub:
	text string
	filter_range Range
	runs []HighlightRun
}
pub struct OptionalCodeLabel { pub: value ?CodeLabel }
pub interface Highlighter {
	highlight_text_resolved(code &string) []HighlightRun
	highlight_id_for_name(name &string) ?u32
}
pub struct Language {
pub:
	has_grammar bool
	highlighter Highlighter
}
pub struct PlainTextHighlighter {}
pub fn (highlighter &PlainTextHighlighter) highlight_text_resolved(code &string) []HighlightRun { return []HighlightRun{} }
pub fn (highlighter &PlainTextHighlighter) highlight_id_for_name(name &string) ?u32 { return none }
pub fn plain_text_language() Language { return Language{ highlighter: PlainTextHighlighter{} } }
fn valid_range(text &string, range Range) bool {
	if range.start < 0 || range.end < range.start || range.end > text.len { return false }
	return (range.start == text.len || ((*text)[range.start] & 0xc0) != 0x80) && (range.end == text.len || ((*text)[range.end] & 0xc0) != 0x80)
}
pub fn labels_from_extension(labels []OptionalLabel, language &Language) []OptionalCodeLabel {
	mut result := []OptionalCodeLabel{}
	for wrapper in labels {
		if label := wrapper.value {
			runs := if label.code.len == 0 { []HighlightRun{} } else { language.highlighter.highlight_text_resolved(&label.code) }
			result << OptionalCodeLabel{ value: build_code_label(&label, &runs, language) }
		} else { result << OptionalCodeLabel{} }
	}
	return result
}
pub fn build_code_label(label &ExtensionCodeLabel, parsed_runs &[]HighlightRun, language &Language) ?CodeLabel {
	mut text := ''
	mut runs := []HighlightRun{}
	for span in label.spans {
		if span.kind == .code_range {
			if !valid_range(&label.code, span.range) { return none }
			mut input_ix := span.range.start
			mut output_ix := text.len
			for run in parsed_runs {
				if run.range.start >= span.range.end { break }
				if run.range.end <= input_ix { continue }
				if run.range.start > input_ix {
					length := run.range.start - input_ix
					output_ix += length
					input_ix += length
				}
				end := if span.range.end < run.range.end { span.range.end } else { run.range.end }
				length := end - input_ix
				runs << HighlightRun{ range: Range{ start: output_ix, end: output_ix + length }, id: run.id }
				output_ix += length
				input_ix += length
			}
			text += label.code[span.range.start..span.range.end]
		} else {
			if language.has_grammar { if name := span.highlight_name { if id := language.highlighter.highlight_id_for_name(&name) { runs << HighlightRun{ range: Range{ start: text.len, end: text.len + span.text.len }, id: id } } } }
			text += span.text
		}
	}
	if !valid_range(&text, label.filter_range) { return none }
	return CodeLabel{ text: text, filter_range: label.filter_range, runs: runs }
}
pub struct CompletionLabelDetails implements IClone { pub: detail ?string description ?string }
pub struct LspCompletion implements IClone {
pub:
	label string
	label_details ?CompletionLabelDetails
	detail ?string
	kind ?i32
	insert_text_format ?i32
}
pub enum CompletionKindTag { text method function_ constructor field variable class interface_ module_ property unit value enum_ keyword snippet color file reference folder enum_member constant struct_ event operator type_parameter other }
pub struct CompletionKind implements Copy { pub: kind CompletionKindTag other i32 }
pub enum InsertTextFormatTag { plain_text snippet other }
pub struct InsertTextFormat implements Copy { pub: kind InsertTextFormatTag other i32 }
pub struct Completion {
pub:
	label string
	label_details ?CompletionLabelDetails
	detail ?string
	kind ?CompletionKind
	insert_text_format ?InsertTextFormat
}
pub fn lsp_completion_to_extension(value LspCompletion) Completion {
	return Completion{ label: value.label, label_details: if details := value.label_details { ?CompletionLabelDetails(lsp_completion_item_label_details_to_extension(details.clone())) } else { ?CompletionLabelDetails(none) }, detail: value.detail, kind: if kind := value.kind { ?CompletionKind(lsp_completion_item_kind_to_extension(kind)) } else { ?CompletionKind(none) }, insert_text_format: if format := value.insert_text_format { ?InsertTextFormat(lsp_insert_text_format_to_extension(format)) } else { ?InsertTextFormat(none) } }
}
pub fn lsp_completion_item_label_details_to_extension(value CompletionLabelDetails) CompletionLabelDetails { return value }
pub fn lsp_completion_item_kind_to_extension(value i32) CompletionKind {
	kind := match value {
		1 { CompletionKindTag.text } 2 { .method } 3 { .function_ } 4 { .constructor } 5 { .field }
		6 { .variable } 7 { .class } 8 { .interface_ } 9 { .module_ } 10 { .property }
		11 { .unit } 12 { .value } 13 { .enum_ } 14 { .keyword } 15 { .snippet }
		16 { .color } 17 { .file } 18 { .reference } 19 { .folder } 20 { .enum_member }
		21 { .constant } 22 { .struct_ } 23 { .event } 24 { .operator } 25 { .type_parameter } else { .other }
	}
	return CompletionKind{ kind: kind, other: if kind == .other { extract_int(value) } else { 0 } }
}
pub fn lsp_insert_text_format_to_extension(value i32) InsertTextFormat {
	return match value { 1 { InsertTextFormat{ kind: .plain_text } } 2 { InsertTextFormat{ kind: .snippet } } else { InsertTextFormat{ kind: .other, other: extract_int(value) } } }
}
pub enum SymbolKind { file module_ namespace package class method property field constructor enum_ interface_ function_ variable constant string_ number boolean array object key null_ enum_member struct_ event operator type_parameter }
pub struct Symbol implements IClone { pub: name string kind SymbolKind container_name ?string }
pub fn symbol_kind_to_extension(value SymbolKind) SymbolKind {
	// Both public symbol contracts have the same exhaustive variants. The match
	// ensures adding a variant requires updating the conversion explicitly.
	return match value {
		.file { .file } .module_ { .module_ } .namespace { .namespace } .package { .package }
		.class { .class } .method { .method } .property { .property } .field { .field }
		.constructor { .constructor } .enum_ { .enum_ } .interface_ { .interface_ } .function_ { .function_ }
		.variable { .variable } .constant { .constant } .string_ { .string_ } .number { .number }
		.boolean { .boolean } .array { .array } .object { .object } .key { .key } .null_ { .null_ }
		.enum_member { .enum_member } .struct_ { .struct_ } .event { .event } .operator { .operator } .type_parameter { .type_parameter }
	}
}
pub fn extract_int[T](value T) i32 { return json2.decode[i32](json2.encode(value), strict: true) or { -1 } }
