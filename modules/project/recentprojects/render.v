// SPDX-License-Identifier: GPL-3.0-or-later
module recentprojects

fn action_button(delegate &RecentProjectsDelegate, id string, label string, action Action) ButtonPlan {
	return ButtonPlan{
		id:             id
		label:          label
		action:         action
		has_keybinding: true
		binding:        Binding{ kind: .action, action: action, focus: [delegate.focus.clone()] }
	}
}

fn paths_tooltip(paths &[]Path) string {
	mut texts := []string{}
	for p in paths { texts << p.compact.clone() }
	return texts.join('\n')
}

fn highlight_paths(paths &[]Path, style PathStyle, positions &[]int, prefix Text, active bool, show_paths bool) HighlightedMatchWithPaths {
	mut name := ''
	mut name_positions := []int{}
	mut path_values := []HighlightedMatch{}
	mut offset := 0
	for i, p in paths {
		parts := highlights_for_path(&p.compact, style, positions, offset)
		offset += parts.path.text.len
		if i > 0 { name += ', ' }
		for position in parts.name.highlight_positions { name_positions << name.len + position }
		name += parts.name.text
		if show_paths { path_values << parts.path.clone() }
	}
	return HighlightedMatchWithPaths{ prefix: prefix, match_label: HighlightedMatch{ text: name, highlight_positions: name_positions }, paths: path_values, active: active }
}

pub fn (delegate &RecentProjectsDelegate) render_match(host &Host, index int, selected bool, current &WorkspaceSnapshot) ?MatchPlan {
	if index < 0 || index >= delegate.filtered_entries.len { return none }
	entry := &delegate.filtered_entries[index]
	show_icon := delegate.filtered_entries_include_remote_project()
	match entry.kind {
		.header {
			return MatchPlan{ kind: .header, index: index, divider_before: index > 0, title: entry.title.clone() }
		}
		.open_folder {
			if entry.index < 0 || entry.index >= delegate.open_folders.len { return none }
			folder := &delegate.open_folders[entry.index]
			show_path := delegate.style == .modal
			button := ButtonPlan{
				id:             'remove-folder-${folder.worktree_id}'
				icon:           .close
				icon_only:      true
				tooltip:        'Remove Folder from Project'
				action:         .remove_selected
				has_keybinding: true
				binding:        Binding{ kind: .remove_folder, worktree_id: folder.worktree_id, focus: [delegate.focus.clone()] }
			}
			return MatchPlan{
				kind:              .open_folder
				index:             index
				selected:          selected
				container_id:      'open_folder_item'
				show_icon:         show_icon
				icon:              icon_for_remote_connection(&folder.connection)
				name:              HighlightedMatch{ text: folder.name.clone(), highlight_positions: entry.hit.positions.clone() }
				branch:            folder.branch.clone()
				active:            folder.is_active
				path:              folder.path.compact.clone()
				show_path:         show_path
				tooltip_title:     if !show_path && folder.branch.present {
					'${folder.name}/${folder.branch.value}'
				} else {
					''
				}
				tooltip_meta:      if !show_path { folder.path.compact.clone() } else { '' }
				buttons:           [button]
				end_slot_on_hover: true
			}
		}
		.project_group {
			i := entry.hit.candidate_id
			if i < 0 || i >= delegate.window_project_groups.len { return none }
			key := &delegate.window_project_groups[i]
			active := delegate.is_active_project_group(key, current)
			style := delegate.path_style_for_project_group(host, key)
			highlighted := highlight_paths(&key.ordered_paths, style, &entry.hit.positions, Text{}, active, delegate.render_paths)
			mut buttons := []ButtonPlan{}
			if key.host.kind == .local && delegate.window_project_groups.len >= 2 {
				buttons << ButtonPlan{
					id:             'move_to_new_window'
					icon:           .arrow_up_right
					icon_only:      true
					tooltip:        'Open in New Window'
					action:         .secondary_confirm
					has_keybinding: true
					binding:        Binding{ kind: .move_group, key: key.clone(), stop_propagation: true, prevent_default: true, dismiss: true, focus: [delegate.focus.clone()] }
				}
			}
			buttons << ButtonPlan{
				id:             'remove_open_project'
				icon:           .close
				icon_only:      true
				tooltip:        'Remove Project from Window'
				action:         .remove_selected
				has_keybinding: true
				binding:        Binding{ kind: .remove_group, key: key.clone(), stop_propagation: true, prevent_default: true, focus: [delegate.focus.clone()] }
			}
			return MatchPlan{
				kind:              .project_group
				index:             index
				selected:          selected
				container_id:      'open_project_info_container'
				show_icon:         show_icon
				icon:              icon_for_project_group(key)
				highlighted:       highlighted
				tooltip_meta:      paths_tooltip(&key.ordered_paths)
				buttons:           buttons
				end_slot_on_hover: true
			}
		}
		.recent_project {
			i := entry.hit.candidate_id
			if i < 0 || i >= delegate.workspaces.len { return none }
			workspace := &delegate.workspaces[i]
			core := host.core.get()
			style := workspace.effective_path_style(core.api.local_path_style(core.id))
			local := workspace.connection.kind == .local
			prefix := if local {
				Text{}
			} else {
				Text{ present: true, value: workspace.connection.display_name.clone() }
			}
			highlighted := highlight_paths(&workspace.ordered_identity_paths, style, &entry.hit.positions, prefix, false, delegate.render_paths)
			paths_text := paths_tooltip(&workspace.ordered_identity_paths)
			tooltip_path := if local {
				paths_text.clone()
			} else if workspace.ordered_identity_paths.len == 1 {
				'${paths_text} (${workspace.connection.display_name})'
			} else {
				'${paths_text}\n(${workspace.connection.display_name})'
			}
			secondary_tooltip := if delegate.create_new_window {
				'Open Project in This Window'
			} else {
				'Open Project in New Window'
			}
			primary_tooltip := if delegate.create_new_window {
				'Open Project in New Window'
			} else {
				'Open Project in This Window'
			}
			mut buttons := []ButtonPlan{}
			if local {
				buttons << ButtonPlan{
					id:             'add_to_workspace'
					icon:           .folder_include
					icon_only:      true
					tooltip:        if workspace.ordered_identity_paths.len > 1 {
						'Add Folders to this Project'
					} else {
						'Add Folder to this Project'
					}
					meta:           'As a multi-root folder'
					action:         .add_to_workspace
					has_keybinding: true
					binding:        Binding{ kind: .add_paths, paths: workspace.paths.clone(), stop_propagation: true, prevent_default: true, focus: [delegate.focus.clone()] }
				}
			}
			buttons << ButtonPlan{
				id:             'alternate_open'
				icon:           if delegate.create_new_window {
					.this_window
				} else {
					.arrow_up_right
				}
				icon_only:      true
				tooltip:        secondary_tooltip
				action:         .secondary_confirm
				has_keybinding: true
				binding:        Binding{ kind: .secondary_at, index: index, stop_propagation: true, prevent_default: true, focus: [delegate.focus.clone()] }
			}
			buttons << ButtonPlan{
				id:             'delete'
				icon:           .close
				icon_only:      true
				tooltip:        'Remove from Recent Projects'
				action:         .remove_selected
				has_keybinding: true
				binding:        Binding{ kind: .delete_at, index: index, stop_propagation: true, prevent_default: true, focus: [delegate.focus.clone()] }
			}
			return MatchPlan{
				kind:              .recent_project
				index:             index
				selected:          selected
				container_id:      'project_info_container'
				show_icon:         show_icon
				icon:              icon_for_remote_connection(&workspace.connection)
				highlighted:       highlighted
				tooltip_title:     primary_tooltip
				tooltip_meta:      tooltip_path
				buttons:           buttons
				end_slot_on_hover: true
			}
		}
	}
}

