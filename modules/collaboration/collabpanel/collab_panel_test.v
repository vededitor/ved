// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module collabpanel

__global fx_serial = u64(100)
__global fx_allocations = 0
__global fx_releases = 0
__global fx_active = map[u64]NativeKind{}
__global fx_effects = []Effect{}
__global fx_kvp = map[string]string{}
__global fx_match_calls = 0
__global fx_fail = ''
__global fx_requests = FixtureWorks{}
__global fx_toasts = FixtureToasts{}

struct FixtureWorks implements Owned {
mut:
	items []Work
}

struct FixtureToasts implements Owned {
mut:
	items []Toast
}

struct FixtureCallbacks implements Owned {
	items []Callback
}

fn fx_release(kind NativeKind, id u64) {
	assert id in fx_active
	assert fx_active[id] == kind
	fx_active.delete(id)
	fx_releases++
}

fn fx_handle(kind NativeKind) NativeHandle {
	fx_serial++
	fx_allocations++
	fx_active[fx_serial] = kind
	return new_native_handle(fx_serial, kind, fx_release)
}

fn fx_resources() PanelResources {
	return PanelResources{ panel: fx_handle(.panel), filesystem: fx_handle(.filesystem), focus: fx_handle(.focus), filter_editor: fx_handle(.editor), filter_focus: fx_handle(.focus), name_editor: fx_handle(.editor), name_focus: fx_handle(.focus), channel_store: fx_handle(.channel_store), user_store: fx_handle(.user_store), client: fx_handle(.client), project: fx_handle(.project), notification_store: fx_handle(.notification_store), active_call: fx_handle(.active_call) }
}

fn fx_effect(value &Effect) ! {
	fx_effects << value.clone()
	if value.kind == .dismiss_toast { fx_toasts.items.clear() }
}

fn fx_schedule(work Work) ! {
	if fx_fail == 'schedule' { return error('scheduler rejected request') }
	fx_requests.items << work
}

fn fx_observe(_ Watch, _ &WeakHandle, _ &NativeHandle) !NativeHandle {
	return fx_handle(.subscription)
}

fn fx_detach_observe(_ Watch, _ &WeakHandle, _ &NativeHandle) ! {}

fn fx_matches(candidates &[]Candidate, query &string) ![]StringMatch {
	fx_match_calls++
	mut matches := []StringMatch{}
	for i in 0 .. candidates.len {
		if query.len == 0 || candidates[i].text.to_lower().contains(query.to_lower()) {
			matches << StringMatch{
				candidate_id: candidates[i].id
				text:         candidates[i].text.clone()
				positions:    if query.len > 0 {
					[0]
				} else {
					[]int{}
				}
			}
		}
	}
	return matches
}

fn fx_read(key &string) !Lookup {
	if fx_fail == 'read' { return error('read failed') }
	return Lookup{ found: *key in fx_kvp, value: fx_kvp[*key].clone() }
}

fn fx_menu(_ &MenuModel) !MenuResources {
	return MenuResources{ menu: fx_handle(.menu), focus: fx_handle(.focus), subscription: fx_handle(.subscription) }
}

fn fx_toast_focus() !NativeHandle { return fx_handle(.focus) }

fn fx_show_toast(toast Toast) ! { fx_toasts.items << toast }

fn fx_link(id u64, notes bool) !string {
	return 'channel://' + id.str() + if notes { '/notes' } else { '' }
}

fn fx_app_state(workspace &NativeHandle) !NativeHandle {
	assert workspace.kind == .workspace
	return fx_handle(.app_state)
}

fn fx_host() Host {
	return Host{ effect: fx_effect, schedule: fx_schedule, observe: fx_observe, detach_observe: fx_detach_observe, match_strings: fx_matches, read_kvp: fx_read, create_menu: fx_menu, create_toast_focus: fx_toast_focus, show_toast: fx_show_toast, channel_link: fx_link, workspace_app_state: fx_app_state }
}

fn fx_user(id u64, name string) User {
	return User{ id: id, username: name, display_name: 'Display ' + id.str(), has_display_name: true, avatar_uri: 'avatar://' + id.str(), owners: [fx_handle(.user)] }
}

