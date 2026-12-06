// SPDX-License-Identifier: GPL-3.0-or-later
module applicationmenu

import sync.arc

/// Activates the menu on the right in the client-side application menu.
///
/// Does not apply to platform menu bars (e.g. on macOS).
pub struct ActivateMenuRight {}

/// Activates the menu on the left in the client-side application menu.
///
/// Does not apply to platform menu bars (e.g. on macOS).
pub struct ActivateMenuLeft {}

pub enum ActivateDirection {
	left
	right
}

/// Opens the named menu in the client-side application menu.
///
/// Does not apply to platform menu bars (e.g. on macOS).
pub struct OpenApplicationMenu {
pub:
	name string
}

pub enum ItemKind {
	separator
	action
	submenu
	system_menu
}

pub struct MenuItem {
pub:
	kind        ItemKind
	name        string
	action      string
	checked     bool
	disabled    bool
	items       []MenuChild
	descendants []MenuChild
}

pub struct Menu {
pub:
	name  string
	items []MenuItem
}

pub struct NativeLease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct Handle {
	owner arc.Arc[NativeLease]
}

pub fn handle(id u64, release fn (u64)) Handle { return Handle{arc.new(NativeLease{id, release})} }

pub fn (handle &Handle) id() u64 { return handle.owner.get().id }

pub enum Timing {
	deferred
	next_frame_then_deferred
}

// Native queue operations own their Handle until dispatch or cancellation.
pub interface Runtime {
mut:
	menus() []Menu
	create_handle() !Handle
	observe_settings() !Handle
	is_deployed(handle &Handle) bool
	hide(handle &Handle)
	queue_show(handle Handle, timing Timing)
	notify()
	propagate()
	focused() ?u64
}

pub struct Settings {
pub:
	disable_ai          bool
	show_menus          bool
	open_menus_on_hover bool
	accessible_mode     bool
	macos               bool
	cross_platform_menu bool
}

pub struct MenuEntry {
pub:
	menu   Menu
	handle Handle
}

pub struct ApplicationMenu {
mut:
	entries               []MenuEntry
	pending_menu_open     ?string
	disable_ai            bool
	settings_subscription Handle
}

pub fn new(settings Settings, mut runtime Runtime) !ApplicationMenu {
	menus := runtime.menus()
	entries := build_entries(&menus, mut runtime)!
	subscription := runtime.observe_settings()!
	return ApplicationMenu{ entries: entries, disable_ai: settings.disable_ai, settings_subscription: subscription }
}

pub fn build_entries(menus &[]Menu, mut runtime Runtime) ![]MenuEntry {
	mut entries := []MenuEntry{}
	for ix in 0 .. menus.len {
		entry_handle := runtime.create_handle()!
		entries << MenuEntry{menus[ix].clone(), entry_handle}
	}
	return entries
}

pub fn (mut app ApplicationMenu) settings_changed(settings Settings, mut runtime Runtime) ! {
	if settings.disable_ai != app.disable_ai {
		app.disable_ai = settings.disable_ai
		for ix in 0 .. app.entries.len {
			entry := &app.entries[ix]
			if runtime.is_deployed(&entry.handle) { runtime.hide(&entry.handle) }
		}
		menus := runtime.menus()
		app.entries = build_entries(&menus, mut runtime)!
	}
	runtime.notify()
}

pub fn sanitize_menu_items(items &[]MenuItem) []MenuItem {
	mut cleaned := []MenuItem{}
	mut last_was_separator := false
	for ix in 0 .. items.len {
		item := &(*items)[ix]
		match item.kind {
			.separator {
				if !last_was_separator {
					cleaned << item.clone()
					last_was_separator = true
				}
			}
			.submenu {
				// Skip empty submenus
				if item.items.len > 0 {
					cleaned << item.clone()
					last_was_separator = false
				}
			}
			else {
				cleaned << item.clone()
				last_was_separator = false
			}
		}
	}
	// Remove trailing separator
	if cleaned.len > 0 && cleaned[cleaned.len - 1].kind == .separator { cleaned.delete_last() }
	return cleaned
}

pub struct ContextMenu {
pub:
	focus ?u64
	items []MenuItem
}

