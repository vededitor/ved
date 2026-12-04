// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/markdown/src/parser.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb.
module markdownparser

import sync.arc

pub const max_duplicate_heading_slugs = 128
pub const parse_options = ParserOptions{}

// Owned strings returned by pulldown-cmark become immutable shared text.
// The zero-or-one array permits a default empty SharedString without a null
// Arc. Cloning a nonempty value retains the same allocation.
pub struct SharedText implements IClone {
	owners []arc.Arc[string]
}

pub fn shared_text(text string) SharedText {
	$if !ownership ? {
		$compile_error('markdownparser requires V -ownership')
	}
	return SharedText{owners: [arc.new(text)]}
}

pub fn (text &SharedText) clone() SharedText {
	if text.owners.len == 0 { return SharedText{} }
	return SharedText{owners: [text.owners[0].clone()]}
}

pub fn (text &SharedText) copy_text() string {
	if text.owners.len == 0 { return '' }
	return text.owners[0].get().clone()
}

// A present view borrows the real Arc allocation through this owner. The
// optional empty case avoids manufacturing a reference for a default value.
pub fn (text &'a SharedText) borrow['a]() ?&'a string {
	if text.owners.len == 0 { return none }
	return text.owners[0].get()
}

pub fn (text &SharedText) strong_count() u64 {
	if text.owners.len == 0 { return 0 }
	return text.owners[0].strong_count()
}

pub struct SourceRange {
pub mut:
	start int
	end int
}

pub fn (range SourceRange) is_empty() bool { return range.start >= range.end }

pub enum Alignment { none left center right }
pub enum BlockQuoteKind { note tip important warning caution }
pub enum MetadataBlockKind { yaml_style pluses_style }
pub enum LinkType {
	inline
	reference
	reference_unknown
	collapsed
	collapsed_unknown
	shortcut
	shortcut_unknown
	autolink
	email
	wiki_link
}

pub enum TagKind {
	paragraph
	heading
	block_quote
	code_block
	html_block
	list
	item
	footnote_definition
	table
	table_head
	table_row
	table_cell
	emphasis
	strong
	strikethrough
	superscript
	subscript
	link
	image
	metadata_block
	definition_list
	definition_list_title
	definition_list_definition
}

pub enum CodeBlockKind { indented fenced fenced_lang fenced_src }

pub struct LineCol {
pub:
	line u32
	col ?u32
}

pub struct LineColRange {
pub:
	start LineCol
	end LineCol
}

// Typed contract for the sibling path_range::PathWithRange.
pub struct PathWithRange implements IClone {
pub:
	path SharedText
	range ?LineColRange
}

pub struct HeadingAttribute implements IClone {
pub:
	key SharedText
	value ?SharedText
}

pub struct CodeBlockMetadata {
pub:
	content_range SourceRange
	line_count int
	is_fenced_closed bool
}

// Tags for elements that can contain other elements. The discriminant chooses
// the associated fields; this is the data-preserving lowering of Rust's enum.
pub struct MarkdownTag implements IClone {
pub mut:
	kind TagKind
	level int = 1
	identifier ?SharedText
	classes []SharedText
	attrs []HeadingAttribute
	quote_kind ?BlockQuoteKind
	code_kind CodeBlockKind
	code_language SharedText
	code_path ?PathWithRange
	code_metadata CodeBlockMetadata
	list_start ?u64
	label SharedText
	alignments []Alignment
	link_type LinkType
	dest_url SharedText
	title SharedText
	link_id SharedText
	metadata_kind MetadataBlockKind
}

pub struct MarkdownTagEnd {
pub:
	kind TagKind
	level int = 1
	quote_kind ?BlockQuoteKind
	list_ordered bool
	metadata_kind MetadataBlockKind
}

pub enum EventKind {
	start
	end
	text
	substituted_text
	code
	substituted_code
	html
	inline_html
	footnote_reference
	soft_break
	hard_break
	rule
	task_list_marker
	root_start
	root_end
}

// A static-lifetime equivalent of pulldown_cmark::Event so we can cache the
// parse result for rendering without resorting to unsafe lifetime coercion.
// Text/Code use their SpannedEvent source range; substituted variants own text.
pub struct MarkdownEvent implements IClone {
pub:
	kind EventKind
	tag MarkdownTag
	end_tag MarkdownTagEnd
	text string
	label SharedText
	checked bool
	root_index int
}

pub struct SpannedEvent implements IClone {
pub:
	range SourceRange
	event MarkdownEvent
}

pub struct MetadataRow {
pub:
	key SourceRange
	value SourceRange
}