fn fx_snapshot() Snapshot {
	alice := fx_user(1, 'alice')
	bob := fx_user(2, 'bob')
	guest := fx_user(u64(1) << 50, 'guest')
	return Snapshot{
		current_user:        1
		users:               [alice.clone(), bob.clone(), guest.clone()]
		contacts:            [
			Contact{ user: bob.clone(), online: true, owners: [fx_handle(.contact)] },
			Contact{ user: guest.clone(), owners: [fx_handle(.contact)] },
		]
		channels:            [
			Channel{ id: 10, name: 'general', visibility: .public_channel, admin: true, owners: [fx_handle(.channel)] },
			Channel{ id: 11, name: 'code', parent_path: [u64(10)], visibility: .members, admin: true, buffer_changed: true, participants: [bob.clone()], owners: [fx_handle(.channel)] },
			Channel{
				id:          12
				name:        'deep'
				parent_path: [
					u64(10),
					11,
				]
				visibility:  .members
				owners:      [fx_handle(.channel)]
			},
			Channel{ id: 20, name: 'lobby', visibility: .public_channel, owners: [fx_handle(.channel)] },
		]
		authenticated:       true
		is_or_was_connected: true
		platform_context:    ['linux']
	}
}

fn fx_panel(workspace &NativeHandle, snapshot Snapshot) CollabPanel {
	return new_panel(fx_resources(), snapshot, downgrade_handle(workspace), Settings{ ui_font_family: 'Inter' }, fx_host()) or { panic(err) }
}

fn fx_take(kind WorkKind) Work {
	for i in 0 .. fx_requests.items.len {
		if fx_requests.items[i].kind == kind {
			work := fx_requests.items[i].clone()
			fx_requests.items.delete(i)
			return work
		}
	}
	panic('missing work ' + kind.str())
}

fn fx_count(kind WorkKind) int {
	mut count := 0
	for i in 0 .. fx_requests.items.len { if fx_requests.items[i].kind == kind { count++ } }
	return count
}

fn fx_entry(p &CollabPanel, kind EntryKind, id u64, favorite bool) ?int {
	for i in 0 .. p.entries.len {
		entry := &p.entries[i]
		if entry.kind != kind { continue }
		if kind == .channel && entry.channel.id == id && entry.is_favorite == favorite { return i }
		if kind == .contact && entry.contact.user.id == id { return i }
		if kind == .call_participant && entry.user.id == id { return i }
		if kind !in [.channel, .contact, .call_participant] { return i }
	}
	return none
}

fn fx_select(mut p CollabPanel, kind EntryKind, id u64, favorite bool) {
	p.selection = fx_entry(&p, kind, id, favorite) or { panic('entry absent ' + kind.str() + ' ' + id.str()) }
}

fn fx_reset() {
	fx_requests.items.clear()
	fx_toasts.items.clear()
	fx_effects.clear()
	fx_kvp.clear()
	fx_fail = ''
}

fn fx_scope(name string, scenario fn ()) {
	assert fx_active.len == 0
	before := fx_allocations
	scenario()
	fx_reset()
	if fx_active.len > 0 { eprintln(name + ': leaked native owners ' + fx_active.str()) }
	assert fx_active.len == 0, name
	assert fx_allocations > before
	assert fx_allocations == fx_releases, name
}

fn fx_expired() WeakHandle {
	owner := fx_handle(.workspace)
	clone := clone_handle(&owner)
	assert strong_count(&owner) == 2 && clone.id == owner.id
	return downgrade_handle(&owner)
}

fn scenario_arc_missing_adapters() {
	before := fx_releases
	weak := fx_expired()
	assert !weak_alive(&weak) && fx_releases == before + 1
	owner := fx_handle(.client)
	request := Work{ kind: .connect, strong: [owner.clone()] }
	dispatch_work(request, &Host{}) or { assert err.msg().contains('missing collaboration') }
	assert strong_count(&owner) == 1
	workspace := fx_handle(.workspace)
	new_panel(fx_resources(), Snapshot{}, downgrade_handle(&workspace), Settings{}, Host{}) or { assert err.msg().contains('missing detached') }
}

