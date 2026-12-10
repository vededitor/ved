// SPDX-License-Identifier: GPL-3.0-or-later
module editorplatform

pub fn (mut window Window) set_editor_fonts() ! {
	$if macos {
		mono := $embed_file('@VMODROOT/editorplatform/fonts/lilex/Lilex-Regular.ttf')
		sans := $embed_file('@VMODROOT/editorplatform/fonts/ibm-plex-sans/IBMPlexSans-Regular.ttf')
		italic := $embed_file('@VMODROOT/editorplatform/fonts/ibm-plex-sans/IBMPlexSans-Italic.ttf')
		mono_data := mono.data()
		sans_data := sans.data()
		italic_data := italic.data()
		if C.zp_set_editor_fonts(window.handle, mono_data, mono.len, sans_data, sans.len, italic_data, italic.len) == 0 {
			return error(native_error(window.handle))
		}
		// Markdown's strong text and links use Lilex's other faces.
		bold := $embed_file('@VMODROOT/editorplatform/fonts/lilex/Lilex-Bold.ttf')
		mono_italic := $embed_file('@VMODROOT/editorplatform/fonts/lilex/Lilex-Italic.ttf')
		bold_italic := $embed_file('@VMODROOT/editorplatform/fonts/lilex/Lilex-BoldItalic.ttf')
		bold_data := bold.data()
		mono_italic_data := mono_italic.data()
		bold_italic_data := bold_italic.data()
		if C.zp_set_editor_font_styles(window.handle, bold_data, bold.len, mono_italic_data, mono_italic.len,
			bold_italic_data, bold_italic.len) == 0 {
			return error(native_error(window.handle))
		}
	}
}

pub fn (mut window Window) editor_digit_metrics(font_size f64) !DigitMetrics {
	$if macos {
		mut width := 0.0
		mut advance := 0.0
		mut descent := 0.0
		mut em_width := 0.0
		if C.zp_editor_digit_metrics(window.handle, font_size, &width, &advance, &descent, &em_width) == 0 {
			return error(native_error(window.handle))
		}
		return DigitMetrics{ width: width, advance: advance, descent: descent, em_width: em_width }
	} $else {
		// Lilex's proportions, from its '0' glyph and descender.
		zero := '0'
		advance := window.measure_text(&zero, font_size)!.width
		return DigitMetrics{
			width: advance * 488.0 / 600.0
			advance: advance
			descent: font_size * 0.275
			em_width: advance * 492.0 / 600.0
		}
	}
}

pub fn (mut window Window) draw_ui_italic_text(text &string, x f64, y f64, font_size f64, color Color) ! {
	$if macos {
		if C.zp_draw_ui_italic_text(window.handle, text.str, text.len, x, y, font_size,
			color.r, color.g, color.b, color.a) == 0 {
			return error(native_error(window.handle))
		}
	} $else {
		window.draw_ui_text(text, x, y, font_size, color)!
	}
}

pub fn (window &Window) prefers_dark_appearance() bool {
	$if macos {
		return C.zp_dark_appearance(window.handle) != 0
	} $else {
		return true
	}
}

// overlay_scrollers reports whether the system hides idle scroll bars. Headless
// windows keep them visible so their frames do not depend on timing.
pub fn (window &Window) overlay_scrollers() bool {
	$if macos {
		return !window.is_headless() && C.zp_overlay_scrollers() != 0
	} $else {
		return false
	}
}

pub fn (mut window Window) set_titlebar_background(color Color) {
	$if macos {
		C.zp_set_titlebar_background(window.handle, color.r, color.g, color.b)
	}
}

pub fn (mut window Window) draw_ui_text(text &string, x f64, y f64, font_size f64, color Color) ! {
	$if macos {
		if C.zp_draw_ui_text(window.handle, text.str, text.len, x, y, font_size,
			color.r, color.g, color.b, color.a) == 0 {
			return error(native_error(window.handle))
		}
	} $else {
		window.draw_text(text, x, y, font_size, color)!
	}
}

pub fn (mut window Window) measure_ui_text(text &string, font_size f64) !Metrics {
	return window.measure_interface_text(text, font_size, false)
}

pub fn (mut window Window) measure_ui_italic_text(text &string, font_size f64) !Metrics {
	return window.measure_interface_text(text, font_size, true)
}

fn (mut window Window) measure_interface_text(text &string, font_size f64, italic bool) !Metrics {
	$if macos {
		mut width := f64(0)
		mut height := f64(0)
		mut ascent := f64(0)
		measured := if italic {
			C.zp_measure_ui_italic_text(window.handle, text.str, text.len, font_size, &width, &height, &ascent)
		} else {
			C.zp_measure_ui_text(window.handle, text.str, text.len, font_size, &width, &height, &ascent)
		}
		if measured == 0 {
			return error(native_error(window.handle))
		}
		return Metrics{ width: width, height: height, ascent: ascent }
	} $else {
		return window.measure_text(text, font_size)
	}
}
