module markdownhtmlparser

pub fn parse_html_block(source &string, source_range SourceRange, backend &HtmlBackend) ?ParsedHtmlBlock {
	bytes := cleanup_html(source, backend)
	document := backend.parse(&bytes) or { return none }
	mut children := []ParsedHtmlElement{}
	parse_html_node(source_range, &document, mut children, default_context())
	return ParsedHtmlBlock{ source_range: source_range, children: children }
}

pub fn cleanup_html(source &string, backend &HtmlBackend) string {
	return backend.minify(source, MinifierOptions{ omit_doctype: true, collapse_whitespace: true }) or { source.clone() }
}

pub fn items_with_range[T](range SourceRange, mut items []T) []Ranged[T] {
	mut result := []Ranged[T]{cap: items.len}
	for items.len > 0 { result << Ranged[T]{ range: range, item: items.pop_left() } }
	return result
}

pub fn parse_paragraph['a](source_range SourceRange, root &'a HtmlNode, mut paragraph []HtmlParagraphChunk, mut highlights []HtmlHighlightStyle, mut links []string) {
	mut stack := [HtmlNodeReference['a]{ node: root }]
	for stack.len > 0 {
		entry := stack.pop()
		node := entry.node
		match node.kind {
			.text {
				if paragraph.len > 0 && paragraph[paragraph.len - 1] is ParsedHtmlText {
					mut chunk := paragraph.pop()
					if mut chunk is ParsedHtmlText {
						new_text := chunk.contents + node.contents
						range := SourceRange{ start: chunk.contents.len, end: new_text.len }
						chunk.highlights << items_with_range[HtmlHighlightStyle](range, mut highlights)
						chunk.links << items_with_range[string](range, mut links)
						chunk.contents = new_text
					}
					paragraph << chunk
				} else {
					range := SourceRange{ end: node.contents.len }
					paragraph << ParsedHtmlText{
						source_range: source_range
						contents:     node.contents.clone()
						highlights:   items_with_range[HtmlHighlightStyle](range, mut highlights)
						links:        items_with_range[string](range, mut links)
					}
				}
			}
			.element {
				if node.name == 'img' {
					if image := extract_image(source_range, &node.attributes) { paragraph << image }
					continue
				}
				match node.name {
					'b', 'strong' { highlights << HtmlHighlightStyle{ weight: 700 } }
					'i' { highlights << HtmlHighlightStyle{ italic: true } }
					'em' { highlights << HtmlHighlightStyle{ oblique: true } }
					'del' { highlights << HtmlHighlightStyle{ strikethrough: true } }
					'ins' { highlights << HtmlHighlightStyle{ underline: true } }
					'a' {
						if url := attr_value(&node.attributes, 'href') {
							highlights << HtmlHighlightStyle{ link: true }
							links << url
						}
					}
					else {}
				}
				mut index := node.children.len
				for index > 0 {
					index--
					stack << HtmlNodeReference['a]{ node: &node.children[index] }
				}
			}
			else {}
		}
	}
}

pub fn consume_paragraph(source_range SourceRange, node &HtmlNode, mut paragraph []HtmlParagraphChunk, mut highlights []HtmlHighlightStyle, mut links []string) {
	for child in node.children {
		parse_paragraph(source_range, &child, mut paragraph, mut highlights, mut links)
	}
}

pub fn consume_children(source_range SourceRange, node &HtmlNode, mut elements []ParsedHtmlElement, context ParseHtmlNodeContext) {
	for child in node.children { parse_html_node(source_range, &child, mut elements, context) }
}

pub fn parse_table_row(source_range SourceRange, node &HtmlNode) ?ParsedHtmlTableRow {
	if node.kind != .element || node.name != 'tr' { return none }
	mut columns := []ParsedHtmlTableColumn{}
	for child in node.children {
		if column := parse_table_column(source_range, &child) { columns << column }
	}
	if columns.len == 0 { return none }
	return ParsedHtmlTableRow{ columns: columns }
}

pub fn parse_table_column(source_range SourceRange, node &HtmlNode) ?ParsedHtmlTableColumn {
	if node.kind != .element || node.name !in ['th', 'td'] { return none }
	mut children := []HtmlParagraphChunk{}
	mut styles := []HtmlHighlightStyle{}
	mut links := []string{}
	consume_paragraph(source_range, node, mut children, mut styles, mut links)
	is_header := node.name == 'th'
	mut alignment := if is_header { Alignment.center } else { Alignment.none }
	if value := attr_value(&node.attributes, 'align') {
		alignment = match value {
			'left' { .left }
			'center' { .center }
			'right' { .right }
			else { alignment }
		}
	}
	return ParsedHtmlTableColumn{ col_span: span_attribute(&node.attributes, 'colspan'), row_span: span_attribute(&node.attributes, 'rowspan'), is_header: is_header, children: children, alignment: alignment }
}

pub fn extract_html_list(node &HtmlNode, ordered bool, depth u16, source_range SourceRange) ?ParsedHtmlList {
	mut items := []ParsedHtmlListItem{cap: node.children.len}
	for index, child in node.children {
		if child.kind != .element || child.name != 'li' { continue }
		mut content := []ParsedHtmlElement{}
		consume_children(source_range, &child, mut content, ParseHtmlNodeContext{ list_item_depth: depth + 1 })
		if content.len > 0 {
			items << ParsedHtmlListItem{
				source_range: source_range
				item_type:    ParsedHtmlListItemType{
					ordered: ordered
					index:   if ordered {
						u64(index) + 1
					} else {
						u64(0)
					}
				}
				content:      content
			}
		}
	}
	if items.len == 0 { return none }
	return ParsedHtmlList{ source_range: source_range, depth: depth, ordered: ordered, items: items }
}

pub fn extract_html_blockquote(node &HtmlNode, source_range SourceRange) ?ParsedHtmlBlockQuote {
	mut children := []ParsedHtmlElement{}
	consume_children(source_range, node, mut children, default_context())
	if children.len == 0 { return none }
	return ParsedHtmlBlockQuote{ source_range: source_range, children: children }
}

pub fn extract_html_table(node &HtmlNode, source_range SourceRange) ?ParsedHtmlTable {
	mut header := []ParsedHtmlTableRow{}
	mut body := []ParsedHtmlTableRow{}
	mut caption := ?[]HtmlParagraphChunk(none)
	for child in node.children {
		if child.kind != .element { continue }
		if child.name == 'caption' {
			mut paragraph := []HtmlParagraphChunk{}
			mut styles := []HtmlHighlightStyle{}
			mut links := []string{}
			parse_paragraph(source_range, &child, mut paragraph, mut styles, mut links)
			caption = paragraph
		}
		if child.name == 'thead' {
			for row_node in child.children {
				if row := parse_table_row(source_range, &row_node) { header << row }
			}
		} else if child.name == 'tbody' {
			for row_node in child.children {
				if row := parse_table_row(source_range, &row_node) { body << row }
			}
		}
	}
	if header.len == 0 && body.len == 0 { return none }
	return ParsedHtmlTable{ source_range: source_range, header: header, body: body, caption: caption }
}
