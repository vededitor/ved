module markdownhtmlparser

pub struct SourceRange {
pub:
	start int
	end   int
}

pub enum TextAlign {
	left
	center
	right
}

pub enum Alignment {
	none
	left
	center
	right
}

pub enum LengthKind {
	pixels
	relative
}

pub struct DefiniteLength {
pub:
	kind  LengthKind
	value f32
}

pub struct ParsedHtmlBlock {
pub:
	source_range SourceRange
	children     []ParsedHtmlElement
}

pub type ParsedHtmlElement = HtmlImage
	| ParsedHtmlBlockQuote
	| ParsedHtmlHeading
	| ParsedHtmlList
	| ParsedHtmlParagraph
	| ParsedHtmlTable
pub type HtmlParagraphChunk = HtmlImage | ParsedHtmlText

pub struct ParsedHtmlParagraph {
pub:
	text_align ?TextAlign
	contents   []HtmlParagraphChunk
}

pub struct ParsedHtmlHeading {
pub:
	source_range SourceRange
	level        int
	contents     []HtmlParagraphChunk
	text_align   ?TextAlign
}

pub struct ParsedHtmlList {
pub:
	source_range SourceRange
	depth        u16
	ordered      bool
	items        []ParsedHtmlListItem
}

pub struct ParsedHtmlListItem {
pub:
	source_range SourceRange
	item_type    ParsedHtmlListItemType
	content      []ParsedHtmlElement
}

pub struct ParsedHtmlListItemType {
pub:
	ordered bool
	index   u64
}

pub struct ParsedHtmlTable {
pub:
	source_range SourceRange
	header       []ParsedHtmlTableRow
	body         []ParsedHtmlTableRow
	caption      ?[]HtmlParagraphChunk
}

pub struct ParsedHtmlTableRow {
pub:
	columns []ParsedHtmlTableColumn
}

pub struct ParsedHtmlTableColumn {
pub:
	col_span  u64
	row_span  u64
	is_header bool
	children  []HtmlParagraphChunk
	alignment Alignment
}

pub struct ParsedHtmlBlockQuote {
pub:
	source_range SourceRange
	children     []ParsedHtmlElement
}

pub struct Ranged[T] {
pub:
	range SourceRange
	item  T
}

pub struct ParsedHtmlText {
pub:
	source_range SourceRange
pub mut:
	contents   string
	highlights []Ranged[HtmlHighlightStyle]
	links      []Ranged[string]
}

pub struct HtmlHighlightStyle {
pub mut:
	italic        bool
	underline     bool
	strikethrough bool
	weight        f32 = 400
	link          bool
	oblique       bool
}

pub struct HtmlImage {
pub:
	dest_url     string
	source_range SourceRange
pub mut:
	alt_text ?string
	width    ?DefiniteLength
	height   ?DefiniteLength
}

pub struct ParseHtmlNodeContext {
pub:
	list_item_depth u16 = 1
}

pub fn (element &ParsedHtmlElement) source_range() ?SourceRange {
	return match element {
		ParsedHtmlParagraph {
			if element.contents.len == 0 { return none }
			match element.contents[0] {
				HtmlImage { element.contents[0].source_range }
				ParsedHtmlText { element.contents[0].source_range }
			}
		}
		HtmlImage { element.source_range }
		ParsedHtmlHeading { element.source_range }
		ParsedHtmlList { element.source_range }
		ParsedHtmlTable { element.source_range }
		ParsedHtmlBlockQuote { element.source_range }
	}
}

pub fn new_image(dest_url string, source_range SourceRange) HtmlImage {
	return HtmlImage{ dest_url: dest_url, source_range: source_range }
}

pub fn (mut image HtmlImage) set_alt_text(alt_text string) { image.alt_text = alt_text }

pub fn (mut image HtmlImage) set_width(width DefiniteLength) { image.width = width }

pub fn (mut image HtmlImage) set_height(height DefiniteLength) { image.height = height }

pub fn default_context() ParseHtmlNodeContext { return ParseHtmlNodeContext{ list_item_depth: 1 } }

// Typed ports of html5ever/rcdom and the sibling HTML minifier. Nodes are an
// immutable owned tree; walking borrows nodes and produces independent output.
pub enum NodeKind {
	document
	text
	comment
	element
	other
}

pub struct HtmlAttribute {
pub:
	name  string
	value string
}

@[heap]
pub struct HtmlNode {
pub:
	kind       NodeKind
	name       string
	contents   string
	attributes []HtmlAttribute
	children   []HtmlNode
}

pub struct MinifierOptions {
pub:
	omit_doctype        bool
	collapse_whitespace bool
}

pub interface HtmlBackend {
	minify(source &string, options MinifierOptions) !string
	parse(source &string) !HtmlNode
}

pub struct MissingHtmlBackend {}

pub fn (_ &MissingHtmlBackend) minify(source &string, options MinifierOptions) !string {
	return error('sibling HTML minifier is not connected')
}

pub fn (_ &MissingHtmlBackend) parse(source &string) !HtmlNode {
	return error('html5ever DOM parser is not connected')
}
