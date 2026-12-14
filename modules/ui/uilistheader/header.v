// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/ui/src/components/list/list_header.rs at 1ee5d079.
module uilistheader

import sync.arc

pub enum Density { comfortable compact default_density }
pub enum DockSide { left right }
pub enum IconButtonShape { square rounded pill }
pub struct ClickEvent { pub: button int x f32 y f32 }

pub interface Ui2Host {
mut:
	action(captures &[]string, event &ClickEvent)
}
pub struct MissingUi2Host {}
pub fn (_ &MissingUi2Host) action(_ &[]string, _ &ClickEvent) {
	panic('UI2 list-header action host is not connected')
}
pub struct ToggleCallback {
pub:
	captures []string
	invoke fn (&[]string, &ClickEvent, mut Ui2Host) @[required]
}

// This owned drawing tree is consumed by the UI2 host. Geometry remains in rems
// and semantic colors, so the host applies the current theme and DPI scale.
pub struct Element {
pub:
	kind string
	id string
	text string
	color string
	group string
	visible_on_hover string
	width_full bool
	relative bool
	absolute bool
	right_zero bool
	flex bool
	flex_one bool
	items_center bool
	justify_between bool
	height ?f32
	padding_x f32
	gap f32
	border f32
	border_left f32
	border_right f32
	border_color string
	background string
	open ?bool
	disclosure_shape ?IconButtonShape
	on_click ?arc.Arc[ToggleCallback]
	children []Element
}

pub struct Settings { pub: density Density base04_rems f32 = 0.25 }

pub struct ListHeader {
	label string
mut:
	start_content ?Element
	end_content ?Element
	end_hover_content ?Element
	toggled ?bool
	shape ?IconButtonShape
	toggle_callback ?arc.Arc[ToggleCallback]
	inset_enabled bool
	selected bool
	explicit_height ?f32
	focus ?bool
	dock_side ?DockSide
}

pub fn new(label string) ListHeader { return ListHeader{label: label} }
pub fn (header ListHeader) height(height f32) ListHeader { mut result := header; result.explicit_height = height; return result }
pub fn (header ListHeader) toggle(toggle ?bool) ListHeader { mut result := header; result.toggled = toggle; return result }
pub fn (header ListHeader) disclosure_shape(shape IconButtonShape) ListHeader { mut result := header; result.shape = shape; return result }
pub fn (header ListHeader) on_toggle(callback ToggleCallback) ListHeader { mut result := header; result.toggle_callback = arc.new(callback); return result }
pub fn (header ListHeader) start_slot(slot ?Element) ListHeader { mut result := header; result.start_content = slot; return result }
pub fn (header ListHeader) end_slot(slot ?Element) ListHeader { mut result := header; result.end_content = slot; return result }
pub fn (header ListHeader) end_hover_slot(slot ?Element) ListHeader { mut result := header; result.end_hover_content = slot; return result }
pub fn (header ListHeader) inset(inset bool) ListHeader { mut result := header; result.inset_enabled = inset; return result }
pub fn (header ListHeader) focused(focused bool) ListHeader { mut result := header; result.focus = focused; return result }
pub fn (header ListHeader) dock(dock ?DockSide) ListHeader { mut result := header; result.dock_side = dock; return result }
pub fn (header ListHeader) toggle_state(selected bool) ListHeader { mut result := header; result.selected = selected; return result }

pub fn (header ListHeader) render(settings &Settings) Element {
	mut left_children := []Element{}
	if is_open := header.toggled {
		mut callback := ?arc.Arc[ToggleCallback](none)
		if action := header.toggle_callback { callback = action.clone() }
		left_children << Element{kind: 'disclosure', id: 'toggle', open: is_open,
			disclosure_shape: header.shape, on_click: callback}
	}
	mut label_children := []Element{}
	if slot := header.start_content { label_children << slot }
	label_children << Element{kind: 'label', text: header.label.clone(), color: 'muted'}
	mut label_callback := ?arc.Arc[ToggleCallback](none)
	if action := header.toggle_callback { label_callback = action.clone() }
	left_children << Element{kind: 'div', id: 'label_container', flex: true,
		gap: settings.base04_rems, items_center: true, children: label_children,
		on_click: label_callback}
	mut right_children := []Element{}
	if slot := header.end_content { right_children << slot }
	mut content := [Element{kind: 'h_flex', flex: true, gap: settings.base04_rems,
		children: left_children}, Element{kind: 'h_flex', flex: true, children: right_children}]
	if slot := header.end_hover_content {
		content << Element{kind: 'div', absolute: true, right_zero: true,
			visible_on_hover: 'list_header', children: [slot]}
	}
	mut border := f32(0)
	mut border_left := f32(0)
	mut border_right := f32(0)
	mut border_color := ''.to_owned()
	if focused := header.focus {
		border = 1
		if dock := header.dock_side {
			if dock == .left { border_left = 2 } else { border_right = 2 }
		}
		if focused { border_color = 'border_focused'.to_owned() }
	}
	height := header.explicit_height or { if settings.density == .comfortable { f32(1.25) } else { f32(1.75) } }
	return Element{kind: 'h_flex', id: header.label.clone(), width_full: true,
		relative: true, group: 'list_header', flex: true,
		children: [Element{kind: 'div', height: height,
			padding_x: if header.inset_enabled { f32(0.5) } else { f32(0) },
			background: if header.selected { 'ghost_element_selected' } else { '' },
			border: border, border_left: border_left, border_right: border_right,
			border_color: border_color, flex: true, flex_one: true, items_center: true,
			justify_between: true, width_full: true, gap: settings.base04_rems, children: content}]}
}

pub fn (element &Element) click(event &ClickEvent, mut host Ui2Host) {
	if callback := element.on_click { callback.get().invoke(&callback.get().captures, event, mut host) }
}
pub fn scope() string { return 'DataDisplay'.to_owned() }
pub fn description() string { return 'A header component for lists with support for icons, actions, and collapsible sections.'.to_owned() }

fn example(title string, content Element) Element {
	return Element{kind: 'single_example', text: title, children: [content]}
}
pub fn preview(settings &Settings) Element {
	return Element{kind: 'v_flex', gap: 1.5, children: [
		Element{kind: 'example_group', text: 'Basic Headers', children: [
			example('Simple', new('Section Header').render(settings)),
			example('With Icon', new('Files').start_slot(Element{kind: 'icon', text: 'File'}).render(settings)),
			example('With End Slot', new('Recent').end_slot(Element{kind: 'label', text: '5', color: 'muted'}).render(settings))]},
		Element{kind: 'example_group', text: 'Collapsible Headers', children: [
			example('Expanded', new('Expanded Section').toggle(true).render(settings)),
			example('Collapsed', new('Collapsed Section').toggle(false).render(settings))]},
		Element{kind: 'example_group', text: 'States', children: [
			example('Selected', new('Selected Header').toggle_state(true).render(settings)),
			example('Inset', new('Inset Header').inset(true).render(settings))]}]}
}
