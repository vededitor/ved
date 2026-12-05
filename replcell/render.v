module replcell

pub struct Hsla {
pub:
	h f64
	s f64
	l f64
	a f64 = 1
}

pub fn selected_bg_color(selected bool, element_hover Hsla) Hsla {
	if selected {
		return Hsla{element_hover.h, element_hover.s, element_hover.l, element_hover.a * 0.5}
	}
	return Hsla{ a: 0 }
}

pub fn default_control() ?CellControl { return none }

pub fn cell_position_spacer(position ?CellPosition, is_first bool) ?Node {
	if pos := position {
		if (pos == .first && is_first) || (pos == .last && !is_first) {
			return Node{ kind: 'spacer', attrs: ['flex', 'width-full', 'height:base12'] }
		}
	}
	return none
}

fn control_node(control &CellControl) Node {
	return Node{
		kind:  'icon-button'
		id:    control.id.clone()
		text:  control.kind.icon_name()
		attrs: ['icon-size:small', 'shape:square', 'on-click:cell-control']
	}
}

fn gutter_line(selected bool, settings &RenderSettings) Node {
	return Node{
		kind:     'line-position'
		attrs:    ['width:${settings.gutter_width}', 'flex', 'flex-none', 'justify-center',
			'height-full']
		children: [Node{
			kind:  'line'
			attrs: ['flex-none', 'width:1', 'height-full', if selected {
				'background:icon_accent'
			} else {
				'background:border'
			}]
		}]
	}
}

pub fn gutter(selected bool, control ?CellControl, settings &RenderSettings) Node {
	mut children := [gutter_line(selected, settings)]
	if value := control {
		children << Node{
			kind:     'control-position'
			attrs:    ['absolute', 'top:${settings.code_block_inset - 2}', 'left:0', 'flex', 'flex-none',
				'width:${settings.gutter_width}', 'height:${settings.gutter_width + 12}', 'items-center',
				'justify-center', 'background:tab_bar_background']
			children: [control_node(&value)]
		}
	}
	return Node{ kind: 'gutter', attrs: ['relative', 'height-full', 'width:${settings.gutter_width}'], children: children }
}

pub fn (cell &CodeCell) gutter_output(settings &RenderSettings) Node {
	mut children := [gutter_line(cell.selected(), settings)]
	if cell.has_outputs() {
		children << Node{
			kind:     'control-position'
			attrs:    ['absolute', 'top:${settings.code_block_inset - 2}', 'left:0', 'flex', 'flex-none',
				'width:${settings.gutter_width}', 'height:${settings.gutter_width + 12}', 'items-center',
				'justify-center', 'background:tab_bar_background']
			// The source output ellipsis has no click handler or CellControl styling.
			children: [Node{ kind: 'icon-button', id: 'control', text: 'Ellipsis' }]
		}
	}
	return Node{ kind: 'gutter', attrs: ['relative', 'height-full', 'width:${settings.gutter_width}'], children: children }
}

pub fn (cell &CodeCell) gutter(settings &RenderSettings) Node {
	mut children := [gutter_line(cell.selected(), settings)]
	if control := cell.control() {
		mut controls := [control_node(&control)]
		if count := cell.count {
			controls << Node{
				kind:  'execution-count'
				text:  '${count}'
				attrs: ['mt-1', 'text-xs', 'text:text_muted']
			}
		}
		children << Node{
			kind:     'control-position'
			attrs:    ['absolute', 'top:${settings.code_block_inset - 2}', 'left:0', 'flex', 'flex-col',
				'width:${settings.gutter_width}', 'items-center', 'justify-center',
				'background:tab_bar_background']
			children: controls
		}
	}
	return Node{ kind: 'gutter', attrs: ['relative', 'height-full', 'width:${settings.gutter_width}'], children: children }
}

fn base_cell(id &string, position ?CellPosition, children []Node) Node {
	mut node := Node{ kind: 'v-flex', id: id.clone(), attrs: ['size-full'], children: children }
	if spacer := cell_position_spacer(position, true) { node.children.prepend(spacer) }
	if spacer := cell_position_spacer(position, false) { node.children << spacer }
	return node
}

fn row_attrs(raw bool, selected bool) []string {
	return ['h-flex', 'width-full', if raw { 'pr-2' } else { 'pr-6' }, 'rounded-xs', 'items-start',
		'gap:base08', if selected {
			'background:element_hover/0.5'
		} else {
			'background:transparent'
		}]
}

pub fn (cell &MarkdownCell) render(settings &RenderSettings) Node {
	// If editing, show the editor
	if cell.editing {
		return base_cell(&cell.data.identifier, cell.cell_position(), [Node{
			kind:     'row'
			attrs:    row_attrs(false, cell.selected())
			children: [gutter(cell.selected(), none, settings), Node{
				kind:     'editor-frame'
				attrs:    ['flex-1', 'p-3', 'background:editor_background', 'rounded-sm',
					'stop-left-mouse-down-propagation']
				children: [Node{
					kind:   'editor'
					text:   cell.current_source()
					attrs:  ['size-by-content', 'hide-gutter', 'modal-editing', 'disable-wheel-zoom',
						'hide-scrollbars-and-minimap']
					owners: RenderOwners{ editors: [cell.editor_handle.clone()] }
				}]
			}]
		}])
	}
	// Preview mode - show rendered markdown
	return base_cell(&cell.data.identifier, cell.cell_position(), [Node{
		kind:     'row'
		attrs:    row_attrs(false, cell.selected())
		children: [gutter(cell.selected(), none, settings), Node{
			kind:     'markdown-content'
			id:       'markdown-content'
			attrs:    ['v-flex', 'size-full', 'flex-1', 'p-3', 'font-ui', 'text-size:default',
				'cursor-pointer', 'on-click:preview_clicked']
			owners:   RenderOwners{ image_caches: [cell.image_cache.clone()] }
			children: [Node{
				kind:   'markdown'
				text:   cell.markdown_source.clone()
				attrs:  ['theme:preview-markdown']
				owners: RenderOwners{ markdown: [cell.markdown_handle.clone()] }
			}]
		}]
	}])
}

