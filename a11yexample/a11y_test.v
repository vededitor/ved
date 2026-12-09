// vtest vflags: -ownership
module a11yexample

struct TestHost {
mut:
	focused u64
	notified int
	next_count int
	prev_count int
	fonts bool = true
	operations []string
	keys []KeyBinding
}
fn (_ &TestHost) new_focus_handle() u64 { return 42 }
fn (mut host TestHost) focus(id u64) { host.focused = id }
fn (mut host TestHost) notify() { host.notified++ }
fn (mut host TestHost) focus_next() { host.next_count++ }
fn (mut host TestHost) focus_prev() { host.prev_count++ }
fn (mut host TestHost) begin_application() ! { host.operations << 'begin' }
fn (mut host TestHost) load_fonts() bool { host.operations << 'fonts'; return host.fonts }
fn (mut host TestHost) bind_keys(keys []KeyBinding) { host.keys = keys; host.operations << 'keys' }
fn (mut host TestHost) open_window(options WindowOptions, factory WindowFactory) ! {
	assert options.width == 500 && options.height == 400 && options.centered
	assert options.title == 'GPUI Accessibility Demo'
	view := factory.build(mut host)
	assert view.count() == 0 && !view.enabled()
	host.operations << 'window'
}
fn (mut host TestHost) activate(ignore bool) { assert ignore; host.operations << 'activate' }
fn (mut host TestHost) configure_logging(default_level &string, module_name &string, module_level &string) {
	assert *default_level == 'warn' && *module_name == 'gpui' && *module_level == 'info'
	host.operations << 'logging'
}
fn (mut host TestHost) web_init() { host.operations << 'web' }

fn test_accessibility_tree_and_event_state() {
	mut host := TestHost{}
	demo := new_demo(mut host)
	assert host.focused == 42
	initial := demo.render()
	assert initial.role == .application && initial.children.len == 4
	assert initial.children[0].aria_level == ?int(1)
	assert initial.children[1].children[0].aria_min_numeric_value == ?f64(0)
	assert initial.children[2].children[0].aria_toggled == ?bool(false)
	assert initial.children[3].children[2].aria_position_in_set == ?int(3)
	assert initial.children[3].children[2].text == '3. Ship it'
	assert demo.callback(.decrement).dispatch(mut host)
	assert demo.count() == 0
	assert demo.callback(.increment).dispatch(mut host)
	assert demo.callback(.click_counter).dispatch(mut host)
	assert demo.count() == 2
	assert demo.callback(.decrement).dispatch(mut host)
	assert demo.count() == 1
	assert demo.callback(.click_reset).dispatch(mut host)
	assert demo.callback(.click_toggle).dispatch(mut host)
	assert demo.count() == 0 && demo.enabled()
	assert host.notified == 6
	assert demo.callback(.tab).dispatch(mut host)
	assert demo.callback(.tab_prev).dispatch(mut host)
	assert host.next_count == 1 && host.prev_count == 1
	after := demo.render()
	assert after.children[2].children[0].aria_toggled == ?bool(true)
	assert 'ml:22px' in after.children[2].children[0].children[0].styles
}

fn expired_callback() Callback {
	mut host := TestHost{}
	demo := new_demo(mut host)
	return demo.callback(.increment)
}
fn test_weak_handlers_do_not_retain_the_view() {
	callback := expired_callback()
	mut host := TestHost{}
	assert !callback.dispatch(mut host)
	assert host.notified == 0
}
fn test_native_web_and_missing_font_startup_order() {
	mut native := TestHost{}
	assert main_example(mut native) or { panic(err) }
	assert native.operations == ['logging', 'begin', 'fonts', 'keys', 'window', 'activate']
	assert native.keys.len == 2 && native.keys[1].keystroke == 'shift-tab'
	mut web := TestHost{}
	assert start(mut web) or { panic(err) }
	assert web.operations == ['web', 'begin', 'fonts', 'keys', 'window', 'activate']
	mut no_fonts := TestHost{fonts: false}
	assert !(run_example(mut no_fonts) or { panic(err) })
	assert no_fonts.operations == ['begin', 'fonts']
}
