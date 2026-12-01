// SPDX-License-Identifier: GPL-3.0-or-later
module terminalelement

pub struct Blocks implements Owned {
pub:
	values []BlockProperties
}

pub fn terminal_element_new(terminal Native, view Native, workspace WeakNative, focus Native, focused bool, cursor_visible bool, blocks Blocks, mode TerminalMode, host Host) TerminalElement {
	activity := create(&host, CreateRequest{ kind: .interactivity })
	call(&host, Command{ op: .track_focus, target: activity.id, other: focus.id })
	retained_blocks := retain_blocks(&blocks, &host)
	return TerminalElement{
		terminal:           retain_native(clone_native(&terminal), &host.owner)
		terminal_view:      retain_native(clone_native(&view), &host.owner)
		workspace:          workspace.clone()
		focus:              retain_native(clone_native(&focus), &host.owner)
		focused:            focused
		cursor_visible:     cursor_visible
		interactivity:      Interactivity{ owner: clone_native(&activity), tracked_focus: retain_native(clone_native(&focus), &host.owner) }
		mode:               mode
		block_below_cursor: retained_blocks.values.clone()
		host:               clone_host(&host)
	}
}

fn retain_blocks(blocks &Blocks, host &Host) Blocks {
	mut values := []BlockProperties{}
	for block in blocks.values {
		values << BlockProperties{ owner: retain_native(clone_native(&block.owner), &host.owner), height: block.height, render: block.render }
	}
	return Blocks{ values: values }
}

pub fn interactivity(mut element TerminalElement) &Interactivity { return &element.interactivity }

pub fn element_id(element &TerminalElement) Natives {
	return Natives{ values: element.interactivity.element_id.clone() }
}

pub fn source_location(_ &TerminalElement) ?u64 { return none }

pub fn rem_size(element &TerminalElement) ?f32 {
	state := snapshot(&element.host, .settings, 0, 0, 0)
	return state.settings.buffer_font_size * (1 + (1 - f32(14) / f32(16)))
}

pub fn request_layout(mut element TerminalElement, global_id ?u64, inspector_id ?u64) u64 {
	view := snapshot(&element.host, .view, element.terminal_view.id, 0, 0)
	mut height := f32(1)
	mut relative := true
	if view.view.content_mode.kind == .inline {
		window := snapshot(&element.host, .window, 0, 0, 0)
		settings := snapshot(&element.host, .settings, 0, 0, 0)
		font_size := length_pixels(window.window.text_style.font_size, window.window.rem_size)
		line_height := font_size * settings.settings.line_height
		scale := rust_max(window.window.scale_factor, 1)
		height = ceil32(f32(view.view.content_mode.displayed_lines) * line_height * scale) / scale
		relative = false
	} else if element.mode == .embedded {
		terminal := snapshot(&element.host, .terminal, element.terminal.id, 0, 0)
		if !terminal.terminal.scrolled_to_top && !terminal.terminal.scrolled_to_bottom && element.focused {
			element.interactivity.occlude_mouse = true
			call(&element.host, Command{ op: .occlude_mouse, target: element.interactivity.owner.id })
		}
	}
	reply := call(&element.host, Command{ op: .request_layout, target: element.interactivity.owner.id, width: 1, height: height, relative_height: relative, global_id: global_id, inspector_id: inspector_id })
	return reply.id
}

fn terminal_font(settings &Settings) Font {
	mut result := Font{ family: settings.buffer_font.family.clone(), weight: settings.terminal_weight or { 400 } }
	if settings.terminal_families.len > 0 { result.family = settings.terminal_families[0].clone() }
	if settings.has_terminal_fallbacks {
		result.fallbacks = settings.terminal_fallbacks.clone()
		result.has_fallbacks = true
	} else {
		result.fallbacks = settings.buffer_font.fallbacks.clone()
		result.has_fallbacks = settings.buffer_font.has_fallbacks
	}
	if settings.has_terminal_features {
		result.features = settings.terminal_features.clone()
	} else {
		result.features = [FontFeature{ tag: 'calt', value: 0 }]
	}
	return result
}

fn terminal_text_style(element &TerminalElement, settings &Settings, window &WindowSnapshot, theme Theme) TextStyle {
	mut font_size := settings.buffer_font_size
	if element.mode == .embedded {
		font_size = length_pixels(window.text_style.font_size, window.rem_size)
	} else if value := settings.terminal_font_size {
		adjusted := call(&element.host, Command{ op: .adjusted_font_size, value: value })
		font_size = adjusted.value
	}
	return TextStyle{ font: terminal_font(settings), font_size: AbsoluteLength{ value: font_size }, line_height: settings.line_height, background: theme.ansi_background, color: theme.foreground }
}