fn scenario_empty_and_load() {
	workspace := fx_handle(.workspace)
	before_matches := fx_match_calls
	mut empty := fx_panel(&workspace, Snapshot{})
	assert empty.entries.len == 3 && fx_match_calls == before_matches
	assert empty.entries[0].section == .channels && empty.entries[1].section == .contacts && empty.entries[2].kind == .contact_placeholder
	assert !is_signed_in_view_visible(&empty.snapshot, false)
	assert is_signed_in_view_visible(&Snapshot{ is_or_was_connected: true }, false)
	assert !is_signed_in_view_visible(&Snapshot{ is_or_was_connected: true, signing_in: true }, false)
	assert !is_signed_in_view_visible(&Snapshot{ is_or_was_connected: true }, true)
	key := serialization_key(7, &empty.session_id, false)
	assert key == ['CollaborationPanel-"7"']
	fx_kvp[key[0]] = '{"collapsed_channels":null}'
	fx_effects.clear()
	loaded := load(fx_resources(), Snapshot{}, downgrade_handle(&workspace), Settings{}, fx_host(), 7, &empty.session_id, false) or { panic(err) }
	mut notifications := 0
	for value in fx_effects { if value.kind == .notify { notifications++ } }
	assert notifications == 2 && loaded.collapsed_channels.len == 0
	fx_kvp[key[0]] = '{"collapsed_channels":[10]}'
	fx_kvp[filter_occupied_channels_key] = '0'
	fx_kvp[favorite_channels_key] = '[20,11]'
	restored := load(fx_resources(), fx_snapshot(), downgrade_handle(&workspace), Settings{}, fx_host(), 7, &empty.session_id, false) or { panic(err) }
	assert restored.filter_occupied_channels && restored.collapsed_channels == [u64(10)] && restored.snapshot.favorites == [
		u64(20),
		11,
	]
	filtered := EntryBatch{ items: restored.entries.filter(it.kind == .channel) }
	assert filtered.items.len == 2
	empty.snapshot.organization_present = true
	empty.snapshot.collaboration_enabled = false
	assert is_collaboration_disabled_by_organization(&empty)
	render := render_panel(mut empty, 0, 3) or { panic(err) }
	assert render.view == 'disabled'
}

fn scenario_entries_filter_favorites_call() {
	workspace := fx_handle(.workspace)
	mut snapshot := fx_snapshot()
	snapshot.favorites = [u64(20), 11]
	snapshot.incoming = [snapshot.users[1].clone()]
	snapshot.outgoing = [snapshot.users[2].clone()]
	snapshot.invitations = [Channel{ id: 30, name: 'invite', owners: [fx_handle(.channel)] }]
	snapshot.room = Room{
		present:    true
		channel_id: 11
		local:      Participant{ user: snapshot.users[0].clone(), role: .admin, projects: [SharedProject{ id: 99, worktree_root_names: ['project'] }], sharing_screen: true }
		remote:     [
			Participant{ user: snapshot.users[2].clone(), peer_id: 500, role: .guest },
			Participant{ user: snapshot.users[1].clone(), peer_id: 200, role: .member, projects: [SharedProject{ id: 100 }], sharing_screen: true },
		]
		pending:    [fx_user(4, 'waiting')]
		owners:     [fx_handle(.active_call)]
	}
	mut p := fx_panel(&workspace, snapshot)
	assert p.entries[0].section == .active_call && p.entries[1].kind == .channel_notes
	bob := fx_entry(&p, .call_participant, 2, false) or { panic('bob missing') }
	guest := fx_entry(&p, .call_participant, u64(1) << 50, false) or { panic('full-width guest missing') }
	assert bob < guest && p.entries[guest].peer_id == ?u64(500)
	assert fx_entry(&p, .channel, 20, true) != none && fx_entry(&p, .channel, 11, true) != none
	p.collapsed_channels = [u64(10)]
	update_entries(mut p, true) or { panic(err) }
	assert fx_entry(&p, .channel, 11, false) == none && fx_entry(&p, .channel, 11, true) != none
	filter_edited(mut p, 'deep')
	assert fx_entry(&p, .channel, 10, false) != none && fx_entry(&p, .channel, 11, false) != none && fx_entry(&p, .channel, 12, false) != none
	assert fx_entry(&p, .channel, 20, false) == none && p.selection != none
	filter_edited(mut p, '')
	p.filter_occupied_channels = true
	update_entries(mut p, true) or { panic(err) }
	assert fx_entry(&p, .channel, 10, false) != none && fx_entry(&p, .channel, 11, false) != none
	assert fx_entry(&p, .channel, 12, false) == none && fx_entry(&p, .channel, 20, true) != none
}

