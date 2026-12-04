module picker

pub fn (view &Picker) set_hovered_index(index int) ! {
	if view.delegate().match_count(view)! == 0 || !view.delegate().can_select(view, index)! {
		return
	}
	previous := view.delegate().selected_index(view)!
	view.delegate().set_hovered_index(view, index)!
	current := view.delegate().selected_index(view)!
	if previous != current { view.selection_changed(index, false)! }
}

fn (view &Picker) selection_changed(index int, scroll bool) ! {
	effects := view.delegate().selected_index_changed(view, index)!
	defer { drop_owned(effects) }
	if effects.len > 0 {
		view.native(NativeCall{ op: .run_selected_effect, object: effects[0].raw() })!
	}
	view.update_preview()!
	if scroll { view.scroll_to_item_index(index)! }
}

pub fn (view &Picker) set_selected_index(index int, fallback ?Direction, scroll bool) ! {
	count := view.delegate().match_count(view)!
	if count == 0 { return }
	mut selected := index
	if direction := fallback {
		for !view.delegate().can_select(view, selected)! {
			selected = match direction {
				.down {
					if selected == count - 1 { 0 } else { selected + 1 }
				}
				.up {
					if selected == 0 { count - 1 } else { selected - 1 }
				}
			}
			// Returning to the initial index means every item was unselectable.
			if selected == index { return }
		}
	} else if !view.delegate().can_select(view, selected)! {
		return
	}
	previous := view.delegate().selected_index(view)!
	view.delegate().set_selected_index(view, selected)!
	current := view.delegate().selected_index(view)!
	if previous != current { view.selection_changed(selected, scroll)! }
}

pub fn (view &Picker) select_next() ! {
	query := view.query()!
	history := view.delegate().select_history(view, .down, query)!
	if new_query := history.value {
		view.set_query(new_query)!
		return
	}
	count := view.delegate().match_count(view)!
	if count > 0 {
		index := view.delegate().selected_index(view)!
		view.set_selected_index(if index == count - 1 { 0 } else { index + 1 }, .down, true)!
		view.notify()!
	}
}

pub fn (view &Picker) editor_move_up() ! { view.select_previous()! }

pub fn (view &Picker) select_previous() ! {
	query := view.query()!
	history := view.delegate().select_history(view, .up, query)!
	if new_query := history.value {
		view.set_query(new_query)!
		return
	}
	count := view.delegate().match_count(view)!
	if count > 0 {
		index := view.delegate().selected_index(view)!
		view.set_selected_index(if index == 0 { count - 1 } else { index - 1 }, .up, true)!
		view.notify()!
	}
}

pub fn (view &Picker) editor_move_down() ! { view.select_next()! }

pub fn (view &Picker) select_first() ! {
	if view.delegate().match_count(view)! > 0 {
		view.set_selected_index(0, .down, true)!
		view.notify()!
	}
}

pub fn (view &Picker) select_last() ! {
	count := view.delegate().match_count(view)!
	if count > 0 {
		view.set_selected_index(count - 1, .up, true)!
		view.notify()!
	}
}

pub fn (view &Picker) cycle_selection() ! {
	count := view.delegate().match_count(view)!
	index := view.delegate().selected_index(view)!
	view.set_selected_index(if index + 1 == count { 0 } else { index + 1 }, .down, true)!
	view.notify()!
}

fn (view &Picker) set_select_mode(value bool) {
	mut guard := view.owner.get().borrow_mut()
	guard.data.select_instead_of_open = value
	drop_owned(guard)
}

pub fn (view &Picker) cancel() ! {
	if view.delegate().should_dismiss(view)! {
		view.set_select_mode(false)
		view.delegate().clear_selection(view)!
		view.delegate().dismissed(view)!
		view.native(NativeCall{ op: .emit_dismiss })!
	}
}

pub fn (view &Picker) toggle_multi_select() ! {
	if !view.delegate().supports_multi_select(view)! {
		view.propagate_action()!
		return
	}
	value := !view.snapshot().select_instead_of_open
	view.set_select_mode(value)
	if !value { view.delegate().clear_selection(view)! }
	view.notify()!
}

pub fn (view &Picker) multi_select_next() ! {
	// Without multi-selection Tab must keep its other action, such as completion.
	if !view.delegate().supports_multi_select(view)! {
		view.propagate_action()!
		return
	}
	view.set_select_mode(true)
	index := view.delegate().selected_index(view)!
	view.delegate().toggle_item_selected(view, index)!
	view.select_next()!
	view.notify()!
}

