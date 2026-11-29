// SPDX-License-Identifier: GPL-3.0-or-later
module markdownview

pub struct MarkdownElement implements Owned {
pub mut:
	markdown            Markdown
	markdown_style      MarkdownStyle
	renderer            CodeBlockRenderer
	input_focus         ?u64
	url_click           u64
	url_hover           u64
	code_span_link      u64
	source_click        u64
	checkbox_toggle     u64
	mermaid_zoom        u64
	resolver            u64
	root_block_markers  bool
	autoscroll_behavior AutoscrollBehavior
	released            bool
}

pub fn markdown_element_new(markdown Markdown, style MarkdownStyle, mut rt MarkdownRuntime) !MarkdownElement {
	retained := rt.retain(markdown)!
	return MarkdownElement{ markdown: retained, markdown_style: style }
}

pub fn (mut e MarkdownElement) release(mut rt MarkdownRuntime) {
	if !e.released {
		if e.autoscroll_behavior.controlled {
			rt.release_scroll(e.autoscroll_behavior.scroll_handle)
		}
		rt.release(e.markdown)
		e.released = true
	}
}

pub fn (mut e MarkdownElement) code_block_renderer(renderer CodeBlockRenderer) {
	e.renderer = renderer
}

pub fn (mut e MarkdownElement) input_focus_handle(focus u64) { e.input_focus = focus }

pub fn (mut e MarkdownElement) on_url_click(callback u64) { e.url_click = callback }

pub fn (mut e MarkdownElement) on_url_hover(callback u64) { e.url_hover = callback }

pub fn (mut e MarkdownElement) on_code_span_link(callback u64) { e.code_span_link = callback }

pub fn (mut e MarkdownElement) on_source_click(callback u64) { e.source_click = callback }

pub fn (mut e MarkdownElement) on_checkbox_toggle(callback u64) { e.checkbox_toggle = callback }

pub fn (mut e MarkdownElement) on_mermaid_zoom(callback u64) { e.mermaid_zoom = callback }

pub fn (mut e MarkdownElement) image_resolver(callback u64) { e.resolver = callback }

pub fn (mut e MarkdownElement) show_root_block_markers() { e.root_block_markers = true }

pub fn (mut e MarkdownElement) scroll_handle(handle u64, mut rt MarkdownRuntime) ! {
	retained := rt.retain_scroll(handle)!
	if e.autoscroll_behavior.controlled { rt.release_scroll(e.autoscroll_behavior.scroll_handle) }
	e.autoscroll_behavior = AutoscrollBehavior{ controlled: true, scroll_handle: retained }
}

pub fn (mut e MarkdownElement) style() &StyleRefinement { return &e.markdown_style.container_style }

pub fn (e &MarkdownElement) id() ?string { return none }

pub fn (e &MarkdownElement) source_location() ?string { return none }

pub struct MarkdownLabel implements IClone {
pub:
	text string
}

pub fn (label MarkdownLabel) render(mut rt MarkdownRuntime) !MarkdownElement {
	mut markdown := Markdown{}
	if existing := rt.keyed_labels[label.text] {
		markdown = existing
	} else {
		markdown = markdown_new(label.text.clone(), none, none, mut rt)
		rt.keyed_labels[label.text] = markdown
	}
	mut style := markdown_style_themed(.editor, rt.theme)
	style.paragraph_line_height = rt.theme.window_text_style.line_height
	style.base_text_style = rt.theme.window_text_style.clone()
	style.prevent_mouse_interaction = true
	style.links_as_text = true
	style.paragraph_spacing = 0
	mut e := markdown_element_new(markdown, style, mut rt)!
	e.renderer = CodeBlockRenderer{ copy_button_visibility: .hidden, wrap_button_visibility: .hidden }
	return e
}

fn (e &MarkdownElement) link_style(url string, mut rt MarkdownRuntime) !TextStyleRefinement {
	if e.markdown_style.link_callback != 0 {
		result := rt.call(CallbackInvocation{ id: e.markdown_style.link_callback, kind: 'link_style', text: url })!
		if style := result.style { return style.clone() }
	}
	return e.markdown_style.link.clone()
}

