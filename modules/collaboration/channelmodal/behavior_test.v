module channelmodal

import sync.arc

fn release_resource(id u64) {
	assert id > 0
}

fn resource(id u64) NativeHandle { return native_handle(id, release_resource) }

fn fixture_user(id u64, name string) arc.Arc[User] {
	return arc.new(User{ legacy_id: id, username: name, avatar_uri: 'avatar:${id}' })
}

fn fixture_member(id u64, name string, role ChannelRole, kind MemberKind) Membership {
	return Membership{ user: fixture_user(id, name), role: role, kind: kind }
}

struct TestRuntime {
mut:
	channels   []Channel = [Channel{ id: 7, name: 'team', visibility: .public_, link: 'https://example.com/team' }]
	current    ?u64
	pending    []u64
	members    []Membership
	users      []arc.Arc[User]
	observers  []ChannelObserver
	dismissals []MenuDismissal
	trace      []string
	logs       []string
	prompts    []string
	clipboard  string
	failed     bool
	menus      int
}

fn (h &TestRuntime) channel_for_id(_ u64, id u64) ?Channel {
	for index in 0 .. h.channels.len {
		if h.channels[index].id == id { return h.channels[index].clone() }
	}
	return none
}

fn (h &TestRuntime) current_user_id(_ u64) ?u64 { return h.current }

fn (h &TestRuntime) has_pending_invite(_ u64, _ u64, id u64) bool { return id in h.pending }

fn (mut h TestRuntime) observe_channel(_ u64, observer ChannelObserver) ! {
	h.observers << observer
}

fn (mut h TestRuntime) search_members(_ u64, channel u64, query &string, limit int) ![]Membership {
	assert channel == 7 && limit == 100
	h.trace << 'members:${*query}'
	if h.failed { return error('offline') }
	return h.members.clone()
}

fn (mut h TestRuntime) search_users(_ u64, query &string) ![]arc.Arc[User] {
	h.trace << 'users:${*query}'
	if h.failed { return error('offline') }
	mut users := []arc.Arc[User]{}
	for index in 0 .. h.users.len { users << h.users[index].clone() }
	return users
}

fn (mut h TestRuntime) set_visibility(_ u64, channel u64, value Visibility) ! {
	assert channel == 7
	if h.failed { return error('offline') }
	h.trace << 'visibility:${value}'
}

fn (mut h TestRuntime) set_member_role(_ u64, _ u64, id u64, role ChannelRole) ! {
	if h.failed { return error('offline') }
	h.trace << 'role:${id}:${role}'
}

fn (mut h TestRuntime) remove_member(_ u64, _ u64, id u64) ! {
	if h.failed { return error('offline') }
	h.trace << 'remove:${id}'
}

fn (mut h TestRuntime) invite_member(_ u64, _ u64, id u64, role ChannelRole) ! {
	assert role == .member
	if h.failed { return error('offline') }
	h.trace << 'invite:${id}'
}

fn (mut h TestRuntime) create_menu(entries &[]MenuEntry) !NativeHandle {
	if h.failed { return error('menu unavailable') }
	assert entries[entries.len - 2].separator
	h.trace << 'create_menu'
	h.menus++
	return resource(u64(100 + h.menus))
}

fn (mut h TestRuntime) subscribe_menu(_ u64, dismissal MenuDismissal) !NativeHandle {
	h.trace << 'subscribe_menu'
	h.dismissals << dismissal
	return resource(u64(200 + h.menus))
}

fn (mut h TestRuntime) focus_picker(id u64) { h.trace << 'focus_picker:${id}' }

fn (mut h TestRuntime) focus_menu(id u64) { h.trace << 'focus_menu:${id}' }

fn (mut h TestRuntime) notify(id u64) { h.trace << 'notify:${id}' }

fn (mut h TestRuntime) dismiss(id u64) { h.trace << 'dismiss:${id}' }

fn (mut h TestRuntime) write_clipboard(text string) { h.clipboard = text }