fn (view &Picker) defer_confirm(secondary bool) {
	mut guard := view.owner.get().borrow_mut()
	guard.data.confirm_on_update = secondary
	drop_owned(guard)
}

pub fn (view &Picker) confirm() ! {
	if view.snapshot().pending_update && !view.delegate().finalize_update_matches(view, view.query()!, 16)! {
		view.defer_confirm(false)
	} else {
		view.cancel_pending_updates()
		view.do_confirm(false)!
	}
}

pub fn (view &Picker) secondary_confirm() ! {
	if view.snapshot().pending_update && !view.delegate().finalize_update_matches(view, view.query()!, 16)! {
		view.defer_confirm(true)
	} else {
		// Deliberately retain a completed pending update here: unlike confirm,
		// the Rust secondary-confirm path does not take the pending task.
		view.do_confirm(true)!
	}
}

pub fn (view &Picker) confirm_input(input ConfirmInput) ! {
	view.delegate().confirm_input(view, input.secondary)!
}

pub fn (view &Picker) confirm_completion() ! {
	result := view.delegate().confirm_completion(view, view.query()!)!
	if query := result.value { view.set_query(query)! } else { view.propagate_action()! }
}

pub fn (view &Picker) select_child() ! {
	result := view.delegate().select_child(view)!
	if query := result.value { view.set_query(query)! } else { view.propagate_action()! }
}

pub fn (view &Picker) select_parent() ! {
	result := view.delegate().select_parent(view)!
	if query := result.value { view.set_query(query)! } else { view.propagate_action()! }
}

pub fn (view &Picker) set_preview_right() ! { view.set_preview_layout(.right)! }

pub fn (view &Picker) set_preview_below() ! { view.set_preview_layout(.below)! }

pub fn (view &Picker) set_preview_hidden() ! { view.set_preview_layout(.hidden)! }

pub fn (view &Picker) toggle_actions_menu() ! {
	menu := view.menu_object()
	defer { drop_owned(menu) }
	view.native(NativeCall{ op: .menu_toggle, object: menu.raw() })!
}

pub fn (view &Picker) handle_click(index int, secondary bool) ! {
	view.native(NativeCall{ op: .stop_propagation })!
	view.native(NativeCall{ op: .prevent_default })!
	if !view.delegate().can_select(view, index)! { return }
	view.set_selected_index(index, none, false)!
	if view.delegate().supports_multi_select(view)! && (secondary || view.snapshot().select_instead_of_open) {
		view.set_select_mode(true)
		view.delegate().toggle_item_selected(view, index)!
		view.notify()!
	} else {
		view.do_confirm(secondary)!
	}
}

pub fn (view &Picker) do_confirm(secondary bool) ! {
	if view.delegate().supports_multi_select(view)! && view.delegate().selected_item_count(view)! > 0 {
		view.set_select_mode(false)
		view.delegate().confirm_multi(view, secondary)!
	} else {
		query := view.delegate().confirm_update_query(view)!
		if value := query.value {
			view.set_query(value)!
			view.set_selected_index(0, .down, false)!
		} else {
			view.delegate().confirm(view, secondary)!
		}
	}
}

// An executable action adapter for the imported actions! registrations.
pub fn (view &Picker) dispatch_action(action Action, secondary bool) ! {
	match action {
		.confirm_completion { view.confirm_completion()! }
		.toggle_preview { view.toggle_preview()! }
		.set_preview_right { view.set_preview_right()! }
		.set_preview_below { view.set_preview_below()! }
		.set_preview_hidden { view.set_preview_hidden()! }
		.toggle_actions_menu { view.toggle_actions_menu()! }
		.toggle_multi_select { view.toggle_multi_select()! }
		.multi_select_next { view.multi_select_next()! }
		.confirm { view.confirm()! }
		.secondary_confirm { view.secondary_confirm()! }
		.confirm_input { view.confirm_input(ConfirmInput{ secondary: secondary })! }
		.cancel { view.cancel()! }
		.select_next { view.select_next()! }
		.select_previous { view.select_previous()! }
		.select_first { view.select_first()! }
		.select_last { view.select_last()! }
		.cycle_selection { view.cycle_selection()! }
		.select_child { view.select_child()! }
		.select_parent { view.select_parent()! }
		.editor_move_up { view.editor_move_up()! }
		.editor_move_down { view.editor_move_down()! }
	}
}
