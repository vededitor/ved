// SPDX-License-Identifier: GPL-3.0-or-later
module channelmodal

import sync.arc

pub fn (delegate &ChannelModalDelegate) member_status(user_id u64, runtime &Runtime) ?MemberKind {
	for index in 0 .. delegate.members.len {
		member := &delegate.members[index]
		if member.user.get().legacy_id == user_id { return member.kind }
	}
	if runtime.has_pending_invite(delegate.channel_store.id(), delegate.channel_id, user_id) {
		return .invitee
	}
	return none
}

pub fn (delegate &'a ChannelModalDelegate) member_at_index['a](index int) ?&'a Membership {
	if index < 0 || index >= delegate.matching_member_indices.len { return none }
	actual := delegate.matching_member_indices[index]
	if actual < 0 || actual >= delegate.members.len { return none }
	return &delegate.members[actual]
}

pub fn (delegate &ChannelModalDelegate) user_at_index(index int) ?arc.Arc[User] {
	if delegate.mode == .manage_members {
		member := delegate.member_at_index(index) or { return none }
		return member.user.clone()
	}
	if index < 0 || index >= delegate.matching_users.len { return none }
	return delegate.matching_users[index].clone()
}

pub fn (mut delegate ChannelModalDelegate) confirm(mut runtime Runtime) {
	user := delegate.user_at_index(delegate.selected) or { return }
	confirm_user(mut delegate, user, mut runtime)
}

fn confirm_user(mut delegate ChannelModalDelegate, user arc.Arc[User], mut runtime Runtime) {
	user_id := user.get().legacy_id
	if runtime.current_user_id(delegate.user_store.id()) == ?u64(user_id) { return }
	if delegate.mode == .manage_members {
		delegate.show_context_menu(delegate.selected, mut runtime) or { runtime.log_error(err.msg()) }
		return
	}
	status := delegate.member_status(user_id, &runtime)
	if status == ?MemberKind(.invitee) {
		delegate.remove_member(user_id) or { false }
		return
	}
	if status == ?MemberKind(.member) { return }
	delegate.invite_member(user)
}

pub fn (delegate &ChannelModalDelegate) dismissed(mut runtime Runtime) {
	if delegate.context_menu.len == 0 {
		if owner := delegate.channel_modal.upgrade() { dismiss_owner(owner, mut runtime) }
	}
}

pub fn (mut delegate ChannelModalDelegate) set_user_role(user_id u64, role ChannelRole) ?bool {
	delegate.operations << OperationTask{
		kind:       .set_role
		store:      delegate.channel_store.clone()
		picker:     delegate.picker.clone()
		channel_id: delegate.channel_id
		user_id:    user_id
		role:       role
	}
	return true
}

pub fn (mut delegate ChannelModalDelegate) remove_member(user_id u64) ?bool {
	delegate.operations << OperationTask{
		kind:       .remove
		store:      delegate.channel_store.clone()
		picker:     delegate.picker.clone()
		channel_id: delegate.channel_id
		user_id:    user_id
	}
	return true
}

pub fn (mut delegate ChannelModalDelegate) invite_member(user arc.Arc[User]) {
	user_id := user.get().legacy_id
	delegate.operations << OperationTask{
		kind:       .invite
		store:      delegate.channel_store.clone()
		picker:     delegate.picker.clone()
		channel_id: delegate.channel_id
		user_id:    user_id
		role:       .member
		users:      [user]
	}
}

fn (task &OperationTask) request(mut runtime Runtime) ! {
	match task.kind {
		.set_role {
			runtime.set_member_role(task.store.id(), task.channel_id, task.user_id, task.role)!
		}
		.remove { runtime.remove_member(task.store.id(), task.channel_id, task.user_id)! }
		.invite { runtime.invite_member(task.store.id(), task.channel_id, task.user_id, .member)! }
	}
}

pub fn (task OperationTask) execute(mut delegate ChannelModalDelegate, mut runtime Runtime) bool {
	return execute_operation(task, mut delegate, mut runtime)
}

fn execute_operation(task OperationTask, mut delegate ChannelModalDelegate, mut runtime Runtime) bool {
	task.request(mut runtime) or {
		title := match task.kind {
			.set_role { 'Failed to update role' }
			.remove { 'Failed to remove member' }
			.invite { 'Failed to invite member' }
		}
		runtime.prompt_error(title, err.msg())
		return false
	}
	if !same_weak(&task.picker, &delegate.picker) { return false }
	match task.kind {
		.set_role {
			for index in 0 .. delegate.members.len {
				if delegate.members[index].user.get().legacy_id == task.user_id {
					delegate.members[index].role = task.role
					break
				}
			}
		}
		.remove { remove_local_member(mut delegate, task.user_id) }
		.invite {
			member := Membership{ user: task.users[0].clone(), kind: .invitee, role: .member }
			index := membership_insertion_index(&delegate.members, &member)
			delegate.members.insert(index, member)
		}
	}
	if owner := delegate.picker.upgrade() { finish_operation(owner, task.kind, mut runtime) }
	return true
}

fn finish_operation(owner arc.Arc[NativeLease], kind OperationKind, mut runtime Runtime) {
	if kind != .invite { runtime.focus_picker(owner.get().id) }
	runtime.notify(owner.get().id)
}

fn remove_local_member(mut delegate ChannelModalDelegate, user_id u64) {
	mut removed := -1
	for index in 0 .. delegate.members.len {
		if delegate.members[index].user.get().legacy_id == user_id {
			removed = index
			break
		}
	}
	if removed >= 0 {
		delegate.members.delete(removed)
		mut retained := []int{}
		for index in delegate.matching_member_indices {
			if index == removed { continue }
			retained << if index > removed { index - 1 } else { index }
		}
		delegate.matching_member_indices = retained
	}
	last := if delegate.matching_member_indices.len > 0 {
		delegate.matching_member_indices.len - 1
	} else {
		0
	}
	if delegate.selected > last { delegate.selected = last }
}

fn membership_cmp(left &Membership, right &Membership) int {
	if left.role != right.role { return if int(left.role) < int(right.role) { -1 } else { 1 } }
	if left.kind != right.kind { return if left.kind == .member { -1 } else { 1 } }
	a := &left.user.get().username
	b := &right.user.get().username
	return if *a < *b {
		-1
	} else if *a > *b {
		1
	} else {
		0
	}
}

fn membership_insertion_index(members &[]Membership, member &Membership) int {
	mut base := 0
	mut size := members.len
	if size == 0 { return 0 }
	// Rust slice::binary_search_by_key keeps the last equal probe as its base.
	for size > 1 {
		half := size / 2
		middle := base + half
		if membership_cmp(&(*members)[middle], member) <= 0 { base = middle }
		size -= half
	}
	return base + if membership_cmp(&(*members)[base], member) < 0 { 1 } else { 0 }
}