fn terminal_dimensions(element &TerminalElement, bounds Bounds, text_style &TextStyle, settings &Settings, window &WindowSnapshot) TerminalBounds {
	font_pixels := length_pixels(text_style.font_size, window.rem_size)
	line_height := font_pixels * settings.line_height
	advance := call(&element.host, Command{ op: .font_advance, font: text_style.font.clone(), value: font_pixels, text: 'm' })
	cell_width := advance.value
	mut size := bounds.size
	size.width -= cell_width
	available_height := size.height
	if pixels_cmp(size.width, cell_width * 2) < 0 { size.width = cell_width * 2 }
	mut origin := bounds.origin
	origin.x += cell_width
	view := snapshot(&element.host, .view, element.terminal_view.id, 0, 0)
	if view.view.mode == .standalone {
		terminal := snapshot(&element.host, .terminal, element.terminal.id, 0, 0)
		anchor := terminal.terminal.alt_screen || (terminal.terminal.scrolled_to_bottom && terminal.terminal.bottom_row_occupied)
		scale := window.scale_factor
		device_line := rust_f32_to_i32(rust_max(round32(line_height * scale), 1))
		device_available := rust_f32_to_i32(rust_max(floor32(available_height * scale), 0))
		mut rows := u64(device_available / device_line)
		if rows < 1 { rows = 1 }
		snapped_height := int(u32(rows)) * device_line
		padding := if device_available - snapped_height > 0 {
			device_available - snapped_height
		} else {
			0
		}
		size.height = f32(snapped_height) / rust_max(scale, 1)
		if anchor { origin.y += f32(padding) / rust_max(scale, 1) }
	}
	origin = Point{ x: floor32(origin.x * window.scale_factor) / window.scale_factor, y: floor32(origin.y * window.scale_factor) / window.scale_factor }
	return TerminalBounds{ line_height: line_height, cell_width: cell_width, bounds: Bounds{ origin: origin, size: size } }
}

fn visible_cells(cells &[]IndexedCell, rows_above u64, visible_count u64) Cells {
	mut result := Cells{}
	mut row := u64(0)
	mut previous := 0
	for index, cell in cells {
		if index == 0 {
			previous = cell.point.line
		} else if previous != cell.point.line {
			row++
			previous = cell.point.line
		}
		if row >= rows_above && row - rows_above < visible_count { result.values << cell.clone() }
	}
	return result
}

fn viewport_grid(content &TerminalSnapshot, dimensions TerminalBounds, window &WindowSnapshot, style &TextStyle, hover ?HoverHighlight, minimum f32, theme Theme, host &Host) GridLayout {
	intersection := intersect_bounds(window.content_mask, dimensions.bounds)
	if pixels_cmp(intersection.size.height, 0) <= 0 || pixels_cmp(intersection.size.width, 0) <= 0 {
		return GridLayout{}
	}
	if intersection == dimensions.bounds {
		cells := Cells{ values: content.cells.clone() }
		return layout_grid(&cells, 0, style, hover, minimum, theme, host)
	}
	rows_above := rust_f32_to_u64(pixels_max(intersection.origin.y - dimensions.bounds.origin.y, 0) / dimensions.line_height)
	visible_count := rust_f32_to_u64(ceil32(intersection.size.height / dimensions.line_height)) + 1
	cells := visible_cells(&content.cells, rows_above, visible_count)
	return layout_grid(&cells, int(u32(rows_above)), style, hover, minimum, theme, host)
}

fn rust_char_is_whitespace(c rune) bool {
	n := u32(c)
	return (n >= 9 && n <= 13) || n == 0x20 || n == 0x85 || n == 0xa0 || n == 0x1680 || (n >= 0x2000 && n <= 0x200a) || n == 0x2028 || n == 0x2029 || n == 0x202f || n == 0x205f || n == 0x3000
}

fn prepaint_cursor(element &TerminalElement, content &TerminalSnapshot, dimensions TerminalBounds, style &TextStyle, window &WindowSnapshot, theme Theme, mut layout LayoutState) {
	text := content.cursor_char.str()
	line := shape_line(&element.host, ShapeRequest{ text: text.clone(), font_size: length_pixels(style.font_size, window.rem_size), style: TextRun{ len: u64(text.len), font: style.font.clone(), color: theme.ansi_background } })
	width := if rust_char_is_whitespace(content.cursor_char) {
		dimensions.cell_width
	} else {
		pixels_max(line.width, dimensions.cell_width)
	}
	cursor := display_cursor_from(content.cursor.point, content.display_offset)
	if position := cursor_position(cursor, dimensions) {
		layout.ime_cursor_bounds = Bounds{ origin: position, size: Size{ width: ceil32(width), height: dimensions.line_height } }
	}
	if content.cursor.shape == .hidden { return }
	if bounds := layout.ime_cursor_bounds {
		mut shape := PaintedCursorShape.hollow
		mut text_lines := []ShapedLine{}
		match content.cursor.shape {
			.block {
				if element.focused {
					shape = .block
					text_lines << line.clone()
				}
			}
			.underline {
				if element.focused { shape = .underline }
			}
			.bar {
				if element.focused { shape = .bar }
			}
			.hollow_block {}
			.hidden { panic('unreachable hidden cursor after visibility guard') }
		}
		layout.cursor << CursorLayout{ shape: shape, bounds: bounds, color: theme.cursor, text: text_lines }
	}
}

