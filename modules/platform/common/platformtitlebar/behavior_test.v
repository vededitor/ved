module platformtitlebar

import sync.arc

struct TestHost {
	calls arc.Atomic[int]
	last  arc.Atomic[int]
}

fn new_test_host() TestHost {
	return TestHost{ calls: arc.new_atomic(0), last: arc.new_atomic(-1) }
}

fn (_ &TestHost) new_system_window_tabs() !arc.Arc[SystemWindowTabs] {
	return arc.new(SystemWindowTabs{ id: 7 })
}

fn (_ &TestHost) init_system_window_tabs() ! {}

fn (host &TestHost) dispatch(command WindowCommand) ! {
	host.calls.add(1)
	host.last.store(int(command.kind))
}

fn (_ &TestHost) render(_ Element) ! {}

fn test_insets_preserve_unselected_padding() {
	result := apply_title_bar_insets(Element{ padding_bottom: 9, padding_left: 8, padding_right: 7 }, true, false, false, 2)
	assert result.margin_top == -2
	assert result.padding_top == 2
	assert result.padding_bottom == 9
	assert result.padding_left == 2
	assert result.padding_right == 7
}

fn test_sidebar_controls_follow_visibility_and_side() {
	window := Window{}
	settings := Settings{ title_bar_visible: true }
	assert new_sidebar_window_controls(.left, &window, .mac, &settings).traffic_lights
	assert !new_sidebar_window_controls(.right, &window, .mac, &settings).right
	assert new_sidebar_window_controls(.left, &window, .linux, &settings).left
	assert new_sidebar_window_controls(.right, &window, .windows, &settings).right
	full := Window{ fullscreen: true }
	assert !new_sidebar_window_controls(.left, &full, .mac, &settings).traffic_lights
	hidden := Settings{}
	assert !new_sidebar_window_controls(.right, &window, .linux, &hidden).right
	assert is_multi_workspace_enabled(&settings)
	assert !is_multi_workspace_enabled(&Settings{ disable_ai: true })
}

fn test_control_rendering_and_layout_precedence() {
	host := new_test_host()
	mut bar := new_title_bar('title', .linux, .linux, &host) or { panic(err) }
	left := WindowButtonLayout{ left: [WindowButton.close, .absent, .absent]! }
	right := WindowButtonLayout{ right: [WindowButton.minimize, .maximize, .close]! }
	settings := Settings{ button_layout: right }
	assert (bar.effective_button_layout(.client, &settings) or { panic('layout') }) == right
	bar.set_button_layout(left)
	assert (bar.effective_button_layout(.client, &settings) or { panic('layout') }) == left
	assert bar.effective_button_layout(.server, &settings) == none
	client := Window{ decorations: .client, title_bar_height: 30 }
	assert (render_left_window_controls(left, Action{ kind: .close }, &client, .linux) or { panic('controls') }).controls[0] == .close
	assert render_left_window_controls(right, Action{ kind: .close }, &client, .linux) == none
	assert render_left_window_controls(left, Action{ kind: .close }, &client, .windows) == none
	assert (render_right_window_controls(none, Action{ kind: .close }, &client, .windows) or { panic('windows') }).height == 30
	assert render_right_window_controls(right, Action{ kind: .close }, &client, .mac) == none
}

fn test_render_transfers_children_and_respects_sidebar_edges() {
	host := new_test_host()
	owner := arc.new(MultiWorkspace{ sidebar: SidebarRenderState{ open: true, side: .left } })
	mut bar := (new_title_bar('title', .linux, .linux, &host) or { panic(err) }).with_multi_workspace(owner.downgrade())
	bar.set_children([Element{ kind: 'first' }])
	bar.extend([Element{ kind: 'second' }])
	settings := Settings{ button_layout: WindowButtonLayout{ left: [
		WindowButton.close,
		.absent,
		.absent,
	]!, right: [WindowButton.close, .absent, .absent]! } }
	window := Window{ active: true, decorations: .client, title_bar_height: 31, controls: SupportedControls{ window_menu: true } }
	theme := Theme{ border: 1, rounding: 8, title_bar_background: Hsla{ l: 0.25, a: 1 } }
	tree := bar.render(&window, &settings, &theme)
	assert tree.children.len == 1 && tree.tabs.len == 1
	title := &tree.children[0]
	assert !title.rounded_top_left && title.rounded_top_right
	assert title.margin_top == -1 && title.margin_bottom == -1
	assert title.border_width == 1
	assert title.children.len == 2
	assert title.children[0].children[0].kind == 'first'
	assert title.children[0].children[1].kind == 'second'
	assert title.children[1].id == 'right-window-controls'
	assert EventKind.right_mouse_down in title.events
	again := bar.render(&window, &settings, &theme)
	assert again.children[0].children[0].children.len == 0
}

