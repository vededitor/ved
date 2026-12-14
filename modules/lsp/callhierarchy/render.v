module callhierarchy

pub fn (delegate &CallHierarchyDelegate) render_footer() ?UiNode {
	if delegate.calls.len == 0 && delegate.root_stack.len == 0 { return none }
	mut children := []UiNode{}
	if delegate.root_stack.len > 0 {
		children << UiNode{ kind: 'button', id: 'collapse-call', label: 'Back', action: 'SelectParent', properties: {
			'keybinding_size_px': '12'
			'focus_handle':       delegate.focus.clone()
		} }
	}
	if delegate.calls.len > 0 {
		children << UiNode{ kind: 'button', id: 'expand-call', label: if delegate.mode == .incoming {
			'Show Callers'
		} else {
			'Show Callees'
		}, action: 'SelectChild', properties: {
			'keybinding_size_px': '12'
			'focus_handle':       delegate.focus.clone()
		} }
	}
	children << UiNode{ kind: 'button', id: 'toggle-direction', label: 'Switch Direction', action: 'ToggleDirection', properties: {
		'keybinding_size_px': '12'
		'focus_handle':       delegate.focus.clone()
	} }
	return UiNode{ kind: 'h_flex', properties: {
		'width':        'full'
		'padding':      '1.5'
		'gap':          '0.5'
		'justify':      'end'
		'flex_wrap':    'true'
		'border_top':   '1'
		'border_color': 'border_variant'
	}, children: children }
}

pub fn match_ranges(value &StringMatch) []ByteRange {
	mut ranges := []ByteRange{}
	mut index := 0
	for index < value.positions.len {
		start := value.positions[index]
		if !utf8_boundary(&value.string, start) || start == value.string.len { break }
		mut end := start + utf8_char_length(&value.string, start)
		index++
		mut valid := true
		for index < value.positions.len && value.positions[index] == end {
			if !utf8_boundary(&value.string, end) || end == value.string.len {
				valid = false
				break
			}
			end += utf8_char_length(&value.string, end)
			index++
		}
		if !valid { break }
		ranges << ByteRange{ start: start, end: end }
	}
	return ranges
}

pub fn render_item(call &Call, ranges []ByteRange, runtime &Runtime) (StyledText, []StyledText) {
	mut details := []StyledText{}
	if !call.label_includes_detail {
		if detail := call.display.detail {
			details << StyledText{ text: detail.clone(), font: runtime.buffer_font.clone(), color: 'text_muted', overflow: '…' }
		}
	}
	mut highlights := []Highlight{}
	mut text := call.display.name.clone()
	mut offset := 0
	if call.labels.len > 0 {
		if label_text := call.display.label_text {
			text = label_text.clone()
			label := call.labels[0].get()
			offset = label.filter_range.start
			for run in label.runs {
				highlights << Highlight{ range: run.range, kind: 'syntax', value: run.syntax_id.clone() }
			}
		}
	}
	for range in ranges {
		highlights << Highlight{ range: ByteRange{ start: offset + range.start, end: offset + range.end }, kind: 'background', value: 'text_accent', alpha: 0.3 }
	}
	return StyledText{ text: text, font: runtime.buffer_font.clone(), overflow: '…', highlights: highlights }, details
}

pub fn (delegate &CallHierarchyDelegate) render_match(index int, selected bool, runtime &Runtime) ?RenderedMatch {
	if index < 0 || index >= delegate.matches.len { return none }
	mat := &delegate.matches[index]
	if mat.candidate_id < 0 || mat.candidate_id >= delegate.calls.len { return none }
	call := &delegate.calls[mat.candidate_id]
	name, detail := render_item(call, match_ranges(mat), runtime)
	mut texts := [name]
	texts << detail
	mut children := [UiNode{ kind: 'h_flex', properties: {
		'gap':        '1'
		'overflow_x': 'hidden'
		'font_size':  runtime.buffer_font_size.str()
	}, texts: texts }]
	if path := call.display.path {
		children << UiNode{ kind: 'label', label: path.clone(), properties: {
			'size':     'small'
			'color':    'muted'
			'truncate': 'true'
		} }
	}
	mut tooltips := []CallSignatureTooltip{}
	if call.display.needs_tooltip {
		tooltips << CallSignatureTooltip{ labels: call.labels.clone(), label_text: if text := call.display.label_text {
			?string(text.clone())
		} else {
			none
		}, full_signature: call.display.full_signature.clone(), separate_detail: if text := call.display.separate_detail {
			?string(text.clone())
		} else {
			none
		}, path: if text := call.display.path { ?string(text.clone()) } else { none }, max_width: delegate.modal_width }
	}
	return RenderedMatch{ node: UiNode{ kind: 'list_item', id: index.str(), selected: selected, properties: {
		'inset':   'true'
		'spacing': 'sparse'
	}, children: [UiNode{ kind: 'v_flex', properties: {
		'text_style': 'ui'
	}, children: children }] }, tooltips: tooltips }
}

pub fn (tooltip &CallSignatureTooltip) render_tooltip(runtime &Runtime) UiNode {
	mut signature := UiNode{ kind: 'text', label: tooltip.full_signature.clone() }
	if tooltip.labels.len > 0 {
		if label_text := tooltip.label_text {
			mut highlights := []Highlight{}
			for run in tooltip.labels[0].get().runs {
				highlights << Highlight{ range: run.range, kind: 'syntax', value: run.syntax_id.clone() }
			}
			signature = UiNode{ kind: 'styled_text', texts: [StyledText{ text: label_text.clone(), font: runtime.buffer_font.clone(), highlights: highlights, line_height: runtime.buffer_line_height }] }
		}
	}
	mut parts := [UiNode{ kind: 'div', properties: {
		'min_width': '0'
		'max_width': tooltip.max_width.str()
	}, children: [signature] }]
	if detail := tooltip.separate_detail {
		parts << UiNode{ kind: 'div', properties: {
			'min_width': '0'
			'max_width': tooltip.max_width.str()
		}, texts: [StyledText{ text: detail.clone(), font: runtime.buffer_font.clone(), color: 'text_muted', line_height: runtime.buffer_line_height }] }
	}
	mut children := [UiNode{ kind: 'h_flex', properties: {
		'gap':       '1'
		'flex_wrap': 'true'
		'font_size': runtime.buffer_font_size.str()
	}, children: parts }]
	if path := tooltip.path {
		children << UiNode{ kind: 'label', label: path.clone(), properties: {
			'size':  'small'
			'color': 'muted'
		} }
	}
	return UiNode{ kind: 'tooltip_container', properties: {
		'max_width': tooltip.max_width.str()
		'gap':       '0.5'
	}, children: children }
}

fn utf8_char_length(text &string, offset int) int {
	first := (*text)[offset]
	return if first < 0x80 {
		1
	} else if first < 0xe0 {
		2
	} else if first < 0xf0 {
		3
	} else {
		4
	}
}
