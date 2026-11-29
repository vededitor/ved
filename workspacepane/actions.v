// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepane

pub struct ActivateLastItem {}

pub struct AlternateFile {}

pub struct GoBack {}

pub struct GoForward {}

pub struct GoToOlderTag {}

pub struct GoToNewerTag {}

pub struct JoinIntoNext {}

pub struct JoinAll {}

pub struct ReopenClosedItem {}

pub struct SplitAndMoveLeft {}

pub struct SplitAndMoveUp {}

pub struct SplitAndMoveRight {}

pub struct SplitAndMoveDown {}

pub struct SwapItemLeft {}

pub struct SwapItemRight {}

pub struct TogglePreviewTab {}

pub struct TogglePinTab {}

pub struct UnpinAllTabs {}

// Expansion of the six split_structs! declarations, including their defaults.
pub fn split_action_definitions() []ActionDefinition {
	return [
		ActionDefinition{ namespace: 'pane', name: 'SplitLeft', doc: 'Splits the pane to the left.' },
		ActionDefinition{ namespace: 'pane', name: 'SplitRight', doc: 'Splits the pane to the right.' },
		ActionDefinition{ namespace: 'pane', name: 'SplitUp', doc: 'Splits the pane upward.' },
		ActionDefinition{ namespace: 'pane', name: 'SplitDown', doc: 'Splits the pane downward.' },
		ActionDefinition{ namespace: 'pane', name: 'SplitHorizontal', doc: 'Splits the pane horizontally.' },
		ActionDefinition{ namespace: 'pane', name: 'SplitVertical', doc: 'Splits the pane vertically.' },
	]
}

// Expansion of actions!(pane, [...]); the runtime action payload preserves
// struct defaults and optional fields without serializing native callbacks.
pub fn unit_action_definitions() []ActionDefinition {
	names := ['ActivateLastItem', 'AlternateFile', 'GoBack', 'GoForward', 'GoToOlderTag', 'GoToNewerTag',
		'JoinIntoNext', 'JoinAll', 'ReopenClosedItem', 'SplitAndMoveLeft', 'SplitAndMoveUp',
		'SplitAndMoveRight', 'SplitAndMoveDown', 'SwapItemLeft', 'SwapItemRight', 'TogglePreviewTab',
		'TogglePinTab', 'UnpinAllTabs']
	docs := ['Activates the last item in the pane.', 'Switches to the alternate file.',
		'Navigates back in history.', 'Navigates forward in history.',
		'Navigates back in the tag stack.', 'Navigates forward in the tag stack.',
		'Joins this pane into the next pane.', 'Joins all panes into one.',
		'Reopens the most recently closed item.',
		'Splits the pane to the left, moving the current item.',
		'Splits the pane upward, moving the current item.',
		'Splits the pane to the right, moving the current item.',
		'Splits the pane downward, moving the current item.',
		'Swaps the current item with the one to the left.',
		'Swaps the current item with the one to the right.', 'Toggles preview mode for the current tab.',
		'Toggles pin status for the current tab.', 'Unpins all tabs in the pane.']
	mut definitions := []ActionDefinition{}
	for index, name in names {
		definitions << ActionDefinition{ namespace: 'pane', name: name.clone(), doc: docs[index].clone() }
	}
	return definitions
}

pub fn pane_actions() []ActionDefinition {
	mut definitions := split_action_definitions()
	definitions << unit_action_definitions()
	names := ['ActivateItem', 'CloseActiveItem', 'CloseOtherItems', 'CloseMultibufferItems',
		'CloseAllItems', 'CloseCleanItems', 'CloseItemsToTheRight', 'CloseItemsToTheLeft',
		'RevealInProjectPanel', 'DeploySearch', 'ActivatePreviousItem', 'ActivateNextItem']
	docs := ['Activates a specific item in the pane by its index.',
		'Closes the currently active item in the pane.', 'Closes all inactive items in the pane.',
		'Closes all multibuffers in the pane.', 'Closes all items in the pane.',
		'Closes all items that have no unsaved changes.',
		'Closes all items to the right of the current item.',
		'Closes all items to the left of the current item.',
		'Reveals the current item in the project panel.',
		'Opens the search interface with the specified configuration.',
		'Activates the previous item in the pane.', 'Activates the next item in the pane.']
	for index, name in names {
		definitions << ActionDefinition{
			namespace: 'pane'
			name:      name.clone()
			doc:       docs[index].clone()
			alias:     if name == 'CloseOtherItems' {
				'pane::CloseInactiveItems'
			} else {
				none
			}
		}
	}
	return definitions
}

pub fn register_pane_actions(mut cx Context) {
	for definition in pane_actions() {
		cx.effect(Effect{ kind: .register_action, action_definition: definition.clone(), text: definition.namespace + '::' + definition.name })
	}
}

