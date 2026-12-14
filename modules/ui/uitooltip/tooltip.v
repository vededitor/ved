// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/ui/src/components/tooltip.rs.
module uitooltip

import modules.ui.buttonlike as ui
import modules.ui.uibutton
import modules.ui.uikeybinding as keys

pub struct Context {
pub mut:
	window keys.BindingWindow
	app keys.App
	theme ui.Theme
	ui_font string
}

pub type TitleCallback = fn (mut Context) ui.Node

struct Title {
	value string
	callback ?TitleCallback
}

fn from_string(value string) Title {
	return Title{value: value}
}

fn (title &Title) render_title(mut cx Context) ui.Node {
	if callback := title.callback { return callback(mut cx) }
	return ui.label(title.value.clone())
}

pub struct Tooltip implements Owned {
mut:
	title Title
	meta_value ?string
	binding ?keys.KeyBinding
}

pub fn new(title string) Tooltip {
	return Tooltip{title: from_string(title)}
}

pub fn simple(title string) Tooltip {
	return new(title)
}

// Factories own their captures and construct a fresh view on each hover.
pub struct Factory implements Owned {
	title Title
	action ?string
	focus ?int
}

pub fn text(title string) Factory {
	return Factory{title: from_string(title)}
}

pub fn element(callback TitleCallback) Factory {
	return Factory{title: Title{callback: callback}}
}

pub fn for_action_title(title string, action &string) Factory {
	return Factory{title: from_string(title), action: action.clone()}
}

pub fn for_action_title_in(title string, action &string, focus int) Factory {
	return Factory{title: from_string(title), action: action.clone(), focus: focus}
}

pub fn (factory &Factory) build(app &keys.App) Tooltip {
	title := factory.title.value.clone()
	if action := factory.action {
		if focus := factory.focus { return for_action_in(title, &action, focus, app) }
		return for_action(title, &action, app)
	}
	return Tooltip{title: Title{value: title, callback: factory.title.callback}}
}

pub fn for_action(title string, action &string, app &keys.App) Tooltip {
	return new(title).key_binding(keys.for_action(action, app))
}

pub fn for_action_in(title string, action &string, focus int, app &keys.App) Tooltip {
	return new(title).key_binding(keys.for_action_in(action, focus, app))
}

pub fn with_meta(title string, action ?string, meta string, app &keys.App) Tooltip {
	if name := action { return for_action(title, &name, app).meta(meta) }
	return new(title).meta(meta)
}

pub fn with_meta_in(title string, action ?string, meta string, focus int, app &keys.App) Tooltip {
	if name := action { return for_action_in(title, &name, focus, app).meta(meta) }
	return new(title).meta(meta)
}

pub fn (tip Tooltip) meta(value string) Tooltip {
	mut result := tip
	result.meta_value = value
	return result
}

pub fn (tip Tooltip) key_binding(binding ?keys.KeyBinding) Tooltip {
	mut result := tip
	result.binding = binding
	return result
}

// The host applies the cursor offset, elevation and typography around the
// column. The optional binding supplies the row's keybinding node contents.
pub struct RenderedTooltip {
pub:
	column ui.Node
	padding_left_rem f32 = 0.5
	padding_top_rem f32 = 0.625
	elevation int = 2
	font string
	font_size f32
	binding ?keys.RenderedBinding
}

pub fn tooltip_container(cx &Context, children []ui.Node, binding ?keys.RenderedBinding) RenderedTooltip {
	// padding to avoid tooltip appearing right below the mouse cursor
	mut column := ui.column()
	column.style.padding_y = ui.rem(0.25)
	column.style.padding_x = ui.rem(0.5)
	column.style.font_ui = true
	column.style.text_color = cx.theme.text
	column.style.background = cx.theme.elevated_surface_background
	column.children = children
	return RenderedTooltip{
		column: column
		font: cx.ui_font.clone()
		font_size: cx.theme.ui_font_size
		binding: binding
	}
}

fn constrained(child ui.Node) ui.Node {
	mut wrapper := ui.node(.div)
	wrapper.style.max_width = ui.rem(18)
	wrapper.children << child
	return wrapper
}

fn muted_label(value &string, size ui.LabelSize) ui.Node {
	mut label := ui.label(value.clone())
	label.label_color = .muted
	label.label_size = size
	return label
}

pub fn (tip &Tooltip) render(mut cx Context) RenderedTooltip {
	mut row := ui.row()
	row.style.gap = ui.rem(1)
	row.children << constrained(tip.title.render_title(mut cx))
	mut rendered := ?keys.RenderedBinding(none)
	if binding := tip.binding {
		row.style.justify = .between
		row.children << ui.node(.keybinding)
		rendered = binding.clone().render(&cx.window, &cx.app)
	}
	mut children := [row]
	if meta := tip.meta_value {
		children << constrained(muted_label(&meta, .small))
	}
	return tooltip_container(&cx, children, rendered)
}

pub struct LinkPreview {
pub:
	link string
}

pub fn new_link_preview(url &string) LinkPreview {
	mut wrapped := []rune{cap: 505}
	mut count := 0
	for ch in url.runes_iterator() {
		if count == 500 {
			wrapped << `…`
			break
		}
		if count > 0 && count % 100 == 0 { wrapped << `\n` }
		wrapped << ch
		count++
	}
	return LinkPreview{link: wrapped.string()}
}

pub fn (preview &LinkPreview) render_link(cx &Context) RenderedTooltip {
	return tooltip_container(cx, [muted_label(&preview.link, .xsmall)], none)
}

pub fn scope() string {
	return 'DataDisplay'
}

pub fn description() string {
	return 'A tooltip that appears when hovering over an element, optionally showing a keybinding or additional metadata.'
}

pub fn preview(cx &Context) ui.Node {
	button := uibutton.new_button('delete-example', 'Delete').render(&uibutton.RenderContext{theme: cx.theme})
	label := button.label.clone()
	mut base := button.base
	base.children << ui.label(label)
	base.tooltip_text = 'This is a tooltip!'
	return ui.example_group('', [ui.single_example('Text only', base)])
}