fn scenario_selection_scrolling_and_editors() {
	workspace := fx_handle(.workspace)
	mut p := fx_panel(&workspace, fx_snapshot())
	select_previous(mut p)
	assert p.selection == none
	select_next(mut p)
	assert p.selection == ?int(0)
	select_previous(mut p)
	assert p.selection == none
	fx_select(mut p, .channel, 11, false)
	p.scroll.last_contents_height = f32(p.entries.len) * 26
	p.scroll.offset = Point{ y: -52 }
	p.scroll.bounds = Bounds{ origin: Point{ x: 10, y: 100 }, width: 240, height: 400 }
	bounds := bounds_for_item(&p, 2) or { panic('bounds missing') }
	assert bounds.origin == Point{ x: 10, y: 100 } && bounds.height == 26
	update_entries(mut p, true) or { panic(err) }
	chosen := selected_channel(&p)
	assert chosen.values[0].id == 11 && p.scroll.offset.y == -52
	collapse_selected_channel(mut p)
	assert is_channel_collapsed(&p, 11)
	expand_selected_channel(mut p)
	assert !is_channel_collapsed(&p, 11)
	new_subchannel(mut p, 10)
	assert p.editing[0].location == ?u64(10)
	assert p.entries[p.selection or { panic('editor selection') }].kind == .channel_editor
	p.name_text = 'new child'
	assert confirm_channel_edit(mut p)
	assert !confirm_channel_edit(mut p)
	request := fx_take(.create_channel)
	assert request.id == 10 && !request.accept && request.text == 'new child'
	name_editor_blurred(mut p)
	assert p.editing.len == 1
	channel_created_or_renamed(mut p, 11)
	assert p.editing.len == 0 && p.name_text == ''
	renamed := selected_channel(&p)
	assert renamed.values[0].id == 11
	rename_channel(mut p, 11)
	assert p.name_text == 'code'
	p.snapshot.window_active = false
	name_editor_blurred(mut p)
	assert p.editing.len == 1
	p.snapshot.window_active = true
	name_editor_blurred(mut p)
	assert p.editing.len == 0
	p.active_drag = true
	cancel(mut p)
	assert !p.active_drag
	p.filter_text = 'query'
	cancel(mut p)
	assert p.filter_text == ''
	p.filter_focused = true
	insert_space(mut p)
	assert p.effects[p.effects.len - 1].kind == .insert_editor_text
	assert dispatch_context(&p) == ['linux', 'CollabPanel', 'menu', 'editing']
}

fn scenario_persistence_cancellation_and_favorites() {
	workspace := fx_handle(.workspace)
	mut p := fx_panel(&workspace, fx_snapshot())
	p.database_id = 7
	serialize(mut p)
	old := fx_take(.write_panel)
	assert !work_is_cancelled(&old)
	p.collapsed_channels = [u64(10)]
	serialize(mut p)
	newest := fx_take(.write_panel)
	assert work_is_cancelled(&old) && newest.payload == '{"collapsed_channels":[10]}'
	assert !complete_work(mut p, &old, &WorkResult{})
	assert complete_work(mut p, &newest, &WorkResult{}) && task_status(&newest.cancel[0]) == .completed
	toggle_favorite_channel(mut p, 11)
	toggle_favorite_channel(mut p, 20)
	assert p.snapshot.favorites == [u64(11), 20]
	reorder_favorite(mut p, 20, .up)
	assert p.snapshot.favorites == [u64(20), 11]
	reorder_favorite(mut p, 20, .up)
	assert p.snapshot.favorites == [u64(20), 11]
	reorder_favorite(mut p, 999, .down)
	assert fx_count(.write_favorites) == 5
	p.filter_occupied_channels = true
	persist_filter_occupied_channels(mut p)
	old_filter := fx_take(.write_filter)
	p.filter_occupied_channels = false
	persist_filter_occupied_channels(mut p)
	assert work_is_cancelled(&old_filter)
	deleting := fx_take(.delete_filter)
	assert complete_work(mut p, &deleting, &WorkResult{ success: false, error_message: 'disk failure' })
	assert p.pending_filter.len == 0
	assert 'disk failure' in p.errors
}

fn scenario_actions_and_actual_completions() {
	workspace := fx_handle(.workspace)
	mut p := fx_panel(&workspace, fx_snapshot())
	new_root_channel(mut p)
	p.name_text = 'new root'
	assert confirm_channel_edit(mut p)
	creation := fx_take(.create_channel)
	assert creation.accept
	assert complete_work(mut p, &creation, &WorkResult{ id: 44 })
	modal := fx_take(.modal)
	assert modal.id == 44 && modal.mode == .invite_members
	remove_channel(mut p, 11)
	prompt := fx_take(.prompt_remove_channel)
	assert fx_count(.remove_channel) == 0
	assert complete_work(mut p, &prompt, &WorkResult{ answer: 1 }) && fx_count(.remove_channel) == 0
	assert complete_work(mut p, &prompt, &WorkResult{ answer: 0 })
	removal := fx_take(.remove_channel)
	assert complete_work(mut p, &removal, &WorkResult{ success: false, error_message: 'server rejected' })
	assert p.effects[p.effects.len - 1].kind == .focus && p.snapshot.channels.len == 4
	leave_channel(mut p, 10)
	leaving := fx_take(.prompt_leave)
	assert complete_work(mut p, &leaving, &WorkResult{ answer: 0 })
	member := fx_take(.remove_member)
	assert member.id == 10 && member.other_id == 1
	start_move_channel(mut p, 11)
	move_channel_on_clipboard(mut p, 20)
	assert p.channel_clipboard == none
	moving := fx_take(.move_channel)
	assert moving.id == 11 && moving.other_id == 20
	assert complete_work(mut p, &moving, &WorkResult{ success: false, error_code: 'WrongMoveTarget' })
	assert p.effects[p.effects.len - 1].text.contains('different root channel')
	set_channel_visibility(mut p, 11, .public_channel)
	visibility := fx_take(.set_visibility)
	assert work_error_detail(&visibility, &WorkResult{ error_code: 'BadPublicNesting', error_direction: 'parent' }).contains('parent channel must be public')
	assert work_error_detail(&visibility, &WorkResult{ error_code: 'BadPublicNesting' }).contains('subchannels must be private')
	copy_channel_link(mut p, 11)
	copy_channel_notes_link(mut p, 11)
	assert p.effects[p.effects.len - 1].text == 'channel://11/notes'
	p.snapshot.multi_workspace = false
	join_channel(mut p, 11)
	assert fx_count(.join_channel) == 0
	p.snapshot.multi_workspace = true
	join_channel(mut p, 11)
	assert fx_count(.join_channel) == 1
	joining := fx_take(.join_channel)
	assert joining.strong.len == 1 && joining.strong[0].kind == .app_state
	join_project(mut p, 100, 2)
	project := fx_take(.join_project)
	assert project.id == 100 && project.other_id == 2 && project.strong[0].kind == .app_state
}

