// SPDX-License-Identifier: GPL-3.0-or-later
module buttonlike

pub fn (button ButtonLike) height(height Length) ButtonLike {mut owned:=button;owned.height_value=height;return owned}
pub fn (button ButtonLike) rounding(rounding ?Corners) ButtonLike {mut owned:=button;owned.rounding_value=rounding;return owned}
pub fn (button ButtonLike) aria_label(label string) ButtonLike {mut owned:=button;owned.aria_label_value=label;return owned}
pub fn (button ButtonLike) aria_keyshortcuts(shortcut string) ButtonLike {mut owned:=button;owned.aria_keyshortcuts_value=shortcut;return owned}
pub fn (button ButtonLike) aria_description(description string) ButtonLike {mut owned:=button;owned.aria_description_value=description;return owned}
pub fn (button ButtonLike) aria_value(value string) ButtonLike {mut owned:=button;owned.aria_value_value=value;return owned}
pub fn (button ButtonLike) aria_role(role Role) ButtonLike {mut owned:=button;owned.aria_role_value=role;return owned}
pub fn (button ButtonLike) aria_expanded(expanded bool) ButtonLike {mut owned:=button;owned.aria_expanded_value=expanded;return owned}
pub fn (button ButtonLike) disabled(disabled bool) ButtonLike {mut owned:=button;owned.disabled_value=disabled;return owned}
pub fn (button ButtonLike) selected_style(style ButtonStyle) ButtonLike {mut owned:=button;owned.selected_style_value=style;return owned}
pub fn (button ButtonLike) cursor_style(cursor Cursor) ButtonLike {mut owned:=button;owned.cursor_style_value=cursor;return owned}
pub fn (button ButtonLike) width(width Length) ButtonLike {mut owned:=button;owned.width_value=width;return owned}
pub fn (button ButtonLike) style(style ButtonStyle) ButtonLike {mut owned:=button;owned.style_value=style;return owned}
pub fn (button ButtonLike) size(size ButtonSize) ButtonLike {mut owned:=button;owned.size_value=size;return owned}
pub fn (button ButtonLike) layer(elevation ElevationIndex) ButtonLike {mut owned:=button;owned.layer_value=elevation;return owned}
pub fn (button ButtonLike) tab_index(index i64) ButtonLike {mut owned:=button;owned.tab_index_value=index;return owned}
pub fn (button ButtonLike) on_click(callback Callback) ButtonLike {mut owned:=button;owned.on_click_value=[callback];return owned}
pub fn (button ButtonLike) on_right_click(callback Callback) ButtonLike {mut owned:=button;owned.on_right_click_value=[callback];return owned}
pub fn (button ButtonLike) tooltip(callback Callback) ButtonLike {mut owned:=button;owned.tooltip_value=[callback];return owned}
pub fn (button ButtonLike) hoverable_tooltip(callback Callback) ButtonLike {mut owned:=button;owned.hoverable_tooltip_value=[callback];return owned}
