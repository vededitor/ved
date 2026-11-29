// SPDX-License-Identifier: GPL-3.0-or-later
module markdownview

pub fn (mut e MarkdownElement) request_layout(mut rt MarkdownRuntime) !RenderedMarkdown {
	if e.released { return error('markdown element released') }
	e.markdown.ensure_parsed(mut rt)!
	state := rt.state(e.markdown)!
	colors := rt.theme.colors
	selection := state.selection
	highlights := MarkdownHighlights{
		search_highlights:         state.search_highlights.clone()
		active_search_highlight:   state.active_search_highlight
		search_match_color:        colors.search_match_background
		active_search_match_color: colors.search_active_match_background
		selection:                 if selection.start < selection.end {
			?ColoredRange(ColoredRange{ range: SourceRange{selection.start, selection.end}, color: e.markdown_style.selection_background_color })
		} else {
			?ColoredRange(none)
		}
	}
	parsed := state.parsed_markdown.clone()
	mut b := markdown_element_builder_new(e.markdown_style.container_style.clone(), e.markdown_style.base_text_style.clone(), e.markdown_style.syntax.clone(), highlights, parsed.first_rendered_block_start())
	end := if parsed.event_stream.len > 0 { parsed.event_stream.last().range.end } else { 0 }
	mut code_ids := []int{}
	mut current_code := ?string(none)
	mut image_range := ?SourceRange(none)
	mut destination := ?string(none)
	mut html_handled := false
	mut mermaid_rendered := false
	mut metadata_rendered := false
	for index, event in parsed.event_stream {
		range := event.range
		tag := event.tag.clone()
		// Rendered image alt text is suppressed until the image's end event.
		if active := image_range {
			if active.end > range.end { continue }
		}
		if html_handled {
			if event.kind == .end && tag.kind == .html_block {
				html_handled = false
			} else {
				continue
			}
		}
		if mermaid_rendered {
			if event.kind == .end && tag.kind == .code_block { mermaid_rendered = false }
			continue
		}
		if metadata_rendered {
			if event.kind == .end && tag.kind == .metadata_block { metadata_rendered = false }
			continue
		}
		match event.kind {
			.root_start {
				if e.root_block_markers { b.push_root_block(range, end)! }
			}
			.root_end {
				if e.root_block_markers {
					b.pop_root_block(state.active_root_block == ?int(event.root_block_index), colors.border, colors.border_variant)!
				}
			}
			.start {
				match tag.kind {
					.image {
						if e.markdown_style.links_as_text { continue }
						alt := collect_image_alt_text(parsed.event_stream[index..], parsed.source_text)
						if image := state.images_by_source_offset[range.start] {
							image_range = range
							e.push_markdown_image(mut b, range, image.clone(), tag.destination.clone(), alt, none, none, mut rt)!
						} else if e.resolver != 0 {
							result := rt.call(CallbackInvocation{ id: e.resolver, kind: 'image_resolver', text: tag.destination.clone() })!
							if image := result.image {
								image_range = range
								e.push_markdown_image(mut b, range, image, tag.destination.clone(), alt, none, none, mut rt)!
							}
						}
					}
					.paragraph {
						e.push_markdown_paragraph(mut b, range, end, table_alignment(b.table))!
					}
					.heading {
						e.push_markdown_heading(mut b, tag.level, range, end, table_alignment(b.table))!
					}
					.block_quote { e.push_markdown_block_quote(mut b, tag.quote_kind, range, end)! }
					.code_block {
						if state.options.render_mermaid_diagrams {
							if diagram := parsed.mermaid_diagrams[range.start] {
								showing := e.markdown.is_mermaid_showing_code(range.start, rt)
								zoom := e.markdown.effective_mermaid_zoom_level(range.start, mut rt)!
								visibility := if e.renderer.custom {
									CopyButtonVisibility.visible_on_hover
								} else {
									e.renderer.copy_button_visibility
								}
								mut raster := ?MermaidRaster(none)
								if r := state.mermaid_state[diagram.contents] { raster = r.clone() }
								result := rt.call(CallbackInvocation{ kind: 'render_mermaid_diagram', markdown: e.markdown, source_range: range, mermaid_diagram: diagram.clone(), mermaid_raster: raster, markdown_style: e.markdown_style.clone(), showing_code: showing, zoom: zoom, copy_visibility: visibility, id: e.mermaid_zoom })!
								node := result.node or { return error('Mermaid render adapter returned no element') }
								b.push_sourced_element(diagram.content_range, node)!
								mermaid_rendered = true
								continue
							}
						}
						current_code = if !e.renderer.custom && e.renderer.copy_button_visibility != .hidden {
							?string('')
						} else {
							?string(none)
						}
						language := parsed.code_block_language(tag.code_kind)
						scroll := if e.markdown_style.code_block_overflow_x_scroll {
							e.markdown.code_block_scroll_handle(range.start, mut rt)
						} else {
							?u64(none)
						}
						if scroll != none { code_ids << range.start }
						if !e.renderer.custom || tag.code_kind.kind == .indented {
							mut parent := div_node({
								'group':    'code_block'
								'position': 'relative'
								'width':    'full'
							})
							if scroll != none { parent.style.set('corner-radius', 'lg') }
							if !e.renderer.custom && e.renderer.border {
								parent.style.set('corner-radius', 'md')
								parent.style.set('border-width', '1px')
								parent.style.set('border-color', color_string(colors.border_variant))
							}
							// Final styles precede scrollbar creation; padding remains over the reserved track.
							parent.style.refine(e.markdown_style.code_block)
							if handle := scroll {
								parent.kind = .stateful
								parent.scroll_handle = handle
								parent.style.set('scrollbar-axis', 'horizontal')
								parent.style.set('scrollbar-id', 'markdown-code-block-scrollbar-${range.start}')
								parent.style.set('tracked-scroll-handle', handle.str())
								parent.style.set('scrollbar-track-background', color_string(colors.editor_background))
								parent.style.set('notify-content', 'true')
								parent.style.set('scrollbar-style-order', 'after-final-style-before-padding-restore')
							}
							b.push_div(parent, range, end)!
							mut code := Node{
								id:    'code-block-${range.start}'
								style: StyleRefinement{
									properties: {
										'corner-radius': 'lg'
									}
								}
							}
							if handle := scroll {
								code.scroll_handle = handle
								code.style.set('display', 'flex')
								code.style.set('overflow-x', 'scroll')
								code.style.set('restrict-scroll-axis', 'true')
								code.style.set('tracked-scroll-handle', handle.str())
							} else {
								code.style.set('width', 'full')
							}
							b.push_text_style(e.markdown_style.code_block.text.clone())
							b.push_code_block(language)
							b.push_div(code, range, end)!
						}
						// The upstream Custom/fenced start arm is empty; no custom invocation is fabricated.
					}
					.html_block {
						b.push_div(Node{}, range, end)!
						if block := parsed.html_blocks[range.start] {
							result := rt.call(CallbackInvocation{ kind: 'render_html_block', markdown: e.markdown, html_block: block.clone(), source_range: range, source_index: end, markdown_style: e.markdown_style.clone() })!
							content := result.rendered_content or { return error('HTML adapter must return rendered content including source mappings') }
							b.append_external_content(content)!
							html_handled = true
						}
					}
					.list {
						b.push_list(tag.bullet_index)
						mut node := div_node({
							'padding-left': '0.625rem'
						})
						if b.list_stack.len == 1 {
							node.style.set('margin-bottom', '${e.markdown_style.list_spacing}px')
						}
						b.push_div(node, range, end)!
					}
					.item {
						mut bullet := Node{}
						if marker := task_list_marker_for_item(parsed.event_stream, index) {
							mut checkbox := Node{
								kind:  .checkbox
								id:    source_slice(parsed.source_text, range)!
								style: StyleRefinement{
									properties: {
										'checked': marker.checked.str()
										'fill':    'true'
									}
								}
							}
							if e.checkbox_toggle != 0 {
								checkbox.actions << ElementAction{ kind: .checkbox_toggle, callback: e.checkbox_toggle, source_range: marker.range, checked: !marker.checked }
							} else {
								checkbox.style.set('visualization-only', 'true')
							}
							line_height := e.markdown_style.paragraph_line_height.pixels(b.text_style().font_size.pixels(rt.theme.rem_size, rt.theme.rem_size), rt.theme.rem_size)
							bullet = Node{
								children: [checkbox]
								style:    StyleRefinement{
									properties: {
										'height':      '${line_height}px'
										'display':     'flex'
										'align-items': 'center'
									}
								}
							}
						} else if n := b.next_bullet_index() {
							bullet = Node{ children: [Node{ kind: .text, text: '${n}.' }] }
						} else {
							bullet = Node{ children: [Node{ kind: .text, text: '•' }] }
						}
						e.push_markdown_list_item(mut b, bullet, range, end)!
					}
					.emphasis { b.push_text_style(TextStyleRefinement{ italic: true }) }
					.strong { b.push_text_style(TextStyleRefinement{ font_weight: 700 }) }
					.strikethrough {
						b.push_text_style(TextStyleRefinement{ strikethrough: Strikethrough{ thickness: 1 } })
					}
					.link {
						if e.markdown_style.links_as_text {
							if tag.link_type !in [.autolink, .email] && tag.destination.len > 0 {
								destination = tag.destination.clone()
							}
						} else if b.code_block_stack.len == 0 {
							b.link_depth++
							b.push_link(tag.destination.clone(), range)
							b.push_text_style(e.link_style(tag.destination, mut rt)!)
						}
					}
					.footnote_definition {
						if !b.rendered_footnote_separator {
							b.rendered_footnote_separator = true
							b.push_div(div_node({
								'border-top':   '1px'
								'margin-top':   '0.5rem'
								'border-color': color_string(e.markdown_style.rule_color)
							}), range, end)!
							b.pop_div()!
						}
						mut footnote := div_node({
							'padding-top':   '0.25rem'
							'margin-bottom': '0.25rem'
							'line-height':   '1.3rem'
							'text-size':     '0.85rem'
							'display':       'flex'
							'align-items':   'start'
							'gap':           '0.5rem'
						})
						footnote.children << Node{
							kind:  .text
							text:  '${tag.label}.'
							style: StyleRefinement{
								properties: {
									'text-size': '0.85rem'
								}
							}
						}
						b.push_div(footnote, range, end)!
						b.push_div(div_node({
							'flex':  '1'
							'width': '0px'
						}), range, end)!
					}
					.metadata_block {
						if block := parsed.metadata_blocks[range.start] {
							e.push_metadata_block(mut b, parsed.source_text, block, end, mut rt)!
							metadata_rendered = true
						}
					}
					.table {
						b.table.start(tag.alignments.clone())
						b.push_div(div_node({
							'display': 'flex'
						}), range, end)!
						mut table := Node{
							id:    'table-${range.start}'
							style: StyleRefinement{
								properties: {
									'debug-selector':       'markdown_table'
									'min-width':            '0px'
									'display':              'grid'
									'grid-columns':         '${tag.alignments.len}'
									'grid-column-sizing':   if e.markdown_style.table_columns_min_size {
										'min-content'
									} else {
										'max-content'
									}
									'margin-bottom':        '0.5rem'
									'border-width':         '1.5px'
									'border-color':         color_string(colors.border)
									'corner-radius':        'sm'
									'restrict-scroll-axis': 'true'
									'scrollbar-axis':       'horizontal'
									'scrollbar-id':         'markdown-table-scrollbar-${range.start}'
									'notify-content':       'true'
								}
							}
						}
						if e.markdown_style.table_columns_min_size {
							table.style.set('width', 'full')
						}
						b.push_div(table, range, end)!
					}
					.table_head {
						b.table.start_head()
						b.push_text_style(TextStyleRefinement{ font_weight: 600 })
					}
					.table_row { b.table.start_row() }
					.table_cell {
						b.table.start_cell()
						header := b.table.in_head
						row := b.table.row_index
						column := b.table.col_index
						alignment := b.table.current_cell_alignment()
						align := table_alignment(b.table) or { e.markdown_style.base_text_style.text_align }
						mut cell := div_node({
							'debug-selector': if header {
								'markdown_table_header_cell_${column}'
							} else {
								'markdown_table_cell_${row}_${column}'
							}
							'display':        'flex'
							'flex-direction': 'column'
							'height':         'full'
							'border-color':   color_string(colors.border)
							'padding-x':      '${e.markdown_style.table_cell_padding.x}px'
							'padding-y':      '${e.markdown_style.table_cell_padding.y}px'
						})
						if column > 0 { cell.style.set('border-left', '1px') }
						if row > 0 { cell.style.set('border-top', '1px') }
						if header {
							cell.style.set('background', color_string(colors.title_bar_background))
						} else if row % 2 == 1 {
							cell.style.set('background', color_string(colors.panel_background))
						}
						if alignment == ?Alignment(.center) {
							cell.style.set('align-items', 'center')
						} else if alignment == ?Alignment(.right) {
							cell.style.set('align-items', 'end')
						}
						b.push_text_style(TextStyleRefinement{ text_align: align })
						b.push_div(cell, range, end)!
						b.push_div(div_node({
							'display':         'flex'
							'flex-direction':  'column'
							'flex':            '1'
							'width':           'full'
							'justify-content': 'center'
							'text-align':      align.str()
						}), range, end)!
					}
					.superscript, .subscript, .definition_list, .definition_list_title,
					.definition_list_definition, .unsupported {
						rt.effects << Effect{ kind: .log, text: 'unsupported markdown tag ${tag.kind}' }
					}
				}
			}
			.end {
				match tag.kind {
					.image { image_range = none }
					.paragraph { e.pop_markdown_paragraph(mut b)! }
					.heading { e.pop_markdown_heading(mut b)! }
					.block_quote { e.pop_markdown_block_quote(mut b)! }
					.code_block {
						b.trim_trailing_newline()
						b.pop_div()!
						b.pop_code_block()
						b.pop_text_style()
						code := current_code or { '' }
						current_code = none
						if !e.renderer.custom && (e.renderer.copy_button_visibility != .hidden || e.renderer.wrap_button_visibility != .hidden) {
							copy_visibility := e.renderer.copy_button_visibility
							wrap := e.renderer.wrap_button_visibility
							hover := (copy_visibility == .visible_on_hover || wrap == .visible_on_hover) && !(copy_visibility == .always_visible || wrap == .always_visible)
							mut buttons := div_node({
								'debug-selector': 'markdown_code_block_buttons_${range.end}'
								'display':        'flex'
								'gap':            '0.125rem'
								'position':       'absolute'
								'background':     color_string(colors.editor_background)
								'top':            if hover { '0.25rem' } else { '0.375rem' }
								'right':          if hover { '0.25rem' } else { '0.375rem' }
							})
							if hover { buttons.style.set('visible-on-hover', 'code_block') }
							if wrap != .hidden {
								buttons.children << render_wrap_code_block_button(range.start, e.markdown.is_code_block_wrapped(range.start, rt), e.markdown)
							}
							if copy_visibility != .hidden {
								buttons.children << render_copy_code_block_button(range.end, code, e.markdown)
							}
							b.modify_current_div(StyleRefinement{}, [buttons])!
						}
						b.pop_div()!
					}
					.html_block { b.pop_div()! }
					.list {
						b.pop_list()
						b.pop_div()!
					}
					.item { e.pop_markdown_list_item(mut b)! }
					.emphasis, .strong, .strikethrough { b.pop_text_style() }
					.link {
						if e.markdown_style.links_as_text {
							if url := destination {
								destination = none
								b.push_text(' (${url})', SourceRange{b.current_source_index, range.end}, rt.adapters)!
							}
						} else if b.code_block_stack.len == 0 {
							b.link_depth = int_max(0, b.link_depth - 1)
							b.pop_text_style()
						}
					}
					.table {
						b.pop_div()!
						b.pop_div()!
						b.table.end()
					}
					.table_head {
						b.pop_text_style()
						b.table.end_head()
					}
					.table_row { b.table.end_row() }
					.table_cell {
						b.replace_pending_checkbox(e.checkbox_toggle, e.markdown)!
						b.pop_div()!
						b.pop_div()!
						b.pop_text_style()
						b.table.end_cell()
					}
					.footnote_definition {
						b.pop_div()!
						b.pop_div()!
					}
					.metadata_block {}
					else {
						rt.effects << Effect{ kind: .log, text: 'unsupported markdown tag end ${tag.kind}' }
					}
				}
			}
			.text, .substituted_text {
				text := if event.kind == .text {
					source_slice(parsed.source_text, range)!
				} else {
					event.text.clone()
				}
				if code := current_code { current_code = code + text }
				mut resolved := ?ResolvedHighlights(none)
				if h := parsed.code_block_highlights[index] { resolved = h.clone() }
				b.push_highlighted_text(text, range, resolved, rt.adapters)!
			}
			.code, .substituted_code {
				text := if event.kind == .code {
					source_slice(parsed.source_text, range)!
				} else {
					event.text.clone()
				}
				e.push_markdown_code_span(mut b, text, range, mut rt)!
			}
			.html {
				html := source_slice(parsed.source_text, range)!
				if html.starts_with('<!--') { b.html_comment = true }
				if unicode_trim_end(html.clone()).ends_with('-->') {
					b.html_comment = false
					continue
				}
				if b.html_comment { continue }
				b.push_text(html, range, rt.adapters)!
			}
			.inline_html {
				html := source_slice(parsed.source_text, range)!
				if html.starts_with('<code>') && html.ends_with('</code>') {
					text := html[6..html.len - 7].clone()
					e.push_markdown_code_span(mut b, text, SourceRange{range.start + 6, range.start + 6 + text.len}, mut rt)!
					continue
				}
				if html.starts_with('<code>') {
					b.push_text_style(e.markdown_style.inline_code.clone())
					continue
				}
				if unicode_trim_end(html.clone()).starts_with('</code>') {
					b.pop_text_style()
					continue
				}
				b.push_text(html, range, rt.adapters)!
			}
			.rule {
				b.push_div(div_node({
					'border-bottom': '1px'
					'margin-y':      '${e.markdown_style.paragraph_spacing}px'
					'border-color':  color_string(e.markdown_style.rule_color)
				}), range, end)!
				b.pop_div()!
			}
			.soft_break {
				if e.markdown_style.soft_break_as_hard_break {
					b.push_line_break(range, rt.adapters)!
				} else {
					b.push_soft_break(range, rt.adapters)!
				}
			}
			.hard_break { b.push_line_break(range, rt.adapters)! }
			.task_list_marker {}
			.footnote_reference {
				b.push_footnote_ref(event.text.clone(), range)
				b.push_text_style(e.markdown_style.link.clone())
				b.push_text('[${event.text}]', range, rt.adapters)!
				b.pop_text_style()
			}
		}
	}
	if e.markdown_style.code_block_overflow_x_scroll {
		e.markdown.retain_code_block_scroll_handles(code_ids, mut rt)!
	} else {
		e.markdown.clear_code_block_scroll_handles(mut rt)!
	}
	mut rendered := b.build()!
	rendered.markdown = e.markdown
	mut requests := []LineRequest{}
	for line in rendered.text.lines {
		requests << LineRequest{ text: line.layout.text.clone(), runs: line.runs.clone(), invisible_anchor: line.invisible_anchor }
	}
	output := rt.adapters.layout(rendered.element.clone(), requests)!
	rendered.layout_id = output.layout_id
	rendered.frame_id = rt.allocate_id()
	if output.lines.len != rendered.text.lines.len {
		rendered.release(mut rt)
		return error('native layout returned an incorrect line count')
	}
	for i, layout in output.lines {
		if layout.text != rendered.text.lines[i].layout.text || layout.line_height <= 0 {
			rendered.release(mut rt)
			return error('native layout text/line-height mismatch')
		}
		rendered.text.lines[i].layout = layout.clone()
		rendered.text.lines[i].visible_bounds_cell = rt.allocate_id()
	}
	for id, bounds in output.image_bounds { rt.set_image_bounds(id, bounds) }
	rendered.layout_id = output.layout_id
	retain_node_actions(rendered.element, mut rendered.retained_actions, mut rt) or {
		rendered.release(mut rt)
		return err
	}
	retain_frame_cells(rendered.element, mut rendered.retained_scrolls, mut rendered.image_bounds_cells, mut rt) or {
		rendered.release(mut rt)
		return err
	}
	return rendered
}

