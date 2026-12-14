// vtest vflags: -ownership
module htmlmarkdownwriter

fn test_wikipedia_chrome() {
	mut handler := WikipediaChromeRemover{}
	mut writer := new()
	tag := HtmlElement{tag:'sup',attrs:{'class':'other reference'}}
	assert handler.handle_tag_start(&tag,mut writer)==.skip
	keep := HtmlElement{tag:'p'}
	assert handler.handle_tag_start(&keep,mut writer)==.proceed
}
fn test_code_fences_and_whitespace() {
	mut handler := new_wikipedia_code_handler()
	mut writer := new()
	div := HtmlElement{tag:'div',attrs:{'class':'mw-highlight-lang-v'}}
	pre := HtmlElement{tag:'pre'}
	_ = handler.handle_tag_start(&div,mut writer)
	_ = handler.handle_tag_start(&pre,mut writer)
	code := 'fn main() {}'
	writer.push_str(&code)
	handler.handle_tag_end(&pre,mut writer)
	assert prettify_markdown(&writer.output)=='```v\nfn main() {}\n```'
	text := 'a\n\n\n\nb'
	assert prettify_markdown(&text)=='a\n\nb'
}
