// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/ui_input/src/input_field.rs.
module uiinput

import modules.ui.buttonlike as ui
import sync.arc
import unicode

// The host owns the editor factory and resolves callbacks against live fields.
pub interface Host {
mut:
	single_line_editor() arc.Arc[ui.NativeLease]
	set_placeholder(id u64, placeholder &string)
	editor_text(id u64) string
	clear_editor(id u64)
	set_editor_text(id u64, text &string)
	mask_editor(id u64, masked bool)
	editor_focus(id u64) arc.Arc[ui.NativeLease]
	contains_focused(focus u64) bool
	render_editor(id u64) ui.Node
	bind_click(handler ToggleMasked) ui.Callback
	notify(id u64)
}

pub struct InputFieldStyle implements Copy {
pub:
	text_color ui.Hsla
	background_color ui.Hsla
	border_color ui.Hsla
}

pub struct InputField implements Owned {
	placeholder string
	owner arc.Arc[ui.NativeLease] @[required]
mut:
	label_value ?string
	size ui.LabelSize = .small
	icon ?string
	index ?i64
	stop bool = true
	mask ?bool
	validation ?string
}

pub fn new(placeholder string, mut host Host) InputField {
	owner := host.single_line_editor()
	host.set_placeholder(owner.get().id, &placeholder)
	return from_editor(placeholder, owner)
}

// The supplied editor must already have its placeholder configured.
pub fn from_editor(placeholder string, owner arc.Arc[ui.NativeLease]) InputField {
	return InputField{placeholder: placeholder, owner: owner}
}

pub fn (field &'a InputField) editor['a]() &'a arc.Arc[ui.NativeLease] {
	return &field.owner
}

pub fn (field &InputField) focus_handle(mut host Host) arc.Arc[ui.NativeLease] {
	return host.editor_focus(field.owner.get().id)
}

pub fn (field InputField) start_icon(icon string) InputField {
	mut owned := field
	owned.icon = icon
	return owned
}

pub fn (field InputField) label(label string) InputField {
	mut owned := field
	owned.label_value = label
	return owned
}

pub fn (field InputField) label_size(size ui.LabelSize) InputField {
	mut owned := field
	owned.size = size
	return owned
}

pub fn (field InputField) tab_index(index i64) InputField {
	mut owned := field
	owned.index = index
	return owned
}

pub fn (field InputField) tab_stop(stop bool) InputField {
	mut owned := field
	owned.stop = stop
	return owned
}

pub fn (field InputField) masked(masked bool) InputField {
	mut owned := field
	owned.mask = masked
	return owned
}

pub fn (mut field InputField) set_error(message ?string, mut host Host) {
	field.validation = message
	host.notify(field.owner.get().id)
}

pub fn (field &InputField) text(mut host Host) string {
	return host.editor_text(field.owner.get().id)
}

pub fn (field &InputField) is_empty(mut host Host) bool {
	value := field.text(mut host)
	for ch in value.runes() {
		if !unicode.is_space(ch) { return false }
	}
	return true
}

pub fn (field &InputField) clear(mut host Host) {
	host.clear_editor(field.owner.get().id)
}

pub fn (field &InputField) set_text(value string, mut host Host) {
	host.set_editor_text(field.owner.get().id, &value)
}

// A direct editor update leaves the optional visibility control unchanged.
pub fn (field &InputField) set_masked(masked bool, mut host Host) {
	host.mask_editor(field.owner.get().id, masked)
}

pub struct ToggleMasked implements Copy {
pub:
	editor_id u64
}

pub fn (action ToggleMasked) invoke(mut field InputField, mut host Host) {
	if action.editor_id != field.owner.get().id { return }
	current := field.mask or { return }
	field.mask = !current
	field.set_masked(!current, mut host)
	host.notify(field.owner.get().id)
}

pub fn (field &InputField) render(theme &ui.Theme, mut host Host) ui.Node {
	if masked := field.mask { field.set_masked(masked, mut host) }
	focus := field.focus_handle(mut host)
	focused := host.contains_focused(focus.get().id)
	style := InputFieldStyle{
		text_color: theme.text
		background_color: theme.editor_background
		border_color: if field.validation != none { theme.error_border }
			else if focused { theme.border_focused } else { theme.border_variant }
	}
	mut children := []ui.Node{}
	if label := field.label_value {
		children << ui.Node{kind: .label, text: label.clone(), label_size: field.size}
	}
	mut row := ui.Node{
		focus_handles: [focus]
		accessibility: ui.Accessibility{tab_index: field.index, tab_stop: field.stop}
		style: ui.NodeStyle{
			direction: .row
			align: .center
			min_width: ui.px(192)
			min_height: ui.rem(2)
			width: ui.relative(1)
			padding_x: ui.rem(0.5)
			padding_y: ui.rem(0.375)
			flex_grow: 1
			text_color: style.text_color
			rounding: .medium
			background: style.background_color
			border_width: 1
			border_color: style.border_color
		}
	}
	if icon := field.icon {
		row.style.gap = ui.rem(0.25)
		row.children << ui.Node{kind: .icon, text: icon.clone(), icon_size: .small, label_color: .muted}
	}
	id := field.owner.get().id
	row.children << host.render_editor(id)
	if masked := field.mask {
		row.children << ui.Node{
			kind: .icon_button
			ids: [ui.element_id('toggle-masked')]
			text: if masked { 'Eye' } else { 'EyeOff' }
			icon_size: .small
			label_color: .muted
			tooltip_text: if masked { 'Show' } else { 'Hide' }
			listeners: [ui.Listener{kind: .click, callbacks: [host.bind_click(ToggleMasked{editor_id: id})]}]
		}
	}
	children << row
	if message := field.validation {
		children << ui.Node{kind: .label, text: message.clone(), label_size: .small, label_color: .error}
	}
	return ui.Node{
		ids: [ui.element_id(field.placeholder.clone())]
		style: ui.NodeStyle{direction: .column, width: ui.relative(1), gap: ui.rem(0.25)}
		children: children
	}
}

pub fn scope() string { return 'Input' }

pub fn description() string {
	return 'A single-line text field used for search inputs, form fields, and similar inputs, supporting labels, placeholders, leading icons, and masked content.'
}

pub fn preview(theme &ui.Theme, mut host Host) ui.Node {
	small := new('placeholder', mut host).label('Small Label')
	regular := new('placeholder', mut host).label('Regular Label').label_size(.default_)
	return ui.Node{
		style: ui.NodeStyle{direction: .column, gap: ui.rem(1.5)}
		children: [ui.example_group('', [
			ui.single_example('Small Label (Default)', small.render(theme, mut host)),
			ui.single_example('Regular Label', regular.render(theme, mut host)),
		])]
	}
}
