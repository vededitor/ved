// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/gpui/examples/window.rs.
module windowexample

pub enum WindowKind { normal popup floating dialog }
pub struct WindowOptions implements Copy {
pub:
	width f32 = 300
	height f32 = 300
	centered bool = true
	kind WindowKind
	show bool = true
	is_movable bool = true
	is_resizable bool = true
	is_minimizable bool = true
	titlebar bool = true
}
pub struct SubWindow implements Copy {
pub:
	custom_titlebar bool
	is_dialog bool
}
pub enum Action { open close hide resize prompt prompt_non_english }
pub struct Button implements Owned {
pub:
	text string
	action Action
	options WindowOptions
	content SubWindow
	background u32 = 0xf7f7f7
	border_color u32 = 0xe0e0e0
	border_width f32 = 1
	active_opacity f32 = 0.85
	padding_x_rems f32 = 0.5
	corner_radius_rems f32 = 0.125
	cursor_pointer bool = true
	flex_none bool = true
}
// These commands replace boxed native closures. Each button owns its label;
// callback data consists only of copyable options and is independent of context.
pub fn button(text string, action Action, options WindowOptions, content SubWindow) Button {
	return Button{text: text, action: action, options: options, content: content}
}
pub struct WindowView implements Owned {
pub:
	buttons []Button
	background u32 = 0xffffff
	gap_rems f32 = 0.5
	padding_rems f32
	content_padding_rems f32
	column bool
	wrap bool
	centered bool
	label string
	custom_titlebar bool
	titlebar_label string
	titlebar_height f32
	titlebar_padding_x_rems f32
	titlebar_background u32
	titlebar_foreground u32
}
pub fn (window &SubWindow) render() WindowView {
	mut buttons := []Button{}
	if window.is_dialog {
		buttons << button('Open Nested Dialog', .open, WindowOptions{width: 250, height: 200, kind: .dialog}, SubWindow{is_dialog: true})
	}
	buttons << button('Close', .close, WindowOptions{}, SubWindow{})
	return WindowView{
		buttons: buttons
		column: true
		content_padding_rems: 2
		label: 'SubWindow'
		custom_titlebar: window.custom_titlebar
		titlebar_label: if window.custom_titlebar { 'Custom Titlebar' } else { '' }
		titlebar_height: if window.custom_titlebar { f32(32) } else { f32(0) }
		titlebar_padding_x_rems: 1
		titlebar_background: 0x0000ff
		titlebar_foreground: 0xffffff
	}
}
pub struct WindowDemo {}
pub fn (_ &WindowDemo) render() WindowView {
	return WindowView{
		padding_rems: 1
		wrap: true
		centered: true
		buttons: [
			button('Normal', .open, WindowOptions{}, SubWindow{}),
			button('Popup', .open, WindowOptions{kind: .popup}, SubWindow{}),
			button('Floating', .open, WindowOptions{kind: .floating}, SubWindow{}),
			button('Dialog', .open, WindowOptions{kind: .dialog}, SubWindow{is_dialog: true}),
			button('Custom Titlebar', .open, WindowOptions{titlebar: false}, SubWindow{custom_titlebar: true}),
			button('Invisible', .open, WindowOptions{show: false}, SubWindow{}),
			button('Unmovable', .open, WindowOptions{is_movable: false, titlebar: false}, SubWindow{}),
			button('Unresizable', .open, WindowOptions{is_resizable: false}, SubWindow{}),
			button('Unminimizable', .open, WindowOptions{is_minimizable: false}, SubWindow{}),
			button('Hide Application', .hide, WindowOptions{}, SubWindow{}),
			button('Resize', .resize, WindowOptions{}, SubWindow{}),
			button('Prompt', .prompt, WindowOptions{}, SubWindow{}),
			button('Prompt (non-English)', .prompt_non_english, WindowOptions{}, SubWindow{}),
		]
	}
}
pub struct Size implements Copy {
pub:
	width f32
	height f32
}
pub struct PromptButton implements IClone {
pub:
	label string
	role string
}
// Explicit host contract for the missing gpui_platform/native services. All
// fallible calls return errors to the caller instead of claiming an OS effect.
pub interface Host {
mut:
	load_fonts() bool
	open_window(options WindowOptions, content SubWindow, demo bool) !u64
	remove_window(id u64) !
	hide() !
	activate(ignore_other_apps bool) !
	window_size(id u64) !Size
	resize(id u64, size Size) !
	prompt(id u64, message string, buttons []PromptButton) !u64
	observe_bounds(id u64) !
	bind_quit(key string) !
	quit() !
	web_init() !
}
pub enum DeferredKind { none restore_application prompt_answer }
pub struct DeferredWork implements Copy {
pub:
	kind DeferredKind
	delay_milliseconds int
	prompt_ticket u64
}
pub fn (button &Button) click(window_id u64, mut host Host) !DeferredWork {
	match button.action {
		.open { host.open_window(button.options, button.content, false)! }
		.close { host.remove_window(window_id)! }
		.hide {
			host.hide()!
			// Restore the application after 3 seconds. The host schedules this
			// owned, pointer-free command; it does not retain a Window borrow.
			return DeferredWork{kind: .restore_application, delay_milliseconds: 3000}
		}
		.resize {
			size := host.window_size(window_id)!
			host.resize(window_id, Size{width: size.height, height: size.width})!
		}
		.prompt, .prompt_non_english {
			buttons := if button.action == .prompt_non_english {
				[PromptButton{label: '确定', role: 'ok'}, PromptButton{label: '取消', role: 'cancel'}]
			} else {
				[PromptButton{label: 'OK'}, PromptButton{label: 'Cancel'}]
			}
			ticket := host.prompt(window_id, 'Are you sure?', buttons)!
			return DeferredWork{kind: .prompt_answer, prompt_ticket: ticket}
		}
	}
	return DeferredWork{}
}
pub struct Completion implements Owned {
pub:
	message ?string
}
pub fn (work DeferredWork) complete(elapsed_milliseconds int, answer ?int, mut host Host) !Completion {
	match work.kind {
		.none { return Completion{} }
		.restore_application {
			if elapsed_milliseconds < work.delay_milliseconds { return error('restore timer has not elapsed') }
			host.activate(false)!
			return Completion{}
		}
		.prompt_answer {
			value := answer or { return error('prompt answer is not ready') }
			return Completion{message: if value == 0 { 'You have clicked Ok' } else { 'You have clicked Cancel' }}
		}
	}
}
pub struct Launch implements Copy {
pub:
	window_id ?u64
}
pub fn run_example(mut host Host) !Launch {
	if !host.load_fonts() { return Launch{} }
	id := host.open_window(WindowOptions{width: 800, height: 600}, SubWindow{}, true)!
	host.observe_bounds(id)!
	host.activate(true)!
	host.bind_quit('cmd-q')!
	return Launch{window_id: id}
}
pub fn main_example(mut host Host) !Launch { return run_example(mut host) }
pub fn start(mut host Host) !Launch {
	host.web_init()!
	return run_example(mut host)
}
pub fn quit(mut host Host) ! { host.quit()! }
pub fn bounds_changed(size Size) string { return 'Window bounds changed: ${size.width} × ${size.height}' }
