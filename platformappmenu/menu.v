// SPDX-License-Identifier: Apache-2.0
// Translated from crates/gpui/src/platform/app_menu.rs.
module platformappmenu

import sync.arc

// The missing Action registry supplies a complete type name and encoded argument
// payload. A host restores that complete value; display text is not its identity.
pub struct Action implements Owned, IClone {
pub:
	type_name string
	payload []u8
}
pub enum SystemMenuType { services }
pub enum OsAction { cut copy paste select_all undo redo }
pub enum ItemKind { separator submenu system_menu action }
pub struct Menu implements Owned {
pub mut:
	name string
	entries []MenuItem
	is_disabled bool
}
pub fn new(name string) Menu { return Menu{name: name} }
pub fn (menu Menu) items(items []MenuItem) Menu {
	mut owned := menu
	owned.entries = items
	return owned
}
pub fn (menu Menu) disabled(disabled bool) Menu {
	mut owned := menu
	owned.is_disabled = disabled
	return owned
}
pub fn (menu Menu) owned() OwnedMenu {
	value := menu
	mut entries := []OwnedMenuItem{}
	for item in value.entries { entries << item.owned() }
	return OwnedMenu{name: value.name.clone(), entries: entries, is_disabled: value.is_disabled}
}
pub struct OsMenu implements Owned {
pub:
	name string
	menu_type SystemMenuType
}
pub fn (menu OsMenu) owned() OwnedOsMenu {
	value := menu
	return OwnedOsMenu{name: value.name.clone(), menu_type: value.menu_type}
}
// Tagged item payloads avoid an erased native pointer. Submenu and action slots
// are present only for their respective kinds and are built by the constructors.
pub struct MenuItem implements Owned {
pub mut:
	kind ItemKind
	name string
	submenus []Menu
	actions []Action
	menu_type SystemMenuType
	os_action_value ?OsAction
	checked_value bool
	disabled_value bool
}
pub fn separator() MenuItem { return MenuItem{} }
pub fn submenu(menu Menu) MenuItem { return MenuItem{kind: .submenu, submenus: [menu]} }
pub fn os_submenu(name string, menu_type SystemMenuType) MenuItem { return MenuItem{kind: .system_menu, name: name, menu_type: menu_type} }
pub fn action(name string, action Action) MenuItem { return MenuItem{kind: .action, name: name, actions: [action]} }
pub fn os_action(name string, action Action, os_action OsAction) MenuItem {
	return MenuItem{kind: .action, name: name, actions: [action], os_action_value: os_action}
}
pub fn (item MenuItem) owned() OwnedMenuItem {
	value := item
	mut submenus := []OwnedMenu{}
	for menu in value.submenus { submenus << menu.owned() }
	return OwnedMenuItem{kind: value.kind, name: value.name, submenus: submenus, actions: value.actions,
		menu_type: value.menu_type, os_action_value: value.os_action_value, checked_value: value.checked_value, disabled_value: value.disabled_value}
}
pub fn (item MenuItem) checked(checked bool) MenuItem {
	mut owned := item
	if owned.kind == .action { owned.checked_value = checked }
	return owned
}
pub fn (item &MenuItem) is_checked() bool { return item.kind == .action && item.checked_value }
pub fn (item MenuItem) disabled(disabled bool) MenuItem {
	mut owned := item
	if owned.kind == .action { owned.disabled_value = disabled }
	if owned.kind == .submenu { owned.submenus[0].is_disabled = disabled }
	return owned
}
pub fn (item &MenuItem) is_disabled() bool {
	return match item.kind {
		.action { item.disabled_value }
		.submenu { item.submenus[0].is_disabled }
		else { false }
	}
}
pub struct OwnedOsMenu implements Owned, IClone {
pub:
	name string
	menu_type SystemMenuType
}
pub struct OwnedMenu implements Owned {
pub:
	name string
	entries []OwnedMenuItem
	is_disabled bool
}
pub fn (menu &OwnedMenu) clone() OwnedMenu {
	mut entries := []OwnedMenuItem{}
	for item in menu.entries { entries << item.clone() }
	return OwnedMenu{name: menu.name.clone(), entries: entries, is_disabled: menu.is_disabled}
}
pub struct OwnedMenuItem implements Owned {
pub:
	kind ItemKind
	name string
	submenus []OwnedMenu
	actions []Action
	menu_type SystemMenuType
	os_action_value ?OsAction
	checked_value bool
	disabled_value bool
}
pub fn (item &OwnedMenuItem) clone() OwnedMenuItem {
	mut submenus := []OwnedMenu{}
	for menu in item.submenus { submenus << menu.clone() }
	mut actions := []Action{}
	for action in item.actions { actions << action.clone() }
	return OwnedMenuItem{kind: item.kind, name: item.name.clone(), submenus: submenus, actions: actions,
		menu_type: item.menu_type, os_action_value: item.os_action_value, checked_value: item.checked_value, disabled_value: item.disabled_value}
}

pub interface AppService {
mut:
	clear_pending_keystrokes()
	is_action_available(action &Action) bool
	dispatch_action(action &Action)
}
struct AppState {
mut:
	service []AppService
}
pub struct AppCore implements Owned, Drop {
	state shared AppState
}
@[markused]
fn (mut core AppCore) drop() {
	lock core.state { core.state.service.clear() }
}
pub struct App implements Owned, Drop {
	core arc.Arc[AppCore]
}
pub fn (mut app App) drop() { app.core.drop() }
pub fn new_app(service AppService) App {
	shared state := AppState{service: [service]}
	return App{core: arc.new(AppCore{state: state})}
}
pub fn (app &App) clone() App { return App{core: app.core.clone()} }
pub fn (app &App) strong_count() u64 { return app.core.strong_count() }
fn upgrade_app(weak &arc.Weak[AppCore]) ?App {
	core := weak.upgrade() or { return none }
	return App{core: core}
}
pub struct WillOpenHandler implements Owned {
	app arc.Weak[AppCore]
}
pub struct ValidateHandler implements Owned {
	app arc.Weak[AppCore]
}
pub struct ActionHandler implements Owned {
	app arc.Weak[AppCore]
}
pub fn (handler &WillOpenHandler) invoke() {
	mut app := upgrade_app(&handler.app) or { return }
	defer { app.drop() }
	core := app.core.get()
	lock core.state { core.state.service[0].clear_pending_keystrokes() }
}
pub fn (handler &ValidateHandler) invoke(action &Action) bool {
	mut app := upgrade_app(&handler.app) or { return false }
	defer { app.drop() }
	core := app.core.get()
	lock core.state { return core.state.service[0].is_action_available(action) }
}
pub fn (handler &ActionHandler) invoke(action &Action) {
	mut app := upgrade_app(&handler.app) or { return }
	defer { app.drop() }
	core := app.core.get()
	lock core.state { core.state.service[0].dispatch_action(action) }
}
pub interface Platform {
mut:
	on_will_open_app_menu(handler WillOpenHandler) !
	on_validate_app_menu_command(handler ValidateHandler) !
	on_app_menu_action(handler ActionHandler) !
}
pub fn init_app_menus(mut platform Platform, app &App) ! {
	platform.on_will_open_app_menu(WillOpenHandler{app: app.core.downgrade()})!
	platform.on_validate_app_menu_command(ValidateHandler{app: app.core.downgrade()})!
	platform.on_app_menu_action(ActionHandler{app: app.core.downgrade()})!
}