fn scenario_menus_render_and_captured_contacts() {
	workspace := fx_handle(.workspace)
	mut p := fx_panel(&workspace, fx_snapshot())
	p.contains_focus = true
	fx_select(mut p, .channel, 11, false)
	deploy_channel_context_menu(mut p, Point{ x: 4, y: 5 }, 11, p.selection or { 0 })
	assert p.context_menu.len == 1
	filtered := MenuModel{ items: p.context_menu[0].model.items.filter(it.label == 'Make Channel Public') }
	assert filtered.items.len == 1
	p.context_contains_focus = true
	dismiss_menu(mut p, false)
	assert p.context_menu.len == 0
	for role in [Role.guest, .talker, .member, .admin] {
		deploy_participant_context_menu(mut p, Point{}, 2, role)
		if role == .admin {
			assert p.context_menu.len == 0
			continue
		}
		expected := if role == .guest || role == .talker { 2 } else { 1 }
		assert p.context_menu[0].model.items.len == expected
		dismiss_menu(mut p, false)
	}
	contact := p.snapshot.contacts[0].clone()
	row := render_contact(&p, &contact, false, true)
	assert row.availability == 'free' && row.tooltip == 'Call bob'
	cb := row.controls[0].callbacks[0].clone()
	p.snapshot.contacts.clear()
	assert invoke_callback(mut p, &cb, &CallbackEvent{ position: Point{ x: 5, y: 6 } })
	assert p.contact_context[0].via_button && p.context_menu[0].model.items[0].label == 'Call bob'
	// Explicit strong Entity capture in the native context-menu move closure.
	assert p.context_menu[0].model.items[0].callbacks[0].strong[0].id == p.resources.panel.id
	menu_view := render_panel(mut p, 0, p.entries.len) or { panic(err) }
	assert menu_view.menu.len == 1 && menu_view.menu_owners.len == 1 && menu_view.actions.len == 15
	dismiss_menu(mut p, true)
	assert p.contact_context.len == 0
	channel := p.snapshot.channels[1].clone()
	highlight := [StringMatch{ positions: [0, 2] }]
	p.hovered = [HoveredChannel{ id: 11 }]
	channel_row := render_channel(&p, &channel, 1, true, false, true, 2, &highlight)
	assert channel_row.disclosure_visible && !channel_row.notes_dot && channel_row.facepile.len == 1
	assert channel_row.highlight_positions == [0, 2] && channel_row.drag_enabled && channel_row.drag_root == 10
	assert channel_row.height == 1.625 && channel_row.height_unit == 'rems'
	drops := FixtureCallbacks{ items: channel_row.callbacks.filter(it.kind == .channel_drop) }
	assert invoke_callback(mut p, &drops.items[0], &CallbackEvent{ dragged: [Channel{ id: 40, parent_path: [u64(20)] }] })
	assert fx_count(.move_channel) == 0
	assert invoke_callback(mut p, &drops.items[0], &CallbackEvent{
		dragged: [Channel{
			id:          12
			parent_path: [
				u64(10),
				11,
			]
		}]
	})
	assert fx_count(.move_channel) == 1
	tooltip := render_join_channel_tooltip(&p, 11)
	assert tooltip.children[0].label == 'Display 2 (bob)'
	tree := render_tree_branch(false, true, Bounds{ width: 16, height: 26 }, 16)
	assert tree.quads[0].origin.x == 7.5 && tree.quads[0].height == 27 && tree.quads[1].origin.y == 12.5
	last := render_tree_branch(true, false, Bounds{ width: 20, height: 32.5 }, 20)
	assert last.quads[0].height == 15.75 && last.height == 32.5 && panel_row_height_pixels(20) == 32.5
	drag := render_dragged_channel(&channel, 250, &p.settings)
	assert drag.icon == 'Lock' && drag.drag_width == 250
	p.snapshot.authenticated = true
	p.snapshot.signing_in = true
	signed_out := render_signed_out(&p)
	assert signed_out.controls[0].label == 'Connecting…' && signed_out.controls[0].disabled
}

