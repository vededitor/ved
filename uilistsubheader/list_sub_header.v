// Zed crates/ui/src/components/list/list_sub_header.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module uilistsubheader

import ui

pub struct ListSubHeader {
	label string
mut:
	start_slot ?string
	end_slot ?ui.Element
	inset bool
	selected bool
}

pub fn new(label string) ListSubHeader {
	return ListSubHeader{label: label}
}

pub fn (mut header ListSubHeader) left_icon(icon ?string) { header.start_slot = icon }
pub fn (mut header ListSubHeader) end_slot(element ui.Element) { header.end_slot = element }
pub fn (mut header ListSubHeader) inset(inset bool) { header.inset = inset }
pub fn (mut header ListSubHeader) toggle_state(selected bool) { header.selected = selected }

pub struct Style {
pub:
	muted u32
	selected_background u32
	base02 f64 = 2
	base04 f64 = 4
	rem f64 = 16
}

// The sibling icon catalog supplies V UI elements with the theme tint.
pub interface IconHost {
	icon(name &string, frame ui.Rect, color u32) ui.Element
}

pub fn (header ListSubHeader) render(frame ui.Rect, style Style, host &IconHost) ui.Element {
	height := 1.25 * style.rem
	inset := if header.inset { style.rem / 2 } else { 0.0 }
	width := frame.width - 2 * style.base02
	mut children := []ui.Element{}
	mut left := inset
	if icon := header.start_slot {
		children << host.icon(&icon, ui.rect(left, 0, 12, height), style.muted)
		left += 12 + style.rem / 4
	}
	mut end_width := 0.0
	if item := header.end_slot {
		end_width = item.frame.width + style.rem / 4
		children << ui.view('', ui.rect(width - inset - item.frame.width, 0, item.frame.width, height),
			ui.BoxStyle{transparent: true}, [item])
	}
	children << ui.label('', header.label, ui.rect(left, 0, width - left - inset - end_width, height),
		ui.TextStyle{size: 12, color: style.muted})
	return ui.view('', frame, ui.BoxStyle{transparent: true}, [
		ui.view('', ui.rect(style.base02, 0, width, height),
			ui.BoxStyle{bg: style.selected_background, transparent: !header.selected}, children),
	])
}

pub fn scope() string { return 'DataDisplay' }
pub fn description() string {
	return 'A sub-header component for organizing list content into subsections with optional icons and end slots.'
}

pub fn preview(frame ui.Rect, style Style, host &IconHost) ui.Element {
	simple := new('Subsection')
	mut icon := new('Documents')
	icon.left_icon('file')
	mut recent := new('Recent')
	recent.end_slot(ui.label('', '3', ui.rect(0, 0, 20, 20), ui.TextStyle{color: style.muted}))
	mut selected := new('Selected')
	selected.toggle_state(true)
	mut inset := new('Inset Sub-header')
	inset.inset(true)
	width := frame.width
	return ui.view('list-sub-header-preview', frame, ui.BoxStyle{transparent: true}, [
		ui.label('', 'Basic Sub-headers', ui.rect(0, 0, width, 24), ui.TextStyle{}),
		ui.label('', 'Simple', ui.rect(0, 24, width, 20), ui.TextStyle{}),
		simple.render(ui.rect(0, 44, width, 24), style, host),
		ui.label('', 'With Icon', ui.rect(0, 68, width, 20), ui.TextStyle{}),
		icon.render(ui.rect(0, 88, width, 24), style, host),
		ui.label('', 'With End Slot', ui.rect(0, 112, width, 20), ui.TextStyle{}),
		recent.render(ui.rect(0, 132, width, 24), style, host),
		ui.label('', 'States', ui.rect(0, 176, width, 24), ui.TextStyle{}),
		ui.label('', 'Selected', ui.rect(0, 200, width, 20), ui.TextStyle{}),
		selected.render(ui.rect(0, 220, width, 24), style, host),
		ui.label('', 'Inset', ui.rect(0, 244, width, 20), ui.TextStyle{}),
		inset.render(ui.rect(0, 264, width, 24), style, host),
	])
}
