// SPDX-License-Identifier: GPL-3.0-or-later
module gpuitextexample

import sync.arc

pub struct Menu { pub: name string disabled bool items []string }
pub struct FontAsset { pub: path string borrowed_static bool = true }
pub struct WindowOptions {
pub:
	title string
	x f32
	y f32
	width f32
	height f32
	windowed bool = true
	other_titlebar_defaults bool = true
	other_window_defaults bool = true
}
pub struct WindowHandle implements Copy { pub: id u64 }
pub type ApplicationCallback = fn (mut Platform) !
pub interface Platform {
mut:
	run_application(ApplicationCallback) !
	load_fonts() !bool
	set_menus([]Menu) !
	add_fonts([]FontAsset) !
	init_colors() !
	set_global(GlobalTextContext) !
	open_window(WindowOptions, TextExample) !WindowHandle
	activate(WindowHandle, bool) !
	web_init() !
}

pub fn run_example(mut platform Platform) ! { platform.run_application(initialize_example)! }

pub fn initialize_example(mut platform Platform) ! {
	if !platform.load_fonts()! { return }
	platform.set_menus([Menu{name: 'GPUI Typography'}])!
	platform.add_fonts([FontAsset{path: 'assets/fonts/lilex/Lilex-Regular.ttf'}]) or {}
	platform.init_colors()!
	platform.set_global(GlobalTextContext{value: arc.new(default_text_context())})!
	window := platform.open_window(WindowOptions{title: 'GPUI Typography', width: 920, height: 720}, new_text_example()) or { panic(err) }
	platform.activate(window, true) or { panic(err) }
}

pub fn native_main(mut platform Platform) ! { run_example(mut platform)! }
pub fn start(mut platform Platform) ! { platform.web_init()!; run_example(mut platform)! }

pub struct MissingPlatform {}
pub fn (mut _ MissingPlatform) run_application(_ ApplicationCallback) ! { return error('GPUI application event loop adapter is not connected') }
pub fn (mut _ MissingPlatform) load_fonts() !bool { return error('GPUI example_support font adapter is not connected') }
pub fn (mut _ MissingPlatform) set_menus(_ []Menu) ! { return error('GPUI menu adapter is not connected') }
pub fn (mut _ MissingPlatform) add_fonts(_ []FontAsset) ! { return error('GPUI text system and static font asset adapter is not connected') }
pub fn (mut _ MissingPlatform) init_colors() ! { return error('GPUI DefaultColors adapter is not connected') }
pub fn (mut _ MissingPlatform) set_global(_ GlobalTextContext) ! { return error('GPUI global state adapter is not connected') }
pub fn (mut _ MissingPlatform) open_window(_ WindowOptions, _ TextExample) !WindowHandle { return error('GPUI window adapter is not connected') }
pub fn (mut _ MissingPlatform) activate(_ WindowHandle, _ bool) ! { return error('GPUI application activation adapter is not connected') }
pub fn (mut _ MissingPlatform) web_init() ! { return error('GPUI wasm platform adapter is not connected') }
