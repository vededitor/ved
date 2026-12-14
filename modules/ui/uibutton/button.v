// SPDX-License-Identifier: GPL-3.0-or-later
module uibutton

import modules.ui.buttonlike
import sync.arc

pub struct Icon implements IClone {
pub:
	name  string
	color buttonlike.Color
	size  buttonlike.IconSize
}

pub struct KeyBinding implements IClone {
pub:
	shortcut ?string
	label    string
}

pub struct RenderContext {
pub:
	theme            buttonlike.Theme
	show_keybindings bool = true
}

pub struct RenderedButton {
pub:
	base                   buttonlike.Node
	label                  string
	label_color            buttonlike.Color
	label_size             buttonlike.LabelSize
	label_alpha            ?f32
	start_icon             ?Icon
	end_icon               ?Icon
	key_binding            ?KeyBinding
	key_binding_visible    bool
	key_binding_position   buttonlike.KeybindingPosition
	wrapped_key_binding    bool
	wrapper_order          []string
	truncate               bool
	spinner                bool
	spinner_period_seconds f32
	content_gap_rems       f32
	label_gap_rems         f32
	row_min_height_rems    f32
}

pub interface Renderer {
	render(RenderedButton) !
}

pub struct MissingRenderer {}

pub fn (_ MissingRenderer) render(rendered RenderedButton) ! {
	return error('GPUI button renderer adapter unavailable for ${rendered.label}')
}

pub struct Button implements Owned {
mut:
	base                       buttonlike.ButtonLike
	label_value                string
	label_color_value          ?buttonlike.Color
	label_size_value           ?buttonlike.LabelSize
	selected_label_value       ?string
	selected_label_color_value ?buttonlike.Color
	start_icon_value           ?Icon
	end_icon_value             ?Icon
	key_binding_value          ?KeyBinding
	key_binding_position_value buttonlike.KeybindingPosition = .end
	wrap_key_binding_value     bool
	alpha_value                ?f32
	truncate_value             bool
	loading_value              bool
	selected_value             bool
	disabled_value             bool
	aria_label_set             bool
	aria_value_set             bool
	aria_role_value            buttonlike.Role       = .button
	size_value                 buttonlike.ButtonSize = .default_
}

pub fn new_button(id string, label string) Button {
	return Button{ base: buttonlike.new_button(buttonlike.element_id(id)), label_value: label }
}

pub fn (button &'a Button) id['a]() &'a buttonlike.ElementId { return button.base.id() }

pub fn (button Button) aria_label(value string) Button {
	mut owned := button
	owned.aria_label_set = true
	owned.base = owned.base.aria_label(value)
	return owned
}

pub fn (button Button) aria_value(value string) Button {
	mut owned := button
	owned.aria_value_set = true
	owned.base = owned.base.aria_value(value)
	return owned
}

pub fn (button Button) aria_role(value buttonlike.Role) Button {
	mut owned := button
	owned.aria_role_value = value
	owned.base = owned.base.aria_role(value)
	return owned
}

pub fn (button Button) toggle_state(value bool) Button {
	mut owned := button
	owned.selected_value = value
	owned.base = owned.base.toggle_state(value)
	return owned
}

pub fn (button Button) disabled(value bool) Button {
	mut owned := button
	owned.disabled_value = value
	owned.base = owned.base.disabled(value)
	return owned
}

pub fn (button Button) size(value buttonlike.ButtonSize) Button {
	mut owned := button
	owned.size_value = value
	owned.base = owned.base.size(value)
	return owned
}

pub fn (button Button) on_a11y_action(action string, listener buttonlike.Callback) Button {
	mut owned := button
	owned.base = owned.base.on_a11y_action(action, listener)
	return owned
}

pub fn (button Button) track_focus(value &arc.Arc[buttonlike.NativeLease]) Button {
	mut owned := button
	owned.base = owned.base.track_focus(value)
	return owned
}

pub fn (button Button) full_width() Button {
	mut owned := button
	owned.base = owned.base.full_width()
	return owned
}

