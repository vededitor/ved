// SPDX-License-Identifier: GPL-3.0-or-later
module collabpanel

import json2

pub enum PanelAction {
	cancel
	select_next
	select_previous
	confirm
	insert_space
	remove
	secondary
	secondary_confirm
	open_selected_channel_notes
	toggle_selected_channel_favorite
	collapse_selected_channel
	expand_selected_channel
	start_move_channel
	move_channel_up
	move_channel_down
}

pub fn invoke_action(mut p CollabPanel, action PanelAction) {
	match action {
		.cancel { cancel(mut p) }
		.select_next { select_next(mut p) }
		.select_previous { select_previous(mut p) }
		.confirm { confirm(mut p) }
		.insert_space { insert_space(mut p) }
		.remove { remove_selected_channel(mut p) }
		.secondary { show_inline_context_menu(mut p) }
		.secondary_confirm { rename_selected_channel(mut p) }
		.open_selected_channel_notes { open_selected_channel_notes(mut p) }
		.toggle_selected_channel_favorite { toggle_selected_channel_favorite(mut p) }
		.collapse_selected_channel { collapse_selected_channel(mut p) }
		.expand_selected_channel { expand_selected_channel(mut p) }
		.start_move_channel { start_move_selected_channel(mut p) }
		.move_channel_up { move_channel_up(mut p) }
		.move_channel_down { move_channel_down(mut p) }
	}
}

pub fn reset_filter_editor_text(mut p CollabPanel) bool {
	if p.filter_text.len == 0 { return false }
	p.filter_text = ''
	emit(mut p, Effect{ kind: .set_editor_text, target: p.resources.filter_editor.id })
	return true
}

pub fn cancel(mut p CollabPanel) {
	if p.active_drag {
		p.active_drag = false
		emit(mut p, Effect{ kind: .stop_drag })
		return
	} else if take_editing_state(mut p) {
		focus_id(mut p, p.resources.filter_focus.id)
	} else if !reset_filter_editor_text(mut p) {
		focus_id(mut p, p.resources.focus.id)
	}
	if p.context_menu.len > 0 {
		p.context_menu.clear()
		notify(mut p)
	}
	refresh(mut p, false)
}

pub fn select_next(mut p CollabPanel) {
	ix := if selected := p.selection { selected + 1 } else { 0 }
	if ix < p.entries.len { p.selection = ix }
	if selected := p.selection { scroll_to_item(mut p, selected) }
	notify(mut p)
}

pub fn select_previous(mut p CollabPanel) {
	ix := p.selection or { 0 }
	p.selection = none
	if ix > 0 { p.selection = ix - 1 }
	if selected := p.selection { scroll_to_item(mut p, selected) }
	notify(mut p)
}

pub fn confirm(mut p CollabPanel) {
	if confirm_channel_edit(mut p) { return }
	ix := p.selection or { return }
	if ix < 0 || ix >= p.entries.len { return }
	entry := p.entries[ix].clone()
	match entry.kind {
		.header {
			match entry.section {
				.active_call { leave_call(mut p) }
				.channels { new_root_channel(mut p) }
				.contacts { toggle_contact_finder(mut p) }
				else { toggle_section_expanded(mut p, entry.section) }
			}
		}
		.contact {
			if entry.contact.online && !entry.contact.busy && !entry.calling {
				call(mut p, entry.contact.user.id)
			}
		}
		.participant_project { join_project(mut p, entry.project_id, entry.host_user_id) }
		.participant_screen {
			if peer := entry.peer_id { open_screen(mut p, peer) }
		}
		.channel {
			if channel_is_active(&p, entry.channel.id) {
				open_channel_notes(mut p, entry.channel.id)
			} else {
				join_channel(mut p, entry.channel.id)
			}
		}
		.contact_placeholder { toggle_contact_finder(mut p) }
		.call_participant {
			if p.snapshot.current_user == ?u64(entry.user.id) {
				leave_call(mut p)
			} else if peer := entry.peer_id {
				follow(mut p, peer)
			}
		}
		.incoming_request { respond_to_contact_request(mut p, entry.user.id, true) }
		.channel_invite { respond_to_channel_invite(mut p, entry.channel.id, true) }
		.channel_notes { open_channel_notes(mut p, entry.channel_id) }
		.outgoing_request, .channel_editor {}
	}
}

