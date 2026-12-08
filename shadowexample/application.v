// SPDX-License-Identifier: Apache-2.0
module shadowexample

pub struct WindowOptions implements Copy {
pub:
	width    f32  = 1000
	height   f32  = 800
	centered bool = true
	windowed bool = true
}

// These native entry points are external in the Rust source. A host installs
// its actual font loader, application loop, window factory and web initializer.
// Defaults fail explicitly; compiling the example never pretends a window exists.
pub struct AppHost implements Owned {
pub:
	begin_application fn () !                   = missing_application
	load_fonts        fn () bool                = missing_fonts
	open_window       fn (WindowOptions, Div) ! = missing_window
	activate          fn (bool) !               = missing_activate
	web_init          fn () !                   = missing_web_init
}

fn missing_application() ! { return error('missing gpui_platform application adapter') }

fn missing_fonts() bool { return false }

fn missing_window(_ WindowOptions, root Div) ! {
	drop_owned(root)
	return error('missing GPUI open_window adapter')
}

fn missing_activate(_ bool) ! { return error('missing GPUI activate adapter') }

fn missing_web_init() ! { return error('missing gpui_platform web_init adapter') }

pub fn run_example(host &AppHost) !bool {
	host.begin_application()!
	if !host.load_fonts() { return false }
	view := Shadow{}
	host.open_window(WindowOptions{}, view.render())!
	host.activate(true)!
	return true
}

// The library entry point exposes native main without installing a second
// process-level main. The caller owns the native application's event loop.
pub fn main_entry(host &AppHost) !bool { return run_example(host) }

pub fn start(host &AppHost) !bool {
	host.web_init()!
	return run_example(host)
}
