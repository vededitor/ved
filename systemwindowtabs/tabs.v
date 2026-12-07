// SPDX-License-Identifier: GPL-3.0-or-later
module systemwindowtabs

pub enum Action { next previous merge move_to_window close activate overview open_recent }
pub enum ClosePosition { left right }
pub enum ShowCloseButton { hidden hover always }
pub enum DropEdge { none left right }

// Native window handles are weak identifiers. The platform adapter resolves
// them at dispatch time, as AnyWindowHandle::update does in GPUI.
pub struct Tab {
pub:
	id u64
	title string
}
pub fn (tab &Tab) clone() Tab { return Tab{id: tab.id, title: tab.title.clone()} }

pub struct NativeCommand {
pub:
	action Action
	window_id u64
	index int = -1
}
pub interface NativeTabs {
mut:
	set_tabbing_identifier(window_id u64, identifier ?string) !
	initialize() !
	add_tabs(window_id u64, tabs []Tab) !
	execute(command NativeCommand) !
	update_tab_position(window_id u64, index int) !
}
// Placeholder for GPUI's native tab controller; failures remain explicit.
pub struct MissingNativeTabs {}
pub fn (mut _ MissingNativeTabs) set_tabbing_identifier(_ u64, _ ?string) ! { return error('native window tabs adapter unavailable') }
pub fn (mut _ MissingNativeTabs) initialize() ! { return error('native window tabs adapter unavailable') }
pub fn (mut _ MissingNativeTabs) add_tabs(_ u64, _ []Tab) ! { return error('native window tabs adapter unavailable') }
pub fn (mut _ MissingNativeTabs) execute(_ NativeCommand) ! { return error('native window tabs adapter unavailable') }
pub fn (mut _ MissingNativeTabs) update_tab_position(_ u64, _ int) ! { return error('native window tabs adapter unavailable') }

pub struct WindowSnapshot {
pub:
	id u64
	title string
	tabs []Tab
	tab_bar_visible bool
	controller_visible bool
	tab_group_count int
	rem_size f32 = 16
	active_background u32
	inactive_background u32
	border_color u32
	ui_font string
	container_height f32
	content_height f32
}
pub struct ItemSettings {
pub:
	close_position ClosePosition = .right
	show_close_button ShowCloseButton = .hover
}
pub struct SettingsObserver {
pub mut:
	use_system_window_tabs bool
}
pub fn init(enabled bool) SettingsObserver { return SettingsObserver{use_system_window_tabs: enabled} }
// This is the detached SettingsStore observer's body. The snapshot owns all
// titles and tab vectors through the native update callback.
pub fn (mut observer SettingsObserver) settings_changed(enabled bool, windows &[]WindowSnapshot, mut native NativeTabs) !bool {
	if enabled == observer.use_system_window_tabs { return false }
	observer.use_system_window_tabs = enabled
	if enabled { native.initialize()! }
	for i in 0 .. windows.len {
		window := windows[i]
		identifier := if enabled { ?string('zed'.to_owned()) } else { ?string(none) }
		native.set_tabbing_identifier(window.id, identifier) or { continue }
		if enabled {
			mut tabs := clone_tabs(&window.tabs)
			if tabs.len == 0 { tabs << Tab{id: window.id, title: window.title.clone()} }
			native.add_tabs(window.id, tabs) or { continue }
		}
	}
	return true
}
pub fn registered_actions(tab_count int, group_count int) []Action {
	mut actions := []Action{}
	if tab_count > 1 { actions << [Action.next, .previous, .move_to_window] }
	if group_count > 1 { actions << .merge }
	return actions
}