pub fn insert_space(mut p CollabPanel) {
	if p.editing.len > 0 {
		emit(mut p, Effect{ kind: .insert_editor_text, target: p.resources.name_editor.id, text: ' ' })
	} else if p.filter_focused {
		emit(mut p, Effect{ kind: .insert_editor_text, target: p.resources.filter_editor.id, text: ' ' })
	}
}

pub fn confirm_channel_edit(mut p CollabPanel) bool {
	if p.editing.len == 0 || p.editing[0].has_pending_name { return false }
	p.editing[0].pending_name = p.name_text.clone()
	p.editing[0].has_pending_name = true
	creating := p.editing[0].kind == .create
	mut work := panel_work(&p, if creating { .create_channel } else { .rename_channel })
	work.id = p.editing[0].location or { 0 }
	work.accept = p.editing[0].location == none
	work.text = p.name_text.clone()
	work.strong = [p.resources.channel_store.clone()]
	if creating { work.error_title = 'Failed to create channel' }
	schedule(mut p, work)
	notify(mut p)
	activate_focus(mut p)
	return true
}

pub fn toggle_section_expanded(mut p CollabPanel, section Section) {
	ix := p.collapsed_sections.index(section)
	if ix >= 0 { p.collapsed_sections.delete(ix) } else { p.collapsed_sections << section }
	refresh(mut p, false)
}

pub fn selected_channel(p &CollabPanel) ChannelSelection {
	if ix := p.selection {
		if ix >= 0 && ix < p.entries.len && p.entries[ix].kind == .channel {
			return ChannelSelection{ values: [p.entries[ix].channel.clone()] }
		}
	}
	return ChannelSelection{}
}

pub fn selected_contact(p &CollabPanel) ContactSelection {
	if ix := p.selection {
		if ix >= 0 && ix < p.entries.len && p.entries[ix].kind == .contact {
			return ContactSelection{ values: [p.entries[ix].contact.clone()] }
		}
	}
	return ContactSelection{}
}

pub fn selected_entry_is_favorite(p &CollabPanel) bool {
	if ix := p.selection {
		return ix >= 0 && ix < p.entries.len && p.entries[ix].kind == .channel && p.entries[ix].is_favorite
	}
	return false
}

pub fn collapse_selected_channel(mut p CollabPanel) {
	chosen := selected_channel(&p)
	if chosen.values.len == 0 { return }
	id := chosen.values[0].id
	if !is_channel_collapsed(&p, id) { toggle_channel_collapsed(mut p, id) }
}

pub fn expand_selected_channel(mut p CollabPanel) {
	chosen := selected_channel(&p)
	if chosen.values.len == 0 { return }
	id := chosen.values[0].id
	if is_channel_collapsed(&p, id) { toggle_channel_collapsed(mut p, id) }
}

fn collapsed_position(p &CollabPanel, id u64) (int, bool) {
	mut lo := 0
	mut hi := p.collapsed_channels.len
	for lo < hi {
		mid := lo + (hi - lo) / 2
		if p.collapsed_channels[mid] < id { lo = mid + 1 } else { hi = mid }
	}
	return lo, lo < p.collapsed_channels.len && p.collapsed_channels[lo] == id
}

pub fn toggle_channel_collapsed(mut p CollabPanel, id u64) {
	ix, found := collapsed_position(&p, id)
	if found { p.collapsed_channels.delete(ix) } else { p.collapsed_channels.insert(ix, id) }
	serialize(mut p)
	refresh(mut p, true)
	notify(mut p)
	activate_focus(mut p)
}

pub fn is_channel_collapsed(p &CollabPanel, id u64) bool {
	_, found := collapsed_position(p, id)
	return found
}

pub fn is_channel_favorited(p &CollabPanel, id u64) bool { return id in p.snapshot.favorites }

pub fn toggle_favorite_channel(mut p CollabPanel, id u64) {
	ix := p.snapshot.favorites.index(id)
	if ix >= 0 { p.snapshot.favorites.delete(ix) } else { p.snapshot.favorites << id }
	emit(mut p, Effect{ kind: .toggle_favorite, id: id })
	persist_favorites(mut p)
}

