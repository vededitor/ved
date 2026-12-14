module markdownhtmlparser

enum WalkPhase {
	visit
	finish_list
	finish_item
	finish_quote
}

struct HtmlWalkTask['a] {
	node        &'a HtmlNode
	phase       WalkPhase
	destination int
	cell        int
	depth       u16
	ordered     bool
	item_index  u64
}

struct HtmlBuildCell {
mut:
	elements []ParsedHtmlElement
	items    []ParsedHtmlListItem
}

struct HtmlNodeReference['a] {
	node &'a HtmlNode
}

// Explicit enter/exit work replaces the Rust stacksafe annotation. Output
// containers remain at stable indexes, and tasks borrow the original DOM.
pub fn parse_html_node['a](source_range SourceRange, node &'a HtmlNode, mut elements []ParsedHtmlElement, context ParseHtmlNodeContext) {
	mut cells := [HtmlBuildCell{}]
	mut stack := [HtmlWalkTask['a]{ node: node, depth: context.list_item_depth }]
	for stack.len > 0 {
		task := stack.pop()
		if task.phase == .finish_item {
			if cells[task.cell].elements.len > 0 {
				content := take_elements(mut cells[task.cell])
				cells[task.destination].items << ParsedHtmlListItem{
					source_range: source_range
					item_type:    ParsedHtmlListItemType{ ordered: task.ordered, index: task.item_index }
					content:      content
				}
			}
			continue
		}
		if task.phase == .finish_list {
			if cells[task.cell].items.len > 0 {
				items := take_list_items(mut cells[task.cell])
				cells[task.destination].elements << ParsedHtmlList{
					source_range: source_range
					depth:        task.depth
					ordered:      task.ordered
					items:        items
				}
			}
			continue
		}
		if task.phase == .finish_quote {
			if cells[task.cell].elements.len > 0 {
				children := take_elements(mut cells[task.cell])
				cells[task.destination].elements << ParsedHtmlBlockQuote{ source_range: source_range, children: children }
			}
			continue
		}
		current := task.node
		match current.kind {
			.document { push_children(mut stack, current, task.destination, task.depth) }
			.text {
				cells[task.destination].elements << ParsedHtmlParagraph{
					contents: [HtmlParagraphChunk(ParsedHtmlText{
						source_range: source_range
						contents:     current.contents.clone()
					})]
				}
			}
			.element {
				styles_map := extract_styles_from_attributes(&current.attributes)
				text_align := text_align_from_attributes(&current.attributes, &styles_map)
				mut styles := []HtmlHighlightStyle{}
				if style := html_style_from_html_styles(styles_map) { styles << style }
				match current.name {
					'img' {
						if image := extract_image(source_range, &current.attributes) {
							cells[task.destination].elements << image
						}
					}
					'p' {
						mut paragraph := []HtmlParagraphChunk{}
						mut links := []string{}
						parse_paragraph(source_range, current, mut paragraph, mut styles, mut links)
						if paragraph.len > 0 {
							cells[task.destination].elements << ParsedHtmlParagraph{ text_align: text_align, contents: paragraph }
						}
					}
					'h1', 'h2', 'h3', 'h4', 'h5', 'h6' {
						mut paragraph := []HtmlParagraphChunk{}
						mut links := []string{}
						consume_paragraph(source_range, current, mut paragraph, mut styles, mut links)
						if paragraph.len > 0 {
							cells[task.destination].elements << ParsedHtmlHeading{
								source_range: source_range
								level:        int(current.name[1] - `0`)
								contents:     paragraph
								text_align:   text_align
							}
						}
					}
					'ul', 'ol' {
						list_cell := cells.len
						cells << HtmlBuildCell{}
						ordered := current.name == 'ol'
						stack << HtmlWalkTask['a]{
							node:        current
							phase:       .finish_list
							destination: task.destination
							cell:        list_cell
							depth:       task.depth
							ordered:     ordered
						}
						mut index := current.children.len
						for index > 0 {
							index--
							child := &current.children[index]
							if child.kind != .element || child.name != 'li' { continue }
							item_cell := cells.len
							cells << HtmlBuildCell{}
							stack << HtmlWalkTask['a]{
								node:        child
								phase:       .finish_item
								destination: list_cell
								cell:        item_cell
								ordered:     ordered
								item_index:  if ordered { u64(index) + 1 } else { u64(0) }
							}
							push_children(mut stack, child, item_cell, task.depth + 1)
						}
					}
					'blockquote' {
						cell := cells.len
						cells << HtmlBuildCell{}
						stack << HtmlWalkTask['a]{ node: current, phase: .finish_quote, destination: task.destination, cell: cell }
						push_children(mut stack, current, cell, default_context().list_item_depth)
					}
					'table' {
						if table := extract_html_table(current, source_range) {
							cells[task.destination].elements << table
						}
					}
					else { push_children(mut stack, current, task.destination, task.depth) }
				}
			}
			else {}
		}
	}
	elements << take_elements(mut cells[0])
}

fn take_elements(mut cell HtmlBuildCell) []ParsedHtmlElement {
	mut result := []ParsedHtmlElement{cap: cell.elements.len}
	for cell.elements.len > 0 { result << cell.elements.pop_left() }
	return result
}

fn take_list_items(mut cell HtmlBuildCell) []ParsedHtmlListItem {
	mut result := []ParsedHtmlListItem{cap: cell.items.len}
	for cell.items.len > 0 { result << cell.items.pop_left() }
	return result
}

fn push_children['a](mut stack []HtmlWalkTask['a], node &'a HtmlNode, destination int, depth u16) {
	mut index := node.children.len
	for index > 0 {
		index--
		stack << HtmlWalkTask['a]{ node: &node.children[index], destination: destination, depth: depth }
	}
}
