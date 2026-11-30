// SPDX-License-Identifier: GPL-3.0-or-later
module hoverpopover

pub enum PopoverKind {
	information
	diagnostic
}

pub enum ScrollbarPolicy {
	editor_settings
	both_always
}

// A complete GPUI construction plan. Native widget construction is an
// external adapter; every condition and callback from the source is retained.
pub struct RenderPopover implements Owned {
pub:
	kind                            PopoverKind
	id                              string
	content_id                      string
	editor                          WeakHandle
	cells                           PopoverCells
	markdown                        []NativeHandle
	debugger                        []NativeHandle
	style                           MarkdownStyle
	occlude                         bool = true
	elevation                       int  = 2
	borderless_elevation            bool
	bounds_canvas_absolute          bool = true
	bounds_canvas_size_full         bool = true
	stop_mouse_move                 bool = true
	stop_left_mouse_down            bool = true
	outer_flex_column               bool
	debugger_header                 bool
	has_content                     bool
	overflow_y_scroll               bool = true
	overflow_x_scroll               bool
	max_width                       f32
	max_height                      f32
	min_width                       ?f32
	content_width                   ?f32
	content_full_width              bool = true
	content_flex_none               bool = true
	content_gap_spacing             int  = 2
	content_padding_spacing         int  = 2
	scrollbars                      ScrollbarPolicy
	scrollbar_view_id               ?u64
	stable_vertical_track           bool
	track_color                     Color
	code_copy_button_hidden         bool = true
	code_wrap_button_hidden         bool = true
	code_border                     bool
	outer_transparent_background    bool
	inner_background                Color
	inner_border                    Color
	inner_border_width              f32
	inner_rounded_large             bool
	padding_top_bottom_spacing      int
	padding_left_spacing            int
	padding_right_spacing           int
	copy_text                       []string
	copy_button_id                  string
	copy_tooltip                    string
	copy_absolute_top_right_spacing int
}

pub struct RenderedHover implements Owned {
pub:
	point    DisplayPoint
	elements []RenderPopover
}

pub fn render_info_popover(popover &InfoPopover, max_size PixelSize, editor &NativeHandle, host &Host, theme &Theme) !RenderPopover {
	debugger_only := popover.debugger_hover.len > 0
	mut width := ?f32(none)
	mut view_id := ?u64(none)
	if debugger_only {
		facts := host.debugger_facts(&popover.debugger_hover[0])!
		width = facts.content_width
		view_id = popover.debugger_hover[0].id
	}
	return RenderPopover{
		kind:                    .information
		id:                      'info_popover'
		content_id:              'info-content-container'
		editor:                  downgrade_handle(editor)
		cells:                   clone_cells(&popover.cells)
		markdown:                clone_handles(&popover.parsed_content)
		debugger:                clone_handles(&popover.debugger_hover)
		style:                   hover_markdown_style(theme)
		outer_flex_column:       debugger_only
		debugger_header:         debugger_only
		has_content:             popover.parsed_content.len > 0 || debugger_only
		overflow_x_scroll:       debugger_only
		max_width:               max_size.width
		max_height:              if debugger_only {
			float_max(max_size.height - debugger_hover_header_height, 0)
		} else {
			max_size.height
		}
		min_width:               if debugger_only {
			?f32(float_min(theme.debugger_min_width, max_size.width))
		} else {
			none
		}
		content_width:           width
		content_full_width:      !debugger_only
		content_gap_spacing:     if debugger_only { 0 } else { 2 }
		content_padding_spacing: if debugger_only { 1 } else { 2 }
		scrollbars:              if debugger_only { .both_always } else { .editor_settings }
		scrollbar_view_id:       view_id
		stable_vertical_track:   debugger_only
		track_color:             theme.elevated_surface_background
	}
}

pub fn render_diagnostic_popover(popover &DiagnosticPopover, max_size PixelSize, editor &NativeHandle, theme &Theme) RenderPopover {
	return RenderPopover{
		kind:                            .diagnostic
		id:                              'diagnostic'
		content_id:                      'diagnostic-content-container'
		editor:                          downgrade_handle(editor)
		cells:                           clone_cells(&popover.cells)
		markdown:                        [clone_handle(&popover.markdown)]
		style:                           diagnostics_markdown_style(theme)
		borderless_elevation:            true
		has_content:                     true
		max_width:                       max_size.width
		max_height:                      max_size.height
		outer_transparent_background:    theme.transparent
		inner_background:                popover.background_color
		inner_border:                    popover.border_color
		inner_border_width:              1
		inner_rounded_large:             true
		padding_top_bottom_spacing:      1
		padding_left_spacing:            2
		padding_right_spacing:           8
		copy_text:                       [popover.local_diagnostic.message.clone()]
		copy_button_id:                  'copy-diagnostic'
		copy_tooltip:                    'Copy Diagnostic'
		copy_absolute_top_right_spacing: 1
	}
}

