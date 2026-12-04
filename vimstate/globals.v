// SPDX-License-Identifier: GPL-3.0-or-later
module vimstate

import sync.arc

pub fn register(mut app AppState, host &Host) Registration {
	app.globals = VimGlobals{}
	host.install_observer(.keystrokes)
	host.install_observer(.new_registers_workspace)
	host.install_observer(.new_marks_workspace)
	host.install_observer(.settings)
	host.install_observer(.new_workspace)
	return Registration{}
}

pub fn (mut registration Registration) on_keystroke(mut app AppState, action &[]ActionBox) {
	if action.len == 0 { return }
	cloned := action[0].clone()
	app.globals.observe_action(cloned.clone())
	drop_owned(cloned)
}

pub fn (mut registration Registration) on_new_workspace(kind ObserveKind, mut app AppState, workspace &arc.Arc[vimstate.Resource], host &Host) {
	match kind {
		.new_registers_workspace { register_registers_view(workspace, host) }
		.new_marks_workspace { register_marks_view(workspace, host) }
		.new_workspace { app.globals.register_workspace(workspace, host) }
		else {}
	}
}

pub fn (mut registration Registration) on_settings(mut app AppState, host &Host) {
	enabled := host.vim_enabled()
	if previous := registration.was_enabled {
		if previous == enabled { return }
	}
	registration.was_enabled = enabled
	if enabled {
		host.set_vim_keybindings(true)
		host.show_namespace(true)
		host.set_command_interceptor(true)
		windows := host.multi_workspaces()
		for i in 0 .. windows.len {
			for j in 0 .. windows[i].workspaces.len {
				app.globals.register_workspace(&windows[i].workspaces[j], host)
			}
		}
		drop_owned(windows)
	} else {
		host.set_vim_keybindings(false)
		app.globals = VimGlobals{}
		host.set_command_interceptor(false)
		host.show_namespace(false)
	}
}

pub fn (mut globals VimGlobals) register_workspace(workspace &arc.Arc[vimstate.Resource], host &Host) {
	id := host.entity_id(workspace.get())
	owner := new_marks_state(workspace, host)
	mut found := -1
	for i in 0 .. globals.marks.len {
		if globals.marks[i].workspace_id == id {
			found = i
			break
		}
	}
	entry := MarksOwner{ workspace_id: id, owner: owner }
	if found >= 0 { globals.marks[found] = entry } else { globals.marks << entry }
	host.observe_workspace_release(workspace.get(), id)
}

pub fn (mut globals VimGlobals) on_workspace_release(id u64) {
	for i in 0 .. globals.marks.len {
		if globals.marks[i].workspace_id == id {
			globals.marks.delete(i)
			return
		}
	}
}

pub fn (mut app AppState) globals() &VimGlobals { return &app.globals }

pub fn update_globals[C, R](mut app AppState, mut context C, callback fn (mut VimGlobals, mut C) R) R {
	return callback(mut app.globals, mut context)
}

pub fn (app &'a AppState) globals_view['a]() &'a VimGlobals { return &app.globals }