fn scenario_notifications_toasts_and_dedup() {
	workspace := fx_handle(.workspace)
	mut snapshot := fx_snapshot()
	snapshot.notifications = [
		NotificationEntry{ id: 1, notification: Notification{ kind: .contact_request_accepted, user_id: 2 } },
		NotificationEntry{ id: 2, is_read: true, notification: Notification{ kind: .contact_request_accepted, user_id: 2 } },
		NotificationEntry{ id: 3, notification: Notification{ kind: .contact_request_accepted, user_id: 1 } },
	]
	mut p := fx_panel(&workspace, snapshot)
	mark_contact_request_accepted_notifications_read(mut p, 2)
	mark_contact_request_accepted_notifications_read(mut p, 2)
	assert fx_count(.mark_notification_read) == 1 && p.mark_read_tasks.len == 1
	read := fx_take(.mark_notification_read)
	assert complete_work(mut p, &read, &WorkResult{ success: false, error_message: 'offline' }) && p.mark_read_tasks.len == 0
	mark_notification_read(mut p, 1)
	assert fx_count(.mark_notification_read) == 1
	entry := NotificationEntry{ id: 50, notification: Notification{ kind: .contact_request, user_id: 2 } }
	on_notification_event(mut p, .new_notification, &entry)
	assert fx_toasts.items.len == 1 && fx_toasts.items[0].text == 'bob wants to add you as a contact'
	first_timer := fx_take(.toast_timer)
	next := NotificationEntry{ id: 51, notification: Notification{ kind: .channel_invitation, user_id: 1, channel_id: 30, channel_name: 'team' } }
	on_notification_event(mut p, .new_notification, &next)
	assert work_is_cancelled(&first_timer) && fx_toasts.items.len == 1 && fx_toasts.items[0].notification[0].channel_id == 30
	toast_view := render_toast(&fx_toasts.items[0])
	assert toast_view.controls[0].label == 'Accept'
	mut toast := fx_toasts.items[0].clone()
	assert invoke_toast_callback(mut toast, mut p, .toast_accept) && toast.notification.len == 0
	reply := fx_take(.respond_invite)
	assert reply.id == 30 && reply.accept
	assert invoke_toast_callback(mut toast, mut p, .toast_accept) && fx_count(.respond_invite) == 0
	timer := fx_take(.toast_timer)
	remove_toast(mut p, 50)
	assert p.current_toast.len == 1
	assert complete_work(mut p, &timer, &WorkResult{}) && p.current_toast.len == 0 && fx_toasts.items.len == 0
	accepted := NotificationEntry{ id: 52, notification: Notification{ kind: .contact_request_accepted, user_id: 2 } }
	add_toast(mut p, &accepted)
	view := render_toast(&fx_toasts.items[0])
	assert view.controls[0].label == 'Dismiss' && view.controls[1].label == 'Close'
	mut last_toast := fx_toasts.items[0].clone()
	fx_effects.clear()
	assert invoke_toast_callback(mut last_toast, mut p, .toast_focus)
	assert fx_effects[0].kind == .focus_panel && fx_effects[0].value
	assert fx_effects[1].kind == .dismiss_notification
	set_active(mut p, true)
	assert p.current_toast.len == 0
	missing := present_notification(&p, &NotificationEntry{ notification: Notification{ user_id: 999 } })
	assert !missing.present
}

fn detached_fixture(workspace &NativeHandle) (Work, WeakHandle) {
	mut p := fx_panel(workspace, fx_snapshot())
	name := 'bob'
	remove_contact(mut p, 2, &name)
	work := fx_take(.prompt_remove_contact)
	return work, downgrade_handle(&p.resources.panel)
}

fn timer_fixture(workspace &NativeHandle) Work {
	mut p := fx_panel(workspace, fx_snapshot())
	p.database_id = 7
	serialize(mut p)
	return fx_take(.write_panel)
}