pub fn render_hover_state(mut editor Editor, visible_rows RowRange, max_size PixelSize) ?RenderedHover {
	if !visible(&editor.hover_state) { return none }
	mut anchor := ?Anchor(none)
	// Diagnostics position the stack. Otherwise prefer text ranges over inlays.
	if editor.hover_state.diagnostic_popover.len > 0 {
		anchor = editor.hover_state.diagnostic_popover[0].local_diagnostic.range.start
	} else {
		for i in 0 .. editor.hover_state.info_popovers.len {
			if editor.hover_state.info_popovers[i].symbol_range.kind == .text {
				anchor = editor.hover_state.info_popovers[i].symbol_range.text.start
				break
			}
		}
		if anchor == none {
			for i in 0 .. editor.hover_state.info_popovers.len {
				if editor.hover_state.info_popovers[i].symbol_range.kind == .inlay {
					anchor = editor.hover_state.info_popovers[i].symbol_range.inlay.inlay_position
					break
				}
			}
		}
	}
	position := anchor or { return none }
	mut point := editor.host.to_display_point(&editor.snapshot, position) or {
		editor.errors << err.msg()
		return none
	}
	// Clamp into the visible display rows using the editor's movement API.
	if visible_rows.end <= point.row {
		point = editor.host.move_display_rows(point, -(1 + point.row - visible_rows.end)) or {
			editor.errors << err.msg()
			return none
		}
	} else if point.row < visible_rows.start {
		point = editor.host.move_display_rows(point, visible_rows.start - point.row) or {
			editor.errors << err.msg()
			return none
		}
	}
	if point.row < visible_rows.start || visible_rows.end <= point.row {
		editor.errors << 'Hover popover point out of bounds after moving'
		return none
	}
	mut elements := []RenderPopover{}
	if editor.hover_state.diagnostic_popover.len > 0 {
		elements << render_diagnostic_popover(&editor.hover_state.diagnostic_popover[0], max_size, &editor.owner, &editor.theme)
	}
	for i in 0 .. editor.hover_state.info_popovers.len {
		element := render_info_popover(&editor.hover_state.info_popovers[i], max_size, &editor.owner, &editor.host, &editor.theme) or {
			editor.errors << err.msg()
			return none
		}
		elements << element
	}
	return RenderedHover{ point: point, elements: elements }
}

pub fn popover_canvas(popover &RenderPopover, bounds Bounds) { set_bounds(&popover.cells, bounds) }

pub fn popover_mouse_move(mut editor Editor, popover &RenderPopover) bool {
	if weak_alive(&popover.editor) && popover.editor.id == editor.owner.id {
		editor.hover_state.closest_mouse_distance = f32(0)
		editor.hover_state.hiding_delay_task.clear()
		editor.hover_state.hint_hover_task.clear()
	}
	return true // Always stop propagation to the editor.
}

pub fn popover_left_mouse_down(popover &RenderPopover) bool {
	set_keyboard_grace(&popover.cells, false)
	return true // Avoid dismissing the popover or moving the selection.
}

pub fn popover_url_click(mut editor Editor, popover &RenderPopover, link string) {
	if !weak_alive(&popover.editor) || popover.editor.id != editor.owner.id { return }
	if popover.kind == .diagnostic {
		emit(mut editor, Effect{ kind: .diagnostic_open_link, text: link, resources: [clone_handle(&editor.owner)] })
	} else {
		open_markdown_url(mut editor, link)
	}
}

pub fn scroll(mut editor Editor, popover &InfoPopover, amount ScrollAmount, line_height f32) {
	current := scroll_offset(&popover.cells)
	bounds := viewport_bounds(&popover.cells)
	pixels := match amount.unit {
		.pixels { amount.value }
		.lines { amount.value * line_height }
		.pages { amount.value * (bounds.size.height - 16) }
	}
	notify_editor(mut editor)
	set_scroll_offset(&popover.cells, PixelPoint{ x: current.x, y: current.y - pixels / 2 })
}

pub fn focused(state &HoverState, host &Host) bool {
	for i in 0 .. state.info_popovers.len {
		popover := &state.info_popovers[i]
		if popover.debugger_hover.len > 0 {
			facts := host.debugger_facts(&popover.debugger_hover[0]) or { DebuggerFacts{} }
			if facts.menu_focused { return true }
		}
		if popover.parsed_content.len > 0 {
			if host.markdown_focused(&popover.parsed_content[0]) or { false } { return true }
		}
	}
	if state.diagnostic_popover.len > 0 {
		if host.markdown_focused(&state.diagnostic_popover[0].markdown) or { false } { return true }
	}
	return false
}

pub fn ensure_debugger_hover_selection_visible(mut editor Editor) {
	for i in 0 .. editor.hover_state.info_popovers.len {
		popover := &editor.hover_state.info_popovers[i]
		if !keyboard_grace(&popover.cells) || popover.debugger_hover.len == 0 { continue }
		facts := editor.host.debugger_facts(&popover.debugger_hover[0]) or {
			editor.errors << err.msg()
			return
		}
		selected := facts.selected_row_bounds or { return }
		viewport := viewport_bounds(&popover.cells)
		offset := scroll_offset(&popover.cells)
		mut y := offset.y
		if selected.origin.y < viewport.origin.y {
			y += viewport.origin.y - selected.origin.y
		} else if selected.origin.y + selected.size.height > viewport.origin.y + viewport.size.height {
			y += viewport.origin.y + viewport.size.height - selected.origin.y - selected.size.height
		}
		if y != offset.y {
			set_scroll_offset(&popover.cells, PixelPoint{ x: offset.x, y: y })
			notify_editor(mut editor)
		}
		return
	}
}

fn navigate_debugger(mut editor Editor, action DebuggerAction, ensure_visible bool) {
	views := keyboard_debugger_hover(&editor.hover_state)
	if views.handles.len == 0 { return }
	editor.host.debugger_action(&views.handles[0], action) or {
		editor.errors << err.msg()
		return
	}
	if ensure_visible { ensure_debugger_hover_selection_visible(mut editor) }
}

pub fn debugger_hover_expand_selected(mut editor Editor) {
	navigate_debugger(mut editor, .expand, false)
}

pub fn debugger_hover_collapse_selected(mut editor Editor) {
	navigate_debugger(mut editor, .collapse, false)
}

pub fn debugger_hover_select_next(mut editor Editor) { navigate_debugger(mut editor, .next, true) }

pub fn debugger_hover_select_previous(mut editor Editor) {
	navigate_debugger(mut editor, .previous, true)
}