pub fn (cell &CodeCell) render(settings &RenderSettings) Node {
	mut editor_children := [Node{
		kind:     'editor-width'
		attrs:    ['width-full']
		children: [Node{
			kind:   'editor'
			text:   cell.current_source()
			attrs:  ['size-by-content', 'hide-gutter', 'modal-editing', 'disable-wheel-zoom',
				'hide-scrollbars-and-minimap']
			owners: RenderOwners{ editors: [cell.editor_handle.clone()] }
		}]
	}]
	value := cell.editor_handle.get()
	rlock value.state {
		if value.state.language.len > 0 {
			editor_children << Node{
				kind:  'language-badge'
				text:  value.state.language.clone()
				attrs: ['absolute', 'top-1', 'right-2', 'px-2', 'py-0.5', 'rounded-md',
					'background:element_background/0.7', 'text-xs', 'text:text_muted']
			}
		}
	}
	mut rows := [Node{
		kind:     'row'
		attrs:    row_attrs(false, cell.selected())
		children: [cell.gutter(settings), Node{
			kind:     'frame-padding'
			attrs:    ['py-1.5', 'width-full']
			children: [Node{
				kind:     'editor-frame'
				attrs:    ['relative', 'flex', 'size-full', 'flex-1', 'py-3', 'px-5', 'rounded-lg',
					'border-1', 'border:border', 'background:editor_background']
				children: editor_children
			}]
		}]
	}]
	if cell.has_outputs() || cell.duration != none || cell.executing {
		mut output_children := []Node{}
		if cell.executing {
			output_children << Node{
				kind:     'execution-status-position'
				attrs:    ['mb-2']
				children: [Node{
					kind:     'execution-status'
					attrs:    ['h-flex', 'gap-1', 'items-center']
					children: [Node{
						kind:  'icon'
						text:  'ArrowCircle'
						attrs: [
							'icon-size:x-small',
							'color:warning',
							'rotate-animation:2',
						]
					}, Node{
						kind:  'text'
						text:  'Running...'
						attrs: [
							'text-xs',
							'text:text_muted',
						]
					}]
				}]
			}
		} else if duration := cell.duration {
			output_children << Node{
				kind:     'execution-status-position'
				attrs:    ['mb-2']
				children: [Node{
					kind:     'execution-status'
					attrs:    ['h-flex', 'gap-1', 'items-center']
					children: [Node{
						kind:  'icon'
						text:  'Check'
						attrs: [
							'icon-size:x-small',
							'color:success',
						]
					}, Node{
						kind:  'text'
						text:  format_duration(duration)
						attrs: [
							'text-xs',
							'text:text_muted',
						]
					}]
				}]
			}
		}
		mut output_nodes := []Node{}
		for output in cell.outputs {
			output_nodes << Node{
				kind:   'output'
				attrs:  ['backend:outputs']
				owners: RenderOwners{ outputs: [output.clone()] }
			}
		}
		mut attrs := ['width-full']
		if settings.max_columns > 0 {
			attrs << ['max-width:${settings.column_width * settings.max_columns}', 'overflow-x-scroll']
		}
		if settings.output_max_height_lines > 0 {
			attrs << [
				'max-height:${settings.line_height * settings.output_max_height_lines}',
				'overflow-y-scroll',
			]
		}
		output_children << Node{ kind: 'output-scroll', id: '${cell.data.identifier}:output-scroll', attrs: attrs, children: output_nodes }
		rows << Node{
			kind:     'row'
			attrs:    row_attrs(false, cell.selected())
			children: [cell.gutter_output(settings), Node{
				kind:     'frame-padding'
				attrs:    ['py-1.5', 'width-full']
				children: [Node{
					kind:     'output-frame'
					attrs:    ['v-flex', 'size-full', 'flex-1', 'py-3', 'px-5', 'rounded-lg', 'border-1']
					children: output_children
				}]
			}]
		}
	}
	return base_cell(&cell.data.identifier, cell.cell_position(), rows)
}

pub fn (cell &RawCell) render(settings &RenderSettings) Node {
	return base_cell(&cell.data.identifier, cell.cell_position(), [Node{
		kind:     'row'
		attrs:    row_attrs(true, cell.selected())
		children: [gutter(cell.selected(), none, settings), Node{
			kind:  'raw-text'
			text:  cell.data.saved_source.clone()
			attrs: [
				'flex',
				'size-full',
				'flex-1',
				'p-3',
				'font-ui',
				'text-size:default',
			]
		}]
	}])
}
