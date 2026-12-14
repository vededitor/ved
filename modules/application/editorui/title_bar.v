// SPDX-License-Identifier: GPL-3.0-or-later
// Zed 1.31.0 draws its own title bar (crates/title_bar) under the macOS window
// controls. The workspace below it keeps its own coordinates.
module editorui

import modules.platform.native.editorplatform
import os

// The bar is 34 points with a 1-point border, measured from Zed at 1000×700.
const title_bar_height = 34.0
const title_bar_band = 35
// The project name starts after the macOS window controls.
const title_project_x = 82.0
const title_label_size = 12.0
const title_label_top = 8.5

fn (mut editor Editor) draw_title_bar() ! {
	width := f64(editor.width)
	background := if editor.focused { editor.theme.title_background } else { editor.theme.inactive_title }
	editor.window.fill_rect(editorplatform.Rect{ width: width, height: title_bar_height }, background)!
	editor.window.fill_rect(editorplatform.Rect{ y: title_bar_height, width: width, height: 1 }, editor.theme.border)!
	if editor.project.tree.root.len > 0 {
		name := os.file_name(editor.project.tree.root)
		defer { drop_owned(name) }
		editor.window.draw_ui_text(&name, title_project_x, title_label_top, title_label_size, editor.theme.foreground)!
	}
	// Zed shows a Sign In button by default (title_bar.show_sign_in).
	sign_in := 'Sign In'
	editor.window.draw_ui_text(&sign_in, width - 72, title_label_top, title_label_size, editor.theme.foreground)!
	$if macos {
		editor.window.draw_ui_icon(.chevron_down, width - 22, 10, 14, editor.theme.foreground)!
	}
}

// A press in the title bar moves the window; a double click zooms it.
fn (mut editor Editor) press_title_bar(event &editorplatform.Event) {
	if event.button != 1 { return }
	if event.click_count == 2 {
		editor.window.toggle_maximize_window()
	} else {
		editor.window.start_window_drag()
	}
}