pub fn (e &MarkdownElement) push_markdown_code_span(mut b MarkdownElementBuilder, text string, range SourceRange, mut rt MarkdownRuntime) ! {
	mut url := ?string(none)
	if b.code_block_stack.len == 0 && b.link_depth == 0 && !e.markdown_style.prevent_mouse_interaction && e.code_span_link != 0 {
		result := rt.call(CallbackInvocation{ id: e.code_span_link, kind: 'code_span_link', text: text.clone() })!
		url = result.text
	}
	mut code := e.markdown_style.inline_code.clone()
	background := code.background_color
	code.background_color = none
	if destination := url {
		b.push_link(destination.clone(), range)
		link := e.link_style(destination, mut rt)!
		b.push_text_style(code)
		b.push_text_style(link)
		b.push_code_chip_text(text, range, background, rt.adapters)!
		b.pop_text_style()
		b.pop_text_style()
	} else {
		if b.link_depth > 0 {
			if color := e.markdown_style.link.color { code.color = color }
		}
		b.push_text_style(code)
		b.push_code_chip_text(text, range, background, rt.adapters)!
		b.pop_text_style()
	}
}

pub fn (e &MarkdownElement) push_markdown_image(mut b MarkdownElementBuilder, range SourceRange, source ImageSource, url string, alt ?string, width ?Length, height ?Length, mut rt MarkdownRuntime) ! {
	enclosing := if b.link_depth > 0 && b.rendered_links.len > 0 {
		?string(b.rendered_links.last().destination_url.clone())
	} else {
		?string(none)
	}
	mut wrapper := Node{
		id:    'markdown-image-link-${range.start}'
		style: StyleRefinement{
			properties: {
				'debug-selector': 'markdown_image_${range.start}'
				'min-width':      '0px'
			}
		}
	}
	if !e.markdown_style.prevent_mouse_interaction {
		if link := enclosing {
			bounds := rt.allocate_id()
			b.push_image_link(link.clone(), bounds)
			wrapper.image_bounds_cell = bounds
			wrapper.style.set('position', 'relative')
			wrapper.style.set('cursor', 'pointer')
			wrapper.actions << ElementAction{ kind: .open_url, markdown: e.markdown, callback: e.url_click, text: link.clone() }
			wrapper.actions << ElementAction{ kind: .capture_context, markdown: e.markdown, text: link }
		}
	}
	mut image := Node{
		kind:     .image
		id:       'markdown-image-${range.start}'
		image:    source
		fallback: ImageFallback{ destination_url: url, alt_text: alt, open_image_url_on_click: enclosing == none }
		style:    StyleRefinement{
			properties: {
				'min-width':     '0px'
				'max-width':     'full'
				'margin-right':  '0.25rem'
				'margin-bottom': '0.25rem'
			}
		}
	}
	if e.markdown_style.rounded_images { image.style.set('corner-radius', 'md') }
	if w := width { image.style.set('width', length_string(w)) }
	if h := height { image.style.set('height', length_string(h)) }
	wrapper.children << image
	b.push_image_child(wrapper)!
}

fn length_string(l Length) string {
	return '${l.value}${match l.unit {
		.pixels { 'px' }
		.rem { 'rem' }
		.relative { 'relative' }
	}}'
}

pub fn (e &MarkdownElement) push_markdown_paragraph(mut b MarkdownElementBuilder, range SourceRange, end int, override ?TextAlign) ! {
	align := override or { e.markdown_style.base_text_style.text_align }
	mut node := div_node({
		'text-align': align.str()
	})
	if !e.markdown_style.height_is_multiple_of_line_height {
		node.style.set('margin-bottom', '${e.markdown_style.paragraph_spacing}px')
		node.style.set('line-height', length_string(e.markdown_style.paragraph_line_height))
	}
	b.push_text_style(TextStyleRefinement{ text_align: align })
	b.push_div(node, range, end)!
}

pub fn (e &MarkdownElement) pop_markdown_paragraph(mut b MarkdownElementBuilder) ! {
	b.pop_div()!
	b.pop_text_style()
}

