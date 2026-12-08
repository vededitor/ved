module markdownhtmlparser

fn text_node(text string) HtmlNode { return HtmlNode{ kind: .text, contents: text } }

fn element(name string, attrs []HtmlAttribute, children []HtmlNode) HtmlNode {
	return HtmlNode{ kind: .element, name: name, attributes: attrs, children: children }
}

fn attr(name string, value string) HtmlAttribute {
	return HtmlAttribute{ name: name, value: value }
}

fn parse_node(node &HtmlNode) []ParsedHtmlElement {
	mut elements := []ParsedHtmlElement{}
	parse_html_node(SourceRange{ start: 10, end: 90 }, node, mut elements, default_context())
	return elements
}

fn test_styled_text_ranges_and_consumed_highlights() {
	node := element('p', [], [text_node('Some text '), element('strong', [], [text_node('strong')]),
		text_node(' '), element('a', [attr('href', 'https://example.com')], [text_node('link')])])
	parsed := parse_node(&node)
	assert parsed.len == 1
	paragraph := parsed[0] as ParsedHtmlParagraph
	text := paragraph.contents[0] as ParsedHtmlText
	assert text.contents == 'Some text strong link'
	assert text.highlights.len == 2
	assert text.highlights[0].range == SourceRange{ start: 10, end: 16 }
	assert text.highlights[0].item.weight == 700
	assert text.highlights[1].range == SourceRange{ start: 17, end: 21 }
	assert text.highlights[1].item.link
	assert text.links.len == 1 && text.links[0].item == 'https://example.com'
	assert text.links[0].range == SourceRange{ start: 17, end: 21 }
	assert text.source_range == SourceRange{ start: 10, end: 90 }
	// Rust drains highlight/link stacks into the first text encountered, even
	// within nested inline elements; it does not reapply them to later siblings.
	nested := element('b', [], [text_node('a'), element('i', [], [text_node('é')]), text_node('z')])
	mut chunks := []HtmlParagraphChunk{}
	mut styles := []HtmlHighlightStyle{}
	mut links := []string{}
	parse_paragraph(SourceRange{}, &nested, mut chunks, mut styles, mut links)
	combined := chunks[0] as ParsedHtmlText
	assert combined.contents == 'aéz'
	assert combined.highlights.len == 2
	assert combined.highlights[0].range == SourceRange{ end: 1 }
	assert combined.highlights[1].range == SourceRange{ start: 1, end: 3 }
	assert styles.len == 0 && links.len == 0
}

fn test_tables_spans_alignment_caption_and_rejections() {
	node := element('table', [], [
		element('caption', [], [text_node('caption')]),
		element('thead', [], [element('tr', [], [element('th', [], [text_node('H')]),
			element('th', [attr('align', 'right')], [text_node('R')])])]),
		element('tbody', [], [element('tr', [], [element('td', [attr('colspan', '2'),
			attr('rowspan', '0')], [text_node('A')]),
			element('td', [attr('colspan', '-2'), attr('align', 'LEFT')], [text_node('B')])])]),
		element('tr', [], [element('td', [], [text_node('direct rows are ignored')])]),
	])
	table := extract_html_table(&node, SourceRange{ end: 90 }) or { panic('table missing') }
	assert table.header.len == 1 && table.body.len == 1
	assert table.header[0].columns[0].alignment == .center
	assert table.header[0].columns[1].alignment == .right
	assert table.body[0].columns[0].col_span == 2
	assert table.body[0].columns[0].row_span == 1
	assert table.body[0].columns[1].col_span == 1
	assert table.body[0].columns[1].alignment == .none
	caption := table.caption or { panic('caption missing') }
	assert (caption[0] as ParsedHtmlText).contents == 'caption'
	empty := element('table', [], [element('caption', [], [text_node('alone')])])
	assert extract_html_table(&empty, SourceRange{}) == none
	non_row := element('p', [], [])
	assert parse_table_row(SourceRange{}, &non_row) == none
}

fn test_lists_nested_depth_original_child_indices_and_quote_reset() {
	node := element('ol', [], [HtmlNode{ kind: .comment }, element('li', [], [
		text_node('parent'),
		element('ul', [], [element('li', [], [text_node('child')])]),
	]), element('li', [], []), element('li', [], [text_node('last')])])
	list := extract_html_list(&node, true, 1, SourceRange{ end: 90 }) or { panic('list missing') }
	assert list.items.len == 2 && list.ordered && list.depth == 1
	assert list.items[0].item_type.index == 2 && list.items[1].item_type.index == 4
	nested := list.items[0].content[1] as ParsedHtmlList
	assert nested.depth == 2 && !nested.ordered
	quote_node := element('blockquote', [], [element('ul', [], [element('li', [], [text_node('quoted')])])])
	quote := extract_html_blockquote(&quote_node, SourceRange{}) or { panic('quote missing') }
	assert (quote.children[0] as ParsedHtmlList).depth == 1
	empty := element('ul', [], [])
	assert extract_html_list(&empty, false, 1, SourceRange{}) == none
}