pub fn persist_filter_occupied_channels(mut p CollabPanel) {
	mut work := panel_work(&p, if p.filter_occupied_channels {
		.write_filter
	} else {
		.delete_filter
	})
	work.key = filter_occupied_channels_key
	work.payload = if p.filter_occupied_channels { '1' } else { '' }
	task := start_attached(mut p, work) or {
		p.errors << err.msg()
		return
	}
	p.pending_filter = [task]
}

pub fn persist_favorites(mut p CollabPanel) {
	mut work := panel_work(&p, .write_favorites)
	work.key = favorite_channels_key
	work.payload = json2.encode(p.snapshot.favorites, escape_unicode: true, time_as_unix: true)
	task := start_attached(mut p, work) or {
		p.errors << err.msg()
		return
	}
	p.pending_favorites = [task]
}

pub fn leave_call(mut p CollabPanel) {
	mut work := panel_work(&p, .hang_up)
	work.error_title = 'Failed to hang up'
	work.strong = [p.resources.active_call.clone()]
	schedule(mut p, work)
}

pub fn toggle_contact_finder(mut p CollabPanel) {
	if !workspace_alive(&p) { return }
	mut work := panel_work(&p, .contact_finder)
	work.strong = [p.resources.user_store.clone()]
	schedule(mut p, work)
}

pub fn new_root_channel(mut p CollabPanel) {
	p.editing = [EditingState{ kind: .create }]
	refresh(mut p, false)
	select_channel_editor(mut p)
	focus_id(mut p, p.resources.name_focus.id)
	notify(mut p)
}

pub fn select_channel_editor(mut p CollabPanel) {
	p.selection = none
	for i in 0 .. p.entries.len {
		if p.entries[i].kind == .channel_editor {
			p.selection = i
			return
		}
	}
}

pub fn new_subchannel(mut p CollabPanel, id u64) {
	for i := p.collapsed_channels.len - 1; i >= 0; i-- {
		if p.collapsed_channels[i] == id { p.collapsed_channels.delete(i) }
	}
	p.editing = [EditingState{ kind: .create, location: id }]
	refresh(mut p, false)
	select_channel_editor(mut p)
	focus_id(mut p, p.resources.name_focus.id)
	notify(mut p)
}

pub fn manage_members(mut p CollabPanel, id u64) { show_channel_modal(mut p, id, .manage_members) }

pub fn remove_selected_channel(mut p CollabPanel) {
	chosen := selected_channel(&p)
	if chosen.values.len > 0 { remove_channel(mut p, chosen.values[0].id) }
}

pub fn rename_selected_channel(mut p CollabPanel) {
	chosen := selected_channel(&p)
	if chosen.values.len > 0 { rename_channel(mut p, chosen.values[0].id) }
}

pub fn rename_channel(mut p CollabPanel, id u64) {
	ix := channel_index(&p.snapshot, id) or { return }
	if !p.snapshot.channels[ix].admin { return }
	p.editing = [EditingState{ kind: .rename, location: id }]
	p.name_text = p.snapshot.channels[ix].name.clone()
	emit(mut p, Effect{ kind: .set_editor_text, target: p.resources.name_editor.id, text: p.name_text.clone() })
	emit(mut p, Effect{ kind: .select_all, target: p.resources.name_editor.id })
	focus_id(mut p, p.resources.name_focus.id)
	refresh(mut p, false)
	select_channel_editor(mut p)
}

pub fn open_selected_channel_notes(mut p CollabPanel) {
	chosen := selected_channel(&p)
	if chosen.values.len > 0 { open_channel_notes(mut p, chosen.values[0].id) }
}

pub fn toggle_selected_channel_favorite(mut p CollabPanel) {
	chosen := selected_channel(&p)
	if chosen.values.len > 0 { toggle_favorite_channel(mut p, chosen.values[0].id) }
}

pub fn set_channel_visibility(mut p CollabPanel, id u64, visibility Visibility) {
	mut work := panel_work(&p, .set_visibility)
	work.id = id
	work.visibility = visibility
	work.error_title = 'Failed to set channel visibility'
	work.strong = [p.resources.channel_store.clone()]
	schedule(mut p, work)
}

