// SPDX-License-Identifier: GPL-3.0-or-later
module editorplatform

fn C.zp_draw_icon(voidptr, &char, &u8, int, f64, f64, f64, f64, f64, f64, f64) int

// Interface icons from Zed 1.31.0's assets/icons.
pub enum UiIcon {
	chevron_down
}

// Draw `icon` tinted with `color` in a `size`-point square at (x, y).
pub fn (mut window Window) draw_ui_icon(icon UiIcon, x f64, y f64, size f64, color Color) ! {
	name, asset := match icon {
		.chevron_down { 'icons/chevron_down.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/chevron_down.svg') }
	}
	data := asset.data()
	if C.zp_draw_icon(window.handle, name.str, data, asset.len, x, y, size, color.r, color.g, color.b, color.a) == 0 {
		return error(native_error(window.handle))
	}
}
