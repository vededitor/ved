// SPDX-License-Identifier: GPL-3.0-or-later
module editorplatform

fn C.zp_draw_icon(voidptr, &char, &u8, int, f64, f64, f64, f64, f64, f64, f64) int
fn C.zp_fill_ellipse(voidptr, f64, f64, f64, f64, f64, f64, f64, f64) int
fn C.zp_fill_selection(voidptr, f64, f64, f64, int, &f64, &f64, f64, f64, f64, f64) int
fn C.zp_stroke_rounded_rect(voidptr, f64, f64, f64, f64, f64, f64, f64, f64, f64) int
fn C.zp_draw_modal_surface(voidptr, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, int) int
fn C.zp_draw_header_surface(voidptr, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, int) int
fn C.zp_draw_elevated_surface(voidptr, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64, f64) int

// Draw Zed's elevated surface with its shadows, fill and border. Dark themes
// use a stronger near shadow.
pub fn (mut window Window) draw_elevated_surface(rect Rect, radius f64, background Color, border Color, dark bool) ! {
	near := if dark { 0.06 } else { 0.03 }
	if C.zp_draw_elevated_surface(window.handle, rect.x, rect.y, rect.width, rect.height, radius, background.r,
		background.g, background.b, background.a, border.r, border.g, border.b, border.a, near) == 0 {
		return error(native_error(window.handle))
	}
}

// Draw Zed's buffer header box, with its shadow while it is sticky.
pub fn (mut window Window) draw_header_surface(rect Rect, radius f64, background Color, border Color, sticky bool) ! {
	if C.zp_draw_header_surface(window.handle, rect.x, rect.y, rect.width, rect.height, radius, background.r,
		background.g, background.b, background.a, border.r, border.g, border.b, border.a, if sticky { 1 } else { 0 }) == 0 {
		return error(native_error(window.handle))
	}
}

// Fill consecutive rows of a selection, from `starts[i]` to `ends[i]`, as one
// shape with rounded corners like Zed's.
pub fn (mut window Window) fill_selection(start_y f64, line_height f64, radius f64, starts &[]f64, ends &[]f64, color Color) ! {
	count := if starts.len < ends.len { starts.len } else { ends.len }
	if count == 0 { return }
	if C.zp_fill_selection(window.handle, start_y, line_height, radius, count, &f64(starts.data), &f64(ends.data),
		color.r, color.g, color.b, color.a) == 0 {
		return error(native_error(window.handle))
	}
}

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
	arrow_up
	arrow_down
	backspace
	check
	chevron_down
	chevron_right
	close
	cursor_i_beam
	debug
	delete_forward
	eye
	file_tree
	filter
	git_branch
	list_tree
	magnifying_glass
	maximize
	minimize
	play_outlined
	plus
	split
	terminal_alt
	threads_sidebar_left_closed
	user_group
	zed_assistant
	zed_predict
	zed_predict_disabled
	// Zed's buffer search bar.
	case_sensitive
	chevron_left
	quote
	regex
	replace
	select_all
	whole_word
	replace_next
	replace_all
	// Zed's macOS keybinding modifiers and the return key.
	command
	shift
	option
	control
	return_key
	escape
	// Zed's file finder.
	file_ignored
	file_multiple
	history_rerun
	// Zed's project search.
	chevron_down_up
	expand_up
	expand_down
	expand_vertical
	folder_search
	chevron_up_down
}