fn test_mouse_handlers_and_platform_colors() {
	host := new_test_host()
	mut bar := new_title_bar('linux', .linux, .linux, &host) or { panic(err) }
	window := Window{ active: true, resizable: true, decorations: .client, controls: SupportedControls{ maximize: true, window_menu: true } }
	theme := Theme{ title_bar_background: Hsla{ l: 0.2 }, title_bar_inactive_background: Hsla{ l: 0.1 } }
	assert bar.title_bar_color(&window, &theme).l == f32(0.2)
	bar.handle_event(Event{ kind: .left_mouse_down }, &window, &host) or { panic(err) }
	assert bar.title_bar_color(&window, &theme).l == f32(0.1)
	bar.handle_event(Event{ kind: .mouse_move }, &window, &host) or { panic(err) }
	bar.handle_event(Event{ kind: .mouse_move }, &window, &host) or { panic(err) }
	assert host.calls.load() == 1 && host.last.load() == int(WindowCommandKind.start_move)
	bar.handle_event(Event{ kind: .click, click_count: 2 }, &window, &host) or { panic(err) }
	assert host.last.load() == int(WindowCommandKind.zoom)
	bar.handle_event(Event{ kind: .right_mouse_down, x: 3, y: 4 }, &window, &host) or { panic(err) }
	assert host.last.load() == int(WindowCommandKind.show_window_menu)
	bar.handle_event(Event{ kind: .left_mouse_down }, &window, &host) or { panic(err) }
	bar.handle_event(Event{ kind: .left_mouse_up }, &window, &host) or { panic(err) }
	bar.handle_event(Event{ kind: .mouse_move }, &window, &host) or { panic(err) }
	assert host.calls.load() == 3
	mut mac := new_title_bar('mac', .mac, .other, &host) or { panic(err) }
	mac.handle_event(Event{ kind: .click, click_count: 2 }, &window, &host) or { panic(err) }
	assert host.last.load() == int(WindowCommandKind.titlebar_double_click)
}

fn expired_workspace() arc.Weak[MultiWorkspace] {
	owner := arc.new(MultiWorkspace{ sidebar: SidebarRenderState{ open: true, side: .right } })
	return owner.downgrade()
}

fn test_weak_workspace_and_shared_tab_cleanup() {
	host := new_test_host()
	mut bar := (new_title_bar('title', .mac, .other, &host) or { panic(err) }).with_multi_workspace(expired_workspace())
	assert !bar.sidebar_render_state().open
	assert bar.system_window_tabs[0].owner.strong_count() == 1
	weak := bar.system_window_tabs[0].downgrade()
	tree := bar.render(&Window{}, &Settings{}, &Theme{ traffic_light_padding: 72 })
	assert tree.children[0].padding_left == 72
	assert bar.system_window_tabs[0].owner.strong_count() == 2
	drop_owned(bar)
	assert tree.tabs[0].owner.strong_count() == 1
	owner := weak.upgrade() or { panic('render tree must retain tabs') }
	assert owner.get().id == 7
	drop_owned(owner)
	drop_owned(tree)
	assert weak.upgrade() == none
}

fn test_missing_native_service_is_explicit() {
	host := MissingHost{}
	if _ := new_title_bar('missing', .linux, .linux, &host) {
		assert false
	} else {
		assert err.msg().contains('unavailable')
	}
}
