// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform

// Zed's icon buttons (ButtonLike, ButtonSize::Default) are 22-point squares
// around their icons with small rounded corners. Hovering an enabled button
// fills it with ghost_element.hover, which One shares with project row hover.
const icon_button_size = 22.0
const icon_button_radius = 2.0

fn (editor &Editor) pointer_in_icon_button(x f64, y f64, size f64) bool {
	inset := (icon_button_size - size) / 2
	left := x - inset
	top := y - inset
	return editor.pointer_x >= left && editor.pointer_x < left + icon_button_size && editor.pointer_y >= top
		&& editor.pointer_y < top + icon_button_size
}

fn (mut editor Editor) draw_icon_button(icon editorplatform.UiIcon, x f64, y f64, size f64, color editorplatform.Color, enabled bool) ! {
	if enabled {
		editor.draw_icon_button_hover(x, y, size)!
	}
	editor.window.draw_ui_icon(icon, x, y, size, color)!
}

// draw_icon_button_hover fills the hover square of the button whose icon
// slot is size points wide at x, y.
fn (mut editor Editor) draw_icon_button_hover(x f64, y f64, size f64) ! {
	if editor.pointer_in_icon_button(x, y, size) {
		inset := (icon_button_size - size) / 2
		starts := [x - inset]
		ends := [x - inset + icon_button_size]
		editor.window.fill_selection(y - inset, icon_button_size, icon_button_radius, &starts, &ends,
			editor.theme.project_hover)!
	}
}
