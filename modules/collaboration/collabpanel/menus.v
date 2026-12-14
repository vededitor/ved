// SPDX-License-Identifier: GPL-3.0-or-later
module collabpanel

pub fn has_subchannels(p &CollabPanel, ix int) bool {
	return ix >= 0 && ix < p.entries.len && p.entries[ix].kind == .channel && p.entries[ix].has_children
}

fn menu_item(p &CollabPanel, label string, kind CallbackKind, id u64) MenuItem {
	return MenuItem{ label: label, callbacks: [callback(p, kind, id)] }
}

fn show_menu(mut p CollabPanel, model MenuModel, contact bool, notify_after bool) {
	resources := p.host.create_menu(&model) or {
		p.errors << err.msg()
		return
	}
	focus_id(mut p, resources.focus.id)
	p.context_menu = [MenuState{ model: model, resources: resources }]
	emit(mut p, Effect{ kind: .show_menu, target: p.context_menu[0].resources.menu.id, value: contact })
	if notify_after { notify(mut p) }
}

pub fn dismiss_menu(mut p CollabPanel, contact bool) {
	if p.context_contains_focus { activate_focus(mut p) }
	p.context_menu.clear()
	if contact { p.contact_context.clear() }
	notify(mut p)
}

pub fn deploy_participant_context_menu(mut p CollabPanel, position Point, user_id u64, role Role) {
	if role !in [.guest, .talker, .member] { return }
	mut items := []MenuItem{}
	if role == .guest {
		items << MenuItem{ label: 'Grant Mic Access', callbacks: [Callback{ kind: .grant_role, target: downgrade_handle(&p.resources.panel), id: user_id, role: .talker, text: 'Failed to grant mic access' }] }
	}
	if role == .guest || role == .talker {
		items << MenuItem{ label: 'Grant Write Access', callbacks: [Callback{ kind: .grant_role, target: downgrade_handle(&p.resources.panel), id: user_id, role: .member, text: 'Failed to grant write access' }] }
	}
	if role == .member || role == .talker {
		items << MenuItem{ label: if role == .talker { 'Mute' } else { 'Revoke Access' }, callbacks: [Callback{ kind: .grant_role, target: downgrade_handle(&p.resources.panel), id: user_id, role: .guest, text: 'Failed to revoke access' }] }
	}
	show_menu(mut p, MenuModel{ items: items, position: position }, false, false)
}

pub fn deploy_channel_context_menu(mut p CollabPanel, position Point, id u64, ix int) {
	mut items := []MenuItem{}
	if has_subchannels(&p, ix) {
		label := if is_channel_collapsed(&p, id) {
			'Expand Subchannels'
		} else {
			'Collapse Subchannels'
		}
		items << menu_item(&p, label, .toggle_channel, id)
	}
	items << menu_item(&p, 'Open Notes', .open_notes, id)
	items << menu_item(&p, 'Copy Channel Link', .copy_channel, id)
	items << menu_item(&p, 'Copy Channel Notes Link', .copy_notes, id)
	items << MenuItem{ separator: true }
	favorite := if is_channel_favorited(&p, id) {
		'Remove from Favorites'
	} else {
		'Add to Favorites'
	}
	items << menu_item(&p, favorite, .favorite, id)
	mut root := false
	mut admin := false
	mut public_channel := false
	if ci := channel_index(&p.snapshot, id) {
		root = p.snapshot.channels[ci].parent_path.len == 0
		admin = p.snapshot.channels[ci].admin
		public_channel = p.snapshot.channels[ci].visibility == .public_channel
	}
	if admin {
		items << MenuItem{ separator: true }
		items << menu_item(&p, 'New Subchannel', .new_subchannel, id)
		items << MenuItem{ label: 'Rename', action: 'SecondaryConfirm', callbacks: [callback(&p, .rename_channel, id)] }
		if clipboard := p.channel_clipboard {
			if ci := channel_index(&p.snapshot, clipboard) {
				items << MenuItem{ separator: true }
				label := "Move '#" + p.snapshot.channels[ci].name + "' here"
				items << menu_item(&p, label, .move_here, id)
			}
		}
		if root {
			items << MenuItem{ separator: true }
			items << menu_item(&p, 'Manage Members', .manage_members, id)
		} else {
			items << menu_item(&p, 'Move this channel', .start_move, id)
			items << MenuItem{ separator: true }
			items << MenuItem{
				label:     if public_channel {
					'Make Channel Private'
				} else {
					'Make Channel Public'
				}
				callbacks: [Callback{
					kind:       .set_visibility
					target:     downgrade_handle(&p.resources.panel)
					id:         id
					visibility: if public_channel {
						.members
					} else {
						.public_channel
					}
				}]
			}
		}
		items << menu_item(&p, 'Delete', .remove_channel, id)
	}
	if root {
		if !admin { items << MenuItem{ separator: true } }
		items << menu_item(&p, 'Leave Channel', .leave_channel, id)
	}
	show_menu(mut p, MenuModel{ items: items, position: position }, false, true)
}

