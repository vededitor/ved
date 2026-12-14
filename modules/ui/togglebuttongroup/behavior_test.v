module togglebuttongroup

import modules.ui.buttonlike as ui

fn test_positions_preserve_each_corner() {
	assert horizontal_first.to_rounding() == ui.Corners{ top_left: true, bottom_left: true }
	assert horizontal_middle.to_rounding() == ui.Corners{}
	assert horizontal_last.to_rounding() == ui.Corners{ top_right: true, bottom_right: true }
	assert ToggleButtonPosition{ leftmost: true, rightmost: true, topmost: true, bottommost: true }.to_rounding() == ui.Corners{ top_left: true, top_right: true, bottom_right: true, bottom_left: true }
}

fn test_configuration_accessible_names_and_owned_callbacks() {
	normal := new_with_icon('Label', 'Check', ui.native_callback(7, fn (_ u64) {})).selected(true).into_configuration()
	assert normal.label or { '' } == 'Label'
	assert normal.aria_label == none
	assert normal.selected
	assert normal.on_click[0].callback_id() == 7
	icon := icon_only('Accessible', 'Menu', ui.no_op_callback()).into_configuration()
	assert icon.label == none
	assert icon.aria_label or { '' } == 'Accessible'
}

fn test_render_grid_rounding_selection_borders_and_tabs() {
	theme := ui.Theme{}
	mut tab := TabIndex{ value: 4 }
	group := two_rows('grid', [
		new_simple('a', ui.no_op_callback()).into_configuration(),
		new_simple('b', ui.no_op_callback()).into_configuration(),
	], [new_simple('c', ui.no_op_callback()).into_configuration(),
		new_simple('d', ui.no_op_callback()).selected(true).into_configuration()]).style(.outlined).selected_index(2).tab_index(mut tab).render(&theme)
	assert tab.value == 8
	assert group.rows.len == 2
	assert group.border_width == 1
	assert group.rows[0].border_bottom == 1
	assert group.rows[1].border_bottom == 0
	assert group.rows[0].buttons[0].border_right == 1
	assert group.rows[0].buttons[1].border_right == 0
	assert group.rows[0].buttons[0].node.style.corners.top_left
	assert !group.rows[0].buttons[0].node.style.corners.bottom_left
	assert group.rows[1].buttons[1].node.style.corners.bottom_right
	assert (group.rows[1].buttons[0].node.accessibility.toggled or { ui.Toggled.off }) == .on
	assert (group.rows[1].buttons[1].node.accessibility.toggled or { ui.Toggled.off }) == .on
	assert group.rows[1].buttons[1].node.accessibility.tab_index or { 0 } == 7
	assert (group.rows[0].buttons[0].wrapper_width or { ui.Length{} }).value == 0.5
}

fn test_icon_only_auto_width_custom_height_and_tooltip() {
	theme := ui.Theme{}
	group := single_row('icons', [icon_only('Menu', 'Menu', ui.no_op_callback()).tooltip_text('Open menu').into_configuration()]).auto_width().size(ToggleButtonGroupSize{ kind: .custom, height: 1.5 }).render(&theme)
	assert group.width == none
	assert group.rows[0].buttons[0].wrapper_width == none
	assert (group.rows[0].buttons[0].node.style.width or { ui.Length{} }) == ui.rem(1.5)
	assert (group.rows[0].buttons[0].node.style.height or { ui.Length{} }) == ui.rem(1.5)
	assert group.rows[0].buttons[0].node.accessibility.label or { '' } == 'Menu'
	assert group.rows[0].buttons[0].node.tooltip_text or { '' } == 'Open menu'
	assert group.rows[0].buttons[0].node.children[0].children.len == 1
}

fn test_transparent_width_label_size_and_content_padding() {
	theme := ui.Theme{}
	group := single_row('group', [new_with_icon('label', 'Check', ui.no_op_callback()).into_configuration()]).width(ui.px(200)).label_size(.xsmall).render(&theme)
	assert group.width or { ui.Length{} } == ui.px(200)
	assert group.gap_pixels == 1
	assert group.rows[0].gap_pixels == 1
	assert group.border_width == 0
	assert group.rows[0].buttons[0].content_padding_y or { ui.Length{} } == ui.rem(0.5)
	assert group.rows[0].buttons[0].node.children[0].children[1].label_size == .xsmall
	assert *group.name() == 'group'
}

fn test_all_source_component_previews() {
	theme := ui.Theme{}
	preview := component_preview(&theme)
	assert preview.sections.len == 3
	assert preview.sections[0].examples.len == 4
	assert preview.sections[1].examples.len == 5
	assert preview.sections[2].examples.len == 4
	assert preview.examples.len == 1
	assert component_name() == 'ToggleButtonGroup'
	assert component_scope() == 'Input'
	assert component_sort_name() == 'ButtonG'
}
