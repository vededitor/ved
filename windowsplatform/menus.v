module windowsplatform

fn (platform &Platform) build_dock_menus(menus []MenuItem) []DockMenu {
	defer { drop_owned(menus) }
	mut actions := []DockMenu{}
	for index in 0 .. menus.len {
		reply := platform.owner.get().backend.call(NativeCall{ op: .dock_menu_new, objects: [menus[index].object.clone()] }) or {
			platform.owner.get().backend.log(.error, err.msg())
			continue
		}
		defer { drop_owned(reply) }
		if reply.dock_menus.len == 0 {
			platform.owner.get().backend.log(.error, 'DockMenuItem.new returned no dock menu')
			continue
		}
		actions << reply.dock_menus[0].clone()
	}
	return actions
}

fn descriptions(menus &[]DockMenu) []DockDescription {
	mut result := []DockDescription{cap: menus.len}
	for index in 0 .. menus.len {
		result << DockDescription{ name: menus[index].name.clone(), description: menus[index].description.clone() }
	}
	return result
}

pub fn (platform &Platform) set_dock_menus(menus []MenuItem) {
	actions := platform.build_dock_menus(menus)
	mut guard := platform.owner.get().inner.owner.get().borrow_mut()
	mut old := []DockMenu{}
	for guard.data.dock.len > 0 { old << guard.data.dock.pop() }
	guard.data.dock = actions
	dock := descriptions(&guard.data.dock)
	recent := guard.data.recent.clone()
	drop_owned(guard)
	drop_owned(old)
	mut task := queue_job(&platform.owner.get().backend, .background, JobPayload{ kind: .jump_list, dock: dock, entries: recent })
	task.detach()
}

pub fn (platform &Platform) update_jump_list(menus []MenuItem, entries []WorkspaceEntry) Task {
	actions := platform.build_dock_menus(menus)
	mut guard := platform.owner.get().inner.owner.get().borrow_mut()
	mut old := []DockMenu{}
	for guard.data.dock.len > 0 { old << guard.data.dock.pop() }
	guard.data.dock = actions
	guard.data.recent = entries
	dock := descriptions(&guard.data.dock)
	recent := guard.data.recent.clone()
	drop_owned(guard)
	drop_owned(old)
	return queue_job(&platform.owner.get().backend, .background, JobPayload{ kind: .jump_list, dock: dock, entries: recent })
}

pub fn (platform &Platform) set_dock_menu(menus []MenuItem) { platform.set_dock_menus(menus) }

pub fn (platform &Platform) platform_update_jump_list(menus []MenuItem, entries []WorkspaceEntry) Task {
	return platform.update_jump_list(menus, entries)
}
