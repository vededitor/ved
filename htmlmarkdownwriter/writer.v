// Zed crates/html_to_markdown/src/markdown_writer.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module htmlmarkdownwriter

pub enum StartTagOutcome {
	proceed
	skip
}
pub enum HandlerOutcome {
	handled
	no_op
}
pub struct HtmlElement implements IClone {
pub:
	tag string
	attrs map[string]string
}
pub fn (e &HtmlElement) classes() []string {
	value := e.attrs['class'] or { return []string{} }
	return value.fields()
}
pub fn (e &HtmlElement) has_class(name &string) bool {
	return *name in e.classes()
}
pub fn (e &HtmlElement) attr(key &string) ?string {
	return e.attrs[*key] or { return none }
}

pub enum NodeKind {
	document
	doctype
	processing_instruction
	comment
	element
	text
}
// DOM storage remains owned by the sibling parser; child IDs are snapshots.
pub struct Node {
pub:
	kind NodeKind
	element HtmlElement
	text string
	children []u64
}
pub interface Dom {
	node(id u64) !Node
}
pub struct MarkdownWriter {
mut:
	stack []HtmlElement
	output string
}
pub fn new() MarkdownWriter { return MarkdownWriter{} }
pub fn (w &'a MarkdownWriter) current_element_stack['a]() &'a []HtmlElement { return &w.stack }
pub fn (w &MarkdownWriter) is_inside(tag &string) bool {
	for i in 0 .. w.stack.len {
		if w.stack[i].tag == *tag { return true }
	}
	return false
}
// Appends the given string slice onto the end of the Markdown output.
pub fn (mut w MarkdownWriter) push_str(text &string) { w.output += *text }
// Appends a newline to the end of the Markdown output.
pub fn (mut w MarkdownWriter) push_newline() { w.output += '\n' }
// Appends a blank line to the end of the Markdown output.
pub fn (mut w MarkdownWriter) push_blank_line() { w.output += '\n\n' }

pub interface HandleTag {
	// Returns whether this handler should handle the given tag.
	should_handle(tag &string) bool
mut:
	// Handles the start of the given tag.
	handle_tag_start(tag &HtmlElement, mut writer MarkdownWriter) StartTagOutcome
	// Handles the end of the given tag.
	handle_tag_end(tag &HtmlElement, mut writer MarkdownWriter)
	handle_text(text &string, mut writer MarkdownWriter) HandlerOutcome
}
// Defaults for handlers with no special behavior.
pub fn default_start() StartTagOutcome { return .proceed }
pub fn default_text() HandlerOutcome { return .no_op }

pub fn (mut w MarkdownWriter) run(root u64, dom &Dom, mut handlers []HandleTag) !string {
	w.visit_node(root, dom, mut handlers)!
	return prettify_markdown(&w.output)
}
pub fn prettify_markdown(markdown &string) string {
	// The empty-line regex matches only a wholly whitespace input (no multiline flag).
	if markdown.trim_space() == '' { return '' }
	mut result := []u8{cap: markdown.len}
	mut newlines := 0
	for byte in markdown.bytes() {
		if byte == 10 {
			newlines++
			if newlines > 2 { continue }
		} else { newlines = 0 }
		result << byte
	}
	return result.bytestr().trim_space()
}
fn (mut w MarkdownWriter) visit_node(id u64, dom &Dom, mut handlers []HandleTag) ! {
	node := dom.node(id)!
	mut has_element := false
	match node.kind {
		.document, .doctype, .processing_instruction, .comment {
			// Currently left unimplemented, as we're not interested in this data
			// at this time.
		}
		.element { has_element = node.element.tag != '' }
		.text { w.visit_text(&node.text, mut handlers) }
	}
	if has_element {
		if w.start_tag(&node.element, mut handlers) == .skip { return }
		w.stack << node.element.clone()
	}
	if w.stack.len < 200 {
		for child in node.children { w.visit_node(child, dom, mut handlers)! }
	}
	if has_element {
		w.stack.delete_last()
		w.end_tag(&node.element, mut handlers)
	}
}
fn (mut w MarkdownWriter) start_tag(tag &HtmlElement, mut handlers []HandleTag) StartTagOutcome {
	for mut h in handlers {
		if h.should_handle(&tag.tag) && h.handle_tag_start(tag, mut w) == .skip { return .skip }
	}
	return .proceed
}
fn (mut w MarkdownWriter) end_tag(tag &HtmlElement, mut handlers []HandleTag) {
	for mut h in handlers {
		if h.should_handle(&tag.tag) { h.handle_tag_end(tag, mut w) }
	}
}
fn (mut w MarkdownWriter) visit_text(text &string, mut handlers []HandleTag) {
	for mut h in handlers {
		if h.handle_text(text, mut w) == .handled { return }
	}
	normalized := text.trim('\n\r\t').replace('\n', ' ')
	w.push_str(&normalized)
}
