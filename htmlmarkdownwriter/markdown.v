// Zed crates/html_to_markdown/src/markdown.rs.
module htmlmarkdownwriter

fn is_inline_tag(tag &string) bool {
	return *tag in ['a','abbr','acronym','audio','b','bdi','bdo','big','br','button','canvas','cite','code','data','datalist','del','dfn','em','embed','i','iframe','img','input','ins','kbd','label','map','mark','meter','noscript','object','output','picture','progress','q','ruby','s','samp','script','select','slot','small','span','strong','sub','sup','svg','template','textarea','time','tt','u','var','video','wbr']
}
pub struct WebpageChromeRemover {}
pub fn (h &WebpageChromeRemover) should_handle(tag &string) bool {return *tag in ['head','script','style','nav']}
pub fn (mut h WebpageChromeRemover) handle_tag_start(tag &HtmlElement,mut w MarkdownWriter) StartTagOutcome {
	return if h.should_handle(&tag.tag) {StartTagOutcome.skip} else {StartTagOutcome.proceed}
}
pub fn (mut h WebpageChromeRemover) handle_tag_end(_ &HtmlElement,mut w MarkdownWriter) {}
pub fn (mut h WebpageChromeRemover) handle_text(_ &string,mut w MarkdownWriter) HandlerOutcome {return .no_op}
pub struct ParagraphHandler {}
pub fn (h &ParagraphHandler) should_handle(_ &string) bool {return true}
pub fn (mut h ParagraphHandler) handle_tag_start(tag &HtmlElement,mut w MarkdownWriter) StartTagOutcome {
	p:='p'
	if is_inline_tag(&tag.tag) && w.is_inside(&p) && w.stack.len>0 && !is_inline_tag(&w.stack[w.stack.len-1].tag) && !w.output.ends_with(' ') && !w.output.ends_with('\n') {w.output+=' '}
	if tag.tag=='p' {w.push_blank_line()}
	return .proceed
}
pub fn (mut h ParagraphHandler) handle_tag_end(_ &HtmlElement,mut w MarkdownWriter) {}
pub fn (mut h ParagraphHandler) handle_text(_ &string,mut w MarkdownWriter) HandlerOutcome {return .no_op}
pub struct HeadingHandler {}
pub fn (h &HeadingHandler) should_handle(tag &string) bool {return *tag in ['h1','h2','h3','h4','h5','h6']}
pub fn (mut h HeadingHandler) handle_tag_start(tag &HtmlElement,mut w MarkdownWriter) StartTagOutcome {
	if h.should_handle(&tag.tag) {w.output+='\n\n'+'#'.repeat(int(tag.tag[1])-48)+' '}
	return .proceed
}
pub fn (mut h HeadingHandler) handle_tag_end(tag &HtmlElement,mut w MarkdownWriter) {if h.should_handle(&tag.tag) {w.push_blank_line()}}
pub fn (mut h HeadingHandler) handle_text(_ &string,mut w MarkdownWriter) HandlerOutcome {return .no_op}
pub struct ListHandler {}
pub fn (h &ListHandler) should_handle(tag &string) bool {return *tag in ['ul','ol','li']}
pub fn (mut h ListHandler) handle_tag_start(tag &HtmlElement,mut w MarkdownWriter) StartTagOutcome {
	match tag.tag {'ul','ol' {w.push_newline()} 'li' {w.output+='- '} else {}}
	return .proceed
}
pub fn (mut h ListHandler) handle_tag_end(tag &HtmlElement,mut w MarkdownWriter) {if h.should_handle(&tag.tag) {w.push_newline()}}
pub fn (mut h ListHandler) handle_text(_ &string,mut w MarkdownWriter) HandlerOutcome {return .no_op}
pub struct TableHandler {
mut:
	// The number of columns in the current <table>.
	current_table_columns int
	is_first_th bool = true
	is_first_td bool = true
}
pub fn new_table_handler() TableHandler {return TableHandler{}}
pub fn (h &TableHandler) should_handle(tag &string) bool {return *tag in ['table','thead','tbody','tr','th','td']}
pub fn (mut h TableHandler) handle_tag_start(tag &HtmlElement,mut w MarkdownWriter) StartTagOutcome {
	match tag.tag {
		'thead' {w.push_blank_line()}
		'tr' {w.push_newline()}
		'th' {h.current_table_columns++;if !h.is_first_th {w.output+=' '};h.is_first_th=false;w.output+='| '}
		'td' {if !h.is_first_td {w.output+=' '};h.is_first_td=false;w.output+='| '}
		else {}
	}
	return .proceed
}
pub fn (mut h TableHandler) handle_tag_end(tag &HtmlElement,mut w MarkdownWriter) {
	match tag.tag {
		'thead' {w.push_newline();for i in 0 .. h.current_table_columns {if i>0 {w.output+=' '};w.output+='| ---'};w.output+=' |';h.is_first_th=true}
		'tr' {w.output+=' |';h.is_first_td=true}
		'table' {h.current_table_columns=0}
		else {}
	}
}
pub fn (mut h TableHandler) handle_text(_ &string,mut w MarkdownWriter) HandlerOutcome {return .no_op}
pub struct StyledTextHandler {}
pub fn (h &StyledTextHandler) should_handle(tag &string) bool {return *tag in ['strong','em']}
fn styled_marker(tag &HtmlElement,mut w MarkdownWriter) {match tag.tag {'strong' {w.output+='**'} 'em' {w.output+='_'} else {}}}
pub fn (mut h StyledTextHandler) handle_tag_start(tag &HtmlElement,mut w MarkdownWriter) StartTagOutcome {styled_marker(tag,mut w);return .proceed}
pub fn (mut h StyledTextHandler) handle_tag_end(tag &HtmlElement,mut w MarkdownWriter) {styled_marker(tag,mut w)}
pub fn (mut h StyledTextHandler) handle_text(_ &string,mut w MarkdownWriter) HandlerOutcome {return .no_op}
pub struct CodeHandler {}
pub fn (h &CodeHandler) should_handle(tag &string) bool {return *tag in ['pre','code']}
pub fn (mut h CodeHandler) handle_tag_start(tag &HtmlElement,mut w MarkdownWriter) StartTagOutcome {
	pre:='pre'
	match tag.tag {'code' {if !w.is_inside(&pre) {w.output+='`'}} 'pre' {w.output+='\n\n```\n'} else {}}
	return .proceed
}
pub fn (mut h CodeHandler) handle_tag_end(tag &HtmlElement,mut w MarkdownWriter) {
	pre:='pre'
	match tag.tag {'code' {if !w.is_inside(&pre) {w.output+='`'}} 'pre' {w.output+='\n```\n'} else {}}
}
pub fn (mut h CodeHandler) handle_text(text &string,mut w MarkdownWriter) HandlerOutcome {
	pre:='pre'
	if w.is_inside(&pre) {w.push_str(text);return .handled}
	return .no_op
}