pub fn (delegate &RecentProjectsDelegate) render_footer(current &WorkspaceSnapshot) FooterPlan {
	if delegate.style == .popover {
		return FooterPlan{
			popover: true
			focus:   [delegate.focus.clone()]
			buttons: [
				ButtonPlan{
					id:             'open_local_folder'
					label:          'Open Local Folders'
					action:         .open_local
					has_keybinding: true
					binding:        Binding{ kind: .open_local, create_new_window: delegate.create_new_window, workspace: [delegate.workspace.clone()], focus: [delegate.focus.clone()] }
				},
				ButtonPlan{
					id:             'open_remote_folder'
					label:          'Open Remote Folder'
					action:         .open_remote
					has_keybinding: true
					binding:        Binding{ kind: .open_remote, create_new_window: delegate.create_new_window }
				},
			]
		}
	}
	selected := delegate.selected
	mut kind := EntryKind.header
	mut candidate := -1
	if selected >= 0 && selected < delegate.filtered_entries.len {
		kind = delegate.filtered_entries[selected].kind
		candidate = delegate.filtered_entries[selected].hit.candidate_id
	}
	mut active_group := false
	mut move_group := false
	if kind == .project_group && candidate >= 0 && candidate < delegate.window_project_groups.len {
		key := &delegate.window_project_groups[candidate]
		active_group = delegate.is_active_project_group(key, current)
		move_group = key.host.kind == .local && delegate.window_project_groups.len >= 2
	}
	mut buttons := []ButtonPlan{}
	if kind == .open_folder {
		buttons << action_button(delegate, 'remove_selected', 'Remove Folder', .remove_selected)
	} else if kind == .project_group && !active_group {
		buttons << action_button(delegate, 'remove_selected', 'Remove from Window', .remove_selected)
	} else if kind == .recent_project {
		buttons << action_button(delegate, 'delete_recent', 'Remove', .remove_selected)
	}
	if kind in [.open_folder, .project_group] {
		if move_group {
			// Capture the selected group's owned key at render time, matching the
			// Rust closure's snapshot of groups, entries, and selection.
			buttons << ButtonPlan{
				id:             'move_to_new_window'
				label:          'New Window'
				action:         .secondary_confirm
				has_keybinding: true
				binding:        Binding{ kind: .move_group, key: delegate.window_project_groups[candidate].clone(), focus: [delegate.focus.clone()] }
			}
		}
		buttons << action_button(delegate, 'activate', 'Activate', .confirm)
	} else if delegate.create_new_window {
		buttons << action_button(delegate, 'open_here', 'This Window', .secondary_confirm)
		buttons << action_button(delegate, 'open_new_window', 'Open', .confirm)
	} else {
		buttons << action_button(delegate, 'open_new_window', 'New Window', .secondary_confirm)
		buttons << action_button(delegate, 'open_here', 'Open', .confirm)
	}
	mut menu := []ButtonPlan{}
	if kind == .recent_project && candidate >= 0 && candidate < delegate.workspaces.len && delegate.workspaces[candidate].connection.kind == .local {
		menu << action_button(delegate, 'add_to_workspace', 'Add Folder to this Project', .add_to_workspace)
		// A separator follows this optional entry in the native context menu.
		menu << ButtonPlan{ id: 'separator', binding: Binding{ kind: .action } }
	}
	menu << ButtonPlan{
		id:             'open_local'
		label:          'Open Local Folders'
		action:         .open_local
		has_keybinding: true
		binding:        Binding{ kind: .open_local, create_new_window: delegate.create_new_window, workspace: [delegate.workspace.clone()], focus: [delegate.focus.clone()] }
	}
	menu << ButtonPlan{
		id:             'open_remote'
		label:          'Open Remote Folder'
		action:         .open_remote
		has_keybinding: true
		binding:        Binding{ kind: .open_remote, create_new_window: delegate.create_new_window }
	}
	return FooterPlan{
		buttons:              buttons
		menu:                 menu
		has_vertical_divider: true
		justify_end:          true
		menu_anchor:          'BottomRight'
		menu_offset_y:        -2
		menu_trigger:         'Actions'
		menu_selected_tint:   'Accent'
		focus:                [delegate.focus.clone()]
	}
}