fn (mut h TestRuntime) log_error(text string) { h.logs << text }

fn (mut h TestRuntime) prompt_error(title string, text string) { h.prompts << '${title}: ${text}' }

fn fixture_modal(mode Mode, mut h TestRuntime) ChannelModal {
	return new_modal(resource(1), resource(2), 7, mode, resource(3), resource(4), resource(5), mut h) or { panic(err) }
}

fn run_search(mut m ChannelModal, query string, mut h TestRuntime) bool {
	task := m.delegate.update_matches(query)
	return task.execute(mut m.delegate, mut h)
}

fn run_operation(mut m ChannelModal, mut h TestRuntime) bool {
	task := m.delegate.operations.pop_left()
	return task.execute(mut m.delegate, mut h)
}

fn test_modal_modes_render_visibility_clipboard_and_observer() {
	mut h := TestRuntime{}
	mut m := fixture_modal(.manage_members, mut h)
	assert h.observers.len == 1 && m.focus_handle().id() == 5
	assert m.searches.len == 1 && m.searches[0].kind == .members && m.searches[0].query == ''
	view := m.render(&h)
	assert !view.empty && view.channel_name == 'team' && view.copy_link
	assert view.visibility == .selected && view.tabs[0].selected && !view.tabs[1].selected
	assert view.picker_embedded && view.picker_uniform_list && view.visibility_height_rems == f32(1.375)
	m.delegate.selected = 8
	m.query = 'old'
	m.toggle_mode(mut h)
	assert m.delegate.mode == .invite_members && m.query == '' && m.delegate.selected == 0
	assert m.searches.len == 1 && m.searches[0].kind == .users
	assert h.trace[h.trace.len - 2..] == ['notify:4', 'notify:3']
	m.set_channel_visibility(.indeterminate)
	assert m.visibility_tasks.len == 0
	m.set_channel_visibility(.unselected)
	m.visibility_tasks.pop_left().run(mut h)
	assert h.trace.last() == 'visibility:members'
	m.dispatch(.copy_link, mut h)
	assert h.clipboard == 'https://example.com/team'
	m.dismiss(mut h)
	assert h.trace.last() == 'dismiss:3'
	h.channels = []Channel{}
	assert m.render(&h).empty
	observer := h.observers.pop()
	observer.changed(mut h)
	assert h.trace.last() == 'notify:3'
}

fn test_member_loading_cache_limit_local_fuzzy_and_tie_order() {
	mut h := TestRuntime{
		members: [fixture_member(1, 'Same', .member, .member),
			fixture_member(2, 'Same', .member, .member), fixture_member(3, 'Same', .member, .member),
			fixture_member(4, 'Other', .member, .member)]
	}
	mut m := fixture_modal(.manage_members, mut h)
	assert run_search(mut m, '', mut h)
	assert m.delegate.has_all_members && m.delegate.matching_member_indices == [0, 1, 2, 3]
	assert run_search(mut m, 'Same', mut h)
	assert m.delegate.matching_member_indices == [2, 1, 0]
	assert h.trace.filter(it.starts_with('members:')).len == 1
	assert run_search(mut m, '', mut h) && m.delegate.match_count() == 4
	m.delegate.has_all_members = false
	assert run_search(mut m, 'Sam', mut h) && !m.delegate.has_all_members
	h.members = []Membership{}
	for index in 0 .. 100 {
		h.members << fixture_member(u64(index + 1), 'User${index}', .member, .member)
	}
	assert run_search(mut m, '', mut h) && !m.delegate.has_all_members
	assert m.delegate.match_count() == 100
}