fn scenario_detached_and_attached_lifetimes() {
	workspace := fx_handle(.workspace)
	work, panel := detached_fixture(&workspace)
	assert !weak_alive(&panel) && work.strong.len == 1 && strong_count(&work.strong[0]) == 1
	host := fx_host()
	assert resume_detached(&work, &WorkResult{ answer: 0 }, &host) or { panic(err) }
	removal := fx_take(.remove_contact)
	assert removal.id == 2 && removal.strong.len == 1 && strong_count(&work.strong[0]) == 2
	timer := timer_fixture(&workspace)
	assert work_is_cancelled(&timer)
	assert !(resume_detached(&timer, &WorkResult{}, &host) or { panic(err) })
	failing := Work{
		kind:        .set_participant_role
		role:        .member
		error_title: 'Failed to grant write access'
		weak:        [
			panel.clone(),
			downgrade_handle(&workspace),
		]
	}
	assert !(resume_detached(&failing, &WorkResult{ success: false, error_code: 'NeedsCla' }, &host) or { panic(err) })
	assert fx_effects[fx_effects.len - 1].kind == .prompt_error && fx_effects[fx_effects.len - 1].text.contains('signed the CLA')
	before := fx_effects.len
	ignored := Work{ kind: .prompt_remove_channel, weak: [panel.clone(), downgrade_handle(&workspace)] }
	assert !(resume_detached(&ignored, &WorkResult{ success: false, error_message: 'cancelled prompt' }, &host) or { panic(err) })
	assert fx_effects.len == before
}

fn scenario_workspace_deferred_sources_and_navigation() {
	workspace := fx_handle(.workspace)
	mut p := fx_panel(&workspace, fx_snapshot())
	init(&p.host) or { panic(err) }
	workspace_action(mut p, .copy_room_id, 0, false)
	assert p.effects[p.effects.len - 1].text.contains('no active call')
	// Project room is resolved at the deferred turn, after this action captures
	// the project. The action was invoked with no active room.
	workspace_action(mut p, .share_project, 0, false)
	deferred := fx_take(.deferred_share_project)
	assert deferred.strong.len == 1
	p.snapshot.room = Room{ present: true, channel_id: 11, local: Participant{ user: p.snapshot.users[0].clone(), role: .admin }, sharing_project: true, owners: [fx_handle(.active_call)] }
	assert execute_deferred_work(&deferred, &p.snapshot, &p.host) or { panic(err) }
	unshare := fx_take(.unshare_project)
	assert unshare.strong.len == 2
	workspace_action(mut p, .copy_room_id, 0, false)
	room_id := fx_take(.room_id)
	assert complete_work(mut p, &room_id, &WorkResult{ text: 'room-123' })
	assert fx_effects[fx_effects.len - 1].text == 'Room ID copied to clipboard'
	workspace_action(mut p, .screen_share, 0, false)
	screen_deferred := fx_take(.deferred_screen_share)
	p.snapshot.is_linux = true
	p.snapshot.is_wayland = true
	assert execute_deferred_work(&screen_deferred, &p.snapshot, &p.host) or { panic(err) }
	assert fx_count(.share_wayland) == 1
	p.snapshot.is_wayland = false
	assert execute_deferred_work(&screen_deferred, &p.snapshot, &p.host) or { panic(err) }
	capture := fx_take(.capture_sources)
	first := fx_handle(.screen_source)
	second := fx_handle(.screen_source)
	first_weak := downgrade_handle(&first)
	second_weak := downgrade_handle(&second)
	sources := ScreenSources{
		items: [
			ScreenCaptureSource{ id: 1, name: 'screen0', owner: first },
			ScreenCaptureSource{ id: 2, name: 'screen1', owner: second },
		]
	}
	assert complete_capture_sources(&capture, sources, &p.host) or { panic(err) }
	assert weak_alive(&first_weak) && !weak_alive(&second_weak)
	screen := fx_take(.share_screen)
	assert screen.id == 1 && screen.text == 'screen0' && screen.strong.len == 0 && screen.room_weak.len == 1 && screen.sources.len == 1
	fx_select(mut p, .contact, 2, false)
	confirm(mut p)
	assert fx_count(.invite) == 1
	fx_select(mut p, .channel, 11, false)
	confirm(mut p)
	assert fx_count(.open_notes) == 1
	notes := fx_take(.open_notes)
	assert notes.strong.len == 1 && notes.strong[0].kind == .workspace
	p.snapshot.room = Room{}
	confirm(mut p)
	assert fx_count(.join_channel) == 1
	p.filter_focused = true
	workspace_action(mut p, .toggle_focus, 0, true)
	assert p.effects[p.effects.len - 1].kind == .select_all
	workspace_action(mut p, .toggle, 0, false)
	assert p.effects[p.effects.len - 1].kind == .close_panel
	assert position_is_valid(&p, .left) && !position_is_valid(&p, .bottom)
	assert panel_row_height() == 1.625 && activation_priority(&p) == 5
	handle := activation_focus_handle(&p)
	assert handle.id == p.resources.filter_focus.id
	uuid := '00000000-0000-4000-8000-000000000001'
	validate_session_id(none, &uuid, true) or { panic(err) }
	assert serialization_key(none, &uuid, true) == ['CollaborationPanel-"00000000-0000-4000-8000-000000000001"']
	bad := 'non-uuid'
	validate_session_id(none, &bad, true) or { assert err.msg().contains('canonical UUID') }
	validate_session_id(7, &bad, true) or { panic(err) }
}