// Draw `icon` tinted with `color` in a `size`-point square at (x, y).
pub fn (mut window Window) draw_ui_icon(icon UiIcon, x f64, y f64, size f64, color Color) ! {
	name, asset := match icon {
		.arrow_left { 'icons/arrow_left.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/arrow_left.svg') }
		.arrow_right { 'icons/arrow_right.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/arrow_right.svg') }
		.arrow_up { 'icons/arrow_up.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/arrow_up.svg') }
		.arrow_down { 'icons/arrow_down.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/arrow_down.svg') }
		.backspace { 'icons/backspace.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/backspace.svg') }
		.delete_forward { 'icons/delete.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/delete.svg') }
		.check { 'icons/check.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/check.svg') }
		.chevron_down { 'icons/chevron_down.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/chevron_down.svg') }
		.chevron_right { 'icons/chevron_right.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/chevron_right.svg') }
		.close { 'icons/close.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/close.svg') }
		.cursor_i_beam { 'icons/cursor_i_beam.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/cursor_i_beam.svg') }
		.debug { 'icons/debug.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/debug.svg') }
		.eye { 'icons/eye.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/eye.svg') }
		.file_tree { 'icons/file_tree.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/file_tree.svg') }
		.filter { 'icons/filter.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/filter.svg') }
		.git_branch { 'icons/git_branch.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/git_branch.svg') }
		.list_tree { 'icons/list_tree.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/list_tree.svg') }
		.magnifying_glass { 'icons/magnifying_glass.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/magnifying_glass.svg') }
		.maximize { 'icons/maximize.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/maximize.svg') }
		.minimize { 'icons/minimize.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/minimize.svg') }
		.play_outlined { 'icons/play_outlined.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/play_outlined.svg') }
		.plus { 'icons/plus.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/plus.svg') }
		.split { 'icons/split.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/split.svg') }
		.terminal_alt { 'icons/terminal_alt.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/terminal_alt.svg') }
		.threads_sidebar_left_closed { 'icons/threads_sidebar_left_closed.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/threads_sidebar_left_closed.svg') }
		.user_group { 'icons/user_group.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/user_group.svg') }
		.zed_assistant { 'icons/zed_assistant.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/zed_assistant.svg') }
		.zed_predict { 'icons/zed_predict.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/zed_predict.svg') }
		.zed_predict_disabled { 'icons/zed_predict_disabled.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/zed_predict_disabled.svg') }
		.case_sensitive { 'icons/case_sensitive.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/case_sensitive.svg') }
		.chevron_left { 'icons/chevron_left.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/chevron_left.svg') }
		.quote { 'icons/quote.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/quote.svg') }
		.regex { 'icons/regex.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/regex.svg') }
		.replace { 'icons/replace.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/replace.svg') }
		.select_all { 'icons/select_all.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/select_all.svg') }
		.whole_word { 'icons/whole_word.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/whole_word.svg') }
		.replace_next { 'icons/replace_next.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/replace_next.svg') }
		.replace_all { 'icons/replace_all.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/replace_all.svg') }
		.command { 'icons/command.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/command.svg') }
		.shift { 'icons/shift.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/shift.svg') }
		.option { 'icons/option.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/option.svg') }
		.control { 'icons/control.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/control.svg') }
		.return_key { 'icons/return.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/return.svg') }
		.escape { 'icons/escape.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/escape.svg') }
		.file_ignored { 'icons/file_ignored.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/file_ignored.svg') }
		.file_multiple { 'icons/file_multiple.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/file_multiple.svg') }
		.history_rerun { 'icons/history_rerun.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/history_rerun.svg') }
		.chevron_down_up { 'icons/chevron_down_up.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/chevron_down_up.svg') }
		.expand_up { 'icons/expand_up.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/expand_up.svg') }
		.expand_down { 'icons/expand_down.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/expand_down.svg') }
		.expand_vertical { 'icons/expand_vertical.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/expand_vertical.svg') }
		.folder_search { 'icons/folder_search.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/folder_search.svg') }
		.chevron_up_down { 'icons/chevron_up_down.svg', $embed_file('@VMODROOT/editorplatform/icons/ui/chevron_up_down.svg') }
	}
	data := asset.data()
	if C.zp_draw_icon(window.handle, name.str, data, asset.len, x, y, size, color.r, color.g, color.b, color.a) == 0 {
		return error(native_error(window.handle))
	}
}

// stroke_rounded_rect draws a one-point border inside rect with rounded
// corners, as GPUI draws a quad's border.
pub fn (mut window Window) stroke_rounded_rect(rect Rect, radius f64, color Color) ! {
	if C.zp_stroke_rounded_rect(window.handle, rect.x, rect.y, rect.width, rect.height, radius, color.r, color.g, color.b,
		color.a) == 0 {
		return error(native_error(window.handle))
	}
}

// draw_modal_surface draws Zed's ModalSurface elevation: elevation_2's
// fill and border with four modal shadows.
pub fn (mut window Window) draw_modal_surface(rect Rect, radius f64, background Color, border Color, dark bool) ! {
	if C.zp_draw_modal_surface(window.handle, rect.x, rect.y, rect.width, rect.height, radius, background.r, background.g,
		background.b, background.a, border.r, border.g, border.b, border.a, if dark { 1 } else { 0 }) == 0 {
		return error(native_error(window.handle))
	}
}