fn test_invite_confirmation_current_user_member_and_pending_status() {
	mut h := TestRuntime{
		current: 1
		pending: [u64(2), 3]
		users:   [fixture_user(1, 'Me'), fixture_user(2, 'Member'), fixture_user(3, 'Pending'),
			fixture_user(4, 'New')]
	}
	mut m := fixture_modal(.invite_members, mut h)
	m.delegate.members = [fixture_member(2, 'Member', .member, .member)]
	assert run_search(mut m, 'name', mut h)
	assert m.delegate.match_count() == 4 && m.delegate.placeholder_text() == 'Search collaborator by username...'
	m.delegate.confirm(mut h)
	assert m.delegate.operations.len == 0
	m.delegate.set_selected_index(1)
	m.delegate.confirm(mut h)
	assert m.delegate.operations.len == 0 && m.delegate.member_status(2, &h)? == .member
	m.delegate.set_selected_index(2)
	m.delegate.confirm(mut h)
	assert m.delegate.operations[0].kind == .remove
	assert run_operation(mut m, mut h)
	m.delegate.set_selected_index(3)
	m.delegate.confirm(mut h)
	assert m.delegate.operations[0].kind == .invite
	assert run_operation(mut m, mut h)
	assert m.delegate.members.len == 2 && m.delegate.members[1].kind == .invitee
	assert m.delegate.member_status(4, &h)? == .invitee
	assert m.delegate.user_at_index(9) == none
}

fn test_role_remove_indices_selection_clamp_and_operation_errors() {
	mut h := TestRuntime{}
	mut m := fixture_modal(.manage_members, mut h)
	m.delegate.members = [fixture_member(1, 'One', .member, .member),
		fixture_member(2, 'Two', .member, .member), fixture_member(3, 'Three', .guest, .member),
		fixture_member(4, 'Four', .guest, .member)]
	m.delegate.matching_member_indices = [3, 1, 0, 2]
	m.delegate.selected = 3
	assert m.delegate.set_user_role(2, .guest)?
	assert run_operation(mut m, mut h) && m.delegate.members[1].role == .guest
	assert h.trace[h.trace.len - 2..] == ['focus_picker:4', 'notify:4']
	assert m.delegate.remove_member(2)?
	assert run_operation(mut m, mut h)
	assert m.delegate.matching_member_indices == [2, 0, 1] && m.delegate.selected == 2
	assert m.delegate.member_at_index(1)?.user.get().legacy_id == 1
	assert m.delegate.set_user_role(1, .admin)?
	h.failed = true
	assert !run_operation(mut m, mut h)
	assert m.delegate.members[0].role == .member
	assert h.prompts.last() == 'Failed to update role: offline'
}

fn test_invitation_sort_key_and_owned_user_retention() {
	mut h := TestRuntime{}
	mut m := fixture_modal(.invite_members, mut h)
	m.delegate.members = [fixture_member(1, 'Zed', .admin, .member),
		fixture_member(2, 'Alice', .member, .member), fixture_member(3, 'Gina', .guest, .member)]
	m.delegate.matching_member_indices = [0, 1, 2]
	bob := fixture_user(4, 'Bob')
	m.delegate.invite_member(bob.clone())
	assert bob.strong_count() == 2
	assert run_operation(mut m, mut h)
	assert bob.strong_count() == 2 && m.delegate.members[2].user.get().legacy_id == 4
	assert m.delegate.members[2].role == .member && m.delegate.members[2].kind == .invitee
	// The source does not rewrite the old manage-mode indices when inviting.
	assert m.delegate.matching_member_indices == [0, 1, 2]
	assert h.trace == ['invite:4', 'notify:4']
}

fn consume_callback(callback MenuCallback, mut delegate ChannelModalDelegate) {
	assert callback.activate(mut delegate)
}

fn inspect_menu(entries &[]MenuEntry, role ChannelRole) MenuCallback {
	assert (*entries)[entries.len - 1].text == 'Remove from Channel'
	if role in [.admin, .member, .guest] {
		assert entries.len == 4
	} else {
		assert entries.len == 2
	}
	if role == .admin {
		assert (*entries)[0].text == 'Demote to Guest' && (*entries)[1].text == 'Demote to Member'
	}
	if role == .guest {
		assert (*entries)[0].text == 'Promote to Member' && (*entries)[1].text == 'Promote to Admin'
	}
	return (*entries)[entries.len - 1].callbacks[0].clone()
}

