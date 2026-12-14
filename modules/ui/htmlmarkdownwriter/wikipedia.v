// Zed crates/html_to_markdown/src/structure/wikipedia.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module htmlmarkdownwriter

pub struct WikipediaChromeRemover {}
pub fn (h &WikipediaChromeRemover) should_handle(_ &string) bool { return true }
pub fn (mut h WikipediaChromeRemover) handle_tag_start(tag &HtmlElement, mut w MarkdownWriter) StartTagOutcome {
	match tag.tag {
		'head', 'script', 'style', 'nav' { return .skip }
		'sup' {
			name := 'reference'
			if tag.has_class(&name) { return .skip }
		}
		'div', 'span', 'a' {
			id := tag.attrs['id'] or { '' }
			if id in ['p-lang-btn', 'p-search'] { return .skip }
			for class in tag.classes() {
				if class in ['noprint', 'mw-editsection', 'mw-jump-link'] { return .skip }
			}
		}
		else {}
	}
	return .proceed
}
pub fn (mut h WikipediaChromeRemover) handle_tag_end(_ &HtmlElement, mut w MarkdownWriter) {}
pub fn (mut h WikipediaChromeRemover) handle_text(_ &string, mut w MarkdownWriter) HandlerOutcome { return .no_op }

pub struct WikipediaInfoboxHandler {}
pub fn (h &WikipediaInfoboxHandler) should_handle(tag &string) bool { return *tag == 'table' }
pub fn (mut h WikipediaInfoboxHandler) handle_tag_start(tag &HtmlElement, mut w MarkdownWriter) StartTagOutcome {
	name := 'infobox'
	return if tag.tag == 'table' && tag.has_class(&name) { StartTagOutcome.skip } else { StartTagOutcome.proceed }
}
pub fn (mut h WikipediaInfoboxHandler) handle_tag_end(_ &HtmlElement, mut w MarkdownWriter) {}
pub fn (mut h WikipediaInfoboxHandler) handle_text(_ &string, mut w MarkdownWriter) HandlerOutcome { return .no_op }

pub struct WikipediaCodeHandler {
mut:
	language ?string
}
pub fn new_wikipedia_code_handler() WikipediaCodeHandler { return WikipediaCodeHandler{} }
pub fn (h &WikipediaCodeHandler) should_handle(tag &string) bool { return *tag in ['div', 'pre', 'code'] }
pub fn (mut h WikipediaCodeHandler) handle_tag_start(tag &HtmlElement, mut w MarkdownWriter) StartTagOutcome {
	pre := 'pre'
	tick := '`'
	fence := '```'
	match tag.tag {
		'code' { if !w.is_inside(&pre) { w.push_str(&tick) } }
		'div' {
			h.language = none
			for class in tag.classes() {
				if index := class.index('mw-highlight-lang-') {
					h.language = class[index + 18..].trim_space()
					break
				}
			}
		}
		'pre' {
			w.push_blank_line()
			w.push_str(&fence)
			if language := h.language { w.push_str(&language) }
			h.language = none
			w.push_newline()
		}
		else {}
	}
	return .proceed
}
pub fn (mut h WikipediaCodeHandler) handle_tag_end(tag &HtmlElement, mut w MarkdownWriter) {
	pre := 'pre'
	tick := '`'
	fence := '\n```\n'
	match tag.tag {
		'code' { if !w.is_inside(&pre) { w.push_str(&tick) } }
		'pre' { w.push_str(&fence) }
		else {}
	}
}
pub fn (mut h WikipediaCodeHandler) handle_text(text &string, mut w MarkdownWriter) HandlerOutcome {
	pre := 'pre'
	if w.is_inside(&pre) { w.push_str(text); return .handled }
	return .no_op
}