pub struct ParsedMetadataBlock implements IClone {
pub:
	content_range SourceRange
	rows ?[]MetadataRow
}

// The HTML sibling's real tree is retained as an owned host payload. The
// markdown state machine treats it opaquely, just as the Rust source does.
pub struct ParsedHtmlBlock implements IClone {
pub:
	content_range SourceRange
	payload string
}

pub struct ParsedMarkdownData implements Owned, IClone {
pub:
	events []SpannedEvent
	language_names map[string]SharedText
	language_paths map[string]SharedText
	root_block_starts []int
	html_blocks map[int]ParsedHtmlBlock
	metadata_blocks map[int]ParsedMetadataBlock
	heading_slugs map[string]int
	footnote_definitions map[string]int
	// Source spans of link reference definitions ([id]: https://example.com), which are
	// consumed by the parser and never appear in any event range.
	link_definition_spans []SourceRange
	has_untagged_code_block bool
}

struct ParseState {
mut:
	events []SpannedEvent
	root_block_starts []int
	depth int
}

// All eleven enabled pulldown-cmark options are explicit at the host boundary.
// Math, definition-list syntax, and wikilinks remain disabled.
pub struct ParserOptions {
pub:
	tables bool = true
	footnotes bool = true
	strikethrough bool = true
	tasklists bool = true
	smart_punctuation bool = true
	heading_attributes bool = true
	pluses_delimited_metadata_blocks bool = true
	old_footnotes bool = true
	gfm bool = true
	superscript bool = true
	subscript bool = true
	yaml_style_metadata_blocks bool
}

pub enum RawEventKind {
	start
	end
	text
	code
	html
	inline_html
	footnote_reference
	soft_break
	hard_break
	rule
	task_list_marker
	inline_math
	display_math
}

pub struct RawAttribute implements IClone {
pub:
	key string
	value ?string
}

pub struct RawTag implements IClone {
pub:
	kind TagKind
	level int = 1
	identifier ?string
	classes []string
	attrs []RawAttribute
	quote_kind ?BlockQuoteKind
	code_fenced bool
	code_info string
	list_start ?u64
	label string
	alignments []Alignment
	link_type LinkType
	dest_url string
	title string
	link_id string
	metadata_kind MetadataBlockKind
}

// All ranges are UTF-8 byte offsets relative to the exact input passed to
// ParserHost.parse. Text contains pulldown-cmark's decoded CowStr value.
pub struct RawSpannedEvent implements IClone {
pub mut:
	range SourceRange
	kind RawEventKind
	tag RawTag
	end_tag MarkdownTagEnd
	text string
	checked bool
}

pub struct RawParse implements IClone {
pub:
	events []RawSpannedEvent
	reference_definitions []SourceRange
}

pub struct HtmlParseResult implements IClone {
pub:
	block ?ParsedHtmlBlock
}

// Missing modules are kept behind typed operations. Implementations must
// return owned results and may borrow input only for the duration of the call.
pub interface ParserHost {
	parse(text &string, options ParserOptions) !RawParse
	links(text &string) ![]SourceRange
	parse_html_block(text &string, range SourceRange) !HtmlParseResult
	heading_slug(text &string) !string
	path_with_range(text &string) !PathWithRange
}

pub struct MissingParserHost {}

pub fn (_ &MissingParserHost) parse(_ &string, _ ParserOptions) !RawParse {
	return error('pulldown-cmark parser adapter is not installed')
}
pub fn (_ &MissingParserHost) links(_ &string) ![]SourceRange {
	return error('linkify URL finder adapter is not installed')
}
pub fn (_ &MissingParserHost) parse_html_block(_ &string, _ SourceRange) !HtmlParseResult {
	return error('HTML block parser adapter is not installed')
}
pub fn (_ &MissingParserHost) heading_slug(_ &string) !string {
	return error('util::markdown::generate_heading_slug adapter is not installed')
}
pub fn (_ &MissingParserHost) path_with_range(_ &string) !PathWithRange {
	return error('path_range::PathWithRange adapter is not installed')
}

// BTreeMap iteration in Rust is ascending; callers use these offsets when
// traversing the HTML or metadata block tables in document order.
pub fn (data &ParsedMarkdownData) html_block_offsets() []int {
	mut offsets := data.html_blocks.keys()
	offsets.sort()
	return offsets
}

pub fn (data &ParsedMarkdownData) metadata_block_offsets() []int {
	mut offsets := data.metadata_blocks.keys()
	offsets.sort()
	return offsets
}