fn test_context_menu_roles_callbacks_subscriptions_and_dismissal() {
	for role in [ChannelRole.admin, .member, .guest, .banned, .talker] {
		mut h := TestRuntime{}
		mut m := fixture_modal(.manage_members, mut h)
		m.delegate.members = [fixture_member(2, 'Other', role, .member)]
		m.delegate.matching_member_indices = [0]
		m.delegate.confirm(mut h)
		assert h.trace == ['create_menu', 'focus_menu:101', 'subscribe_menu']
		callback := inspect_menu(&m.delegate.context_menu[0].entries, role)
		m.delegate.dismissed(mut h)
		assert h.trace.len == 3
		dismissal := h.dismissals.pop()
		assert dismissal.complete(mut m.delegate, mut h)
		assert m.delegate.context_menu.len == 0 && m.picker.strong_count() == 2
		consume_callback(callback, mut m.delegate)
		assert m.picker.strong_count() == 1 && m.delegate.operations[0].kind == .remove
		m.delegate.dismissed(mut h)
		assert h.trace.last() == 'dismiss:3'
	}
}

fn test_row_rendering_self_roles_invited_and_selected_overlay() {
	mut h := TestRuntime{ current: 1 }
	mut m := fixture_modal(.manage_members, mut h)
	m.delegate.members = [fixture_member(1, 'Me', .admin, .member),
		fixture_member(2, 'Invited', .guest, .invitee)]
	m.delegate.matching_member_indices = [0, 1]
	me := m.delegate.render_match(0, false, &h)?
	assert !me.ellipsis && me.labels[0].text == 'Admin' && me.labels[1].text == 'You' && me.labels[1].muted
	m.delegate.show_context_menu(1, mut h)!
	view := m.delegate.render_match(1, true, &h)?
	assert view.labels[0].text == 'Invited' && view.labels[1].text == 'Guest'
	assert view.ellipsis && view.menus.len == 1 && view.menu_deferred && view.menu_priority == 1
	assert view.inset && view.spacing == 'sparse' && view.avatar_uri == 'avatar:2'
	m.delegate.mode = .invite_members
	m.delegate.matching_users = [m.delegate.members[0].user.clone(),
		m.delegate.members[1].user.clone()]
	invited := m.delegate.render_match(1, true, &h)?
	assert invited.labels.len == 1 && invited.labels[0].text == 'Invited' && invited.menus.len == 0
	assert m.delegate.render_match(8, false, &h) == none
}

fn test_search_failures_and_exact_picker_identity_guards() {
	mut h := TestRuntime{ members: [fixture_member(2, 'One', .member, .member)] }
	mut first := fixture_modal(.manage_members, mut h)
	mut second := fixture_modal(.manage_members, mut h)
	task := first.delegate.update_matches('old')
	result := task.run(mut h)!
	// Equal numeric IDs do not substitute for the same Arc allocation.
	assert !result.complete(mut second.delegate, mut h)
	assert second.delegate.members.len == 0
	h.failed = true
	assert !run_search(mut first, 'new', mut h) && first.delegate.members.len == 0
	assert h.logs.last() == 'offline'
	first.set_channel_visibility(.selected)
	first.visibility_tasks.pop_left().run(mut h)
	assert h.logs.last() == 'offline'
}

fn consume_handle(handle NativeHandle) {
	assert handle.id() == 9
}

fn test_native_ownership_and_explicit_missing_adapters() {
	handle := resource(9)
	consume_handle(handle.clone())
	assert handle.strong_count() == 1
	weak := handle.downgrade()
	consume_handle(handle)
	assert weak.upgrade() == none
	mut missing := MissingRuntime{}
	if _ := new_modal(resource(1), resource(2), 7, .manage_members, resource(3), resource(4), resource(5), mut missing) {
		assert false
	} else {
		assert err.msg().contains('observer adapter is missing')
	}
	assert delegate_name() == 'channel modal' && ToggleMode{}.name() == 'channel_modal::ToggleMode'
}
