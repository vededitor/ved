// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

pub fn terminal_view_handle_drop(view &TerminalView, active_pane &PaneSnapshot, dropped &DropPayload, mut host Host) !bool {
	if view.read_only { return false }
	return drop_with_project(upgrade_native(&view.project), view, active_pane, dropped, mut host)
}

fn drop_with_project(projects []NativeHandle, view &TerminalView, active_pane &PaneSnapshot, dropped &DropPayload, mut host Host) !bool {
	defer { drop_owned(projects) }
	if projects.len == 0 { return false }
	match dropped.kind {
		.external_paths {
			project := host.call(HostCall{ kind: .project_snapshot, handles: [clone_native(&projects[0])] })!
			if project.projects.len == 0 || !project.projects[0].is_local { return false }
			terminal_view_add_paths_to_terminal(view, &dropped.paths, mut host)!
			return true
		}
		.dragged_tab {
			if view.self_handle.len == 0 { return false }
			return tab_with_view(upgrade_view(&view.self_handle[0]), &projects[0], view, active_pane, dropped, mut host)
		}
		.dragged_selection {
			mut paths := []NativePath{}
			for id in dropped.entry_ids {
				resolved := resolve_entry_path(&projects[0], id, mut host)!
				for path in resolved.values { paths << clone_path(&path) }
			}
			if paths.len > 0 { terminal_view_add_paths_to_terminal(view, &paths, mut host)! }
			return true
		}
		.project_entry {
			if dropped.entry_ids.len > 0 {
				path := resolve_entry_path(&projects[0], dropped.entry_ids[0], mut host)!
				if path.values.len > 0 {
					terminal_view_add_paths_to_terminal(view, &path.values, mut host)!
				}
			}
			return true
		}
		.other { return false }
	}
}

fn resolve_entry_path(project &NativeHandle, id u64, mut host Host) !Paths {
	path := host.call(HostCall{ kind: .project_entry_path, handles: [clone_native(project)], ids: [id] })!
	if path.texts.len == 0 { return Paths{} }
	return paths_from_reply(host.call(HostCall{ kind: .project_absolute_path, handles: [clone_native(project)], texts: path.texts.clone() })!)
}

fn tab_with_view(views []ViewRef, project &NativeHandle, view &TerminalView, active_pane &PaneSnapshot, dropped &DropPayload, mut host Host) !bool {
	defer { drop_owned(views) }
	if views.len == 0 { return false }
	return tab_with_workspace(upgrade_native(&view.workspace), project, view, active_pane, dropped, mut host)
}

fn tab_with_workspace(workspaces []NativeHandle, project &NativeHandle, view &TerminalView, active_pane &PaneSnapshot, dropped &DropPayload, mut host Host) !bool {
	defer { drop_owned(workspaces) }
	if workspaces.len == 0 || dropped.source_pane.len == 0 { return false }
	this_pane := host.call(HostCall{ kind: .workspace_pane, handles: [clone_native(&workspaces[0])], ids: [view.self_handle[0].id] })!
	if this_pane.handles.len == 0 { return false }
	if dropped.source_pane[0].id == this_pane.handles[0].id {
		if dropped.tab_index >= u64(active_pane.items.len) { return false }
		return drop_item(&active_pane.items[int(dropped.tab_index)], &this_pane.handles[0], &workspaces[0], project, view, active_pane, dropped, mut host)
	}
	source := host.call(HostCall{ kind: .pane_snapshot, handles: dropped.source_pane.clone() })!
	if source.panes.len == 0 || dropped.tab_index >= u64(source.panes[0].items.len) { return false }
	return drop_item(&source.panes[0].items[int(dropped.tab_index)], &this_pane.handles[0], &workspaces[0], project, view, active_pane, dropped, mut host)
}

fn drop_item(item &ItemSnapshot, this_pane &NativeHandle, workspace &NativeHandle, project &NativeHandle, view &TerminalView, active_pane &PaneSnapshot, dropped &DropPayload, mut host Host) !bool {
	if !item.is_terminal {
		if item.project_path.len == 0 { return false }
		path := host.call(HostCall{ kind: .project_absolute_path, handles: [clone_native(project)], texts: item.project_path.clone() })!
		if path.paths.len == 0 { return false }
		terminal_view_add_paths_to_terminal(view, &path.paths, mut host)!
		return true
	}
	direction := active_pane.drag_split_direction or { return false }
	panel := host.call(HostCall{ kind: .workspace_panel, handles: [clone_native(workspace)] })!
	if panel.handles.len == 0 { return false }
	panel_state := host.call(HostCall{ kind: .panel_snapshot, handles: panel.handles.clone() })!
	if panel_state.panels.len == 0 {
		return error('terminal panel adapter did not supply its state')
	}
	if this_pane.id !in panel_state.panels[0].panes { return false }
	mut zoomed := active_pane.is_zoomed
	if panel_state.panels[0].active_pane.id != this_pane.id {
		pane := host.call(HostCall{ kind: .pane_snapshot, handles: [clone_native(&panel_state.panels[0].active_pane)] })!
		if pane.panes.len == 0 { return error('active pane adapter did not supply its state') }
		zoomed = pane.panes[0].is_zoomed
	}
	host.detached << new_task(Work{ kind: .split_drop, workspace: [downgrade_native(workspace)], project: [clone_native(project)], panel: [downgrade_native(&panel.handles[0])], source_pane: dropped.source_pane.clone(), this_pane: [clone_native(this_pane)], item_id: item.handle.id, split_direction: direction, zoomed: zoomed })
	return true
}

fn run_split_drop(mut work Work, mut host Host) ! {
	if !host.ui_available { return }
	if work.panel.len == 0 { return }
	split_with_panel(upgrade_native(&work.panel[0]), work, mut host)!
}

fn split_with_panel(panels []NativeHandle, work &Work, mut host Host) ! {
	defer { drop_owned(panels) }
	if panels.len == 0 { return }
	new_pane := reply_handle(host.call(HostCall{ kind: .new_terminal_pane, handles: work.project.clone(), weak_handles: work.workspace.clone(), flag: work.zoomed })!) or {
		log_error(err.msg(), mut host)
		return
	}
	host_effect(HostCall{
		kind:    .apply_tab_bar_buttons
		handles: [
			clone_native(&panels[0]),
			clone_native(&new_pane),
		]
	}, mut host)!
	host_effect(HostCall{
		kind:            .split_pane
		handles:         [clone_native(&panels[0]), clone_native(&work.this_pane[0]),
			clone_native(&new_pane)]
		split_direction: work.split_direction
	}, mut host)!
	state := host.call(HostCall{ kind: .pane_snapshot, handles: [clone_native(&new_pane)] })!
	if state.panes.len == 0 { return error('new pane adapter did not return its insertion index') }
	host_effect(HostCall{
		kind:    .move_item
		handles: [
			clone_native(&work.source_pane[0]),
			clone_native(&new_pane),
		]
		ids:     [work.item_id, state.panes[0].active_item_index]
		flag:    true
	}, mut host)!
}