pub fn (e &MarkdownElement) push_markdown_heading(mut b MarkdownElementBuilder, level int, range SourceRange, end int, override ?TextAlign) ! {
	align := override or { e.markdown_style.base_text_style.text_align }
	mut node := apply_heading_style(div_node({
		'margin-top':    '1rem'
		'margin-bottom': '0.5rem'
	}), level, e.markdown_style.heading_level_styles, e.markdown_style.heading_border_color)
	node.style.set('text-align', align.str())
	mut text := e.markdown_style.heading.text.clone()
	node.style.refine(e.markdown_style.heading)
	if s := heading_level_style(level, e.markdown_style.heading_level_styles) {
		merge_text_refinement(mut text, s)
	}
	text.text_align = align
	b.push_text_style(text)
	b.push_div(node, range, end)!
}

pub fn (e &MarkdownElement) pop_markdown_heading(mut b MarkdownElementBuilder) ! {
	b.pop_div()!
	b.pop_text_style()
}

pub fn (e &MarkdownElement) push_markdown_block_quote(mut b MarkdownElementBuilder, kind ?BlockQuoteKind, range SourceRange, end int) ! {
	color := e.markdown_style.block_quote_kind_colors.for_kind(kind, e.markdown_style.block_quote_border_color)
	mut node := div_node({
		'padding-left':  '1rem'
		'margin-bottom': '${e.markdown_style.paragraph_spacing}px'
		'border-left':   '4px'
		'border-color':  color_string(color)
	})
	if k := kind {
		label := match k {
			.note { 'Note' }
			.tip { 'Tip' }
			.important { 'Important' }
			.warning { 'Warning' }
			.caution { 'Caution' }
		}
		icon := match k {
			.note { 'Info' }
			.tip { 'Sparkle' }
			.important { 'Chat' }
			.warning { 'Warning' }
			.caution { 'Stop' }
		}
		mut header := div_node({
			'display':       'flex'
			'gap':           '0.25rem'
			'align-items':   'center'
			'margin-bottom': '0.25rem'
		})
		header.children << Node{
			kind:  .icon
			text:  icon
			style: StyleRefinement{
				properties: {
					'size':  'small'
					'color': color_string(color)
				}
			}
		}
		header.children << Node{ kind: .label, text: label, style: StyleRefinement{ text: TextStyleRefinement{ color: color, font_weight: 700 } } }
		node.children << header
	}
	b.push_text_style(e.markdown_style.block_quote.clone())
	b.push_div(node, range, end)!
}

pub fn (e &MarkdownElement) pop_markdown_block_quote(mut b MarkdownElementBuilder) ! {
	b.pop_div()!
	b.pop_text_style()
}

pub struct MetadataCellStyle {
pub:
	row_index int
	is_key    bool
}

pub fn (e &MarkdownElement) push_metadata_block(mut b MarkdownElementBuilder, source string, block ParsedMetadataBlock, end int, mut rt MarkdownRuntime) ! {
	range := block.content_range
	if rows := block.rows {
		b.push_div(div_node({
			'display':       'grid'
			'grid-columns':  '2'
			'width':         'full'
			'margin-bottom': '0.5rem'
			'border-width':  '1px'
			'border-color':  color_string(rt.theme.colors.border)
			'corner-radius': 'sm'
			'overflow':      'hidden'
		}), range, end)!
		for i, row in rows {
			e.push_metadata_cell(mut b, source, row.key, range, end, MetadataCellStyle{ row_index: i, is_key: true }, mut rt)!
			e.push_metadata_cell(mut b, source, row.value, range, end, MetadataCellStyle{ row_index: i }, mut rt)!
		}
		b.pop_div()!
	} else {
		mut node := div_node({
			'width':         'full'
			'corner-radius': 'md'
		})
		node.style.refine(e.markdown_style.code_block)
		b.push_text_style(e.markdown_style.code_block.text.clone())
		b.push_code_block(none)
		b.push_div(node, range, end)!
		b.push_text(source_slice(source, range)!, range, rt.adapters)!
		b.trim_trailing_newline()
		b.pop_div()!
		b.pop_code_block()
		b.pop_text_style()
	}
}

