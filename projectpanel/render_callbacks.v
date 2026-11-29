// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

pub struct CallbackResult implements IClone {
pub:
	drag_view      ?DraggedProjectEntryView
	external_paths ?[]FileDragPath
}

fn secondary(modifiers Modifiers, macos bool) bool {
	return if macos { modifiers.platform } else { modifiers.control }
}

pub fn (mut panel ProjectPanel) invoke_callback(callback Callback, event UiEvent, mut cx PanelContext) CallbackResult {
	if !panel.alive || !callback.weak_panel.matches(&panel) { return CallbackResult{} }
	match callback.kind {
		.workspace_file_history {
			if panel.workspace_alive(&cx) {
				if path := panel.selected_entry_project_path(&cx) {
					panel.start_native('detached', NativeRequest{ kind: .file_history, worktree_id: path.worktree_id, path: path.path }, mut cx)
				}
			} else {
				cx.log('workspace has been released')
			}
			cx.emit(NativeEffect{ kind: .stop_propagation })
		}
		.action { panel.dispatch_action(callback.action, false, none, mut cx) }
		.row_mouse_down {
			panel.mouse_down = true
			cx.emit(NativeEffect{ kind: .propagate })
		}
		.row_click { panel.on_row_click(callback, event, mut cx) }
		.row_aux_click {
			if event.middle_click && !callback.show_editor && callback.is_file {
				panel.open_entry(callback.entry_id, true, false, mut cx)
				cx.emit(NativeEffect{ kind: .stop_propagation })
			}
		}
		.row_context_menu {
			cx.emit(NativeEffect{ kind: .stop_propagation })
			if callback.selection !in panel.marked_entries { panel.marked_entries.clear() }
			panel.deploy_context_menu(ContextMenuPlacement{ mouse_position: event.position }, callback.entry_id, mut cx)
		}
		.component_mouse_down {
			if original := panel.ancestors_snapshot(callback.entry_id) {
				mut folds := original.clone()
				if folds.set_active_index(callback.index) {
					panel.state.ancestors[callback.entry_id] = folds
					cx.notify(panel.id)
				}
			}
		}
		.component_drag {
			if target := callback.folded_target {
				panel.update_folded_directory_drag_target(event.bounds.contains(event.position), target)
			}
		}
		.component_drop_selection {
			panel.clear_drag_state(mut cx)
			if id := callback.target_entry_id {
				panel.drag_onto(event.selections, id, callback.is_file, mut cx)
			}
		}
		.component_drop_external {
			panel.clear_drag_state(mut cx)
			if id := callback.target_entry_id { panel.drop_external_files(event.paths, id, mut cx) }
		}
		.row_drag_external { panel.on_row_drag(callback, event, true, mut cx) }
		.row_drag_selection { panel.on_row_drag(callback, event, false, mut cx) }
		.row_drop_external {
			panel.clear_drag_state(mut cx)
			panel.drop_external_files(event.paths, callback.entry_id, mut cx)
			cx.emit(NativeEffect{ kind: .stop_propagation })
		}
		.row_drop_selection {
			panel.clear_drag_state(mut cx)
			if callback.folded_target == none {
				panel.drag_onto(event.selections, callback.entry_id, callback.is_file, mut cx)
			}
		}
		.start_drag {
			if details := callback.details {
				mut name := details.filename
				if ancestors := panel.ancestors_snapshot(callback.entry_id) {
					if component := ancestors.active_component(details.filename) {
						name = component
					}
				}
				return CallbackResult{ drag_view: DraggedProjectEntryView{ selection: callback.selection, chevron: details.chevron, icon: details.icon, filename: name, click_offset: event.click_offset, selections: callback.marked_selections.snapshot() } }
			}
		}
		.external_drag_payload {
			return CallbackResult{ external_paths: panel.external_paths_for_dragged_selection(event.selections, &cx) }
		}
		.panel_drag_move {
			panel.handle_drag_move(event.position, event.bounds, event.modifiers, mut cx)
		}
		.panel_mouse_exit {
			cx.active_drag = false
			cx.emit(NativeEffect{ kind: .stop_drag })
			panel.clear_drag_state(mut cx)
		}
		.panel_file_drop_exit { panel.clear_drag_state(mut cx) }
		.modifiers_changed { panel.refresh_drag_cursor_style(event.modifiers, mut cx) }
		.blank_scroll {
			original := panel.scroll_handle.offset
			max := panel.scroll_handle.max_offset
			scale := if event.line_delta { cx.window.line_height } else { f32(1) }
			next := Point{float_clamp(original.x + event.delta.x * scale, -max.x, 0), float_clamp(original.y + event.delta.y * scale, -max.y, 0)}
			if next != original {
				panel.scroll_handle.offset = next
				cx.emit(NativeEffect{ kind: .set_scroll_offset, id: panel.scroll_handle.id, point: next })
				cx.notify(panel.id)
			}
		}
		.blank_drag_external, .blank_drag_selection {
			root := panel.last_root_id() or { return CallbackResult{} }
			if event.bounds.contains(event.position) {
				if callback.kind == .blank_drag_external || panel.should_highlight_background_for_selection_drag(event.selections, root, &cx) {
					panel.drag_target_entry = DragTarget{ background: true }
				}
			} else {
				if target := panel.drag_target_snapshot() {
					if target.background { panel.drag_target_entry = none }
				}
			}
		}
		.blank_drop_external {
			panel.clear_drag_state(mut cx)
			root := panel.last_root_id()
			if id := root { panel.drop_external_files(event.paths, id, mut cx) }
			cx.emit(NativeEffect{ kind: .stop_propagation })
		}
		.blank_drop_selection {
			panel.clear_drag_state(mut cx)
			root := panel.last_root_id()
			if id := root { panel.drag_onto(event.selections, id, false, mut cx) }
			cx.emit(NativeEffect{ kind: .stop_propagation })
		}
		.blank_click {
			if !event.keyboard {
				cx.emit(NativeEffect{ kind: .stop_propagation })
				panel.selection = none
				panel.marked_entries.clear()
				cx.focus(panel.focus_handle)
			}
		}
		.blank_context_menu {
			root := panel.last_root_id()
			if id := root {
				panel.deploy_context_menu(ContextMenuPlacement{ mouse_position: event.position }, id, mut cx)
			}
		}
		.blank_double_click {
			if event.click_count > 1 {
				root := panel.last_root_id()
				if id := root {
					if project := panel.project_snapshot(&cx) {
						if tree := project.worktree_for_entry(id) {
							panel.selection = SelectedEntry{tree.id, id}
							panel.new_file(mut cx)
						}
					}
				}
			}
		}
		.open_project, .clone_repository {
			cx.emit(NativeEffect{
				kind:    .telemetry
				message: if callback.kind == .open_project {
					'Project Panel Add Project Clicked'
				} else {
					'Project Panel Clone Repo Clicked'
				}
			})
			if panel.workspace_alive(&cx) {
				cx.emit(NativeEffect{
					kind:    .dispatch_action
					id:      panel.workspace
					message: if callback.kind == .open_project {
						'workspace.Open'
					} else {
						'git.Clone'
					}
				})
			}
		}
		.empty_drop {
			panel.clear_drag_state(mut cx)
			if panel.workspace_alive(&cx) {
				panel.start_native('detached', NativeRequest{ kind: .open_workspace, paths: event.paths, flag: true }, mut cx)
			}
			cx.emit(NativeEffect{ kind: .stop_propagation })
		}
		.indent_click {
			if secondary(event.modifiers, cx.window.platform_macos) {
				if located := panel.entry_at_index(callback.index) {
					if parent := parent_path(located.entry.path) {
						if project := panel.project_snapshot(&cx) {
							if tree := project.worktree_for_id(located.worktree.id) {
								if entry := tree.entry_for_path(parent) {
									panel.collapse_entry(entry, tree, mut cx)
								}
							}
						}
					}
				}
			}
		}
		.menu_dismiss { panel.dismiss_context_menu(callback.entry_id, mut cx) }
	}
	return CallbackResult{}
}