pub fn (button Button) render(context &RenderContext) RenderedButton {
	mut owned := button
	selected := owned.selected_value
	disabled := owned.disabled_value
	label := if selected {
		owned.selected_label_value or { owned.label_value.clone() }
	} else {
		owned.label_value.clone()
	}
	if !owned.aria_label_set { owned.base = owned.base.aria_label(label.clone()) }
	mut shortcut := ?string(none)
	if owned.key_binding_value != none {
		binding := owned.key_binding_value.clone()
		if text := binding.shortcut { shortcut = text.clone() }
	}
	wrap := owned.wrap_key_binding_value && shortcut != none && context.show_keybindings
	// Announce the displayed keybinding to assistive technology via
	// `aria-keyshortcuts` so screen-reader users hear the same shortcut
	// sighted users see next to the button.
	if text := shortcut { owned.base = owned.base.aria_keyshortcuts(text.clone()) }
	// A combobox's value is its visible text, so expose it as the
	// accessible value by default. This lets combobox triggers announce
	// their current selection without each caller wiring it up.
	if owned.aria_role_value == .combobox && !owned.aria_value_set {
		owned.base = owned.base.aria_value(label.clone())
	}
	label_color := if disabled {
		buttonlike.Color.disabled
	} else if selected {
		owned.selected_label_color_value or { buttonlike.Color.selected }
	} else {
		owned.label_color_value or { buttonlike.Color.default_ }
	}
	mut start := ?Icon(none)
	if owned.loading_value {
		start = Icon{ name: 'LoadCircle', color: .muted, size: .small }
	} else if icon := owned.start_icon_value {
		start = Icon{
			name:  icon.name.clone()
			color: if disabled {
				buttonlike.Color.disabled
			} else {
				icon.color
			}
			size:  icon.size
		}
	}
	mut end := ?Icon(none)
	if icon := owned.end_icon_value {
		end = Icon{
			name:  icon.name.clone()
			color: if disabled {
				buttonlike.Color.disabled
			} else {
				icon.color
			}
			size:  icon.size
		}
	}
	mut order := []string{}
	if wrap {
		owned.base = owned.base.auto_height()
		// Wrapping follows child order even in a reversed row, so order the
		// children instead to keep a `Start` keybinding on the first line.
		if owned.key_binding_position_value == .start {
			order = ['key_binding', 'content']
		} else {
			order = ['content', 'key_binding']
		}
	} else {
		order = ['content']
	}
	return RenderedButton{
		base:                   owned.base.render(&context.theme)
		label:                  label
		label_color:            label_color
		label_size:             owned.label_size_value or { buttonlike.LabelSize.default_ }
		label_alpha:            owned.alpha_value
		start_icon:             start
		end_icon:               end
		key_binding:            owned.key_binding_value
		key_binding_visible:    context.show_keybindings
		key_binding_position:   owned.key_binding_position_value
		wrapped_key_binding:    wrap
		wrapper_order:          order
		truncate:               owned.truncate_value
		spinner:                owned.loading_value
		spinner_period_seconds: if owned.loading_value { f32(2) } else { f32(0) }
		content_gap_rems:       context.theme.spacing_rem(4).value
		label_gap_rems:         context.theme.spacing_rem(6).value
		row_min_height_rems:    if wrap { owned.size_value.rems() } else { f32(0) }
	}
}

pub fn scope() string { return 'Input' }

pub fn sort_name() string { return 'ButtonA' }

pub fn description() string { return 'A button triggers an event or action.' }

pub struct ExampleGroup {
pub:
	title   string
	buttons []Button
}