pub fn start_move_channel(mut p CollabPanel, id u64) { p.channel_clipboard = id }

pub fn start_move_selected_channel(mut p CollabPanel) {
	chosen := selected_channel(&p)
	if chosen.values.len > 0 { start_move_channel(mut p, chosen.values[0].id) }
}

pub fn move_channel_on_clipboard(mut p CollabPanel, to u64) {
	id := p.channel_clipboard or { return }
	p.channel_clipboard = none
	move_channel(mut p, id, to)
}

pub fn move_channel(mut p CollabPanel, id u64, to u64) {
	mut work := panel_work(&p, .move_channel)
	work.id = id
	work.other_id = to
	work.error_title = 'Failed to move channel'
	work.strong = [p.resources.channel_store.clone()]
	schedule(mut p, work)
}

pub fn move_channel_up(mut p CollabPanel) { reorder_selected_channel(mut p, .up) }

pub fn move_channel_down(mut p CollabPanel) { reorder_selected_channel(mut p, .down) }

pub fn reorder_selected_channel(mut p CollabPanel, direction Direction) {
	chosen := selected_channel(&p)
	if chosen.values.len == 0 { return }
	id := chosen.values[0].id
	if selected_entry_is_favorite(&p) {
		reorder_favorite(mut p, id, direction)
		return
	}
	mut work := panel_work(&p, .reorder_channel)
	work.id = id
	work.direction = direction
	work.error_title = if direction == .up {
		'Failed to move channel up'
	} else {
		'Failed to move channel down'
	}
	work.strong = [p.resources.channel_store.clone()]
	schedule(mut p, work)
}

pub fn reorder_favorite(mut p CollabPanel, id u64, direction Direction) {
	ix := p.snapshot.favorites.index(id)
	if ix >= 0 {
		target := if direction == .up { ix - 1 } else { ix + 1 }
		if target >= 0 && target < p.snapshot.favorites.len {
			value := p.snapshot.favorites[ix]
			p.snapshot.favorites[ix] = p.snapshot.favorites[target]
			p.snapshot.favorites[target] = value
			emit(mut p, Effect{ kind: .set_favorites, ids: p.snapshot.favorites.clone() })
		}
	}
	persist_favorites(mut p)
}

pub fn open_channel_notes(mut p CollabPanel, id u64) {
	workspace := upgrade_handle(&p.workspace) or { return }
	mut work := panel_work(&p, .open_notes)
	work.id = id
	work.strong = [workspace]
	schedule(mut p, work)
}

pub fn show_inline_context_menu(mut p CollabPanel) {
	ix := p.selection or { return }
	bounds := bounds_for_item(&p, ix) or { return }
	center := Point{ x: bounds.origin.x + bounds.width / 2, y: bounds.origin.y + bounds.height / 2 }
	chosen := selected_channel(&p)
	if chosen.values.len > 0 {
		deploy_channel_context_menu(mut p, center, chosen.values[0].id, ix)
		emit(mut p, Effect{ kind: .stop_propagation })
		return
	}
	contact := selected_contact(&p)
	if contact.values.len > 0 {
		deploy_contact_context_menu(mut p, center, &contact.values[0], false)
		emit(mut p, Effect{ kind: .stop_propagation })
	}
}

pub fn dispatch_context(p &CollabPanel) []string {
	mut context := p.snapshot.platform_context.clone()
	context << 'CollabPanel'
	context << 'menu'
	context << if p.name_focused || p.filter_focused { 'editing' } else { 'not_editing' }
	return context
}

pub fn show_channel_modal(mut p CollabPanel, id u64, mode ModalMode) {
	mut work := panel_work(&p, .modal)
	work.id = id
	work.mode = mode
	work.strong = [p.resources.user_store.clone(), p.resources.channel_store.clone()]
	schedule(mut p, work)
}

