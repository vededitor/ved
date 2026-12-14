module editpredictionspec

// Typed projection of pulldown-cmark's external events. All other event/tag
// variants map to `other`; starts still clear text exactly as in the source.
// The existing markdownparser module's full implementation is not needed at
// this boundary and does not yet compile under the current ownership compiler.
pub enum MarkdownEventKind { start end text other }
pub enum MarkdownTagKind { paragraph heading code_block other }
pub struct MarkdownTag implements IClone {
pub:
	kind MarkdownTagKind
	code_fenced bool
	code_info string
}
pub struct MarkdownTagEnd {
pub:
	kind MarkdownTagKind
	level int
}
pub struct MarkdownEvent implements IClone {
pub:
	kind MarkdownEventKind
	tag MarkdownTag
	end_tag MarkdownTagEnd
	text string
}
