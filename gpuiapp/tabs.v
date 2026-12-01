// SPDX-License-Identifier: Apache-2.0
module gpuiapp

pub struct SystemWindowTabControllerValue {
pub mut:
	controller SystemWindowTabController
}

pub fn (_ &SystemWindowTabControllerValue) type_key() string { return 'SystemWindowTabController' }

pub fn new_tab(title string, handle WindowHandle, now i64) SystemWindowTab {
	return SystemWindowTab{ id: handle.id, title: title, handle: handle, last_active_at: now }
}

pub fn new_tab_controller() SystemWindowTabController { return SystemWindowTabController{} }

pub fn init_tab_controller(mut app App) {
	app.set_global(SystemWindowTabControllerValue{ controller: new_tab_controller() })
}

pub fn (controller &SystemWindowTabController) tab_groups(inspect fn (&map[int][]SystemWindowTab)) {
	inspect(&controller.groups)
}

pub fn (controller &SystemWindowTabController) tabs(id u64, inspect fn (&[]SystemWindowTab)) bool {
	for group in controller.groups.keys() {
		for index in 0 .. controller.groups[group].len {
			if controller.groups[group][index].id == id {
				// A validated map projection is borrowed only for this inspector.
				inspect(unsafe { &controller.groups[group] })
				return true
			}
		}
	}
	return false
}

pub fn (controller &SystemWindowTabController) copy_tabs_for(id u64) ?[]SystemWindowTab {
	for group in controller.groups.keys() {
		for index in 0 .. controller.groups[group].len {
			if controller.groups[group][index].id == id {
				mut result := []SystemWindowTab{}
				for candidate in 0 .. controller.groups[group].len {
					result << clone_system_window_tab(unsafe { &controller.groups[group][candidate] })
				}
				return result
			}
		}
	}
	return none
}

fn (controller &SystemWindowTabController) adjacent_group(id u64, step int) ?WindowHandle {
	// As in Rust HashMap::keys, group iteration order is deliberately unspecified.
	groups := controller.groups.keys()
	mut current := -1
	for index, key in groups {
		for tab in controller.groups[key] {
			if tab.id == id {
				current = index
				break
			}
		}
		if current >= 0 { break }
	}
	if current < 0 { return none }
	next := (current + step + groups.len) % groups.len
	tabs := controller.groups[groups[next]]
	if tabs.len == 0 { return none }
	mut latest := 0
	for index in 1 .. tabs.len {
		if tabs[index].last_active_at >= tabs[latest].last_active_at { latest = index }
	}
	return tabs[latest].handle
}

pub fn (controller &SystemWindowTabController) get_next_tab_group_window(id u64) ?WindowHandle {
	return controller.adjacent_group(id, 1)
}

pub fn (controller &SystemWindowTabController) get_prev_tab_group_window(id u64) ?WindowHandle {
	return controller.adjacent_group(id, -1)
}

pub fn (mut controller SystemWindowTabController) init_visible(visible bool) {
	if controller.visible == none { controller.visible = visible }
}

pub fn (controller &SystemWindowTabController) is_visible() bool {
	return controller.visible or { false }
}

pub fn (mut controller SystemWindowTabController) set_visible(visible bool) {
	controller.visible = visible
}

pub fn (mut controller SystemWindowTabController) update_last_active(id u64, now i64) {
	keys := controller.groups.keys()
	for key in keys {
		for index in 0 .. controller.groups[key].len {
			if controller.groups[key][index].id == id {
				controller.groups[key][index].last_active_at = now
			}
		}
	}
}

pub fn (mut controller SystemWindowTabController) update_tab_position(id u64, position int) {
	for key in controller.groups.keys() {
		mut tabs := controller.copy_group(key)
		for index in 0 .. tabs.len {
			if tabs[index].id == id {
				if position >= 0 && position < tabs.len && index != position {
					tab := clone_system_window_tab(unsafe { &tabs[index] })
					tabs.delete(index)
					tabs.insert(position, tab)
					controller.groups[key] = tabs.clone()
				}
				return
			}
		}
	}
}