pub fn leave_channel(mut p CollabPanel, id u64) {
	user := p.snapshot.current_user or { return }
	ix := channel_index(&p.snapshot, id) or { return }
	mut work := panel_work(&p, .prompt_leave)
	work.id = id
	work.other_id = user
	work.text = 'Are you sure you want to leave "#' + p.snapshot.channels[ix].name + '"?'
	work.payload = 'Leave\nCancel'
	work.error_title = 'Failed to leave channel'
	schedule(mut p, work)
}

pub fn remove_channel(mut p CollabPanel, id u64) {
	ix := channel_index(&p.snapshot, id) or { return }
	mut work := panel_work(&p, .prompt_remove_channel)
	work.id = id
	work.text = 'Are you sure you want to remove the channel "' + p.snapshot.channels[ix].name + '"?'
	work.payload = 'Remove\nCancel'
	work.strong = [p.resources.channel_store.clone()]
	schedule(mut p, work)
}

pub fn remove_contact(mut p CollabPanel, id u64, login &string) {
	mut work := panel_work(&p, .prompt_remove_contact)
	work.id = id
	work.text = 'Are you sure you want to remove "' + login.clone() + '" from your contacts?'
	work.payload = 'Remove\nCancel'
	work.error_title = 'Failed to remove contact'
	work.strong = [p.resources.user_store.clone()]
	schedule(mut p, work)
}

pub fn respond_to_contact_request(mut p CollabPanel, id u64, accept bool) {
	mut work := panel_work(&p, .respond_contact)
	work.id = id
	work.accept = accept
	work.error_title = 'Failed to respond to contact request'
	work.strong = [p.resources.user_store.clone()]
	schedule(mut p, work)
}

pub fn respond_to_channel_invite(mut p CollabPanel, id u64, accept bool) {
	mut work := panel_work(&p, .respond_invite)
	work.id = id
	work.accept = accept
	work.strong = [p.resources.channel_store.clone()]
	schedule(mut p, work)
}

pub fn call(mut p CollabPanel, id u64) {
	mut work := panel_work(&p, .invite)
	work.id = id
	work.error_title = 'Call failed'
	work.strong = [p.resources.project.clone(), p.resources.active_call.clone()]
	schedule(mut p, work)
}

pub fn join_channel(mut p CollabPanel, id u64) {
	workspace := upgrade_handle(&p.workspace) or { return }
	if !p.snapshot.multi_workspace { return }
	app_state := p.host.workspace_app_state(&workspace) or {
		p.errors << err.msg()
		return
	}
	mut work := panel_work(&p, .join_channel)
	work.id = id
	work.error_title = 'Failed to join channel'
	work.strong = [app_state]
	schedule(mut p, work)
}

pub fn copy_channel_link(mut p CollabPanel, id u64) {
	channel_index(&p.snapshot, id) or { return }
	link := p.host.channel_link(id, false) or {
		p.errors << err.msg()
		return
	}
	emit(mut p, Effect{ kind: .clipboard, text: link })
}

pub fn copy_channel_notes_link(mut p CollabPanel, id u64) {
	channel_index(&p.snapshot, id) or { return }
	link := p.host.channel_link(id, true) or {
		p.errors << err.msg()
		return
	}
	emit(mut p, Effect{ kind: .clipboard, text: link })
}

pub fn channel_is_active(p &CollabPanel, id u64) bool {
	return p.snapshot.room.present && p.snapshot.room.channel_id == ?u64(id)
}

fn join_project(mut p CollabPanel, id u64, host_user_id u64) {
	workspace := upgrade_handle(&p.workspace) or { return }
	app_state := p.host.workspace_app_state(&workspace) or {
		p.errors << err.msg()
		return
	}
	mut work := panel_work(&p, .join_project)
	work.id = id
	work.other_id = host_user_id
	work.error_title = 'Failed to join project'
	work.strong = [app_state]
	schedule(mut p, work)
}

fn open_screen(mut p CollabPanel, peer u64) {
	workspace := upgrade_handle(&p.workspace) or { return }
	mut work := panel_work(&p, .open_screen)
	work.id = peer
	work.strong = [workspace]
	schedule(mut p, work)
}

fn follow(mut p CollabPanel, peer u64) {
	workspace := upgrade_handle(&p.workspace) or { return }
	mut work := panel_work(&p, .follow)
	work.id = peer
	work.strong = [workspace]
	schedule(mut p, work)
}
