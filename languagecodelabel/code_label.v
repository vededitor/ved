module languagecodelabel

// Source: crates/language_core/src/code_label.rs (rank 1309).
pub enum SymbolKind {
	file = 1
	module_kind
	namespace
	package_kind
	class
	method
	property
	field
	constructor
	enum_kind
	interface_kind
	function
	variable
	constant
	string_kind
	number
	boolean
	array
	object
	key
	null_kind
	enum_member
	struct_kind
	event
	operator
	type_parameter
}

// The Rust proto_mapping macro is represented by explicit discriminants.
pub fn (kind SymbolKind) to_proto() int {
	return int(kind)
}

pub fn from_proto(value int) SymbolKind {
	if value < 1 || value > 26 {
		return .null_kind
	}
	return unsafe { SymbolKind(value) }
}

pub struct Symbol implements IClone {
pub:
	name string
	kind SymbolKind
	container_name ?string
}

pub struct ByteRange {
pub:
	start int
	end int
}

// Placeholder for the sibling highlight_map::HighlightId.
pub type HighlightId = u32

pub struct HighlightRun {
pub:
	range ByteRange
	highlight HighlightId
}

pub struct CodeLabel implements IClone {
pub:
	// The text to display.
	text string
	// Syntax highlighting runs.
	runs []HighlightRun
	// The portion of the text that should be used in fuzzy filtering.
	filter_range ByteRange
}

pub struct CodeLabelBuilder {
pub mut:
	// The text to display.
	text string
	// Syntax highlighting runs.
	runs []HighlightRun
	// The portion of the text that should be used in fuzzy filtering.
	filter_range ByteRange
}

fn valid_boundary(text &string, pos int) bool {
	return pos >= 0 && pos <= text.len && (pos == text.len || ((*text)[pos] & 0xc0) != 0x80)
}

fn valid_range(text &string, span ByteRange) bool {
	return span.start <= span.end && valid_boundary(text, span.start) && valid_boundary(text, span.end)
}

fn filter_span(text &string, label_len int, filter_text ?string) ByteRange {
	if filter := filter_text {
		if index := text.index(filter) {
			return ByteRange{start: index, end: index + filter.len}
		}
	}
	return ByteRange{end: label_len}
}

pub fn new(text string, filter_range ByteRange, runs []HighlightRun) CodeLabel {
	assert valid_range(&text, filter_range), 'invalid filter range'
	for run in runs {
		assert valid_range(&text, run.range), 'invalid run range'
	}
	return CodeLabel{text: text, runs: runs, filter_range: filter_range}
}

pub fn filtered(text string, label_len int, filter_text ?string, runs []HighlightRun) CodeLabel {
	assert label_len >= 0 && label_len <= text.len
	span := filter_span(&text, label_len, filter_text)
	return new(text, span, runs)
}

pub fn plain(text string, filter_text ?string) CodeLabel {
	length := text.len
	return filtered(text, length, filter_text, []HighlightRun{})
}

pub fn from_string(value string) CodeLabel {
	return plain(value, none)
}

pub fn from_str(value &string) CodeLabel {
	return plain(value.clone(), none)
}

pub fn (label &'a CodeLabel) text_ref['a]() &'a string {
	return &label.text
}

// Return an independent slice because callers may retain it past the label.
pub fn (label &CodeLabel) filter_text() string {
	return label.text[label.filter_range.start..label.filter_range.end].clone()
}

pub fn (mut builder CodeLabelBuilder) respan_filter_range(filter_text ?string) {
	builder.filter_range = filter_span(&builder.text, builder.text.len, filter_text)
}

pub fn (mut builder CodeLabelBuilder) push_str(text &string, highlight ?HighlightId) {
	start := builder.text.len
	builder.text += *text
	if id := highlight {
		builder.runs << HighlightRun{range: ByteRange{start: start, end: builder.text.len}, highlight: id}
	}
}

// Consumes the builder's owning fields, just as Rust build(self) does.
pub fn build(mut builder CodeLabelBuilder) CodeLabel {
	if builder.filter_range.end == 0 {
		builder.respan_filter_range(none)
	}
	return CodeLabel{text: builder.text.clone(), runs: builder.runs.clone(), filter_range: builder.filter_range}
}
