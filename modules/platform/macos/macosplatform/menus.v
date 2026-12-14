// SPDX-License-Identifier: Apache-2.0
module macosplatform

import sync.arc

pub fn create_menu_bar(owner &Platform, menus &[]Menu, delegate &arc.Arc[macosplatform.Resource], mut actions []Action, keymap &arc.Arc[macosplatform.Resource]) arc.Arc[macosplatform.Resource] {
	host := owner.get().host
	bar := host.object(NativeCall{ op: .new_menu })
	host.perform(NativeCall{ op: .set_menu_delegate, objects: [bar.clone(), delegate.clone()] })
	for i := 0; i < menus.len; i++ {
		menu := host.object(NativeCall{ op: .new_menu })
		host.perform(NativeCall{ op: .set_menu_title, objects: [menu.clone()], texts: [menus[i].name.clone()] })
		host.perform(NativeCall{ op: .set_menu_delegate, objects: [menu.clone(), delegate.clone()] })
		for j := 0; j < menus[i].items.len; j++ {
			item := create_menu_item(owner, &menus[i].items[j], delegate, mut actions, keymap)
			host.perform(NativeCall{ op: .menu_add_item, objects: [menu.clone(), item] })
		}
		item := host.object(NativeCall{ op: .new_menu_item })
		host.perform(NativeCall{ op: .menu_set_title, objects: [item.clone()], texts: [menus[i].name.clone()] })
		host.perform(NativeCall{ op: .menu_set_submenu, objects: [item.clone(), menu.clone()] })
		host.perform(NativeCall{ op: .menu_add_item, objects: [bar.clone(), item] })
		if menus[i].name == 'Window' {
			host.perform(NativeCall{ op: .set_windows_menu, objects: [
				application(owner),
				menu.clone(),
			] })
		}
		drop_owned(menu)
	}
	return bar
}

pub fn create_dock_menu(owner &Platform, items []MenuItem, delegate &arc.Arc[macosplatform.Resource], mut actions []Action, keymap &arc.Arc[macosplatform.Resource]) arc.Arc[macosplatform.Resource] {
	config := Menu{ items: items }
	menu := owner.get().host.object(NativeCall{ op: .new_menu })
	owner.get().host.perform(NativeCall{ op: .set_menu_delegate, objects: [
		menu.clone(),
		delegate.clone(),
	] })
	for i := 0; i < config.items.len; i++ {
		item := create_menu_item(owner, &config.items[i], delegate, mut actions, keymap)
		owner.get().host.perform(NativeCall{ op: .menu_add_item, objects: [
			menu.clone(),
			item,
		] })
	}
	return menu
}

fn action_selector(action ?OsAction) string {
	if value := action {
		return match value {
			.cut { 'cut:' }
			.copy { 'copy:' }
			.paste { 'paste:' }
			.select_all { 'selectAll:' }
			.undo, .redo { 'handleGPUIMenuItem:' }
		}
	}
	return 'handleGPUIMenuItem:'
}

pub fn preferred_binding(bindings &[]Binding) ?int {
	if bindings.len == 0 { return none }
	contexts := [KeyContext{ tags: ['Workspace', 'Pane', 'Editor'] }]
	for i := 0; i < bindings.len; i++ {
		if bindings[i].predicates.len == 0 || bindings[i].predicates[0].evaluate(&bindings[i].predicates[0].native, &contexts) {
			return i
		}
	}
	return 0
}