pub struct DraggedWindowTab {
pub:
	id u64
	ix int
	title string
	width f32
	is_active bool
	active_background_color u32
	inactive_background_color u32
}
pub fn (tab &DraggedWindowTab) clone() DraggedWindowTab {
	return DraggedWindowTab{id: tab.id, ix: tab.ix, title: tab.title.clone(), width: tab.width,
		is_active: tab.is_active, active_background_color: tab.active_background_color,
		inactive_background_color: tab.inactive_background_color}
}
pub struct DragPreview {
pub:
	title string
	width f32
	height f32
	background u32
	border u32
	font string
	muted bool
	truncate bool = true
	horizontal_padding f32 = 16
}
pub fn (tab &DraggedWindowTab) render(window &WindowSnapshot) DragPreview {
	return DragPreview{title: tab.title.clone(), width: tab.width, height: window.container_height,
		background: if tab.is_active { tab.active_background_color } else { tab.inactive_background_color },
		border: window.border_color, font: window.ui_font.clone(), muted: !tab.is_active}
}
pub struct SystemWindowTabs {
pub mut:
	measured_tab_width f32
	last_dragged_tab ?DraggedWindowTab
	scroll_offset f32
	notifications int
}
pub fn new() SystemWindowTabs { return SystemWindowTabs{} }
pub struct TabRender {
pub:
	index int
	id u64
	title string
	active bool
	muted bool
	width f32
	minimum_width f32
	height f32
	background u32
	border_top u32
	border_left u32
	close_position ClosePosition
	show_close_button ShowCloseButton
	dragged DraggedWindowTab
	tabs []Tab
	context_labels []string
	truncate bool = true
	centered bool = true
	horizontal_padding f32 = 16
}
pub fn (view &SystemWindowTabs) render_tab(ix int, item &Tab, tabs &[]Tab, window &WindowSnapshot, settings ItemSettings) TabRender {
	width := if view.measured_tab_width > window.rem_size * 10 { view.measured_tab_width } else { window.rem_size * 10 }
	active := window.id == item.id
	return TabRender{index: ix, id: item.id, title: item.title.clone(), active: active, muted: !active,
		width: width, minimum_width: window.rem_size * 10, height: window.content_height,
		background: if active { window.active_background } else { window.inactive_background },
		border_top: if active { window.active_background } else { window.border_color }, border_left: window.border_color,
		close_position: settings.close_position, show_close_button: settings.show_close_button,
		dragged: DraggedWindowTab{id: item.id, ix: ix, title: item.title.clone(), width: width, is_active: active,
			active_background_color: window.active_background, inactive_background_color: window.inactive_background},
		tabs: clone_tabs(tabs), context_labels: ['Close Tab', 'Close Other Tabs', 'Move Tab to New Window', 'Show All Tabs']}
}
pub fn drop_edge(tab_index int, dragged_index int) DropEdge {
	return if tab_index < dragged_index { .left } else if tab_index > dragged_index { .right } else { .none }
}
pub fn (mut view SystemWindowTabs) start_drag(tab &DraggedWindowTab) DraggedWindowTab {
	view.last_dragged_tab = tab.clone()
	return tab.clone()
}
pub fn handle_tab_drop(dragged_tab &DraggedWindowTab, ix int, mut native NativeTabs) ! {
	native.update_tab_position(dragged_tab.id, ix)!
}
pub fn (mut view SystemWindowTabs) drop_tab(dragged_tab &DraggedWindowTab, ix int, mut native NativeTabs) ! {
	view.last_dragged_tab = none
	handle_tab_drop(dragged_tab, ix, mut native)!
}
pub fn handle_right_click_action(tabs &[]Tab, selected_id u64, other_tabs bool, action Action, mut native NativeTabs) {
	for i in 0 .. tabs.len {
		if (tabs[i].id == selected_id) != other_tabs {
			native.execute(NativeCommand{action: action, window_id: tabs[i].id}) or { continue }
		}
	}
}
pub fn (tab &TabRender) click(mut native NativeTabs) ! { native.execute(NativeCommand{action: .activate, window_id: tab.id})! }
pub fn (tab &TabRender) close(mut native NativeTabs) ! { native.execute(NativeCommand{action: .close, window_id: tab.id})! }
pub fn (tab &TabRender) context_action(index int, mut native NativeTabs) ! {
	match index {
		0 { handle_right_click_action(&tab.tabs, tab.id, false, .close, mut native) }
		1 { handle_right_click_action(&tab.tabs, tab.id, true, .close, mut native) }
		2 { handle_right_click_action(&tab.tabs, tab.id, false, .move_to_window, mut native) }
		3 { handle_right_click_action(&tab.tabs, tab.id, false, .overview, mut native) }
		else { return error('unknown native-tab context action') }
	}
}
pub fn (mut view SystemWindowTabs) mouse_up_out(mut native NativeTabs) ! {
	if tab := view.last_dragged_tab {
		id := tab.id
		view.last_dragged_tab = none
		native.execute(NativeCommand{action: .move_to_window, window_id: id})!
	}
}
pub fn (mut view SystemWindowTabs) measure_width(width f32, number_of_tabs int) bool {
	count := if number_of_tabs > 0 { number_of_tabs } else { 1 }
	new_width := width / f32(count)
	if new_width == view.measured_tab_width { return false }
	view.measured_tab_width = new_width
	view.notifications++
	return true
}
pub struct TabBarRender {
pub:
	visible bool
	tabs []TabRender
	background u32
	height f32
	scroll_offset f32
	plus_action Action = .open_recent
	create_new_window bool = true
	debug_selector string = 'system-window-tabs'
	scroll_id string = 'window tabs'
	actions []Action
}
pub fn (view &SystemWindowTabs) render(window &WindowSnapshot, enabled bool, settings ItemSettings) TabBarRender {
	mut tabs := clone_tabs(&window.tabs)
	if tabs.len == 0 { tabs << Tab{id: window.id, title: window.title.clone()} }
	mut rendered := []TabRender{}
	for i in 0 .. tabs.len { tab := tabs[i].clone(); rendered << view.render_tab(i, &tab, &tabs, window, settings) }
	visible := (window.tab_bar_visible || window.controller_visible) && (enabled || rendered.len > 1)
	return TabBarRender{visible: visible, tabs: rendered, background: window.inactive_background,
		height: window.container_height, scroll_offset: view.scroll_offset,
		actions: registered_actions(tabs.len, window.tab_group_count)}
}
fn clone_tabs(tabs &[]Tab) []Tab {
	mut result := []Tab{cap: tabs.len}
	for i in 0 .. tabs.len { result << tabs[i].clone() }
	return result
}
