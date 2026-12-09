// vtest vflags: -ownership
module windowexample

struct TestHost {
mut:
	fonts bool = true
	opened []WindowOptions
	contents []SubWindow
	demos []bool
	removed []u64
	hidden bool
	activations []bool
	size Size = Size{width: 600, height: 400}
	prompt_buttons []PromptButton
	observed []u64
	quit_key string
	quitted bool
	web bool
	fail_open bool
}
fn (mut host TestHost) load_fonts() bool { return host.fonts }
fn (mut host TestHost) open_window(options WindowOptions, content SubWindow, demo bool) !u64 {
	if host.fail_open { return error('native open failed') }
	host.opened << options
	host.contents << content
	host.demos << demo
	return u64(host.opened.len)
}
fn (mut host TestHost) remove_window(id u64) ! { host.removed << id }
fn (mut host TestHost) hide() ! { host.hidden = true }
fn (mut host TestHost) activate(ignore bool) ! { host.activations << ignore }
fn (mut host TestHost) window_size(_ u64) !Size { return host.size }
fn (mut host TestHost) resize(_ u64, size Size) ! { host.size = size }
fn (mut host TestHost) prompt(_ u64, message string, buttons []PromptButton) !u64 {
	assert message == 'Are you sure?'
	host.prompt_buttons = buttons
	return 42
}
fn (mut host TestHost) observe_bounds(id u64) ! { host.observed << id }
fn (mut host TestHost) bind_quit(key string) ! { host.quit_key = key }
fn (mut host TestHost) quit() ! { host.quitted = true }
fn (mut host TestHost) web_init() ! { host.web = true }
fn test_all_window_options_and_nested_dialog() {
	demo := WindowDemo{}
	view := demo.render()
	assert view.buttons.len == 13 && view.wrap && view.centered
	mut host := TestHost{}
	for index in 0 .. 9 { view.buttons[index].click(9, mut host) or { panic(err) } }
	assert host.opened.len == 9
	assert host.opened[1].kind == .popup && host.opened[2].kind == .floating
	assert host.opened[3].kind == .dialog && host.contents[3].is_dialog
	assert !host.opened[4].titlebar && host.contents[4].custom_titlebar
	assert !host.opened[5].show && !host.opened[6].is_movable && !host.opened[6].titlebar
	assert !host.opened[7].is_resizable && !host.opened[8].is_minimizable
	dialog := SubWindow{is_dialog: true, custom_titlebar: true}
	nested := dialog.render()
	assert nested.custom_titlebar && nested.titlebar_height == 32
	nested.buttons[0].click(9, mut host) or { panic(err) }
	assert host.opened.last().width == 250 && host.opened.last().height == 200
	nested.buttons[1].click(9, mut host) or { panic(err) }
	assert host.removed == [u64(9)]
}
fn test_deferred_timer_resize_and_localized_prompt() {
	demo := WindowDemo{}
	view := demo.render()
	mut host := TestHost{}
	work := view.buttons[9].click(1, mut host) or { panic(err) }
	assert host.hidden && work.delay_milliseconds == 3000
	work.complete(2999, none, mut host) or { assert err.msg().contains('not elapsed') }
	assert host.activations.len == 0
	work.complete(3000, none, mut host) or { panic(err) }
	assert host.activations == [false]
	view.buttons[10].click(1, mut host) or { panic(err) }
	assert host.size.width == 400 && host.size.height == 600
	prompt := view.buttons[12].click(1, mut host) or { panic(err) }
	assert prompt.prompt_ticket == 42 && host.prompt_buttons[0].label == '确定'
	assert host.prompt_buttons[0].role == 'ok' && host.prompt_buttons[1].role == 'cancel'
	result := prompt.complete(0, 0, mut host) or { panic(err) }
	assert result.message == ?string('You have clicked Ok')
	cancel := prompt.complete(0, 1, mut host) or { panic(err) }
	assert cancel.message == ?string('You have clicked Cancel')
}
fn test_startup_font_failure_and_native_error() {
	mut missing := TestHost{fonts: false}
	launch := main_example(mut missing) or { panic(err) }
	assert launch.window_id == none && missing.opened.len == 0
	mut host := TestHost{}
	started := start(mut host) or { panic(err) }
	assert started.window_id == ?u64(1) && host.web
	assert host.opened[0].width == 800 && host.opened[0].height == 600 && host.demos[0]
	assert host.observed == [u64(1)] && host.activations == [true] && host.quit_key == 'cmd-q'
	quit(mut host) or { panic(err) }
	assert host.quitted
	mut failed := TestHost{fail_open: true}
	main_example(mut failed) or { assert err.msg() == 'native open failed'; return }
	assert false
}
