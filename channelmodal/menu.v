// SPDX-License-Identifier: GPL-3.0-or-later
module channelmodal

import sync.arc

fn menu_entry(text string, user_id u64, kind OperationKind, role ChannelRole, picker &NativeHandle) MenuEntry {
	return MenuEntry{ text: text, callbacks: [MenuCallback{ picker: picker.clone(), user_id: user_id, kind: kind, role: role }] }
}

fn menu_entries(role ChannelRole, user_id u64, picker NativeHandle) []MenuEntry {
	mut entries := []MenuEntry{}
	if role == .admin || role == .member {
		entries << menu_entry('Demote to Guest', user_id, .set_role, .guest, &picker)
	}
	if role == .admin || role == .guest {
		label := if role == .guest { 'Promote to Member' } else { 'Demote to Member' }
		entries << menu_entry(label, user_id, .set_role, .member, &picker)
	}
	if role == .member || role == .guest {
		entries << menu_entry('Promote to Admin', user_id, .set_role, .admin, &picker)
	}
	entries << MenuEntry{ separator: true }
	entries << menu_entry('Remove from Channel', user_id, .remove, .member, &picker)
	finished := entries.clone()
	drop_owned(entries)
	// Entries retain their own cloned picker. Release the construction owner
	// explicitly after lending it to the entry builders.
	drop_owned(picker)
	return finished
}

pub fn (mut delegate ChannelModalDelegate) show_context_menu(index int, mut runtime Runtime) ! {
	show_context_menu(mut delegate, index, mut runtime)!
}

fn show_context_menu(mut delegate ChannelModalDelegate, index int, mut runtime Runtime) ! {
	membership := delegate.member_at_index(index) or { return }
	user_id := membership.user.get().legacy_id
	role := membership.role
	owner := delegate.picker.upgrade() or { return }
	entries := menu_entries(role, user_id, NativeHandle{ core: owner })
	menu := runtime.create_menu(&entries)!
	runtime.focus_menu(menu.id())
	subscription := runtime.subscribe_menu(menu.id(), MenuDismissal{ picker: delegate.picker.clone() })!
	delegate.context_menu = [MenuSession{ entries: entries, resources: MenuResources{ menu: menu, subscription: subscription } }]
}

pub fn (callback &MenuCallback) activate(mut delegate ChannelModalDelegate) bool {
	if !handle_matches(&callback.picker, &delegate.picker) { return false }
	match callback.kind {
		.set_role { delegate.set_user_role(callback.user_id, callback.role) or { false } }
		.remove { delegate.remove_member(callback.user_id) or { false } }
		.invite { return false }
	}
	return true
}

pub fn (dismissal MenuDismissal) complete(mut delegate ChannelModalDelegate, mut runtime Runtime) bool {
	return complete_dismissal(dismissal, mut delegate, mut runtime)
}

fn complete_dismissal(dismissal MenuDismissal, mut delegate ChannelModalDelegate, mut runtime Runtime) bool {
	if !same_weak(&dismissal.picker, &delegate.picker) { return false }
	delegate.context_menu = []MenuSession{}
	if owner := delegate.picker.upgrade() { focus_and_notify(owner, mut runtime) }
	return true
}

fn focus_and_notify(owner arc.Arc[NativeLease], mut runtime Runtime) {
	runtime.focus_picker(owner.get().id)
	runtime.notify(owner.get().id)
}
