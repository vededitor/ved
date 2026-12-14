// SPDX-License-Identifier: GPL-3.0-or-later
module uitoggle

import modules.ui.buttonlike as ui

pub fn (value Checkbox) disabled(disabled bool) Checkbox {mut owned:=value;owned.disabled_value=disabled;return owned}
pub fn (value Checkbox) placeholder(placeholder bool) Checkbox {mut owned:=value;owned.placeholder_value=placeholder;return owned}
pub fn (value Checkbox) visualization_only(visualization bool) Checkbox {mut owned:=value;owned.visualization=visualization;return owned}
pub fn (value Checkbox) style(style ToggleStyle) Checkbox {mut owned:=value;owned.style_value=style;return owned}
pub fn (value Checkbox) label(label string) Checkbox {mut owned:=value;owned.label_value=label;return owned}
pub fn (value Checkbox) label_size(size ui.LabelSize) Checkbox {mut owned:=value;owned.label_size_value=size;return owned}
pub fn (value Checkbox) label_color(color ui.Color) Checkbox {mut owned:=value;owned.label_color_value=color;return owned}
pub fn (value Switch) color(color SwitchColor) Switch {mut owned:=value;owned.color_value=color;return owned}
pub fn (value Switch) disabled(disabled bool) Switch {mut owned:=value;owned.disabled_value=disabled;return owned}
pub fn (value Switch) label(label string) Switch {mut owned:=value;owned.label_value=label;return owned}
pub fn (value Switch) label_position(position ?SwitchLabelPosition) Switch {mut owned:=value;owned.label_position_value=position;return owned}
pub fn (value Switch) label_size(size ui.LabelSize) Switch {mut owned:=value;owned.label_size_value=size;return owned}
pub fn (value Switch) label_color(color ui.Color) Switch {mut owned:=value;owned.label_color_value=color;return owned}
pub fn (value Switch) full_width(full bool) Switch {mut owned:=value;owned.full_width_value=full;return owned}
pub fn (value Switch) tab_index(index i64) Switch {mut owned:=value;owned.tab_index_value=index;return owned}
pub fn (value Switch) aria_label(label string) Switch {mut owned:=value;owned.aria_label_value=label;return owned}
pub fn (value Switch) aria_description(description string) Switch {mut owned:=value;owned.aria_description_value=description;return owned}
pub fn (value SwitchField) description(description string) SwitchField {mut owned:=value;owned.description_value=description;return owned}
pub fn (value SwitchField) disabled(disabled bool) SwitchField {mut owned:=value;owned.disabled_value=disabled;return owned}
pub fn (value SwitchField) color(color SwitchColor) SwitchField {mut owned:=value;owned.color_value=color;return owned}
pub fn (value SwitchField) tab_index(index i64) SwitchField {mut owned:=value;owned.tab_index_value=index;return owned}
