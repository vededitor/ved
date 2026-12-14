// SPDX-License-Identifier: Apache-2.0
module main

import modules.gpui.appkitfieldexample as field
import modules.gpui.nativeviewexample as native
import os

#flag darwin -fobjc-arc
#flag darwin -framework AppKit
#flag darwin -framework WebKit
#flag darwin @VMODROOT/examples/native_view_appkit_field/bridge.m
#include "@VMODROOT/examples/native_view_appkit_field/bridge.h"

fn C.af_fonts() bool
fn C.af_window(bool) u64
fn C.af_close(u64)
fn C.af_release(u64)
fn C.af_string(&u8) u64
fn C.af_web(u64) u64
fn C.af_text(u64) u64
fn C.af_attach(u64, u64) u64
fn C.af_width(u64) f64
fn C.af_height(u64) f64
fn C.af_flipped(u64) bool
fn C.af_add(u64, u64, f64, f64, f64, f64, u64)
fn C.af_focus(u64, u64) bool
fn C.af_responder(u64) u64
fn C.af_inside(u64, u64) bool
fn C.af_label(u64, &u8)
fn C.af_activate(u64, bool)
fn C.af_wait(u64, int, bool) bool

struct AppKitHost {
	hidden bool
mut:
	window u64
	ticks int
	took bool
	kept bool
}

fn release_object(id u64) {
	C.af_release(id)
}

fn retained(id u64) !native.NativeObject {
	if id == 0 { return error('Could not create native object') }
	return native.native_object(id, release_object)
}

fn (mut h AppKitHost) load_fonts() !bool {
	return C.af_fonts()
}

fn (mut h AppKitHost) open_window() ! {
	h.window = C.af_window(h.hidden)
	if h.window == 0 { return error('Could not open AppKit window') }
}

fn (mut h AppKitHost) make_ns_text(text string) !native.NativeObject {
	return retained(C.af_string(text.str))!
}

fn (mut h AppKitHost) web_view_with_html(html &native.NativeObject) !native.NativeObject {
	return retained(C.af_web(html.id()))!
}

fn (mut h AppKitHost) create_text_view(text &native.NativeObject) !native.NativeObject {
	return retained(C.af_text(text.id()))!
}

fn (mut h AppKitHost) compose_web_view(web &native.NativeObject) !native.NativeView {
	composition := retained(C.af_attach(h.window, web.id()))!
	return native.NativeView{object: web.clone(), composition: composition, focus: web.clone()}
}

fn (mut h AppKitHost) content_bounds() field.Bounds {
	return field.Bounds{width: C.af_width(h.window), height: C.af_height(h.window), flipped: C.af_flipped(h.window)}
}

fn (mut h AppKitHost) add_field(view &native.NativeObject, frame field.Frame) ! {
	C.af_add(h.window, view.id(), frame.x, frame.y, frame.width, frame.height, frame.mask)
}

fn (mut h AppKitHost) focus_web_view(handle &native.NativeObject) ! {
	C.af_focus(h.window, handle.id())
}

fn (mut h AppKitHost) activate_app(force bool) {
	if !h.hidden { C.af_activate(h.window, force) }
}

fn (mut h AppKitHost) wait_tick(milliseconds int) bool {
	if h.hidden && h.ticks >= 6 { return false }
	h.ticks++
	return C.af_wait(h.window, milliseconds, h.hidden)
}

fn (mut h AppKitHost) make_first_responder(view &native.NativeObject) bool {
	return C.af_focus(h.window, view.id())
}

fn (mut h AppKitHost) first_responder_view() u64 {
	return C.af_responder(h.window)
}

fn (mut h AppKitHost) is_descendant(responder u64, view &native.NativeObject) bool {
	return C.af_inside(responder, view.id())
}

fn (mut h AppKitHost) present(tree native.Element) {
	C.af_label(h.window, tree.children[0].text.str)
}

fn (mut h AppKitHost) report(line string) {
	println(line)
	if line == 'AppKit field took keyboard input: true' { h.took = true }
	if line == 'AppKit field kept keyboard input: true' { h.kept = true }
}

fn run_native() ! {
	mut host := AppKitHost{hidden: '--check' in os.args}
	defer {
		if host.window != 0 { C.af_close(host.window) }
	}
	field.main_macos(mut host)!
	if host.hidden && (!host.took || !host.kept) {
		return error('AppKit field failed to take or retain focus')
	}
}
