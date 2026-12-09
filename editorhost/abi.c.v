// SPDX-License-Identifier: GPL-3.0-or-later
module editorhost

// libzed-ui2 owns UI2, Sokol and their V runtime. scripts/build_editor.sh
// builds it beside the editor.
#flag -I @VMODROOT/ui2host
#flag -L @VMODROOT/build -lzed-ui2
#flag darwin -Wl,-rpath,@loader_path
#flag linux -Wl,-rpath,$ORIGIN
#include "ui2host.h"

struct C.zed_ui2_event {
	kind      int
	key_code  int
	char_code u32
	modifiers u32
	button    int
	repeat    int
	x         f64
	y         f64
	scroll_x  f64
	scroll_y  f64
}

struct C.zed_ui2_callbacks {
	user_data voidptr
	ready     fn (voidptr, voidptr)
	event     fn (voidptr, &C.zed_ui2_event)
	frame     fn (voidptr)
	cleanup   fn (voidptr)
}

struct C.zed_ui2_options {
	title      &char
	width      int
	height     int
	min_width  int
	min_height int
	background u32
}

fn C.zed_ui2_abi_version() u32
fn C.zed_ui2_run(&C.zed_ui2_options, &C.zed_ui2_callbacks) int
fn C.zed_ui2_present(&u8, int, int) int
fn C.zed_ui2_set_background(u32)
fn C.zed_ui2_refresh()
fn C.zed_ui2_quit()
fn C.zed_ui2_bounds(&f64, &f64, &f64)
fn C.zed_ui2_set_title(&char)
fn C.zed_ui2_set_clipboard(&char, u64) int
fn C.zed_ui2_clipboard(&u64) &char
fn C.zed_ui2_free(voidptr)
fn C.zed_ui2_post(fn (voidptr), voidptr) int

const abi_version = u32(1)

// Event kinds of ui2host.h.
enum HostEventKind {
	none
	key_down
	char
	mouse_down
	mouse_up
	mouse_move
	mouse_enter
	mouse_leave
	scroll
	focus
	blur
	close
	resize
}
