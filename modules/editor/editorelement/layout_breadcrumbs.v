// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

fn layout_highlighted_text(segment &HighlightedSegment, font ?BreadcrumbFont, color Color) UiElement {
	mut result := UiElement{
		kind:   'styled_text'
		text:   segment.text.replace('\n', ' ')
		styles: {
			'color': layout_color(color)
		}
	}
	if family := font {
		result.styles['font_family'] = family.family.clone()
		result.styles['font_style'] = family.style.clone()
		result.styles['font_weight'] = family.weight.str()
		for key, value in family.features { result.styles['font_feature:' + key] = value.str() }
	}
	for highlight in segment.highlights {
		result.children << UiElement{
			kind:   'text_highlight'
			styles: highlight.styles.clone()
			data:   {
				'start': highlight.range.start.str()
				'end':   highlight.range.end.str()
			}
		}
	}
	return result
}

pub fn apply_dirty_filename_style(segment &HighlightedSegment, font ?BreadcrumbFont, theme &LayoutTheme, windows bool) ?UiElement {
	mut path := segment.text.clone()
	if windows { path = path.replace('\\', '/') }
	path = path.trim_right('/')
	filename := path.all_after_last('/')
	if filename == '' || filename == '.' || filename == '..' { return none }
	index := segment.text.last_index(filename) or { return none }
	mut element := UiElement{
		kind:   'styled_text'
		text:   segment.text.replace('\n', ' ')
		styles: {
			'color': layout_color(theme.muted_text)
		}
	}
	if family := font {
		element.styles['font_family'] = family.family.clone()
		element.styles['font_style'] = family.style.clone()
		element.styles['font_weight'] = family.weight.str()
		for key, value in family.features { element.styles['font_feature:' + key] = value.str() }
	}
	if index == 0 {
		element.styles['font_weight'] = '700'
		element.styles['color'] = layout_color(theme.default_text)
	} else {
		element.children << UiElement{
			kind:   'text_highlight'
			data:   {
				'start': index.str()
				'end':   element.text.len.str()
			}
			styles: {
				'font_weight': '700'
				'color':       layout_color(theme.default_text)
			}
		}
	}
	return element
}

pub fn render_breadcrumb_text(input &BreadcrumbInput, theme &LayoutTheme) UiElement {
	prefix_end := layout_min_int(input.segments.len, 6)
	suffix_start := layout_max_int(prefix_end, layout_max_int(input.segments.len - 6, 0))
	mut segments := []HighlightedSegment{}
	for index, segment in input.segments {
		if index < prefix_end || index >= suffix_start {
			segments << segment.clone()
		} else if index == prefix_end {
			segments << HighlightedSegment{ text: '⋯' }
		}
	}
	mut stack := UiElement{
		kind:   'horizontal'
		styles: {
			'gap': '1'
		}
	}
	if input.multibuffer_header {
		stack.styles['padding_left'] = '2'
		stack.styles['border_left'] = '1'
		stack.styles['border_opacity'] = '0.6'
	}
	for index, segment in segments {
		if index > 0 {
			stack.children << UiElement{
				kind:   'label'
				text:   '›'
				styles: {
					'color': 'placeholder'
				}
			}
		}
		mut item := layout_highlighted_text(&segment, input.font, theme.muted_text)
		if index == 0 && !input.tab_bar_visible && input.dirty {
			if styled := apply_dirty_filename_style(&segment, input.font, theme, input.windows_paths) {
				item = styled.clone()
			}
		}
		stack.children << item
	}
	mut breadcrumbs := stack
	if prefix := input.prefix {
		breadcrumbs = UiElement{
			kind:     'horizontal'
			styles:   {
				'gap': '1.5'
			}
			children: [prefix.clone(), breadcrumbs.clone()]
		}
	}
	mut breadcrumb_container := UiElement{
		id:     'breadcrumb_container'
		kind:   'horizontal'
		styles: {
			'flex_grow':  '1'
			'text_style': 'ui'
		}
	}
	if editor_id := input.editor_id {
		mut button := UiElement{ id: 'toggle outline view', kind: 'button', children: [breadcrumbs] }
		if input.multibuffer_header {
			button.styles['style'] = 'transparent'
		} else {
			breadcrumb_container.styles['overflow_x'] = 'scroll'
			button.action = 'breadcrumb.toggle_outline'
			button.data['editor_id'] = editor_id.str()
			button.data['tooltip'] = 'Show Symbol Outline'
			button.data['keybinding_action'] = 'outline.ToggleOutline'
			if input.has_project_path {
				button.data['right_click_action'] = 'breadcrumb.copy_path'
				button.data['tooltip_path'] = 'Right-Click to Copy Path'
			}
		}
		breadcrumb_container.children << button
	} else {
		// Match the native ButtonLike height and padding in the editor arm.
		breadcrumb_container.styles['height'] = '22px'
		breadcrumb_container.styles['padding_left'] = '1'
		breadcrumb_container.children << breadcrumbs
	}
	return breadcrumb_container.clone()
}

// The closures capture the editor identity; liveness/path/callback availability
// are checked when the event is delivered, just as the Rust weak handle is read.
pub fn dispatch_breadcrumb_action(action string, input &BreadcrumbInput, mut cx ElementContext) {
	editor_id := input.editor_id or { return }
	if !input.editor_alive { return }
	if action == 'breadcrumb.toggle_outline' && input.outline_callback_available {
		cx.emit(HostEffect{ kind: 'outline.toggle', editor_id: editor_id })
	} else if action == 'breadcrumb.copy_path' && input.has_project_path {
		if path := input.target_abs_path {
			cx.emit(HostEffect{ kind: 'clipboard.write', text: path.clone() })
		}
	}
}