fn (mut panel ProjectPanel) on_row_click(callback Callback, event UiEvent, mut cx PanelContext) {
	if event.right_click || callback.show_editor { return }
	if event.standard_click { panel.mouse_down = false }
	cx.emit(NativeEffect{ kind: .stop_propagation })
	mut range_selection := ?SelectedEntry(none)
	if event.modifiers.shift { range_selection = panel.selection_snapshot() }
	if source := range_selection {
		current := panel.index_for_selection(source) or { return }
		target := panel.index_for_selection(callback.selection) or { return }
		range := IndexRange{int_min(current.index, target.index), int_max(current.index, target.index) + 1}
		for item in panel.iter_visible_entries_range(range, &cx) {
			selection := SelectedEntry{item.worktree_id, item.entry.id}
			if selection !in panel.marked_entries { panel.marked_entries << selection }
			if selection.entry_id != source.entry_id && selection.entry_id != callback.entry_id {
				panel.select_outermost_folded_ancestor(selection.entry_id)
			}
		}
		panel.selection = callback.selection
		if callback.selection !in panel.marked_entries {
			panel.marked_entries << callback.selection
		}
	} else if secondary(event.modifiers, cx.window.platform_macos) {
		if event.click_count > 1 {
			panel.split_entry(callback.entry_id, false, none, mut cx)
		} else {
			panel.selection = callback.selection
			index := panel.marked_entries.index(callback.selection)
			if index >= 0 {
				panel.marked_entries.delete(index)
			} else {
				panel.marked_entries << callback.selection
			}
		}
	} else if !callback.is_file {
		panel.marked_entries.clear()
		if callback.is_sticky {
			if index := panel.index_for_entry(callback.entry_id, callback.selection.worktree_id) {
				panel.scroll_handle.requested_index = index.index
				panel.scroll_handle.strategy = 'top_strict'
				panel.scroll_handle.sticky_offset = callback.sticky_index
				cx.emit(NativeEffect{ kind: .scroll_to, id: panel.scroll_handle.id, index: index.index, number: f32(callback.sticky_index), message: 'top_strict' })
				cx.notify(panel.id)
				id := panel.start_native('sticky_scroll', NativeRequest{ kind: .next_frame }, mut cx)
				mut operation := panel.operation_snapshot(id) or { return }
				operation.stage = 'first'
				panel.operations[id] = operation
				return
			}
		}
		if event.modifiers.alt {
			panel.toggle_expand_all(callback.entry_id, mut cx)
		} else {
			panel.toggle_expanded(callback.entry_id, mut cx)
		}
	} else {
		panel.open_entry(callback.entry_id, event.click_count > 1, cx.settings.preview_tabs && event.click_count == 1, mut cx)
	}
}

