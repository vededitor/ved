// vtest vflags: -ownership
module applicationmenu

fn release(_ u64) {}

struct Host {
mut:
	deployed      []u64
	queued        []u64
	timing        []Timing
	menus_list    []Menu
	next          u64
	notifications int
	propagated    int
}

fn (mut host Host) menus() []Menu { return host.menus_list.clone() }

fn (mut host Host) create_handle() !Handle {
	host.next++
	return handle(host.next, release)
}

fn (mut host Host) observe_settings() !Handle { return handle(999, release) }

fn (mut host Host) is_deployed(handle &Handle) bool { return handle.id() in host.deployed }

fn (mut host Host) hide(handle &Handle) { host.deployed = host.deployed.filter(it != handle.id()) }

fn (mut host Host) queue_show(handle Handle, timing Timing) {
	host.queued << handle.id()
	host.timing << timing
}

fn (mut host Host) notify() { host.notifications++ }

fn (mut host Host) propagate() { host.propagated++ }

fn (mut host Host) focused() ?u64 { return u64(77) }

fn test_sanitize_and_one_level_flattening() {
	items := [MenuItem{ kind: .separator }, MenuItem{ kind: .separator }, MenuItem{ kind: .submenu },
		MenuItem{ kind: .action, name: 'A'.to_owned() }, MenuItem{
			kind:  .submenu
			items: [
				MenuChild{ kind: .action, name: 'B'.to_owned(), checked: true },
				MenuChild{ kind: .submenu },
				MenuChild{ kind: .system_menu },
				MenuChild{ kind: .separator },
			]
		}, MenuItem{ kind: .separator }]
	cleaned := sanitize_menu_items(&items)
	assert cleaned.len == 3 && cleaned[0].kind == .separator && cleaned[2].kind == .submenu
	mut host := Host{}
	menu := build_menu_from_items(MenuEntry{Menu{'Zed', cleaned}, handle(1, release)}, mut host)
	assert menu.focus? == 77
	assert menu.items.len == 4 && menu.items[2].name == 'B' && menu.items[2].checked
}

fn test_direction_wraps_and_unopened_propagates() {
	mut host := Host{ menus_list: [Menu{ name: 'A'.to_owned() }, Menu{ name: 'B' }, Menu{ name: 'C' }] }
	mut menu := new(Settings{}, mut host)!
	menu.navigate_menus_in_direction(.left, mut host)
	assert host.propagated == 1 && host.queued.len == 0
	host.deployed = [u64(1)]
	menu.navigate_menus_in_direction(.left, mut host)
	assert host.deployed.len == 0 && host.queued == [u64(3)]
	host.deployed = [u64(3)]
	menu.navigate_menus_in_direction(.right, mut host)
	assert host.queued == [u64(3), 1]
}

fn test_pending_opens_after_frame_and_accessibility_expands() {
	mut host := Host{ menus_list: [Menu{ name: 'Zed' }, Menu{ name: 'View' }] }
	mut menu := new(Settings{}, mut host)!
	compact := menu.render(Settings{}, mut host)
	assert compact.controls.len == 1 && compact.controls[0].aria_label == 'Application menu'
	menu.open_menu(&OpenApplicationMenu{'View'})
	expanded := menu.render(Settings{}, mut host)
	assert expanded.controls.len == 2 && host.queued == [u64(2)]
	assert host.timing[0] == .next_frame_then_deferred
	assert menu.render(Settings{ accessible_mode: true }, mut host).controls.len == 2
}

fn test_settings_only_rebuild_when_ai_setting_changes_and_hover_policy() {
	mut host := Host{ menus_list: [Menu{ name: 'Zed' }, Menu{ name: 'View' }], deployed: [u64(2)] }
	mut menu := new(Settings{}, mut host)!
	menu.settings_changed(Settings{}, mut host)!
	assert host.deployed == [u64(2)] && host.next == 2
	menu.hover(0, true, Settings{}, mut host)
	assert host.queued == [u64(1)] && host.deployed.len == 0
	menu.settings_changed(Settings{ disable_ai: true }, mut host)!
	assert host.next == 4 && host.notifications == 2
	assert !show_menus(Settings{ show_menus: true, macos: true })
	assert show_menus(Settings{ show_menus: true, macos: true, cross_platform_menu: true })
}

fn test_owned_hover_callback_retains_rendered_handles_across_rebuild() {
	mut host := Host{ menus_list: [Menu{ name: 'A'.to_owned() }, Menu{ name: 'B'.to_owned() }] }
	mut menu := new(Settings{}, mut host)!
	bar := menu.render(Settings{ show_menus: true }, mut host)
	menu.settings_changed(Settings{ disable_ai: true }, mut host)!
	host.deployed = [u64(2)]
	bar.controls[0].hover(true, Settings{}, mut host)
	assert host.queued == [u64(1)]
	assert host.deployed.len == 0
}

fn test_pending_hide_timing_unknown_name_and_empty_menus() {
	mut host := Host{ menus_list: [Menu{ name: 'Zed'.to_owned() }, Menu{ name: 'View'.to_owned() }], deployed: [u64(1)] }
	mut menu := new(Settings{}, mut host)!
	menu.open_menu(&OpenApplicationMenu{'View'.to_owned()})
	rendered := menu.render(Settings{}, mut host)
	assert rendered.controls.len == 2 && host.deployed.len == 0
	assert host.queued == [u64(2)] && host.timing == [Timing.deferred]
	menu.open_menu(&OpenApplicationMenu{'Missing'.to_owned()})
	unmatched := menu.render(Settings{}, mut host)
	assert unmatched.controls.len == 2 && host.queued.len == 1
	assert !menu.all_menus_shown(Settings{}, mut host)
	mut empty_host := Host{}
	mut empty := new(Settings{}, mut empty_host)!
	assert empty.render(Settings{}, mut empty_host).controls.len == 0
}