fn table_alignment(table TableState) ?TextAlign {
	if a := table.current_cell_alignment() { return alignment_to_text_align(a) }
	return none
}

fn retain_node_actions(node Node, mut retained []Markdown, mut rt MarkdownRuntime) ! {
	for action in node.actions {
		if action.markdown.id != 0 && action.kind in [.capture_context, .wrap_code, .copy_code] {
			retained << rt.retain(action.markdown)!
		}
	}
	for child in node.children { retain_node_actions(child, mut retained, mut rt)! }
}

pub fn (mut frame RenderedMarkdown) release(mut rt MarkdownRuntime) {
	if frame.released { return }
	for md in frame.retained_actions { rt.release(md) }
	frame.retained_actions.clear()
	frame.released = true
	rt.action_bindings = rt.action_bindings.filter(it.frame_id != frame.frame_id)
	rt.input_bindings = rt.input_bindings.filter(it.frame_id != frame.frame_id)
	rt.mouse_handlers = rt.mouse_handlers.filter(it.frame_id != frame.frame_id)
	for handle in frame.retained_scrolls { rt.release_scroll(handle) }
	frame.retained_scrolls.clear()
	for id in frame.image_bounds_cells { rt.image_bounds.delete(id) }
	frame.image_bounds_cells.clear()
	for line in frame.text.lines { rt.visible_bounds.delete(line.visible_bounds_cell) }
	frame.element = Node{}
	frame.text = RenderedText{}
	rt.effects << Effect{ kind: .release_layout, id: frame.layout_id }
}

pub struct ExternalRenderedContent implements IClone {
pub:
	node Node
	text RenderedText
}

pub fn (mut b MarkdownElementBuilder) append_external_content(content ExternalRenderedContent) ! {
	b.flush_text()!
	offset := b.rendered_lines.len
	node := shift_line_indices(content.node, offset)
	b.rendered_lines << content.text.lines
	b.rendered_links << content.text.links
	b.rendered_image_links << content.text.image_links
	b.rendered_footnote_refs << content.text.footnote_refs
	b.append_child(node)!
}

fn shift_line_indices(node Node, offset int) Node {
	mut n := node.clone()
	if n.line_index >= 0 { n.line_index += offset }
	n.children.clear()
	for c in node.children { n.children << shift_line_indices(c, offset) }
	return n
}

fn retain_frame_cells(node Node, mut scrolls []u64, mut image_cells []u64, mut rt MarkdownRuntime) ! {
	if handle := node.scroll_handle {
		if handle !in scrolls { scrolls << rt.retain_scroll(handle)! }
	}
	if node.image_bounds_cell != 0 { image_cells << node.image_bounds_cell }
	for child in node.children { retain_frame_cells(child, mut scrolls, mut image_cells, mut rt)! }
}
