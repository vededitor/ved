// SPDX-License-Identifier: GPL-3.0-or-later
module pickerrender

import sync.arc

pub fn (mut picker Picker) render() Element {
	picker.finish_any_completed_resize()
	// toggle between BelowForced and Right based on whether it'd clamp if
	// horizontal
	rendered_layout := picker.preview_layout_rendered()
	state := picker.state.get()
	content := if state.has_preview && state.preview.layout == .below {
		picker.render_with_preview_below(&state.preview)
	} else if state.has_preview && state.preview.layout == .right && rendered_layout == ?Layout(Layout.below) {
		// render sideways based on bounds
		picker.render_with_preview_below(&state.preview)
	} else if state.has_preview && state.preview.layout == .right {
		picker.render_with_preview_right(&state.preview)
	} else {
		picker.render_results()
	}
	// The border, background and rounding wrap the whole picker (results and
	// preview together). When there's a preview, clip the contents so its
	// corners follow the rounded border. Avoid clipping otherwise, so a
	// documentation aside (which is positioned outside the picker) isn't cut
	// off.
	mut wrapped := element(.div, [], [])
	if state.draws_own_container { wrapped.add_style(Style{ key: .elevation, value: 3 }) }
	if state.has_preview { wrapped.add_style(Style{ key: .overflow_hidden }) }
	wrapped.child(content)
	layout := picker.preview_layout_rendered() or { Layout.hidden }
	mut outer := element(.div, [Style{ key: .relative }], [wrapped])
	if state.resizable {
		outer.add_style(Style{ key: .left, value: state.host.horizontal_offset(state.shape), unit: .pixels })
		for edge in [ResizeEdge.left, .right, .bottom, .left_corner, .right_corner] {
			outer.child(state.host.render_resize(ResizeControl{edge, layout}))
		}
	}
	return outer
}

pub fn (picker &Picker) render_editor(editor &EditorHandle) Element {
	state := picker.state.get()
	mut custom := state.delegate.render_editor(editor)
	defer { custom.drop() }
	if custom.custom { return custom.content.clone() }
	position := state.delegate.editor_position()
	mut wrapper := element(.vertical, [], [])
	if position == .end { wrapper.child(element(.divider, [], [])) }
	mut searchbar := element(.horizontal, [Style{ key: .h_9 }, Style{ key: .px_2p5 },
		Style{ key: .flex_none }, Style{ key: .overflow_hidden }], [])
	searchbar.child(element(.div, [Style{ key: .flex_one }], [editor.api.get().render()]))
	searchbar.children(state.delegate.searchbar_trailer())
	if state.delegate.supports_multi_select() {
		searchbar.child(picker.render_multi_select_toggle())
	}
	wrapper.child(searchbar)
	if position == .start { wrapper.child(element(.divider, [], [])) }
	return wrapper
}

/// The multi-select toggle is picker-owned so it can reflect the mode,
/// which delegates don't know about.
pub fn (picker &Picker) render_multi_select_toggle() Element {
	state := picker.state.get()
	focus := state.host.focus_handle()
	mut toggle := element(.icon_button, [Style{ key: .small_icon }], [])
	toggle.id('picker-multi-select-toggle')
	toggle.text('FileMultiple')
	mut node := unsafe { &ElementNode(toggle.node.get()) }
	node.toggled = state.select_instead_of_open
	node.tooltip << TooltipSpec{'Toggle Multi Select', .toggle_multi_select, focus}
	node.click << ActionHandler{ action: .toggle_multi_select, window_dispatch: true, picker: picker.state.downgrade() }
	return toggle
}

