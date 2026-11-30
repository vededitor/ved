// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

pub fn terminal_view_is_renaming(view &TerminalView) bool { return view.rename_editor.len > 0 }

pub fn terminal_view_rename_editor_is_focused(view &TerminalView, mut host Host) !bool {
	if view.rename_editor.len == 0 { return false }
	reply := host.call(HostCall{ kind: .editor_snapshot, handles: view.rename_editor.clone() })!
	return reply.editors.len > 0 && reply.editors[0].focus == host.focused
}

pub fn terminal_view_finish_renaming(mut view TerminalView, save bool, mut host Host) ! {
	if view.rename_editor.len == 0 { return }
	editor := view.rename_editor.pop()
	view.rename_editor_subscription.clear()
	if save {
		reply := host.call(HostCall{ kind: .editor_snapshot, handles: [clone_native(&editor)] })!
		if reply.editors.len == 0 { return error('editor adapter did not supply the rename text') }
		new_label := unicode_trim(&reply.editors[0].text)
		mut labels := []string{}
		if new_label.len > 0 {
			terminal := host.read_terminal(&view.terminal)!
			if new_label != terminal.title { labels << new_label.clone() }
		}
		terminal_view_set_custom_title(mut view, labels, mut host)!
	}
	notify(view, mut host)!
	focus(&view.focus_handle, mut host)!
}

pub fn terminal_view_rename_terminal(mut view TerminalView, mut host Host) ! {
	terminal := host.read_terminal(&view.terminal)!
	if terminal.task.len > 0 { return }
	label := if view.custom_title.len > 0 {
		view.custom_title[0].clone()
	} else {
		terminal.title.clone()
	}
	editor := reply_handle(host.call(HostCall{ kind: .create_editor, flag: true })!)!
	subscription := reply_handle(host.call(HostCall{ kind: .subscribe_editor_blur, handles: [clone_native(&editor)], view: view.self_handle.clone() })!)!
	view.rename_editor = [clone_native(&editor)]
	view.rename_editor_subscription = [subscription]
	host_effect(HostCall{ kind: .editor_set_text, handles: [clone_native(&editor)], texts: [label] }, mut host)!
	host_effect(HostCall{ kind: .editor_select_all, handles: [clone_native(&editor)] }, mut host)!
	editor_focus(&editor, mut host)!
	notify(view, mut host)!
}

fn editor_focus(editor &NativeHandle, mut host Host) ! {
	reply := host.call(HostCall{ kind: .editor_snapshot, handles: [clone_native(editor)] })!
	if reply.editors.len == 0 { return error('editor adapter did not supply its focus handle') }
	host_effect(HostCall{ kind: .focus, handles: [clone_native(editor)], ids: [reply.editors[0].focus] }, mut host)!
	host.focused = reply.editors[0].focus
}

pub fn rename_editor_blurred(view &TerminalView, editor &NativeHandle, mut host Host) {
	host.detached << new_task(Work{ kind: .rename_blur, view: view.self_handle.clone(), editor: [clone_native(editor)] })
}

// Native blur listeners borrow their captured editor owner for this delivery.
pub fn editor_blurred(entity &ViewRef, editor &NativeHandle, mut host Host) {
	mut core := entity.core.get()
	lock core.state {
		rename_editor_blurred(&core.state.values[0], editor, mut host)
	}
}