pub fn (mut controller SystemWindowTabController) update_tab_title(id u64, title string) {
	keys := controller.groups.keys()
	for key in keys {
		for index in 0 .. controller.groups[key].len {
			if controller.groups[key][index].id == id {
				if controller.groups[key][index].title != title {
					controller.groups[key][index].title = title.clone()
				}
				return
			}
		}
	}
}

pub fn (mut controller SystemWindowTabController) add_tab(id u64, tabs []SystemWindowTab) {
	mut target := -1
	mut expected := []u64{}
	for index, tab in tabs { if tab.id == id { target = index } else { expected << tab.id } }
	if target < 0 { return }
	expected.sort()
	keys := controller.groups.keys()
	for key in keys {
		mut ids := []u64{}
		for tab in controller.groups[key] { ids << tab.id }
		ids.sort()
		if ids == expected {
			controller.groups[key] << tabs[target].clone()
			return
		}
	}
	// Deliberately mirrors the source len-based group key, including its collision behavior.
	controller.groups[controller.groups.len] = tabs
}

pub fn (mut controller SystemWindowTabController) remove_tab(id u64) []SystemWindowTab {
	mut removed := []SystemWindowTab{}
	for key in controller.groups.keys() {
		mut tabs := controller.copy_group(key)
		for index in 0 .. tabs.len {
			if tabs[index].id == id {
				removed = [clone_system_window_tab(unsafe { &tabs[index] })]
				tabs.delete(index)
				break
			}
		}
		if tabs.len == 0 { controller.groups.delete(key) } else { controller.groups[key] = tabs }
	}
	return removed
}

pub fn (mut controller SystemWindowTabController) move_tab_to_new_window(id u64) {
	mut removed := controller.remove_tab(id)
	if removed.len == 0 { return }
	mut key := 0
	for existing in controller.groups.keys() { if existing >= key { key = existing + 1 } }
	controller.groups[key] = removed.clone()
}

pub fn (mut controller SystemWindowTabController) merge_all_windows(id u64) {
	mut all_tabs := controller.copy_tabs_for(id) or { return }
	initial_length := all_tabs.len
	keys := controller.groups.keys()
	for key in keys {
		for index in 0 .. controller.groups[key].len {
			// The key/index is validated above; the borrow remains tied to this source, and no map mutation occurs while it is used.
			candidate := unsafe { &controller.groups[key][index] }
			mut duplicate := false
			for initial in 0 .. initial_length {
				if all_tabs[initial] == *candidate {
					duplicate = true
					break
				}
			}
			if !duplicate { all_tabs << candidate.clone() }
		}
	}
	controller.groups.clear()
	controller.groups[0] = all_tabs
}

fn (controller &SystemWindowTabController) adjacent_tab(id u64, step int) ?WindowHandle {
	for group in controller.groups.keys() {
		for index in 0 .. controller.groups[group].len {
			if controller.groups[group][index].id == id {
				next := (index + step + controller.groups[group].len) % controller.groups[group].len
				return controller.groups[group][next].handle
			}
		}
	}
	return none
}

pub fn (controller &SystemWindowTabController) select_next_tab(id u64, mut app App) {
	handle := controller.adjacent_tab(id, 1) or { return }
	app.update_window(handle, fn (mut window Window, mut _ App) {
		window.operations << WindowOperation{ kind: .activate }
	}) or {}
}

pub fn (controller &SystemWindowTabController) select_previous_tab(id u64, mut app App) {
	handle := controller.adjacent_tab(id, -1) or { return }
	app.update_window(handle, fn (mut window Window, mut _ App) {
		window.operations << WindowOperation{ kind: .activate }
	}) or {}
}

pub fn (tab &SystemWindowTab) clone() SystemWindowTab { return clone_system_window_tab(tab) }

fn (controller &SystemWindowTabController) copy_group(key int) []SystemWindowTab {
	mut result := []SystemWindowTab{}
	for index in 0 .. controller.groups[key].len {
		// An explicit clone reads the validated map element without moving it.
		result << clone_system_window_tab(unsafe { &controller.groups[key][index] })
	}
	return result
}