pub fn create_menu_item(owner &Platform, config &MenuItem, delegate &arc.Arc[macosplatform.Resource], mut actions []Action, keymap &arc.Arc[macosplatform.Resource]) arc.Arc[macosplatform.Resource] {
	host := owner.get().host
	match config.kind {
		.separator { return host.object(NativeCall{ op: .separator_item }) }
		.action {
			assert config.actions.len == 1, 'action menu item requires exactly one action'
			// Earlier bindings intentionally take precedence for menu equivalents.
			// https://github.com/zed-industries/zed/issues/23621
			bindings := host.bindings(keymap.get(), &config.actions[0])
			defer { drop_owned(bindings) }
			selected := preferred_binding(&bindings)
			mut key := ''
			mut mask := Modifiers{}
			mut single := false
			if index := selected {
				if bindings[index].strokes.len == 1 {
					single = true
					mask = bindings[index].strokes[0].modifiers
					key = host.text(NativeCall{ op: .key_to_menu_equivalent, texts: [bindings[index].strokes[0].key.clone()] })
				}
			}
			// Undo/redo use our responder: native undo:/redo: stay disabled without
			// an NSTextView/NSTextField to enable them.
			item := host.object(NativeCall{ op: .new_action_menu_item, texts: [
				config.name.clone(),
				action_selector(config.os_action),
				key,
			] })
			if single {
				if os_version(&host).at_least(12, 0, 0) {
					host.perform(NativeCall{ op: .disable_key_localization, objects: [item.clone()] })
				}
				host.perform(NativeCall{ op: .set_modifier_mask, objects: [item.clone()], modifiers: mask })
			}
			if config.checked {
				host.perform(NativeCall{ op: .set_item_checked, objects: [item.clone()], flag: true })
			}
			host.perform(NativeCall{ op: .set_item_enabled, objects: [item.clone()], flag: !config.disabled })
			host.perform(NativeCall{ op: .set_item_tag, objects: [item.clone()], number: i64(actions.len) })
			actions << config.actions[0].clone()
			return item
		}
		.submenu, .system_menu {
			item := host.object(NativeCall{ op: .new_menu_item })
			submenu := host.object(NativeCall{ op: .new_menu })
			host.perform(NativeCall{ op: .set_menu_delegate, objects: [
				submenu.clone(),
				delegate.clone(),
			] })
			if config.kind == .submenu {
				for i := 0; i < config.items.len; i++ {
					child := create_menu_item(owner, &config.items[i], delegate, mut actions, keymap)
					host.perform(NativeCall{ op: .menu_add_item, objects: [
						submenu.clone(),
						child,
					] })
				}
			}
			host.perform(NativeCall{ op: .menu_set_submenu, objects: [item.clone(), submenu] })
			if config.kind == .submenu {
				host.perform(NativeCall{ op: .set_item_enabled, objects: [item.clone()], flag: !config.disabled })
			}
			host.perform(NativeCall{ op: .menu_set_title, objects: [item.clone()], texts: [config.name.clone()] })
			if config.kind == .system_menu {
				host.perform(NativeCall{ op: .set_services_menu, objects: [
					application(owner),
					item.clone(),
				] })
			}
			return item
		}
	}
}

struct MenuTransfer implements Owned {
mut:
	values []Menu
}

fn take_menu(mut values []Menu) Menu { return values.pop() }

pub fn set_menus(owner &Platform, menus []Menu, keymap &arc.Arc[macosplatform.Resource]) {
	mut incoming := MenuTransfer{ values: menus }
	app := application(owner)
	delegate := owner.get().host.object(NativeCall{ op: .delegate, objects: [app.clone()] })
	mut guard := owner.get().borrow_mut()
	bar := create_menu_bar(owner, &incoming.values, &delegate, mut guard.data.menu_actions, keymap)
	drop_owned(guard)
	drop_owned(delegate)
	owner.get().host.perform(NativeCall{ op: .set_main_menu, objects: [app, bar] })
	mut old := []Menu{}
	mut state := owner.get().borrow_mut()
	for state.data.menus.len > 0 { old << state.data.menus.pop() }
	for incoming.values.len > 0 { state.data.menus << take_menu(mut incoming.values) }
	state.data.menus.reverse_in_place()
	state.data.menus_set = true
	drop_owned(state)
	drop_owned(old)
}

pub fn get_menus(owner &Platform) ?[]Menu {
	guard := owner.get().borrow_mut()
	if !guard.data.menus_set {
		drop_owned(guard)
		return none
	}
	mut menus := []Menu{}
	for i := 0; i < guard.data.menus.len; i++ { menus << guard.data.menus[i].clone() }
	drop_owned(guard)
	return menus
}

pub fn set_dock_menu(owner &Platform, items []MenuItem, keymap &arc.Arc[macosplatform.Resource]) {
	delegate := owner.get().host.object(NativeCall{ op: .delegate, objects: [application(owner)] })
	mut old := []arc.Arc[macosplatform.Resource]{}
	mut guard := owner.get().borrow_mut()
	menu := create_dock_menu(owner, items, &delegate, mut guard.data.menu_actions, keymap)
	for guard.data.dock_menu.len > 0 { old << guard.data.dock_menu.pop() }
	guard.data.dock_menu << menu
	drop_owned(guard)
	drop_owned(delegate)
	drop_owned(old)
}
