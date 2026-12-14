// SPDX-License-Identifier: Apache-2.0
module visualtestcontext

import os

pub struct VisualTestAppContext implements Owned, Drop {
pub mut:
	app AppCell @[required]
mut:
	background Resource @[required]
	foreground Resource @[required]
	dispatcher Resource @[required]
	platform   Resource @[required]
	text       Resource @[required]
pub:
	api NativeApi
}

pub fn new_context(platform Resource, api NativeApi) VisualTestAppContext {
	return with_asset_source(platform, api.builtin(.noop_assets), api)
}

pub fn with_asset_source(platform Resource, assets Resource, api NativeApi) VisualTestAppContext {
	seed_text := os.getenv_opt('SEED') or { '' }
	defer { unsafe { seed_text.free() } }
	return with_seed(platform, assets, api, parse_seed(&seed_text))
}

fn parse_seed(text &string) u64 {
	if text.len == 0 { return 0 }
	start := if (*text)[0] == `+` { 1 } else { 0 }
	if start == text.len { return 0 }
	mut value := u64(0)
	for index in start .. text.len {
		byte := (*text)[index]
		if byte < `0` || byte > `9` { return 0 }
		digit := u64(byte - `0`)
		if value > (u64(18446744073709551615) - digit) / 10 { return 0 }
		value = value * 10 + digit
	}
	return value
}

fn with_seed(platform Resource, assets Resource, api NativeApi, seed u64) VisualTestAppContext {
	visual := api.create_visual_platform(platform, seed)
	dispatcher := api.service(&visual, .dispatcher)
	background := api.service(&visual, .background_executor)
	foreground := api.service(&visual, .foreground_executor)
	text := api.create_text_system(api.service(&visual, .platform_text_system))
	native := api.create_app(visual.clone(), assets, api.builtin(.http_404))
	api.app.set_mode(&native, .test)
	return VisualTestAppContext{ app: app_cell(App{ native: native, mode: .test, api: api.app }), background: background, foreground: foreground, dispatcher: dispatcher, platform: visual, text: text, api: api }
}

pub fn (context &VisualTestAppContext) clone() VisualTestAppContext {
	return VisualTestAppContext{ app: context.app.clone(), background: context.background.clone(), foreground: context.foreground.clone(), dispatcher: context.dispatcher.clone(), platform: context.platform.clone(), text: context.text.clone(), api: context.api }
}

pub fn (mut context VisualTestAppContext) drop() {
	context.app.drop()
	context.background.drop()
	context.foreground.drop()
	context.dispatcher.drop()
	context.platform.drop()
	context.text.drop()
}

pub fn (context &VisualTestAppContext) open_offscreen_window(size Size, builder WindowBuilder) !WindowHandle {
	context.app.enter_write()
	defer { context.app.leave_write() }
	core := context.app.core.get()
	options := WindowOptions{ bounds: Bounds{ origin: Point{ x: -10000, y: -10000 }, size: size }, focus: false, show: true }

	mut state := unsafe { &core.state }

	api := state.api
	return api.open_window(mut state, options, builder)
}

pub fn (context &VisualTestAppContext) open_offscreen_window_default(builder WindowBuilder) !WindowHandle {
	return context.open_offscreen_window(Size{ width: 1280, height: 800 }, builder)
}

pub fn (context &VisualTestAppContext) is_screen_capture_supported() bool {
	return context.api.capture_supported(&context.platform)
}

pub fn (context &'a VisualTestAppContext) text_system['a]() &'a Resource { return &context.text }

pub fn (context &VisualTestAppContext) executor() Resource { return context.background.clone() }

pub fn (context &VisualTestAppContext) foreground_executor() Resource {
	return context.foreground.clone()
}

pub fn (context &VisualTestAppContext) run_until_parked() {
	context.api.run_until_parked(&context.dispatcher)
}

pub fn (context &VisualTestAppContext) advance_clock(duration_ns i64) {
	assert duration_ns >= 0
	context.api.advance_clock(&context.dispatcher, duration_ns)
}

pub fn (context &VisualTestAppContext) update[R](callback fn (mut App) R) R {
	return context.app.update[R](callback)
}

pub fn (context &VisualTestAppContext) read[R](callback fn (&App) R) R {
	return context.app.read[R](callback)
}

pub fn (context &VisualTestAppContext) spawn(future Future) Resource {
	return context.api.spawn(&context.foreground, future)
}

pub fn (context &VisualTestAppContext) background_spawn(future Future) Resource {
	return context.api.spawn(&context.background, future)
}

pub fn (context &VisualTestAppContext) write_to_clipboard(item ClipboardItem) {
	context.api.write_clipboard(&context.platform, item)
}

pub fn (context &VisualTestAppContext) read_from_clipboard() ?ClipboardItem {
	return context.api.read_clipboard(&context.platform)
}

pub fn (_ &VisualTestAppContext) as_mut(_ &Entity) Resource {
	panic('Cannot use as_mut with a visual test app context. Try calling update() first')
}