fn test_images_dimensions_attribute_priority_and_paragraph_split() {
	attrs := [attr('src', 'image.png'), attr('alt', 'description'), attr('width', 'bad'),
		attr('style', 'width: 50%; height: 20px')]
	image := extract_image(SourceRange{ start: 2, end: 8 }, &attrs) or { panic('image missing') }
	assert image.dest_url == 'image.png'
	assert image.alt_text or { '' } == 'description'
	assert image.width == none
	assert image.height or { panic('height missing') } == DefiniteLength{ kind: .pixels, value: 20 }
	percent := '25%%'
	assert parse_html_element_dimension(&percent) or { panic('percent missing') } == DefiniteLength{ kind: .relative, value: 0.25 }
	pixels := '12pxpx'
	assert parse_html_element_dimension(&pixels) or { panic('pixels missing') } == DefiniteLength{ kind: .pixels, value: 12 }
	spaced := ' 12px'
	assert parse_html_element_dimension(&spaced) == none
	missing_source := [attr('alt', 'without source')]
	assert extract_image(SourceRange{}, &missing_source) == none
	node := element('p', [], [text_node('left'), element('img', [attr('src', 'x')], []),
		text_node('right')])
	parsed := parse_node(&node)
	paragraph := parsed[0] as ParsedHtmlParagraph
	assert paragraph.contents.len == 3
	assert (paragraph.contents[0] as ParsedHtmlText).contents == 'left'
	assert (paragraph.contents[1] as HtmlImage).dest_url == 'x'
	assert (paragraph.contents[2] as ParsedHtmlText).contents == 'right'
}

fn test_alignment_css_precedence_style_properties_and_ranges() {
	node := element('h2', [attr('align', 'left'),
		attr('style', 'TEXT-ALIGN: CENTER; font-weight: 650; font-style: OBLIQUE; text-decoration: underline')], [text_node('Title')])
	parsed := parse_node(&node)
	heading := parsed[0] as ParsedHtmlHeading
	assert heading.level == 2
	assert heading.text_align or { panic('alignment missing') } == .center
	style := (heading.contents[0] as ParsedHtmlText).highlights[0].item
	assert style.weight == 650 && style.oblique && style.underline
	assert parsed[0].source_range() or { panic('range missing') } == SourceRange{ start: 10, end: 90 }
	empty := ParsedHtmlElement(ParsedHtmlParagraph{})
	assert empty.source_range() == none
	fallback_attrs := [attr('align', ' RIGHT ')]
	fallback_styles := {
		'text-align': 'invalid'
	}
	fallback := text_align_from_attributes(&fallback_attrs, &fallback_styles)
	assert fallback or { panic('fallback missing') } == .right
	style_attrs := [attr('style', 'font-weight:bold;bad; font-weight: lighter; url:a:b')]
	styles := extract_styles_from_attributes(&style_attrs)
	assert styles['font-weight'] == 'lighter' && styles['url'] == 'a:b'
	assert html_style_from_html_styles(styles) or { panic('style missing') }.weight == 100
}

struct TestBackend {
	fail_minify bool
	fail_parse  bool
}

fn (backend &TestBackend) minify(source &string, options MinifierOptions) !string {
	assert options.omit_doctype && options.collapse_whitespace
	if backend.fail_minify { return error('minifier failed') }
	return source.replace('  ', ' ')
}

fn (backend &TestBackend) parse(source &string) !HtmlNode {
	if backend.fail_parse { return error('parser failed') }
	return HtmlNode{ kind: .document, children: [text_node(source.clone()), HtmlNode{ kind: .comment }] }
}

fn test_cleanup_fallback_dom_errors_document_and_empty_blocks() {
	source := 'one  two'.to_owned()
	backend := HtmlBackend(TestBackend{})
	block := parse_html_block(&source, SourceRange{ end: 8 }, &backend) or { panic('block missing') }
	assert block.source_range == SourceRange{ end: 8 }
	assert ((block.children[0] as ParsedHtmlParagraph).contents[0] as ParsedHtmlText).contents == 'one two'
	fallback := HtmlBackend(TestBackend{ fail_minify: true })
	assert cleanup_html(&source, &fallback) == 'one  two'
	failed := HtmlBackend(TestBackend{ fail_parse: true })
	assert parse_html_block(&source, SourceRange{}, &failed) == none
	missing := HtmlBackend(MissingHtmlBackend{})
	assert parse_html_block(&source, SourceRange{}, &missing) == none
	assert source == 'one  two'
	mut output := []ParsedHtmlElement{}
	empty := HtmlNode{ kind: .document }
	parse_html_node(SourceRange{}, &empty, mut output, default_context())
	assert output.len == 0
}

fn test_deep_dom_uses_explicit_work_stacks() {
	mut block_root := text_node('deep block')
	for _ in 0 .. 12000 {
		block_root = wrap_node(block_root, 'div')
	}
	block := parse_node(&block_root)
	assert block.len == 1
	assert ((block[0] as ParsedHtmlParagraph).contents[0] as ParsedHtmlText).contents == 'deep block'
	mut inline_root := text_node('deep inline')
	for _ in 0 .. 12000 {
		inline_root = wrap_node(inline_root, 'span')
	}
	mut paragraph := []HtmlParagraphChunk{}
	mut styles := [HtmlHighlightStyle{ italic: true }]
	mut links := ['https://deep.example'.to_owned()]
	parse_paragraph(SourceRange{ start: 5, end: 50 }, &inline_root, mut paragraph, mut styles, mut links)
	text := paragraph[0] as ParsedHtmlText
	assert text.contents == 'deep inline'
	assert text.highlights.len == 1 && text.highlights[0].item.italic
	assert text.links.len == 1 && text.links[0].item == 'https://deep.example'
	assert text.source_range == SourceRange{ start: 5, end: 50 }
	assert styles.len == 0 && links.len == 0
}

fn wrap_node(child HtmlNode, name string) HtmlNode {
	return HtmlNode{ kind: .element, name: name, children: [child] }
}