pub fn (mut pane Pane) dispatch_action(action &Action, mut window Window, mut cx Context) {
	name := action.name.all_after_last('::')
	match name {
		'SplitLeft' { pane.split(.left, action.mode, window, mut cx) }
		'SplitUp' { pane.split(.up, action.mode, window, mut cx) }
		'SplitRight' { pane.split(.right, action.mode, window, mut cx) }
		'SplitDown' { pane.split(.down, action.mode, window, mut cx) }
		'SplitHorizontal' {
			pane.split(cx.settings.horizontal_direction, action.mode, window, mut cx)
		}
		'SplitVertical' { pane.split(cx.settings.vertical_direction, action.mode, window, mut cx) }
		'SplitAndMoveUp' { pane.split(.up, .move_pane, window, mut cx) }
		'SplitAndMoveDown' { pane.split(.down, .move_pane, window, mut cx) }
		'SplitAndMoveLeft' { pane.split(.left, .move_pane, window, mut cx) }
		'SplitAndMoveRight' { pane.split(.right, .move_pane, window, mut cx) }
		'JoinIntoNext' { cx.emit(pane.id, Event{ kind: .join_into_next }) }
		'JoinAll' { cx.emit(pane.id, Event{ kind: .join_all }) }
		'ToggleZoom' { pane.toggle_zoom(mut window, mut cx) }
		'ZoomIn' { pane.zoom_in(mut window, mut cx) }
		'ZoomOut' { pane.zoom_out(mut cx) }
		'GoBack' { pane.navigate_backward(window, mut cx) }
		'GoForward' { pane.navigate_forward(window, mut cx) }
		'GoToOlderTag' { pane.go_to_older_tag(window, mut cx) }
		'GoToNewerTag' { pane.go_to_newer_tag(window, mut cx) }
		'ActivateItem' {
			pane.activate_item(int_min(action.index, int_max(pane.item_list.len - 1, 0)), true, true, mut window, mut cx)
		}
		'AlternateFile' { pane.alternate_file(mut window, mut cx) }
		'ActivateLastItem' { pane.activate_last_item(mut window, mut cx) }
		'ActivatePreviousItem' {
			pane.activate_previous_item(ActivatePreviousItem{ wrap_around: action.wrap_around }, mut window, mut cx)
		}
		'ActivateNextItem' {
			pane.activate_next_item(ActivateNextItem{ wrap_around: action.wrap_around }, mut window, mut cx)
		}
		'SwapItemLeft' { pane.swap_item_left(mut window, mut cx) }
		'SwapItemRight' { pane.swap_item_right(mut window, mut cx) }
		'TogglePinTab' { pane.toggle_pin_tab(mut window, mut cx) }
		'UnpinAllTabs' { pane.unpin_all_tabs(mut window, mut cx) }
		'TogglePreviewTab' {
			if cx.settings.preview_tabs_enabled {
				if item := pane.active_item() {
					if pane.is_active_preview_item(item.id) {
						pane.unpreview_item_if_preview(item.id, mut cx)
					} else {
						_ = pane.replace_preview_item_id(item.id, mut window, mut cx)
					}
				}
			}
		}
		'CloseActiveItem' {
			_ = pane.close_active_item(CloseActiveItem{ save_intent: action.save_intent, close_pinned: action.close_pinned }, mut window, mut cx)
		}
		'CloseOtherItems', 'CloseInactiveItems' {
			_ = pane.close_other_items(CloseOtherItems{ save_intent: action.save_intent, close_pinned: action.close_pinned }, none, window, mut cx)
		}
		'CloseCleanItems' {
			_ = pane.close_clean_items(CloseCleanItems{ close_pinned: action.close_pinned }, window, mut cx)
		}
		'CloseItemsToTheLeft' {
			_ = pane.close_items_to_the_left_by_id(none, CloseItemsToTheLeft{ close_pinned: action.close_pinned }, window, mut cx)
		}
		'CloseItemsToTheRight' {
			_ = pane.close_items_to_the_right_by_id(none, CloseItemsToTheRight{ close_pinned: action.close_pinned }, window, mut cx)
		}
		'CloseAllItems' {
			_ = pane.close_all_items(CloseAllItems{ save_intent: action.save_intent, close_pinned: action.close_pinned }, window, mut cx)
		}
		'CloseMultibufferItems' {
			_ = pane.close_multibuffer_items(CloseMultibufferItems{ save_intent: action.save_intent, close_pinned: action.close_pinned }, window, mut cx)
		}
		'RevealInProjectPanel' { pane.reveal_in_project_panel(action.entry_id, mut cx) }
		'Cancel' {
			if window.active_drag {
				window.active_drag = false
				cx.effect(Effect{ kind: .stop_active_drag, window_id: window.id })
			} else {
				cx.effect(Effect{ kind: .propagate })
			}
		}
		else {
			cx.effect(Effect{ kind: .dispatch_action, action: action.clone(), window_id: window.id })
		}
	}
}

pub fn (pane &Pane) reveal_in_project_panel(supplied_entry ?u64, mut cx Context) {
	project := cx.project(pane.project.id) or {
		cx.log_error('Project was released')
		return
	}
	mut entry_id := supplied_entry
	if entry_id == none {
		if item := pane.active_item() {
			if path := item.project_path {
				if entry := project.entry_for_path(path) { entry_id = entry.id }
			}
		}
	}
	if id := entry_id {
		if path := project.path_for_entry(id) {
			if tree := project.worktree(path.worktree_id) {
				if tree.visible {
					cx.effect(Effect{ kind: .reveal_project_entry, project_id: project.id, item_id: id })
					return
				}
			}
		}
	}
	// Unsaved buffers and invisible worktrees still activate the project panel.
	cx.effect(Effect{ kind: .activate_project_panel, project_id: project.id })
}
