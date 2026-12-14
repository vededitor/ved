// SPDX-License-Identifier: GPL-3.0-or-later
module workspacestatusbar

import sync.arc

pub enum SidebarSide {
	left
	right
}

pub enum Decorations {
	server
	client
}

pub enum Platform {
	linux
	macos
	windows
	other
}

pub struct Window implements Copy {
pub:
	decorations  Decorations
	platform     Platform
	wayland      bool
	scale_factor f32 = 1
	tiled_bottom bool
	tiled_left   bool
	tiled_right  bool
}

pub struct Theme implements Copy {
pub:
	background u32
	rounding   f32
	base08_rem f32
	base04_rem f32
}

pub struct FocusHandle implements Owned {
pub:
	id u64
}

pub interface ItemHandle {
	native_id() u64
}

pub interface Fs {
	native_name() string
}

pub interface SettingsContent {
	kind() string
}

pub interface HideAction {
	apply(mut settings SettingsContent) !
}

pub struct Pane implements Drop {
pub mut:
	active_items []arc.Arc[ItemHandle]
}

pub fn (mut pane Pane) drop() {
	for pane.active_items.len > 0 {
		mut item := pane.active_items.pop()
		item.drop()
	}
	unsafe { pane.active_items.free() }
}

pub struct MultiWorkspace implements Owned {
pub mut:
	enabled           bool
	sidebar_open      bool
	side              SidebarSide
	has_notifications bool
}

pub struct MultiWorkspaceOption implements Drop {
pub mut:
	values []arc.Arc[MultiWorkspace]
}

pub fn (mut value MultiWorkspaceOption) drop() {
	for value.values.len > 0 {
		mut owner := value.values.pop()
		owner.drop()
	}
	unsafe { value.values.free() }
}

pub struct FocusSnapshot implements Drop {
pub mut:
	values []arc.Arc[FocusHandle]
}

pub fn (mut snapshot FocusSnapshot) drop() {
	for snapshot.values.len > 0 {
		mut owner := snapshot.values.pop()
		owner.drop()
	}
	unsafe { snapshot.values.free() }
}

pub struct HideSetting implements Drop {
pub mut:
	values []HideStatusItem
}

pub fn (mut setting HideSetting) drop() {
	for setting.values.len > 0 { drop_owned(setting.values.pop()) }
	unsafe { setting.values.free() }
}

pub interface StatusItemView {
	type_id() u64
	render() !Node
	/// Returns metadata describing how this item can be hidden from the
	/// status bar by writing to the user settings file.
	///
	/// Implementors that return `None` must be inherently conditional on
	/// another user-exposed setting; otherwise, they should return `Some` so
	/// that the status bar can show a "Hide Button" entry in its
	/// right-click menu.
	hide_setting() !HideSetting
	/// Event callback that is triggered when the active pane item changes.
mut:
	set_active_pane_item(active &[]arc.Arc[ItemHandle]) !
}

pub struct StatusItemViewHandle implements Drop {
	owner arc.Arc[StatusItemView]
}

pub fn status_item(item StatusItemView) StatusItemViewHandle {
	return StatusItemViewHandle{ owner: arc.new(item) }
}

pub fn (mut item StatusItemViewHandle) drop() { item.owner.drop() }

pub fn (item &StatusItemViewHandle) clone() StatusItemViewHandle {
	return StatusItemViewHandle{ owner: item.owner.clone() }
}

pub fn (item &StatusItemViewHandle) to_any() AnyView { return AnyView{ owner: item.owner.clone() } }

pub fn (item &StatusItemViewHandle) set_active_pane_item(active &[]arc.Arc[ItemHandle]) ! {
	mut view := unsafe { item.owner.get() }
	view.set_active_pane_item(active)!
}

pub fn (item &StatusItemViewHandle) hide_setting() !HideSetting {
	return item.owner.get().hide_setting()!
}

pub struct AnyView implements Drop {
	owner arc.Arc[StatusItemView]
}

pub fn (mut view AnyView) drop() { view.owner.drop() }

pub fn (view &'a AnyView) read['a]() &'a StatusItemView { return view.owner.get() }

pub fn any_view_from(item &StatusItemViewHandle) AnyView { return item.to_any() }

pub interface SubscriptionResource {
mut:
	cancel()
}

pub struct Subscription implements Drop {
mut:
	resources []SubscriptionResource
}

pub fn subscription(resource SubscriptionResource) Subscription {
	return Subscription{ resources: [resource] }
}

pub fn (mut lease Subscription) drop() {
	for lease.resources.len > 0 {
		mut resource := lease.resources.pop()
		resource.cancel()
		drop_owned(resource)
	}
	unsafe { lease.resources.free() }
}

pub struct Node implements Drop {
pub mut:
	kind       string
	id         string
	styles     []string
	children   []Node
	views      []AnyView
	hide_menus []HideMenu
	toggles    []SidebarToggle
}

pub struct HideMenu implements Drop {
pub:
	id   string
	view AnyView
	hide HideStatusItem
}

pub fn (mut menu HideMenu) drop() {
	menu.view.drop()
	menu.hide.drop()
}

pub fn (menu &HideMenu) build() ContextMenu {
	return add_hide_button_entry(ContextMenu{}, menu.hide.clone())
}

pub struct ContextMenu implements Drop {
pub mut:
	entries []MenuEntry
}