pub fn (e &MarkdownElement) push_metadata_cell(mut b MarkdownElementBuilder, source string, text_range SourceRange, block_range SourceRange, end int, style MetadataCellStyle, mut rt MarkdownRuntime) ! {
	mut node := div_node({
		'display':        'flex'
		'flex-direction': 'column'
		'min-width':      '0px'
		'padding-x':      '0.5rem'
		'padding-y':      '0.25rem'
		'border-color':   color_string(rt.theme.colors.border)
	})
	if style.row_index > 0 { node.style.set('border-top', '1px') }
	if !style.is_key { node.style.set('border-left', '1px') }
	if style.is_key { node.style.set('background', color_string(rt.theme.colors.panel_background)) }
	b.push_div(node, block_range, end)!
	b.push_text_style(if style.is_key {
		TextStyleRefinement{ color: rt.theme.colors.text_muted, font_weight: 600 }
	} else {
		TextStyleRefinement{}
	})
	b.push_text(source_slice(source, text_range)!, text_range, rt.adapters)!
	b.pop_text_style()
	b.pop_div()!
}

pub fn (e &MarkdownElement) push_markdown_list_item(mut b MarkdownElementBuilder, bullet Node, range SourceRange, end int) ! {
	mut node := div_node({
		'display':        'flex'
		'flex-direction': 'row'
		'align-items':    'start'
	})
	if !e.markdown_style.height_is_multiple_of_line_height {
		node.style.set('margin-bottom', '0.25rem')
		node.style.set('gap', '0.25rem')
		node.style.set('line-height', length_string(e.markdown_style.paragraph_line_height))
	}
	node.children << bullet
	b.push_div(node, range, end)!
	b.push_div(div_node({
		'flex':      '1'
		'min-width': '0px'
	}), range, end)!
}

pub fn (e &MarkdownElement) pop_markdown_list_item(mut b MarkdownElementBuilder) ! {
	b.pop_div()!
	b.pop_div()!
}

pub fn collect_image_alt_text(events []MarkdownEvent, source string) ?string {
	mut alt := ''
	for i, event in events {
		if i == 0 { continue }
		if event.kind == .end && event.tag.kind == .image { break }
		if event.kind == .text { alt += source_slice(source, event.range) or { return none } }
	}
	if alt.len == 0 { return none }
	return alt
}

pub fn image_fallback_element(url string, alt ?string, opens bool) Node {
	mut label := url.clone()
	if text := alt {
		if text.len > 0 { label = text.clone() }
	}
	mut node := Node{
		id:       'image-fallback'
		style:    StyleRefinement{
			properties: {
				'min-width': '0px'
				'tooltip':   'Image failed to load. Open `zed: log` for more details.'
			}
		}
		children: [Node{
			kind:  .label
			text:  'Failed to Load: ${label}'
			style: StyleRefinement{
				properties: {
					'color':     'warning'
					'underline': 'true'
				}
			}
		}]
	}
	if opens {
		node.style.set('cursor', 'pointer')
		node.actions << ElementAction{ kind: .open_url, text: url }
	}
	return node
}

pub fn render_wrap_code_block_button(id int, wrapped bool, markdown Markdown) Node {
	return Node{
		kind:    .button
		id:      'wrap-code-block-${markdown.id}-${id}'
		text:    if wrapped {
			'TextUnwrap'
		} else {
			'TextWrap'
		}
		style:   StyleRefinement{
			properties: {
				'icon-size':  'small'
				'icon-color': 'muted'
				'tooltip':    if wrapped { 'Unwrap Content' } else { 'Wrap Content' }
			}
		}
		actions: [ElementAction{ kind: .wrap_code, markdown: markdown, id: id }]
	}
}

pub fn render_copy_code_block_button(id int, code string, markdown Markdown) Node {
	return Node{ kind: .button, id: 'copy-markdown-code-${markdown.id}-${id}', text: 'Copy', actions: [ElementAction{ kind: .copy_code, markdown: markdown, id: id, text: code }] }
}
