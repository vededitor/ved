// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/ui/src/components/button/toggle_button.rs.
module togglebuttongroup

import modules.ui.buttonlike as ui
import sync.arc

pub struct ToggleButtonPosition implements Copy {
pub:
	leftmost   bool
	rightmost  bool
	topmost    bool
	bottommost bool
}

pub const horizontal_first = ToggleButtonPosition{ leftmost: true, topmost: true, bottommost: true }
pub const horizontal_middle = ToggleButtonPosition{ topmost: true, bottommost: true }
pub const horizontal_last = ToggleButtonPosition{ rightmost: true, topmost: true, bottommost: true }

pub fn (position ToggleButtonPosition) to_rounding() ui.Corners {
	return ui.Corners{ top_left: position.topmost && position.leftmost, top_right: position.topmost && position.rightmost, bottom_right: position.bottommost && position.rightmost, bottom_left: position.bottommost && position.leftmost }
}

pub struct ButtonConfiguration implements Owned {
pub mut:
	label        ?string
	aria_label   ?string
	icon         ?string
	on_click     []ui.Callback
	selected     bool
	tooltip      []arc.Arc[ui.Callback]
	tooltip_text ?string
}

pub interface ButtonBuilder {
	into_configuration() ButtonConfiguration
}

pub struct ToggleButtonSimple implements Owned {
mut:
	label              string
	on_click           []ui.Callback
	selected_value     bool
	tooltip_value      []arc.Arc[ui.Callback]
	tooltip_text_value ?string
}

pub fn new_simple(label string, on_click ui.Callback) ToggleButtonSimple {
	return ToggleButtonSimple{ label: label, on_click: [on_click] }
}

pub fn (button ToggleButtonSimple) selected(selected bool) ToggleButtonSimple {
	mut owned := button
	owned.selected_value = selected
	return owned
}

pub fn (button ToggleButtonSimple) tooltip(tooltip ui.Callback) ToggleButtonSimple {
	mut owned := button
	owned.tooltip_value = [ui.shared_callback(tooltip)]
	return owned
}

pub fn (button ToggleButtonSimple) tooltip_text(text string) ToggleButtonSimple {
	mut owned := button
	owned.tooltip_text_value = text
	return owned
}

pub fn (button ToggleButtonSimple) into_configuration() ButtonConfiguration {
	mut owned := button
	mut tooltips := []arc.Arc[ui.Callback]{}
	for owned.tooltip_value.len > 0 { tooltips << owned.tooltip_value.pop_left() }
	return ButtonConfiguration{ label: owned.label.clone(), on_click: [owned.on_click.pop()], selected: owned.selected_value, tooltip: tooltips, tooltip_text: clone_optional(owned.tooltip_text_value) }
}

pub struct ToggleButtonWithIcon implements Owned {
mut:
	label              string
	icon               string
	icon_only_value    bool
	on_click           []ui.Callback
	selected_value     bool
	tooltip_value      []arc.Arc[ui.Callback]
	tooltip_text_value ?string
}

pub fn new_with_icon(label string, icon string, on_click ui.Callback) ToggleButtonWithIcon {
	return ToggleButtonWithIcon{ label: label, icon: icon, on_click: [on_click] }
}

pub fn icon_only(label string, icon string, on_click ui.Callback) ToggleButtonWithIcon {
	mut result := new_with_icon(label, icon, on_click)
	result.icon_only_value = true
	return result
}

pub fn (button ToggleButtonWithIcon) selected(selected bool) ToggleButtonWithIcon {
	mut owned := button
	owned.selected_value = selected
	return owned
}

pub fn (button ToggleButtonWithIcon) tooltip(tooltip ui.Callback) ToggleButtonWithIcon {
	mut owned := button
	owned.tooltip_value = [ui.shared_callback(tooltip)]
	return owned
}

pub fn (button ToggleButtonWithIcon) tooltip_text(text string) ToggleButtonWithIcon {
	mut owned := button
	owned.tooltip_text_value = text
	return owned
}

pub fn (button ToggleButtonWithIcon) into_configuration() ButtonConfiguration {
	mut owned := button
	mut label := ?string(none)
	mut aria_label := ?string(none)
	if owned.icon_only_value {
		aria_label = owned.label.clone()
	} else {
		label = owned.label.clone()
	}
	mut tooltips := []arc.Arc[ui.Callback]{}
	for owned.tooltip_value.len > 0 { tooltips << owned.tooltip_value.pop_left() }
	return ButtonConfiguration{ label: label, aria_label: aria_label, icon: owned.icon.clone(), on_click: [owned.on_click.pop()], selected: owned.selected_value, tooltip: tooltips, tooltip_text: clone_optional(owned.tooltip_text_value) }
}

fn clone_optional(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}