pub struct MenuEntry implements Drop {
pub:
	label         string = 'Hide Button'
	checked       bool
	icon_position string = 'start'
	action_names  []string
	hide          HideStatusItem
}

pub fn (mut entry MenuEntry) drop() { entry.hide.drop() }

pub fn (entry &MenuEntry) invoke(host &Host) ! { entry.hide.apply(host)! }

pub struct SidebarToggle {
pub:
	id               string = 'sidebar-status-toggle-menu'
	anchor           string
	attach           string
	button_id        string = 'toggle-workspace-sidebar'
	icon             string
	icon_size        string = 'small'
	tab_index        int
	aria_label       string = 'Open threads sidebar'
	indicator        bool
	indicator_color  string = 'accent'
	indicator_border u32
	tooltip          string = 'Open Threads Sidebar'
	tooltip_action   string = 'ToggleWorkspaceSidebar'
	divider_before   bool
	divider_after    bool
	styles           []string = ['h_flex', 'gap_0p5', 'divider:vertical:border']
}

pub fn (_ &SidebarToggle) click(host &Host) ! {
	mut root := host.root_multi_workspace()!
	defer { root.drop() }
	if root.values.len > 0 { host.toggle_sidebar(&root.values[0])! }
}

pub struct RenderTree implements Drop {
pub:
	id                   string = 'status-bar'
	role                 string = 'toolbar'
	aria_label           string = 'Status bar'
	key_context          string = 'StatusBar'
	tab_group            bool   = true
	focus                arc.Arc[FocusHandle]
	binding              KeyDownBinding
	styles               []string = ['h_flex', 'w_full', 'justify_between']
	gap_rem              f32
	padding_rem          f32
	background           u32
	rounded_bottom_left  f32
	rounded_bottom_right f32
	margin_bottom        f32
	margin_top           f32
	border_bottom        f32
	border_color         u32
	left                 Node
	right                Node
}

pub fn (mut tree RenderTree) drop() {
	tree.focus.drop()
	tree.binding.drop()
	tree.left.drop()
	tree.right.drop()
}

// GPUI, SettingsContent, filesystem and drawing remain explicit native services.
pub interface Host {
	new_focus_handle() !arc.Arc[FocusHandle]
	observe_pane(pane &arc.Arc[Pane], listener PaneObserver) !Subscription
	notify(status &arc.Arc[StatusBarState]) !
	global_fs() !arc.Arc[Fs]
	update_settings_file(fs arc.Arc[Fs], hide HideStatusItem) !
	focused() !FocusSnapshot
	focus_next() !
	focus_previous() !
	focus_contains(parent &arc.Arc[FocusHandle], child &arc.Arc[FocusHandle]) !bool
	focus(handle &arc.Arc[FocusHandle]) !
	stop_propagation() !
	root_multi_workspace() !MultiWorkspaceOption
	toggle_sidebar(workspace &arc.Arc[MultiWorkspace]) !
	render(tree RenderTree) !
}

pub struct MissingHost {}

pub fn (_ &MissingHost) new_focus_handle() !arc.Arc[FocusHandle] {
	return error('GPUI focus adapter unavailable')
}

pub fn (_ &MissingHost) observe_pane(_ &arc.Arc[Pane], _ PaneObserver) !Subscription {
	return error('pane observation adapter unavailable')
}

pub fn (_ &MissingHost) notify(_ &arc.Arc[StatusBarState]) ! {
	return error('GPUI notification adapter unavailable')
}

pub fn (_ &MissingHost) global_fs() !arc.Arc[Fs] {
	return error('global filesystem adapter unavailable')
}

pub fn (_ &MissingHost) update_settings_file(_ arc.Arc[Fs], _ HideStatusItem) ! {
	return error('settings persistence adapter unavailable')
}

pub fn (_ &MissingHost) focused() !FocusSnapshot {
	return error('focused control adapter unavailable')
}

pub fn (_ &MissingHost) focus_next() ! { return error('focus next adapter unavailable') }

pub fn (_ &MissingHost) focus_previous() ! { return error('focus previous adapter unavailable') }

pub fn (_ &MissingHost) focus_contains(_ &arc.Arc[FocusHandle], _ &arc.Arc[FocusHandle]) !bool {
	return error('focus containment adapter unavailable')
}

pub fn (_ &MissingHost) focus(_ &arc.Arc[FocusHandle]) ! {
	return error('focus restore adapter unavailable')
}

pub fn (_ &MissingHost) stop_propagation() ! {
	return error('event propagation adapter unavailable')
}

pub fn (_ &MissingHost) root_multi_workspace() !MultiWorkspaceOption {
	return error('window root adapter unavailable')
}

pub fn (_ &MissingHost) toggle_sidebar(_ &arc.Arc[MultiWorkspace]) ! {
	return error('sidebar toggle adapter unavailable')
}

pub fn (_ &MissingHost) render(_ RenderTree) ! {
	return error('GPUI status bar renderer unavailable')
}

pub fn (mut node Node) drop() {
	for node.children.len > 0 { drop_owned(node.children.pop()) }
	for node.views.len > 0 { drop_owned(node.views.pop()) }
	for node.hide_menus.len > 0 { drop_owned(node.hide_menus.pop()) }
	unsafe {
		node.children.free()
		node.views.free()
		node.hide_menus.free()
		node.toggles.free()
	}
}

pub fn (mut menu ContextMenu) drop() {
	for menu.entries.len > 0 { drop_owned(menu.entries.pop()) }
	unsafe { menu.entries.free() }
}