pub fn preview() []ExampleGroup {
	return [
		ExampleGroup{
			title:   'Button Styles'
			buttons: [
				new_button('default', 'Default'),
				new_button('filled', 'Filled').style(buttonlike.ButtonStyle{ kind: .filled }),
				new_button('outline', 'Subtle').style(buttonlike.ButtonStyle{ kind: .subtle }),
				new_button('tinted_accent_style', 'Accent').style(buttonlike.ButtonStyle{ kind: .tinted, tint: .accent }),
				new_button('transparent', 'Transparent').style(buttonlike.ButtonStyle{ kind: .transparent }),
			]
		},
		ExampleGroup{
			title:   'Tint Styles'
			buttons: [
				new_button('tinted_accent', 'Accent').style(buttonlike.ButtonStyle{ kind: .tinted, tint: .accent }),
				new_button('tinted_negative', 'Error').style(buttonlike.ButtonStyle{ kind: .tinted, tint: .error }),
				new_button('tinted_warning', 'Warning').style(buttonlike.ButtonStyle{ kind: .tinted, tint: .warning }),
				new_button('tinted_positive', 'Success').style(buttonlike.ButtonStyle{ kind: .tinted, tint: .success }),
			]
		},
		ExampleGroup{
			title:   'Special States'
			buttons: [
				new_button('default_state', 'Default'),
				new_button('disabled', 'Disabled').disabled(true),
				new_button('selected', 'Selected').toggle_state(true),
			]
		},
		ExampleGroup{
			title:   'Buttons with Icons'
			buttons: [
				new_button('icon_start', 'Start Icon').start_icon(Icon{ name: 'Check' }),
				new_button('icon_end', 'End Icon').end_icon(Icon{ name: 'Check' }),
				new_button('both_icons', 'Both Icons').start_icon(Icon{ name: 'Check' }).end_icon(Icon{ name: 'ChevronDown' }),
				new_button('icon_color', 'Icon Color').start_icon(Icon{ name: 'Check', color: .accent }),
			]
		},
	]
}

pub fn (button Button) color(value ?buttonlike.Color) Button {
	mut owned := button
	owned.label_color_value = value
	return owned
}

pub fn (button Button) label_size(value ?buttonlike.LabelSize) Button {
	mut owned := button
	owned.label_size_value = value
	return owned
}

pub fn (button Button) selected_label(value ?string) Button {
	mut owned := button
	owned.selected_label_value = value
	return owned
}

pub fn (button Button) selected_label_color(value ?buttonlike.Color) Button {
	mut owned := button
	owned.selected_label_color_value = value
	return owned
}

pub fn (button Button) start_icon(value ?Icon) Button {
	mut owned := button
	owned.start_icon_value = value
	return owned
}

pub fn (button Button) end_icon(value ?Icon) Button {
	mut owned := button
	owned.end_icon_value = value
	return owned
}

pub fn (button Button) key_binding(value ?KeyBinding) Button {
	mut owned := button
	owned.key_binding_value = value
	return owned
}

pub fn (button Button) wrap_key_binding(value bool) Button {
	mut owned := button
	owned.wrap_key_binding_value = value
	return owned
}

pub fn (button Button) key_binding_position(value buttonlike.KeybindingPosition) Button {
	mut owned := button
	owned.key_binding_position_value = value
	return owned
}

pub fn (button Button) alpha(value f32) Button {
	mut owned := button
	owned.alpha_value = value
	return owned
}

pub fn (button Button) truncate(value bool) Button {
	mut owned := button
	owned.truncate_value = value
	return owned
}

pub fn (button Button) loading(value bool) Button {
	mut owned := button
	owned.loading_value = value
	return owned
}

pub fn (button Button) aria_description(value string) Button {
	mut owned := button
	owned.base = owned.base.aria_description(value)
	return owned
}

pub fn (button Button) aria_expanded(value bool) Button {
	mut owned := button
	owned.base = owned.base.aria_expanded(value)
	return owned
}

pub fn (button Button) selected_style(value buttonlike.ButtonStyle) Button {
	mut owned := button
	owned.base = owned.base.selected_style(value)
	return owned
}

pub fn (button Button) on_click(value buttonlike.Callback) Button {
	mut owned := button
	owned.base = owned.base.on_click(value)
	return owned
}

pub fn (button Button) cursor_style(value buttonlike.Cursor) Button {
	mut owned := button
	owned.base = owned.base.cursor_style(value)
	return owned
}

pub fn (button Button) width(value buttonlike.Length) Button {
	mut owned := button
	owned.base = owned.base.width(value)
	return owned
}

pub fn (button Button) style(value buttonlike.ButtonStyle) Button {
	mut owned := button
	owned.base = owned.base.style(value)
	return owned
}

pub fn (button Button) tooltip(value buttonlike.Callback) Button {
	mut owned := button
	owned.base = owned.base.tooltip(value)
	return owned
}

pub fn (button Button) tab_index(value i64) Button {
	mut owned := button
	owned.base = owned.base.tab_index(value)
	return owned
}

pub fn (button Button) layer(value buttonlike.ElevationIndex) Button {
	mut owned := button
	owned.base = owned.base.layer(value)
	return owned
}
