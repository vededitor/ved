// SPDX-License-Identifier: GPL-3.0-or-later
module editorplatform

fn C.zp_draw_icon(voidptr, &char, &u8, int, f64, f64, f64, f64, f64, f64, f64) int
fn C.zp_fill_ellipse(voidptr, f64, f64, f64, f64, f64, f64, f64, f64) int

// Fill the ellipse inscribed in `rect`.
pub fn (mut window Window) fill_ellipse(rect Rect, color Color) ! {
	if C.zp_fill_ellipse(window.handle, rect.x, rect.y, rect.width, rect.height, color.r, color.g, color.b, color.a) == 0 {
		return error(native_error(window.handle))
	}
}

// Interface icons from Zed 1.31.0's assets/icons.
pub enum UiIcon {
	arrow_left
	arrow_right
	chevron_down
	close
	cursor_i_beam
	eye
	filter
	magnifying_glass
	maximize
	minimize
	plus
	split
	zed_assistant
}

// Draw `icon` tinted with `color` in a `size`-point square at (x, y).
pub fn (mut window Window) draw_ui_icon(icon UiIcon, x f64, y f64, size f64, color Color) ! {
	name, asset := match icon {
		.arrow_left { 'icons/arrow_left.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/arrow_left.svg') }
		.arrow_right { 'icons/arrow_right.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/arrow_right.svg') }
		.chevron_down { 'icons/chevron_down.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/chevron_down.svg') }
		.close { 'icons/close.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/close.svg') }
		.cursor_i_beam { 'icons/cursor_i_beam.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/cursor_i_beam.svg') }
		.eye { 'icons/eye.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/eye.svg') }
		.filter { 'icons/filter.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/filter.svg') }
		.magnifying_glass { 'icons/magnifying_glass.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/magnifying_glass.svg') }
		.maximize { 'icons/maximize.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/maximize.svg') }
		.minimize { 'icons/minimize.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/minimize.svg') }
		.plus { 'icons/plus.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/plus.svg') }
		.split { 'icons/split.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/split.svg') }
		.zed_assistant { 'icons/zed_assistant.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/zed_assistant.svg') }
	}
	data := asset.data()
	if C.zp_draw_icon(window.handle, name.str, data, asset.len, x, y, size, color.r, color.g, color.b, color.a) == 0 {
		return error(native_error(window.handle))
	}
}