pub fn prepaint(mut element TerminalElement, bounds Bounds, global_id ?u64, inspector_id ?u64) LayoutState {
	rem_override := rem_size(element)
	call(&element.host, Command{ op: .begin_prepaint, target: element.interactivity.owner.id, bounds: bounds, global_id: global_id, inspector_id: inspector_id })
	defer { call(&element.host, Command{ op: .end_prepaint, target: element.interactivity.owner.id }) }
	hitbox := create(&element.host, CreateRequest{ kind: .hitbox, target: element.interactivity.owner.id, bounds: bounds })
	settings_state := snapshot(&element.host, .settings, 0, 0, 0)
	theme_state := snapshot(&element.host, .theme, 0, 0, 0)
	window_state := snapshot(&element.host, .window, 0, 0, 0)
	theme := theme_state.theme
	style := terminal_text_style(element, &settings_state.settings, &window_state.window, theme)
	dimensions := terminal_dimensions(element, bounds, &style, &settings_state.settings, &window_state.window)
	before := snapshot(&element.host, .terminal, element.terminal.id, 0, 0)
	view_before := snapshot(&element.host, .view, element.terminal_view.id, 0, 0)
	call(&element.host, Command{ op: .set_size, target: element.terminal.id, dimensions: dimensions })
	call(&element.host, Command{ op: .sync_terminal, target: element.terminal.id, mouse_mode: view_before.view.mouse_input_mode })
	hover_content := snapshot(&element.host, .terminal, element.terminal.id, 0, 0)
	hover_window := snapshot(&element.host, .window, 0, 0, 0)
	view := snapshot(&element.host, .view, element.terminal_view.id, 0, 0)
	mut layout := LayoutState{ hitbox: clone_native(&hitbox), background_color: theme.background, dimensions: dimensions, display_offset: hover_content.terminal.display_offset, base_text_style: style.clone(), content_mode: view.view.content_mode }
	mut hover := ?HoverHighlight(none)
	if hover_window.window.secondary_modifier && bounds_contains(bounds, hover_window.window.mouse_position) && view.view.hovers.len > 0 {
		if word := hover_content.terminal.last_hovered_word {
			if word.id == view.view.hovers[0].id {
				hover = HoverHighlight{ range: word.word_match, style: HighlightStyle{ color: theme.link_hover, font_weight: style.font.weight, underline: Decoration{ color: theme.link_hover, thickness: 1 } } }
				tooltip := create(&element.host, CreateRequest{ kind: .tooltip, text: view.view.hovers[0].tooltip.clone() })
				call(&element.host, Command{ op: .prepaint_element, target: tooltip.id, position: Point{ x: dimensions.bounds.origin.x, y: dimensions.bounds.origin.y - view.view.scroll_top }, width: bounds.size.width, height: bounds.size.height, text: 'terminal-element' })
				layout.hyperlink_tooltip << clone_native(&tooltip)
			}
		}
	}
	content := snapshot(&element.host, .terminal, element.terminal.id, 0, 0)
	content_view := snapshot(&element.host, .view, element.terminal_view.id, 0, 0)
	paint_window := snapshot(&element.host, .window, 0, 0, 0)
	layout.display_offset = content.terminal.display_offset
	layout.content_mode = content_view.view.content_mode
	for range in before.terminal.search_matches {
		layout.relative_highlighted_ranges << ColoredRange{ range: range, color: theme.search_match }
	}
	if selection := content.terminal.selection {
		layout.relative_highlighted_ranges << ColoredRange{ range: selection, color: theme.selection }
	}
	grid := viewport_grid(&content.terminal, dimensions, &paint_window.window, &style, hover, settings_state.settings.minimum_contrast, theme, &element.host)
	layout.batched_text_runs = grid.text_runs.clone()
	layout.block_element_rects = grid.block_rects.clone()
	layout.rects = grid.rects.clone()
	prepaint_cursor(element, &content.terminal, dimensions, &style, &paint_window.window, theme, mut layout)
	if element.block_below_cursor.len > 0 && content.terminal.display_offset == 0 {
		block := &element.block_below_cursor[0]
		child := render_block(&element.host, block, dimensions)
		wrapper := create(&element.host, CreateRequest{ kind: .block_wrapper, child: child.id })
		retained := retain_native(clone_native(&wrapper), &child)
		target_line := content.terminal.cursor.point.line + 1
		origin := Point{ x: bounds.origin.x, y: dimensions.bounds.origin.y + f32(target_line) * dimensions.line_height - view.view.scroll_top }
		call(&element.host, Command{ op: .begin_rem, optional_value: rem_override })
		call(&element.host, Command{ op: .prepaint_element, target: retained.id, position: origin, width: dimensions.bounds.size.width + dimensions.cell_width, height: f32(block.height) * dimensions.line_height, boolean: true })
		call(&element.host, Command{ op: .end_rem })
		layout.block_below_cursor_element << clone_native(&retained)
	}
	return layout
}