pub fn build_menu_from_items(entry MenuEntry, mut runtime Runtime) ContextMenu {
	// Grab current focus handle so menu can shown items in context with the focused element
	focus := runtime.focused()
	sanitized := sanitize_menu_items(&entry.menu.items)
	mut items := []MenuItem{}
	for ix in 0 .. sanitized.len {
		item := &sanitized[ix]
		match item.kind {
			.separator, .action { items << item.clone() }
			.submenu {
				for child_ix in 0 .. item.items.len {
					child := &item.items[child_ix]
					match child.kind {
						.separator, .action {
							items << MenuItem{ kind: child.kind, name: child.name.clone(), action: child.action.clone(), checked: child.checked, disabled: child.disabled }
						}
						.submenu {}
						.system_menu {
							// A system menu doesn't make sense in this context, so ignore it
						}
					}
				}
			}
			.system_menu {
				// A system menu doesn't make sense in this context, so ignore it
			}
		}
	}
	return ContextMenu{focus, items}
}

pub struct MenuControl {
pub:
	id          string
	popover_id  string
	trigger_id  string
	label       string
	icon        string
	aria_label  string
	tooltip     string
	subtle      bool = true
	small       bool = true
	tab_index   int
	occlude     bool = true
	handle      Handle
	entry       MenuEntry
	all_handles []Handle
}

pub fn (app &ApplicationMenu) render_application_menu(entry &MenuEntry) MenuControl {
	// Application menu must have same ids as first menu item in standard menu
	return MenuControl{
		id:         '${entry.menu.name}-menu-item'
		popover_id: '${entry.menu.name}-menu-popover'
		trigger_id: '${entry.menu.name}-menu-trigger'
		icon:       'Menu'
		aria_label: 'Application menu'
		tooltip:    'Open Application Menu'
		handle:     entry.handle.clone()
		entry:      entry.clone()
	}
}

pub fn (app &ApplicationMenu) render_standard_menu(entry &MenuEntry) MenuControl {
	mut all_handles := []Handle{}
	for ix in 0 .. app.entries.len { all_handles << app.entries[ix].handle.clone() }
	return MenuControl{
		id:          '${entry.menu.name}-menu-item'
		popover_id:  '${entry.menu.name}-menu-popover'
		trigger_id:  '${entry.menu.name}-menu-trigger'
		label:       entry.menu.name.clone()
		handle:      entry.handle.clone()
		entry:       entry.clone()
		all_handles: all_handles
	}
}

pub fn (app &ApplicationMenu) hover(index int, hover_enter bool, settings Settings, mut runtime Runtime) {
	if index < 0 || index >= app.entries.len { return }
	control := app.render_standard_menu(&app.entries[index])
	control.hover(hover_enter, settings, mut runtime)
}

// A rendered hover callback retains the handles from its render, just like the
// Rust move closure. It remains valid if the live menu entries are rebuilt.
pub fn (control &MenuControl) hover(hover_enter bool, settings Settings, mut runtime Runtime) {
	if !hover_enter || runtime.is_deployed(&control.handle) { return }
	mut any_deployed := false
	for ix in 0 .. control.all_handles.len {
		if runtime.is_deployed(&control.all_handles[ix]) {
			any_deployed = true
			break
		}
	}
	if !open_menus_on_hover(settings) && !any_deployed { return }
	for ix in 0 .. control.all_handles.len { runtime.hide(&control.all_handles[ix]) }
	// We need to defer this so that this menu handle can take focus from the previous menu
	runtime.queue_show(control.handle.clone(), .deferred)
}

pub fn (mut app ApplicationMenu) open_menu(action &OpenApplicationMenu) {
	app.pending_menu_open = action.name.clone()
}

pub fn (mut app ApplicationMenu) navigate_menus_in_direction(direction ActivateDirection, mut runtime Runtime) {
	mut current_index := -1
	for ix in 0 .. app.entries.len {
		if runtime.is_deployed(&app.entries[ix].handle) {
			current_index = ix
			break
		}
	}
	if current_index < 0 {
		// No menu is open, so there is nothing to switch between. Let the
		// arrow key continue to the title bar's toolbar navigation so it
		// can move focus between title bar controls. Without this, the
		// `left`/`right` bindings in the `ApplicationMenu` context would
		// silently swallow the key as a no-op.
		runtime.propagate()
		return
	}
	mut next_index := current_index + 1
	if direction == .left {
		next_index = current_index - 1
		if next_index < 0 { next_index = app.entries.len - 1 }
	} else if next_index >= app.entries.len {
		next_index = 0
	}

	runtime.hide(&app.entries[current_index].handle)
	// We need to defer this so that this menu handle can take focus from the previous menu
	runtime.queue_show(app.entries[next_index].handle.clone(), .deferred)
}

