// vtest vflags: -ownership
module platformappmenu

import sync.arc

fn test_builders_only_change_supported_item_kinds() {
	item := action('Test'.to_owned(), Action{type_name: 'app::Test'.to_owned(), payload: [u8(1), 2]}).checked(true).disabled(true)
	assert item.name == 'Test' && item.is_checked() && item.is_disabled()
	assert item.actions[0].type_name == 'app::Test' && item.actions[0].payload == [u8(1), 2]
	separator_item := separator().checked(true).disabled(true)
	assert !separator_item.is_checked() && !separator_item.is_disabled()
	system := os_submenu('Services'.to_owned(), .services).checked(true).disabled(true)
	assert !system.is_checked() && !system.is_disabled()
	sub := submenu(new('Sub'.to_owned()).disabled(true)).checked(true).disabled(false)
	assert !sub.is_checked() && !sub.is_disabled()
	menu := new('App'.to_owned()).items([item, separator_item, system, sub]).disabled(true)
	assert menu.name == 'App' && menu.entries.len == 4 && menu.is_disabled
}
fn test_owned_conversion_and_recursive_clone_preserve_complete_actions() {
	menu := new('App'.to_owned()).items([
		os_action('Copy'.to_owned(), Action{type_name: 'editor::Copy'.to_owned(), payload: [u8(0), 128, 255]}, .copy).checked(true).disabled(true),
		submenu(new('Nested'.to_owned()).items([separator(), os_submenu('Services'.to_owned(), .services)]).disabled(true)),
	]).owned()
	cloned := menu.clone()
	assert cloned.name == menu.name && cloned.entries.len == 2
	assert cloned.entries[0].os_action_value == ?OsAction(.copy)
	assert cloned.entries[0].checked_value && cloned.entries[0].disabled_value
	assert cloned.entries[0].actions[0].payload == [u8(0), 128, 255]
	assert cloned.entries[0].actions[0].payload.data != menu.entries[0].actions[0].payload.data
	assert cloned.entries[1].submenus[0].is_disabled
	assert cloned.entries[1].submenus[0].entries[0].kind == .separator
	assert cloned.entries[1].submenus[0].entries[1].menu_type == .services
	os := OsMenu{name: 'Services'.to_owned(), menu_type: .services}.owned()
	assert os.name == 'Services' && os.clone().menu_type == .services
}
struct TestService {
	clear_count arc.Atomic[int]
	dispatch_count arc.Atomic[int]
}
fn (mut service TestService) clear_pending_keystrokes() { service.clear_count.add(1) }
fn (mut service TestService) is_action_available(action &Action) bool { return action.type_name == 'app::Run' && action.payload == [u8(7)] }
fn (mut service TestService) dispatch_action(action &Action) {
	assert action.type_name == 'app::Run' && action.payload == [u8(7)]
	service.dispatch_count.add(1)
}
struct TestPlatform {
mut:
	opening []WillOpenHandler
	validation []ValidateHandler
	action []ActionHandler
}
fn (mut platform TestPlatform) on_will_open_app_menu(handler WillOpenHandler) ! { platform.opening << handler }
fn (mut platform TestPlatform) on_validate_app_menu_command(handler ValidateHandler) ! { platform.validation << handler }
fn (mut platform TestPlatform) on_app_menu_action(handler ActionHandler) ! { platform.action << handler }
fn destroy_app(app App) { drop_owned(app) }
fn test_callbacks_use_weak_application_and_mutable_services() {
	clear_count := arc.new_atomic(0)
	dispatch_count := arc.new_atomic(0)
	app := new_app(TestService{clear_count: clear_count.clone(), dispatch_count: dispatch_count.clone()})
	mut platform := TestPlatform{}
	init_app_menus(mut platform, &app) or { panic(err) }
	assert app.strong_count() == 1
	assert platform.opening.len == 1 && platform.validation.len == 1 && platform.action.len == 1
	run := Action{type_name: 'app::Run'.to_owned(), payload: [u8(7)]}
	unavailable := Action{type_name: 'app::Run'.to_owned(), payload: [u8(8)]}
	platform.opening[0].invoke()
	assert platform.validation[0].invoke(&run)
	assert !platform.validation[0].invoke(&unavailable)
	platform.action[0].invoke(&run)
	assert clear_count.load() == 1 && dispatch_count.load() == 1
	assert app.strong_count() == 1
	destroy_app(app)
	platform.opening[0].invoke()
	assert !platform.validation[0].invoke(&run)
	platform.action[0].invoke(&run)
	assert clear_count.load() == 1 && dispatch_count.load() == 1
}
