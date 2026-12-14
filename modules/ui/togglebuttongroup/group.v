// SPDX-License-Identifier: GPL-3.0-or-later
module togglebuttongroup

import modules.ui.buttonlike as ui

pub enum ToggleButtonGroupStyle {
	transparent
	filled
	outlined
}

pub enum ToggleButtonGroupSizeKind {
	default_
	medium
	large
	custom
}

pub struct ToggleButtonGroupSize implements Copy {
pub:
	kind   ToggleButtonGroupSizeKind
	height f32
}

pub struct ButtonRow implements Owned {
pub mut:
	buttons []ButtonConfiguration
}

pub struct ToggleButtonGroup implements Owned {
mut:
	group_name           string
	rows                 []ButtonRow
	columns              int
	style_value          ToggleButtonGroupStyle
	size_value           ToggleButtonGroupSize
	label_size_value     ui.LabelSize = .small
	group_width          ?ui.Length
	auto_width_value     bool
	selected_index_value int
	tab_index_value      ?i64
}

pub fn single_row(group_name string, buttons []ButtonConfiguration) ToggleButtonGroup {
	columns := buttons.len
	return ToggleButtonGroup{ group_name: group_name, rows: [ButtonRow{ buttons: buttons }], columns: columns }
}

pub fn two_rows(group_name string, first_row []ButtonConfiguration, second_row []ButtonConfiguration) ToggleButtonGroup {
	assert first_row.len == second_row.len
	columns := first_row.len
	return ToggleButtonGroup{
		group_name: group_name
		rows:       [
			ButtonRow{ buttons: first_row },
			ButtonRow{ buttons: second_row },
		]
		columns:    columns
	}
}

pub fn (group ToggleButtonGroup) style(style ToggleButtonGroupStyle) ToggleButtonGroup {
	mut owned := group
	owned.style_value = style
	return owned
}

pub fn (group ToggleButtonGroup) size(size ToggleButtonGroupSize) ToggleButtonGroup {
	mut owned := group
	owned.size_value = size
	return owned
}

pub fn (group ToggleButtonGroup) selected_index(index int) ToggleButtonGroup {
	mut owned := group
	owned.selected_index_value = index
	return owned
}

pub fn (group ToggleButtonGroup) auto_width() ToggleButtonGroup {
	mut owned := group
	owned.auto_width_value = true
	return owned
}

pub fn (group ToggleButtonGroup) label_size(size ui.LabelSize) ToggleButtonGroup {
	mut owned := group
	owned.label_size_value = size
	return owned
}

pub struct TabIndex implements Copy {
pub mut:
	value i64
}

pub fn (group ToggleButtonGroup) tab_index(mut index TabIndex) ToggleButtonGroup {
	mut owned := group
	owned.tab_index_value = index.value
	index.value += i64(owned.columns * owned.rows.len)
	return owned
}

pub fn button_width(columns int) ui.Length { return ui.relative(1.0 / f32(columns)) }

pub fn (group ToggleButtonGroup) width(width ui.Length) ToggleButtonGroup {
	mut owned := group
	owned.group_width = width
	return owned
}

pub fn (group ToggleButtonGroup) full_width() ToggleButtonGroup {
	mut owned := group
	owned.group_width = ui.relative(1)
	return owned
}

// The native layout adapter consumes these fields alongside the existing
// ButtonLike node. They retain GPUI properties absent from buttonlike.NodeStyle.
pub struct RenderedButton implements Owned {
pub:
	node              ui.Node
	entry_index       int
	wrapper_width     ?ui.Length
	border_right      f32
	border_color      ui.Hsla
	overflow_hidden   bool = true
	content_padding_y ?ui.Length
}

pub struct RenderedRow implements Owned {
pub:
	gap_pixels    f32
	border_bottom f32
	border_color  ui.Hsla
pub mut:
	buttons []RenderedButton
}

pub struct RenderedGroup implements Owned {
pub:
	group_name      string
	width           ?ui.Length
	rounded_medium  bool = true
	overflow_hidden bool = true
	gap_pixels      f32
	border_width    f32
	border_color    ui.Hsla
pub mut:
	rows []RenderedRow
}