fn (mut panel ProjectPanel) on_row_drag(callback Callback, event UiEvent, external bool, mut cx PanelContext) {
	mut current := false
	if target := panel.drag_target_snapshot() {
		current = !target.background && target.entry_id == callback.entry_id
	}
	if !event.bounds.contains(event.position) {
		if current { panel.drag_target_entry = none }
		return
	}
	if current { return }
	if external {
		panel.marked_entries.clear()
	} else if event.selections.items().len == 1 {
		panel.marked_entries = [event.selections.active_selection]
	}
	project := panel.project_snapshot(&cx) or { return }
	tree := project.worktree_for_id(callback.selection.worktree_id) or { return }
	entry := tree.entry_for_path(callback.path) or { return }
	highlight := if external {
		panel.highlight_entry_for_external_drag(&entry, &tree)
	} else {
		panel.highlight_entry_for_selection_drag(&entry, &tree, event.selections, &cx)
	}
	id := highlight or { return }
	panel.drag_target_entry = DragTarget{ entry_id: entry.id, highlight_entry_id: id }
	if external { return }
	old := panel.hover_expand_task
	if task_id := old { panel.timers.delete(task_id) }
	panel.hover_expand_task = none
	if callback.is_file || entry.id in panel.expanded_ids(tree.id) { return }
	task_id := panel.start_timer('hover_expand', 500, entry.id, tree.id, event.position, 0, mut cx)
	if original := panel.timer_snapshot(task_id) {
		mut task := original.clone()
		task.bounds = event.bounds
		panel.timers[task_id] = task
	}
	panel.hover_expand_task = task_id
}