pub fn (app &ApplicationMenu) all_menus_shown(settings Settings, mut runtime Runtime) bool {
	if show_menus(settings) || app.pending_menu_open != none { return true }
	for ix in 0 .. app.entries.len {
		if runtime.is_deployed(&app.entries[ix].handle) { return true }
	}
	// In accessible mode, keep the full menu bar expanded so every menu
	// is individually reachable and labeled for assistive technology.
	return settings.accessible_mode
}

pub fn show_menus(settings Settings) bool {
	return settings.show_menus && (!settings.macos || settings.cross_platform_menu)
}

pub fn open_menus_on_hover(settings Settings) bool { return settings.open_menus_on_hover }

pub struct MenuBar {
pub:
	key_context string = 'ApplicationMenu'
	flex_row    bool   = true
	gap_x       int    = 1
	controls    []MenuControl
}

pub fn (mut app ApplicationMenu) render(settings Settings, mut runtime Runtime) MenuBar {
	all_shown := app.all_menus_shown(settings, mut runtime)
	if pending := app.pending_menu_open {
		app.pending_menu_open = none
		for ix in 0 .. app.entries.len {
			entry := &app.entries[ix]
			if entry.menu.name != pending || runtime.is_deployed(&entry.handle) { continue }
			mut hides := 0
			for other_ix in 0 .. app.entries.len {
				other := &app.entries[other_ix]
				if other.menu.name != pending && runtime.is_deployed(&other.handle) {
					runtime.hide(&other.handle)
					hides++
				}
			}
			if hides == 0 {
				// We need to wait for the next frame to show all menus first,
				// before we can handle show/hide operations
				runtime.queue_show(entry.handle.clone(), .next_frame_then_deferred)
			} else {
				// Since menus are already shown, we can directly handle show/hide operations
				runtime.queue_show(entry.handle.clone(), .deferred)
			}
			break
		}
	}
	mut controls := []MenuControl{}
	if !all_shown && app.entries.len > 0 {
		control := app.render_application_menu(&app.entries[0])
		controls << control
	}
	if all_shown {
		for ix in 0 .. app.entries.len {
			control := app.render_standard_menu(&app.entries[ix])
			controls << control
		}
	}
	return MenuBar{ controls: controls }
}

// Submenu trees are stored in an owned flat arena. Child indices refer to this
// MenuItem's descendants, so no returned view can outlive its owning menu.
// The source renders exactly one submenu level; deeper submenu nodes are kept
// for faithful ownership but ignored by build_menu_from_items.
pub struct MenuChild {
pub:
	kind     ItemKind
	name     string
	action   string
	checked  bool
	disabled bool
	children []int
}

pub fn (item &MenuChild) clone() MenuChild {
	return MenuChild{ kind: item.kind, name: item.name.clone(), action: item.action.clone(), checked: item.checked, disabled: item.disabled, children: item.children.clone() }
}

pub fn (item &MenuItem) clone() MenuItem {
	mut children := []MenuChild{}
	mut descendants := []MenuChild{}
	for ix in 0 .. item.items.len { children << item.items[ix].clone() }
	for ix in 0 .. item.descendants.len { descendants << item.descendants[ix].clone() }
	return MenuItem{ kind: item.kind, name: item.name.clone(), action: item.action.clone(), checked: item.checked, disabled: item.disabled, items: children, descendants: descendants }
}

pub fn (menu &Menu) clone() Menu {
	mut items := []MenuItem{}
	for ix in 0 .. menu.items.len { items << menu.items[ix].clone() }
	return Menu{menu.name.clone(), items}
}

pub fn (handle &Handle) clone() Handle { return Handle{handle.owner.clone()} }

pub fn (entry &MenuEntry) clone() MenuEntry {
	return MenuEntry{entry.menu.clone(), entry.handle.clone()}
}