pub fn deploy_contact_context_menu(mut p CollabPanel, position Point, contact &Contact, via_button bool) {
	p.contact_context = [ContactContext{ user_id: contact.user.id, via_button: via_button }]
	mut items := []MenuItem{}
	if contact.online && !contact.busy {
		label := if p.snapshot.room.present {
			'Invite ' + contact.user.username + ' to join'
		} else {
			'Call ' + contact.user.username
		}
		items << MenuItem{ label: label, callbacks: [Callback{ kind: .invite, target: downgrade_handle(&p.resources.panel), id: contact.user.id, strong: [p.resources.panel.clone()] }] }
	}
	mut captured := contact.owners.clone()
	captured << contact.user.owners.clone()
	captured << p.resources.panel.clone()
	items << MenuItem{ label: 'Remove Contact', callbacks: [Callback{ kind: .remove_contact, target: downgrade_handle(&p.resources.panel), id: contact.user.id, text: contact.user.username.clone(), strong: captured }] }
	show_menu(mut p, MenuModel{ items: items, position: position }, true, true)
}

pub struct CallbackEvent {
pub:
	position Point
	hovered  bool
	dragged  []Channel
}

// Hosts pass the freshly observed event/drag payload and borrow the owned
// callback. A callback cannot keep the panel alive after its entity expires.
pub fn invoke_callback(mut p CollabPanel, cb &Callback, event &CallbackEvent) bool {
	if cb.target.id != p.resources.panel.id || !weak_alive(&cb.target) { return false }
	match cb.kind {
		.leave_call { leave_call(mut p) }
		.follow { follow(mut p, cb.id) }
		.join_project { join_project(mut p, cb.id, cb.other_id) }
		.open_screen { open_screen(mut p, cb.id) }
		.open_notes { open_channel_notes(mut p, cb.id) }
		.join_channel { join_channel(mut p, cb.id) }
		.contact_finder { toggle_contact_finder(mut p) }
		.participant_menu { deploy_participant_context_menu(mut p, event.position, cb.id, cb.role) }
		.channel_menu { deploy_channel_context_menu(mut p, event.position, cb.id, cb.index) }
		.contact_menu {
			if cb.contacts.len > 0 {
				deploy_contact_context_menu(mut p, event.position, &cb.contacts[0], cb.value)
			}
		}
		.toggle_channel { toggle_channel_collapsed(mut p, cb.id) }
		.favorite { toggle_favorite_channel(mut p, cb.id) }
		.new_root { new_root_channel(mut p) }
		.new_subchannel { new_subchannel(mut p, cb.id) }
		.rename_channel { rename_channel(mut p, cb.id) }
		.manage_members { manage_members(mut p, cb.id) }
		.move_here { move_channel_on_clipboard(mut p, cb.id) }
		.start_move { start_move_channel(mut p, cb.id) }
		.set_visibility { set_channel_visibility(mut p, cb.id, cb.visibility) }
		.remove_channel { remove_channel(mut p, cb.id) }
		.leave_channel { leave_channel(mut p, cb.id) }
		.remove_contact { remove_contact(mut p, cb.id, &cb.text) }
		.respond_contact { respond_to_contact_request(mut p, cb.id, cb.value) }
		.respond_invite { respond_to_channel_invite(mut p, cb.id, cb.value) }
		.invite { call(mut p, cb.id) }
		.grant_role {
			if p.snapshot.room.present {
				mut work := panel_work(&p, .set_participant_role)
				work.id = cb.id
				work.role = cb.role
				work.error_title = cb.text.clone()
				work.strong = p.snapshot.room.owners.clone()
				schedule(mut p, work)
			}
		}
		.toggle_section { toggle_section_expanded(mut p, cb.section) }
		.clear_filter {
			reset_filter_editor_text(mut p)
			notify(mut p)
		}
		.filter_occupied {
			p.filter_occupied_channels = !p.filter_occupied_channels
			refresh(mut p, true)
			persist_filter_occupied_channels(mut p)
		}
		.toggle_auto_watch { schedule(mut p, panel_work(&p, .toggle_auto_watch)) }
		.connect {
			mut work := panel_work(&p, .connect)
			work.strong = [p.resources.client.clone()]
			schedule(mut p, work)
		}
		.copy_channel { copy_channel_link(mut p, cb.id) }
		.copy_notes { copy_channel_notes_link(mut p, cb.id) }
		.copy_text { emit(mut p, Effect{ kind: .clipboard, text: cb.text.clone() }) }
		.channel_hover {
			same := p.hovered.len > 0 && p.hovered[0].id == cb.id && p.hovered[0].favorite == cb.value
			if event.hovered && !same {
				p.hovered = [HoveredChannel{ id: cb.id, favorite: cb.value }]
				notify(mut p)
			} else if !event.hovered && same {
				p.hovered.clear()
				notify(mut p)
			}
		}
		.channel_drop {
			if event.dragged.len > 0 && channel_root(&event.dragged[0]) == cb.other_id {
				move_channel(mut p, event.dragged[0].id, cb.id)
			}
		}
		.drag_channel { p.active_drag = true }
		.toast_accept, .toast_decline, .toast_dismiss, .toast_focus { return false }
	}
	return true
}