pub fn (mut list RecentProjects) dispatch(action Action) ! {
	match action {
		.toggle_actions_menu { list.handle_toggle_open_menu()! }
		.remove_selected { list.handle_remove_selected()! }
		.add_to_workspace { list.handle_add_to_workspace()! }
		.confirm { list.delegate.confirm(&list.host, false, list.picker.id())! }
		.secondary_confirm { list.delegate.confirm(&list.host, true, list.picker.id())! }
		else { return error('unsupported picker action') }
	}
}

pub fn (mut list RecentProjects) dispatch_binding(binding &Binding) ! {
	if binding.stop_propagation { notice(&list.host, Notice{ kind: .stop_propagation })! }
	if binding.prevent_default { notice(&list.host, Notice{ kind: .prevent_default })! }
	match binding.kind {
		.action { list.dispatch(binding.action)! }
		.remove_folder { list.remove_open_folder(binding.worktree_id)! }
		.remove_group {
			list.delegate.remove_project_group(&list.host, binding.key.clone())!
			list.refresh_matches()!
		}
		.move_group { move_project_group_to_new_window(&list.host, &binding.key)! }
		.add_paths { list.add_paths_to_project(binding.paths.clone())! }
		.secondary_at {
			list.delegate.selected = binding.index
			list.delegate.confirm(&list.host, true, list.picker.id())!
		}
		.delete_at { list.delete_recent_project(binding.index)! }
		.open_local {
			if binding.workspace.len > 0 {
				open_local_project(&list.host, &binding.workspace[0], binding.create_new_window)!
			}
		}
		.open_remote {
			notice(&list.host, Notice{ kind: .dispatch_action, action: .open_remote, create_new_window: binding.create_new_window })!
		}
	}
	if binding.dismiss { notice(&list.host, Notice{ kind: .dismiss, target: list.picker.id() })! }
}
