// Zed crates/ui/src/components/disclosure.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module uidisclosure

import sync.arc
import ui

pub enum IconButtonShape {
	square
	rounded
	pill
}

pub struct ClickEvent {
pub:
	x f32
	y f32
	button int
}

// V UI's event dispatcher supplies the app context and hover state.
pub interface DisclosureHost {
mut:
	hovered(group &string) bool
	action(id &string, event &ClickEvent)
	tooltip(id &string) string
}

pub struct ToggleHandler {
pub:
	action_id string
	invoke fn (&string, &ClickEvent, mut DisclosureHost) @[required]
}

pub struct Disclosure {
	id string
	is_open bool
mut:
	selected bool
	disabled bool
	closed_icon string = '›'
	opened_icon string = '⌄'
	shape ?IconButtonShape
	visible_on_hover ?string
	tooltip_id ?string
	on_toggle_expanded ?arc.Arc[ToggleHandler]
}

pub fn new(id string, is_open bool) Disclosure {
	return Disclosure{id: id, is_open: is_open}
}

pub fn (mut disclosure Disclosure) tooltip(id string) {
	disclosure.tooltip_id = id
}

pub fn (mut disclosure Disclosure) on_toggle_expanded(handler ?arc.Arc[ToggleHandler]) {
	disclosure.on_toggle_expanded = handler
}

pub fn (mut disclosure Disclosure) opened_icon(icon string) { disclosure.opened_icon = icon }
pub fn (mut disclosure Disclosure) closed_icon(icon string) { disclosure.closed_icon = icon }
pub fn (mut disclosure Disclosure) disabled(disabled bool) { disclosure.disabled = disabled }

// Sets the shape of the underlying IconButton.
pub fn (mut disclosure Disclosure) shape(shape IconButtonShape) { disclosure.shape = shape }

// Alias for on_toggle_expanded.
pub fn (mut disclosure Disclosure) on_click(handler ToggleHandler) {
	disclosure.on_toggle_expanded = arc.new(handler)
}

pub fn (mut disclosure Disclosure) toggle_state(selected bool) { disclosure.selected = selected }

pub fn (mut disclosure Disclosure) visible_on_hover(group_name string) {
	disclosure.visible_on_hover = group_name
}

pub struct Theme {
pub:
	muted_color u32
	selected_background u32
	hover_background u32
}

pub fn (disclosure &Disclosure) render(frame ui.Rect, theme Theme, mut host DisclosureHost) ui.Element {
	mut visible := true
	if group := disclosure.visible_on_hover {
		visible = host.hovered(&group)
	}
	mut tooltip := ''
	if id := disclosure.tooltip_id {
		tooltip = host.tooltip(&id)
	}
	radius := match disclosure.shape or { IconButtonShape.rounded } {
		.square { 0.0 }
		.rounded { 4.0 }
		.pill { frame.height / 2 }
	}
	icon := if disclosure.is_open { disclosure.opened_icon.clone() } else { disclosure.closed_icon.clone() }
	return ui.Element{
		kind: .button
		id: disclosure.id.clone()
		action_id: disclosure.id.clone()
		frame: frame
		text: icon
		box: ui.BoxStyle{
			bg: theme.selected_background
			transparent: !disclosure.selected
			radius: radius
		}
		text_style: ui.TextStyle{color: theme.muted_color, size: 12, align: .center}
		enabled: !disclosure.disabled
		hidden: !visible
		tooltip: tooltip
		accessibility_role: 'button'
		accessibility_label: if disclosure.is_open { 'Collapse' } else { 'Expand' }
		accessibility_value: if disclosure.is_open { 'expanded' } else { 'collapsed' }
	}
}

pub fn (disclosure &Disclosure) dispatch(event &ClickEvent, mut host DisclosureHost) {
	if disclosure.disabled { return }
	if callback := disclosure.on_toggle_expanded {
		handler := callback.get()
		handler.invoke(&handler.action_id, event, mut host)
	}
}

pub fn scope() string { return 'Input' }
pub fn description() string {
	return 'An interactive element used to show or hide content, typically used in expandable sections or tree-like structures.'
}

pub fn preview(frame ui.Rect, theme Theme, mut host DisclosureHost) ui.Element {
	closed := new('closed', false)
	opened := new('open', true)
	interactive := new('interactive', false)
	return ui.view('disclosure-preview', frame, ui.BoxStyle{transparent: true}, [
		ui.label('', 'Disclosure States', ui.rect(0, 0, 160, 24), ui.TextStyle{}),
		ui.label('', 'Closed', ui.rect(0, 28, 100, 24), ui.TextStyle{}),
		closed.render(ui.rect(104, 28, 24, 24), theme, mut host),
		ui.label('', 'Open', ui.rect(0, 56, 100, 24), ui.TextStyle{}),
		opened.render(ui.rect(104, 56, 24, 24), theme, mut host),
		ui.label('', 'Interactive Example', ui.rect(0, 104, 160, 24), ui.TextStyle{}),
		ui.label('', 'Toggleable', ui.rect(0, 132, 160, 24), ui.TextStyle{}),
		interactive.render(ui.rect(0, 160, 24, 24), theme, mut host),
		ui.label('', 'Click to toggle', ui.rect(28, 160, 160, 24), ui.TextStyle{}),
	])
}