pub fn (picker &Picker) render_results() Element {
	state := picker.state.get()
	ui_font_size := state.host.ui_font_size()
	window_size := state.host.viewport_size()
	rem_size := state.host.rem_size()
	// ui::rems_from_px uses the pinned 16px base rem size.
	is_wide_window := window_size.width / rem_size > f32(800) / f32(16)
	mut aside_result := arc.new(state.delegate.documentation_aside())
	defer { aside_result.drop() }
	position := state.delegate.editor_position()
	mut menu := element(.vertical, [Style{ key: .relative }], [])
	mut node := unsafe { &ElementNode(menu.node.get()) }
	node.key_context << 'Picker'
	if state.has_preview { node.key_context << 'with_preview' }
	menu.add_styles(state.host.apply_results_size(state.shape, picker.preview_layout_rendered(), state.size_bounds, state.fill_height))
	mut bounds_canvas := element(.canvas, [Style{ key: .size_full }, Style{ key: .absolute },
		Style{ key: .top, value: 0 }, Style{ key: .left, value: 0 }], [])
	mut canvas_node := unsafe { &ElementNode(bounds_canvas.node.get()) }
	canvas_node.canvas << BoundsCallback{state.bounds.clone()}
	menu.child(bounds_canvas)
	for action in picker_actions() {
		node.actions << ActionHandler{ action: action, picker: picker.state.downgrade() }
	}
	if state.head.kind == .editor {
		if position == .start {
			mut editor := state.head.editor.clone()
			defer { editor.drop() }
			menu.child(picker.render_editor(&editor))
		}
	} else {
		menu.child(element(.horizontal, [], [state.head.empty.clone()]))
	}
	if state.delegate.match_count() > 0 {
		mut results := element(.vertical, [Style{ key: .relative }, Style{ key: .flex_grow, value: 1 },
			Style{ key: .min_height, value: 0 }], [])
		results.id('element-container')
		if height := state.host.results_max_height(state.shape, state.size_bounds, state.fill_height) {
			results.add_style(Style{ key: .max_height, value: height, unit: .pixels })
		}
		results.add_style(Style{ key: .overflow_hidden })
		results.children(state.delegate.render_header())
		results.child(state.host.render_element_container(&state.container))
		if state.show_scrollbar {
			mut results_node := unsafe { &ElementNode(results.node.get()) }
			results_node.scrollbars << ScrollbarSpec{ container: state.container.clone() }
		}
		menu.child(results)
	}
	if state.delegate.match_count() == 0 {
		if text := state.delegate.no_matches_text() {
			mut label := element(.label, [Style{ key: .muted }], [])
			label.text(text.clone())
			mut empty := element(.list_item, [Style{ key: .inset }, Style{ key: .sparse },
				Style{ key: .disabled }], [label])
			empty.id('empty_state')
			menu.child(element(.vertical, [Style{ key: .flex_grow, value: 1 }, Style{ key: .py_2 }], [empty]))
		}
	}
	menu.children(state.host.render_footer())
	if state.head.kind == .editor {
		if position == .end {
			mut editor := state.head.editor.clone()
			defer { editor.drop() }
			menu.child(picker.render_editor(&editor))
		}
	} else {
		menu.child(element(.div, [], [state.head.empty.clone()]))
	}
	if !aside_result.get().present { return menu }
	aside := &aside_result.get().aside
	if is_wide_window {
		aside_index := state.delegate.documentation_aside_index()
		mut position_bounds := ?Bounds(none)
		if picker_bounds := state.bounds.get().value {
			if index := aside_index {
				if item := state.item_bounds[index] {
					position_bounds = Bounds{Point{0, item.origin.y - picker_bounds.origin.y}, Size{0, item.size.height}}
				}
			}
		}
		mut outer := element(.div, [Style{ key: .relative }], [menu])
		// Only render the aside once we have bounds to avoid flicker
		if placement := position_bounds {
			mut attached := element(.horizontal, [Style{ key: .absolute }], [])
			if aside.side == .left {
				attached.add_styles([Style{ key: .right_full }, Style{ key: .mr_1 }])
			}
			if aside.side == .right {
				attached.add_styles([Style{ key: .left_full }, Style{ key: .ml_1 }])
			}
			attached.add_styles([
				Style{ key: .top, value: placement.origin.y, unit: .pixels },
				Style{ key: .height, value: placement.size.height, unit: .pixels },
			])
			attached.child(render_aside(aside, ui_font_size, is_wide_window))
			outer.child(attached)
		}
		return outer
	}
	return element(.vertical, [Style{ key: .width_full }, Style{ key: .gap_1 },
		Style{ key: .justify_end }],
		[render_aside(aside, ui_font_size, is_wide_window), menu])
}

fn render_aside(aside &DocumentationAside, ui_font_size f32, is_wide_window bool) Element {
	mut value := element(.rem_container, [
		Style{ key: .ui_rem_size, value: ui_font_size, unit: .pixels },
		Style{ key: .occlude },
		Style{ key: .elevation, value: 2 },
		Style{ key: .width_full },
		Style{ key: .p_2 },
		Style{ key: .overflow_hidden },
	], [])
	value.add_style(Style{ key: if is_wide_window { StyleKey.max_w_96 } else { .max_w_48 } })
	value.child(aside.backend.get().render())
	return value
}

pub fn (picker &Picker) render_with_preview_below(preview &Preview) Element {
	state := picker.state.get()
	mut column := element(.vertical, [Style{ key: .height, value: state.host.height(state.shape, .below, state.size_bounds), unit: .pixels }], [])
	column.child(element(.div, [
		Style{ key: .height, value: state.host.results_height(state.shape, .below, state.size_bounds), unit: .pixels },
		Style{ key: .overflow_hidden },
	], [picker.render_results()]))
	column.child(element(.div, [
		Style{ key: .height, value: state.host.preview_height(state.shape, .below, state.size_bounds), unit: .pixels },
		Style{ key: .border_t_1 },
		Style{ key: .border_variant },
	], [preview.backend.get().render(preview.layout)]))
	mut outer := element(.horizontal, [Style{ key: .relative }], [column])
	if state.resizable { outer.child(state.host.render_resize(ResizeControl{.middle, .below})) }
	return outer
}

pub fn (picker &Picker) render_with_preview_right(preview &Preview) Element {
	state := picker.state.get()
	mut row := element(.horizontal, [Style{ key: .height, value: state.host.height(state.shape, .right, state.size_bounds), unit: .pixels }], [])
	row.child(element(.div, [Style{ key: .flex_one }, Style{ key: .height_full },
		Style{ key: .overflow_hidden }], [picker.render_results()]))
	mut pane := element(.div, [Style{ key: .width, value: state.host.preview_width(state.shape, .right, state.size_bounds), unit: .pixels }], [])
	pane.add_styles(state.host.apply_height(state.shape, .right, state.size_bounds))
	pane.add_styles([Style{ key: .border_l_1 }, Style{ key: .border_variant },
		Style{ key: .overflow_hidden }])
	pane.child(preview.backend.get().render(preview.layout))
	row.child(pane)
	mut outer := element(.vertical, [Style{ key: .relative }], [row])
	if state.resizable { outer.child(state.host.render_resize(ResizeControl{.middle, .right})) }
	return outer
}

pub fn (mut picker Picker) finish_any_completed_resize() {
	mut state := unsafe { &PickerState(picker.state.get()) }
	if state.shape.kind == .resizing && !state.host.has_active_drag() {
		centered := state.host.centered_and_relative(state.shape.position, picker.preview_layout_rendered())
		state.host.store_shape_for_this_layout(state.delegate.name(), picker.preview_layout(), centered)
		state.shape = Shape{ kind: .horizontally_centered, centered: centered }
		if state.has_preview { state.preview.backend.get().adjust_to_new_size() }
	}
}
