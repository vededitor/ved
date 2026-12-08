// SPDX-License-Identifier: GPL-3.0-or-later
module editorplatform

$if zed_appkit_dylib ? {
	#flag darwin @VMODROOT/build/libzed-appkit.dylib
} $else {
	#flag darwin -fobjc-arc
	#flag darwin -framework AppKit
	#flag darwin -framework CoreText
	#flag darwin -framework CoreGraphics
	#flag darwin -framework ImageIO
	#flag darwin @VMODROOT/editorplatform/native_macos.m
}
#include "@VMODROOT/editorplatform/native_macos.h"

fn C.zp_set_editor_fonts(voidptr, &u8, int, &u8, int) int
fn C.zp_dark_appearance(voidptr) int
fn C.zp_set_titlebar_background(voidptr, f64, f64, f64)
fn C.zp_draw_ui_text(voidptr, &char, int, f64, f64, f64, f64, f64, f64, f64) int
fn C.zp_measure_ui_text(voidptr, &char, int, f64, &f64, &f64, &f64) int
