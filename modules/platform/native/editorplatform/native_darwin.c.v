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
	#flag darwin @VMODROOT/modules/platform/native/editorplatform/native_macos.m
}
#include "@VMODROOT/modules/platform/native/editorplatform/native_macos.h"

fn C.zp_set_editor_fonts(voidptr, &u8, int, &u8, int, &u8, int) int
fn C.zp_set_editor_font_styles(voidptr, &u8, int, &u8, int, &u8, int) int
fn C.zp_editor_digit_metrics(voidptr, f64, &f64, &f64, &f64, &f64) int
fn C.zp_dark_appearance(voidptr) int
fn C.zp_overlay_scrollers() int
fn C.zp_set_titlebar_background(voidptr, f64, f64, f64)
fn C.zp_draw_ui_text(voidptr, &char, int, f64, f64, f64, f64, f64, f64, f64) int
fn C.zp_draw_ui_italic_text(voidptr, &char, int, f64, f64, f64, f64, f64, f64, f64) int
fn C.zp_measure_ui_text(voidptr, &char, int, f64, &f64, &f64, &f64) int
fn C.zp_measure_ui_italic_text(voidptr, &char, int, f64, &f64, &f64, &f64) int
fn C.zp_reveal_in_finder(&char) int
fn C.zp_open_in_default_app(&char) int
fn C.zp_trash_file(&char, &&char) int
fn C.zp_choose_open_paths(voidptr, &char, &voidptr) int
fn C.zp_copy_open_path(voidptr, int) &char
fn C.zp_release_open_paths(voidptr)
fn C.zp_choose_save_path(voidptr, &char, &char, &&char) int
fn C.zp_confirm_file_action(voidptr, &char, &char, &char, &char, int) int

pub fn (window &Window) reveal_in_finder(path &string) ! {
	if !path.starts_with('/') || path.contains('\x00') {
		return error('Finder requires an absolute file path.')
	}
	if window.offscreen { return error('Reveal in Finder requires a live macOS window.') }
	if C.zp_reveal_in_finder(path.str) == 0 { return error(native_error(window.handle)) }
}

pub fn (window &Window) open_in_default_app(path &string) ! {
	if !path.starts_with('/') || path.contains('\x00') {
		return error('Opening an item with macOS requires an absolute file path.')
	}
	if window.offscreen { return error('Opening an item with macOS requires a live window.') }
	if C.zp_open_in_default_app(path.str) == 0 { return error(native_error(window.handle)) }
}

pub fn (window &Window) trash_file(path &string) !string {
	if !path.starts_with('/') || path.contains('\x00') { return error('Trash requires an absolute file path.') }
	if window.offscreen { return error('Moving an item to Trash requires a live macOS window.') }
	mut trashed_path := unsafe { &char(nil) }
	if C.zp_trash_file(path.str, &trashed_path) == 0 { return error(native_error(window.handle)) }
	if trashed_path == unsafe { nil } { return ''.to_owned() }
	defer { unsafe { C.free(trashed_path) } }
	return unsafe { trashed_path.vstring().clone() }
}

// The panel yields existing paths. An empty list means the user canceled.
pub fn (mut window Window) choose_open_paths(directory &string) ![]string {
	if directory.contains('\x00') { return error('native path contains NUL') }
	mut selection := voidptr(unsafe { nil })
	count := C.zp_choose_open_paths(window.handle, directory.str, &selection)
	if count < 0 { return error(native_error(window.handle)) }
	defer { C.zp_release_open_paths(selection) }
	mut paths := []string{cap: count}
	for index in 0 .. count {
		path := C.zp_copy_open_path(selection, index)
		if path == unsafe { nil } {
			drop_owned(paths)
			return error(native_error(window.handle))
		}
		paths << unsafe { path.vstring().clone() }
		unsafe { C.free(path) }
	}
	return paths
}

// The system confirms replacement before returning an existing destination.
pub fn (mut window Window) choose_save_path(directory &string, filename &string) !string {
	if directory.contains('\x00') || filename.contains('\x00') {
		return error('native path contains NUL')
	}
	mut selection := unsafe { &char(nil) }
	result := C.zp_choose_save_path(window.handle, directory.str, filename.str, &selection)
	if result < 0 { return error(native_error(window.handle)) }
	if result == 0 { return ''.to_owned() }
	defer { unsafe { C.free(selection) } }
	return unsafe { selection.vstring().clone() }
}

pub fn (mut window Window) confirm_file_action(message &string, detail &string, primary string, alternate string, destructive_primary bool) !ConfirmationChoice {
	result := C.zp_confirm_file_action(window.handle, message.str, detail.str, primary.str, alternate.str, int(destructive_primary))
	return match result {
		0 { .cancel }
		1 { .primary }
		2 { .alternate }
		else { error(native_error(window.handle)) }
	}
}

fn C.zp_attach_window(voidptr, voidptr) int
fn C.zp_current_click_count() int
fn C.zp_current_scroll(&f64, &f64) int
fn C.zp_main_async(fn (voidptr), voidptr)

// Native panels, sheets and appearance use the host's NSWindow.
pub fn (mut window Window) attach_native_window(native voidptr) ! {
	if C.zp_attach_window(window.handle, native) == 0 { return error(native_error(window.handle)) }
}

// The click count of the AppKit mouse event being dispatched.
pub fn current_click_count() int { return C.zp_current_click_count() }

pub struct NativeScroll {
pub:
	dx      f64
	dy      f64
	precise bool
}

// The unscaled deltas of the AppKit scroll event being dispatched.
pub fn current_scroll() ?NativeScroll {
	mut dx := f64(0)
	mut dy := f64(0)
	precise := C.zp_current_scroll(&dx, &dy)
	if precise < 0 { return none }
	return NativeScroll{ dx: dx, dy: dy, precise: precise == 1 }
}

// Run callback from the main run loop, outside the frame being drawn.
pub fn main_async(callback fn (voidptr), context voidptr) {
	C.zp_main_async(callback, context)
}