pub fn (group ToggleButtonGroup) render(theme &ui.Theme) RenderedGroup {
	mut owned := group
	button_size := match owned.size_value.kind {
		.medium { ui.ButtonSize.medium }
		.large { ui.ButtonSize.large }
		else { ui.ButtonSize.default_ }
	}
	custom_height := if owned.size_value.kind == .custom {
		?f32(owned.size_value.height)
	} else {
		?f32(none)
	}
	button_height := custom_height or { button_size.rems() }
	bordered := owned.style_value in [.outlined, .filled]
	transparent := owned.style_value == .transparent
	border_color := theme.border.opacity(0.6)
	width := if value := owned.group_width {
		?ui.Length(value)
	} else if owned.auto_width_value {
		?ui.Length(none)
	} else {
		?ui.Length(ui.relative(1))
	}
	mut result := RenderedGroup{
		group_name:   owned.group_name.clone()
		width:        width
		gap_pixels:   if transparent {
			f32(1)
		} else {
			f32(0)
		}
		border_width: if transparent { f32(0) } else { f32(1) }
		border_color: border_color
	}
	row_count := owned.rows.len
	mut row_index := 0
	for owned.rows.len > 0 {
		mut row := owned.rows.pop_left()
		mut rendered := RenderedRow{
			gap_pixels:    if bordered { f32(0) } else { f32(1) }
			border_bottom: if bordered && row_index != row_count - 1 {
				f32(1)
			} else {
				f32(0)
			}
			border_color:  border_color
		}
		mut col_index := 0
		for row.buttons.len > 0 {
			mut config := row.buttons.pop_left()
			entry_index := row_index * owned.columns + col_index
			icon_only_value := config.label == none
			selected := entry_index == owned.selected_index_value || config.selected
			mut button := ui.new_button(ui.native_element_id('named-integer:${owned.group_name}:${entry_index}', 'NamedInteger("${owned.group_name}", ${entry_index})'))
			if !owned.auto_width_value { button = button.full_width() }
			if aria := config.aria_label { button = button.aria_label(aria.clone()) }
			button = button.rounding(ToggleButtonPosition{ leftmost: col_index == 0, rightmost: col_index == owned.columns - 1, topmost: row_index == 0, bottommost: row_index == row_count - 1 }.to_rounding())
			if index := owned.tab_index_value {
				button = button.tab_index(index + i64(entry_index))
			}
			if selected {
				button = button.toggle_state(true).selected_style(ui.ButtonStyle{ kind: .tinted, tint: .accent })
			}
			if owned.style_value == .filled {
				button = button.style(ui.ButtonStyle{ kind: .filled })
			}
			button = button.size(button_size)
			if height := custom_height { button = button.height(ui.rem(height)) }
			if icon_only_value {
				button = button.size(.none).height(ui.rem(button_height))
				if owned.auto_width_value { button = button.width(ui.rem(button_height)) }
			}
			mut content := ui.Node{ style: ui.NodeStyle{ direction: .row, align: .center, justify: .center, flex_none: true } }
			if !icon_only_value {
				content.style.width = ui.relative(1)
				content.style.padding_x = ui.rem(0.5)
				content.style.gap = ui.rem(0.375)
			}
			mut padding_y := ?ui.Length(none)
			if icon := config.icon {
				if !icon_only_value { padding_y = ui.rem(0.5) }
				content.children << ui.Node{
					kind:        .icon
					text:        icon.clone()
					icon_size:   .xsmall
					label_color: if selected {
						.accent
					} else {
						.muted
					}
				}
			}
			if label := config.label {
				content.children << ui.Node{
					kind:        .label
					text:        label.clone()
					label_size:  owned.label_size_value
					label_color: if selected {
						.accent
					} else {
						.default_
					}
				}
			}
			button = button.child(content).on_click(config.on_click.pop())
			mut node := button.render(theme)
			for config.tooltip.len > 0 { node.shared_tooltip << config.tooltip.pop_left() }
			node.tooltip_text = clone_optional(config.tooltip_text)
			rendered.buttons << RenderedButton{
				node:              node
				entry_index:       entry_index
				wrapper_width:     if owned.auto_width_value {
					?ui.Length(none)
				} else {
					?ui.Length(button_width(owned.columns))
				}
				border_right:      if bordered && col_index != owned.columns - 1 {
					f32(1)
				} else {
					f32(0)
				}
				border_color:      border_color
				content_padding_y: padding_y
			}
			col_index++
		}
		append_rendered_row(mut result, rendered)
		row_index++
	}
	return result
}

pub fn (group &'a RenderedGroup) name['a]() &'a string { return &group.group_name }

fn append_rendered_row(mut group RenderedGroup, row RenderedRow) { group.rows << row }
