// vtest vflags: -ownership
module gpuianimationexample

import math
import os

fn test_spring_listeners_and_drag_bounds() {
	mut view := AnimationExample{}
	mut cx := EventContext{}
	view.dispatch_event(.damping_mouse_move, 200, mut cx)
	assert cx.notifications == 0
	for _ in 0 .. 4 {
		view.dispatch_event(.advance_phase, 0, mut cx)
	}
	assert view.spring_phase == 1
	assert cx.notifications == 4
	view.dispatch_event(.damping_mouse_down, 10, mut cx)
	view.dispatch_event(.damping_mouse_move, 234, mut cx)
	assert view.spring_damping == maximum_damping
	view.dispatch_event(.damping_mouse_move, -500, mut cx)
	assert view.spring_damping == minimum_damping
	view.dispatch_event(.damping_mouse_up_out, 0, mut cx)
	assert view.spring_damping_drag == none
	view.dispatch_event(.damping_mouse_down, 0, mut cx)
	view.dispatch_event(.damping_mouse_up, 0, mut cx)
	assert view.spring_damping_drag == none
	assert cx.propagation_stopped
	view.dispatch_event(.controls_click, 0, mut cx)
}

fn test_render_and_animation_closures() {
	view := AnimationExample{ spring_phase: 2 }
	tree := view.render()
	assert tree.children[0].children[0].id == 'content'
	demo := &tree.children[0].children[0].children[1]
	assert demo.events == [Event.advance_phase]
	assert demo.children[2].children[0].animation.target == 196
	assert demo.children[2].children[0].debug_selector == 'spring-position'
	assert demo.children[3].animation.target == 2
	assert tree.children[0].children[0].children[2].animation.repeat
	assert phase_style(0).color == 0xf97316ff
	assert phase_style(1).color == 0x22c55eff
	assert phase_style(2).color == 0xa855f7ff
	assert phase_style(-1).width == -128
	assert phase_style(-1).color == 0xf97316ff
	assert phase_style(3).width == -32
	assert phase_style(3).color == 0xa855f7ff
	assert math.abs(phase_style(0.5).width - 136) < 0.001
	assert rotation_turns(0.25) == 0.25
}

struct Host {
mut:
	fonts     bool = true
	opened    int
	activated int
	web       bool
	fail      bool
	assets    ?Assets
	events    []string
}

fn (mut host Host) install_assets(assets Assets) {
	host.assets = assets
	host.events << 'assets'
}

fn (mut host Host) load_fonts() bool {
	assert host.assets != none
	host.events << 'fonts'
	return host.fonts
}

fn (mut host Host) activate(ignore bool) {
	assert !ignore
	host.activated++
	host.events << 'activate'
}

fn (mut host Host) web_init() {
	host.web = true
	host.events << 'web'
}

fn (mut host Host) open_window(options WindowOptions, content WindowContentFactory) ! {
	assert options.width == 300 && options.height == 300 && options.centered
	host.events << 'open'
	if host.fail { return error('window unavailable') }
	view := content.build(mut host)
	assert view.spring_phase == 0 && view.spring_damping == 14
	host.events << 'content'
	host.opened++
}

fn test_startup_and_font_failure() {
	mut host := Host{}
	start(mut host) or { panic(err) }
	assert host.web && host.opened == 1 && host.activated == 1
	assert host.events == ['web', 'assets', 'fonts', 'open', 'activate', 'content']
	mut unavailable := Host{ fonts: false }
	main_example(mut unavailable) or { panic(err) }
	assert unavailable.opened == 0
	assert unavailable.events == ['assets', 'fonts']
	mut failed := Host{ fail: true }
	run_example(mut failed) or {
		assert err.msg() == 'window unavailable'
		assert failed.activated == 0
		assert failed.events == ['assets', 'fonts', 'open']
		return
	}
	assert false
}

fn test_registered_asset_provider_is_usable_by_the_host() {
	mut host := Host{}
	run_example(mut host) or { panic(err) }
	provider := host.assets or { panic('application must retain the installed asset provider') }
	path := os.join_path(os.temp_dir(), 'gpuianimation_registered_asset.svg')
	os.write_file(path, '<svg>registered</svg>') or { panic(err) }
	defer { os.rm(path) or {} }
	data := provider.load(&path) or { panic(err) }
	assert data.present && data.bytes == '<svg>registered</svg>'.bytes()
}

fn test_asset_loading_and_directory_listing() {
	assets := Assets{}
	path := os.join_path(os.temp_dir(), 'gpuianimation_asset_fixture')
	os.mkdir_all(path) or { panic(err) }
	file := os.join_path(path, 'icon.svg')
	os.write_file(file, '<svg/>') or { panic(err) }
	data := assets.load(&file) or { panic(err) }
	assert data.present && data.bytes == '<svg/>'.bytes()
	entries := assets.list(&path) or { panic(err) }
	assert entries == [file.clone()]
	os.rm(file) or { panic(err) }
	os.rmdir(path) or { panic(err) }
	assets.load(&file) or { return }
	assert false
}