fn expired_capture_fixture() Work {
	workspace := fx_handle(.workspace)
	mut p := fx_panel(&workspace, fx_snapshot())
	p.snapshot.room = Room{ present: true, owners: [fx_handle(.active_call)] }
	workspace_action(mut p, .screen_share, 0, false)
	deferred := fx_take(.deferred_screen_share)
	assert execute_deferred_work(&deferred, &p.snapshot, &p.host) or { panic(err) }
	return fx_take(.capture_sources)
}

fn scenario_expired_room_releases_sources() {
	request := expired_capture_fixture()
	assert request.strong.len == 0 && request.room_weak.len == 1
	assert !weak_alive(&request.room_weak[0])
	first := fx_handle(.screen_source)
	second := fx_handle(.screen_source)
	first_weak := downgrade_handle(&first)
	second_weak := downgrade_handle(&second)
	sources := ScreenSources{
		items: [ScreenCaptureSource{ id: 1, owner: first },
			ScreenCaptureSource{ id: 2, owner: second }]
	}
	host := fx_host()
	assert !(complete_capture_sources(&request, sources, &host) or { panic(err) })
	assert !weak_alive(&first_weak) && !weak_alive(&second_weak)
	assert fx_count(.share_screen) == 0
	assert fx_effects[fx_effects.len - 1].kind == .log_error
	assert fx_effects[fx_effects.len - 1].text.contains('room was released')
}

fn expired_creation_fixture() Work {
	workspace := fx_handle(.workspace)
	mut p := fx_panel(&workspace, fx_snapshot())
	new_root_channel(mut p)
	p.name_text = 'created root'
	assert confirm_channel_edit(mut p)
	return fx_take(.create_channel)
}

fn expired_leave_fixture() Work {
	workspace := fx_handle(.workspace)
	mut p := fx_panel(&workspace, fx_snapshot())
	leave_channel(mut p, 10)
	return fx_take(.prompt_leave)
}

fn scenario_expired_panel_success_continuations() {
	host := fx_host()
	creation := expired_creation_fixture()
	assert !weak_alive(&creation.weak[0])
	assert !(resume_detached(&creation, &WorkResult{ id: 44 }, &host) or { panic(err) })
	assert fx_count(.modal) == 0
	assert fx_effects[fx_effects.len - 1].kind == .prompt_error
	assert fx_effects[fx_effects.len - 1].text.starts_with('Failed to create channel:')
	leaving := expired_leave_fixture()
	assert !weak_alive(&leaving.weak[0])
	assert !(resume_detached(&leaving, &WorkResult{ answer: 0 }, &host) or { panic(err) })
	assert fx_count(.remove_member) == 0
	assert fx_effects[fx_effects.len - 1].text.starts_with('Failed to leave channel:')
}

fn test_collab_panel_behavior_and_lifetimes() {
	fx_scope('arc/missing adapters', scenario_arc_missing_adapters)
	fx_scope('empty/load', scenario_empty_and_load)
	fx_scope('entries/filter/favorites/call', scenario_entries_filter_favorites_call)
	fx_scope('selection/scrolling/editors', scenario_selection_scrolling_and_editors)
	fx_scope('persistence/cancellation', scenario_persistence_cancellation_and_favorites)
	fx_scope('actions/completions', scenario_actions_and_actual_completions)
	fx_scope('menus/render/captures', scenario_menus_render_and_captured_contacts)
	fx_scope('notifications/toasts/dedup', scenario_notifications_toasts_and_dedup)
	fx_scope('detached/attached lifetimes', scenario_detached_and_attached_lifetimes)
	fx_scope('workspace/deferred/sources/navigation', scenario_workspace_deferred_sources_and_navigation)
	fx_scope('expired room/source release', scenario_expired_room_releases_sources)
	fx_scope('expired panel/success continuations', scenario_expired_panel_success_continuations)
	assert fx_allocations == fx_releases
	println('collabpanel: 12 scenarios; native acquisitions=' + fx_allocations.str() + ', releases=' + fx_releases.str())
}
