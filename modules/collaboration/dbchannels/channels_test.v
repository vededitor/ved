// vtest vflags: -ownership
module dbchannels

struct ScriptHost {
mut:
	responses   []Rows
	queries     []Query
	works       []Work
	logs        []string
	index       int
	begun       int
	committed   int
	rolled_back int
	fail_query  int = -1
	fail_commit bool
	notified    int
	joined      int
}

fn (mut h ScriptHost) schedule(work Work) Task {
	h.works << work
	return Task{ id: u64(h.works.len) }
}

fn (mut h ScriptHost) begin(database_id u64) !Transaction {
	h.begun++
	return Transaction{ id: database_id }
}

fn (mut h ScriptHost) commit(tx &Transaction) ! {
	if h.fail_commit { return error('commit failed') }
	h.committed++
}

fn (mut h ScriptHost) rollback(tx &Transaction) { h.rolled_back++ }

fn (mut h ScriptHost) query(tx &Transaction, query Query) !Rows {
	index := h.index
	h.index++
	h.queries << query
	if index == h.fail_query { return error('database query failed') }
	if index >= h.responses.len { return error('unexpected query ${index}') }
	return h.responses[index].clone()
}

fn (mut h ScriptHost) create_invitation_notification(tx &Transaction, invitee i64, channel_id i64, channel_name &string, inviter i64, unread bool) ![]Notification {
	h.notified++
	return [Notification{ id: 31 }]
}

fn (mut h ScriptHost) mark_invitation_read(tx &Transaction, user_id i64, channel_id i64, response bool) ![]Notification {
	h.notified++
	return [Notification{ id: 32 }]
}

fn (mut h ScriptHost) remove_invitation_notification(tx &Transaction, user_id i64, channel_id i64) !OptionalId {
	h.notified++
	return OptionalId{ value: i64(33) }
}

fn (mut h ScriptHost) observed_channel_buffer_changes(tx &Transaction, buffers &map[i64]i64, user_id i64) ![]BufferVersion {
	return []BufferVersion{}
}

fn (mut h ScriptHost) join_channel_room_internal(tx &Transaction, room_id i64, user_id i64, connection_id u64, role Role) !JoinRoom {
	h.joined++
	return JoinRoom{ id: room_id }
}

fn (mut h ScriptHost) random_id(length int) string { return 'x'.repeat(length) }

fn (mut h ScriptHost) log(message string) { h.logs << message }

fn admin_rows() Rows {
	return Rows{ memberships: [Membership{ id: 1, channel_id: 1, accepted: true, role: .admin }] }
}

fn root_channel() Channel { return Channel{ id: 1, name: 'root', visibility: .public } }

fn child_channel() Channel {
	return Channel{ id: 2, name: 'child', parent_path: '1/', visibility: .public, channel_order: 5 }
}

fn test_sanitize_names() {
	name := '  ###hello  '
	assert sanitize_channel_name(&name)! == 'hello'
	blank := ' ### '
	if _ := sanitize_channel_name(&blank) {
		assert false
	} else {
		assert err.msg() == "channel name can't be blank"
	}
	space := '# hello'
	assert sanitize_channel_name(&space)! == ' hello'
}

fn test_owned_async_schedule() {
	mut h := ScriptHost{}
	db := Database{ id: 17 }
	_ := db.create_channel('channel'.to_owned(), none, 7, mut h)
	assert h.works[0].database.id == 17
	assert h.works[0].name == 'channel'
	assert h.begun == 0
}

fn test_root_creation_membership_and_commit() {
	mut h := ScriptHost{ responses: [Rows{ channels: [root_channel()] }, admin_rows()] }
	result := Work{ database: Database{ id: 4 }, kind: .create, name: ' #root ', user_id: 9 }.run(mut h)!
	assert result is CreatedChannel
	if result is CreatedChannel {
		assert result.channel.id == 1
		assert result.membership != none
	}
	assert h.begun == 1 && h.committed == 1 && h.rolled_back == 0
	assert h.queries[0].parameters[0] == SqlValue('root')
	assert h.queries[0].parameters[3] == SqlValue(i64(1))
	assert h.queries[1].parameters[1] == SqlValue(i64(9))
}

fn test_child_creation_appends_order_without_membership() {
	mut h := ScriptHost{
		responses: [Rows{ channels: [root_channel()] }, admin_rows(), Rows{ maximum: 19 },
			Rows{ channels: [child_channel()] }]
	}
	name := 'child'
	result := create_channel_in_transaction(&name, i64(1), 9, &Transaction{}, mut h)!
	assert result.membership == none
	assert h.queries.len == 4
	assert h.queries[3].parameters[2] == SqlValue('1/')
	assert h.queries[3].parameters[3] == SqlValue(i64(20))
}

fn test_failure_rolls_back_transaction() {
	mut h := ScriptHost{ responses: [Rows{}], fail_query: 0 }
	if _ := Work{ kind: .create, name: 'good' }.run(mut h) {
		assert false
	}
	assert h.committed == 0 && h.rolled_back == 1
	mut bad := ScriptHost{}
	if _ := Work{ kind: .create, name: '##' }.run(mut bad) {
		assert false
	}
	assert bad.begun == 0
}

fn test_commit_failure_rolls_back() {
	mut h := ScriptHost{ responses: [Rows{ channels: [root_channel()] }, admin_rows()], fail_commit: true }
	if _ := Work{ kind: .create, name: 'good' }.run(mut h) {
		assert false
	}
	assert h.rolled_back == 1
}

fn test_role_visibility_and_permissions() {
	for role in [Role.admin, .member, .talker, .guest, .banned] {
		mut h := ScriptHost{ responses: [Rows{ memberships: [Membership{ role: role }] }] }
		channel := Channel{ id: 1, visibility: .members }
		actual := channel_role_for_user(&channel, 2, &Transaction{}, mut h)!
		assert (actual.value != none) == (role in [.admin, .member])
	}
	mut h := ScriptHost{ responses: [Rows{ memberships: [Membership{ role: .member }] }] }
	channel := root_channel()
	if _ := check_user_is_channel_admin(&channel, 2, &Transaction{}, mut h) {
		assert false
	}
}

fn test_visibility_nesting_rejects_parent_and_children() {
	mut h := ScriptHost{
		responses: [Rows{ channels: [child_channel()] }, admin_rows(),
			Rows{ channels: [Channel{ id: 1, visibility: .members }] }]
	}
	if _ := set_channel_visibility_in_transaction(2, .public, 9, &Transaction{}, mut h) {
		assert false
	} else {
		assert err.msg().contains('direction=parent')
	}
	mut child := ScriptHost{
		responses: [Rows{ channels: [root_channel()] }, admin_rows(),
			Rows{ channels: [child_channel()] }]
	}
	if _ := set_channel_visibility_in_transaction(1, .members, 9, &Transaction{}, mut child) {
		assert false
	} else {
		assert err.msg().contains('direction=children')
	}
}

fn test_active_room_prevents_delete() {
	mut h := ScriptHost{
		responses: [Rows{ channels: [root_channel()] }, admin_rows(),
			Rows{ channels: [child_channel()] }, Rows{ count: 1 }]
	}
	if _ := delete_channel_in_transaction(1, 9, &Transaction{}, mut h) {
		assert false
	} else {
		assert err.msg().contains('call is in progress')
	}
	assert h.queries.len == 4
	assert h.queries[3].parameters == [SqlValue(i64(2)), SqlValue(i64(1))]
}

fn test_decline_missing_invitation_does_not_notify() {
	mut h := ScriptHost{ responses: [Rows{ channels: [root_channel()] }, Rows{ affected: 0 }] }
	if _ := respond_to_channel_invite_in_transaction(1, 5, false, &Transaction{}, mut h) {
		assert false
	} else {
		assert err.msg() == 'no such invitation'
	}
	assert h.notified == 0
}

fn test_decline_invitation_deletes_and_notifies() {
	mut h := ScriptHost{ responses: [Rows{ channels: [root_channel()] }, Rows{ affected: 1 }] }
	result := respond_to_channel_invite_in_transaction(1, 5, false, &Transaction{}, mut h)!
	assert result.membership_update == none
	assert result.notifications.len == 1
	assert h.queries[1].sql.starts_with('DELETE')
}

fn test_reorder_root_noop_and_sibling_swap() {
	mut root := ScriptHost{ responses: [Rows{ channels: [root_channel()] }] }
	assert reorder_channel_in_transaction(1, .up, 9, &Transaction{}, mut root)!.len == 0
	assert root.queries.len == 1
	mut h := ScriptHost{
		responses: [Rows{ channels: [child_channel()] }, admin_rows(),
			Rows{ channels: [Channel{ id: 3, parent_path: '1/', channel_order: 2 }] }, Rows{},
			Rows{}]
	}
	result := reorder_channel_in_transaction(2, .up, 9, &Transaction{}, mut h)!
	assert result[0].channel_order == 2 && result[1].channel_order == 5
	assert h.queries[2].sql.contains('channel_order < $2')
	assert h.queries[2].sql.contains('DESC')
	assert h.queries[3].parameters == [SqlValue(i64(5)), SqlValue(i64(3))]
}

fn test_move_rejects_cycle_and_other_root() {
	mut h := ScriptHost{
		responses: [Rows{ channels: [child_channel()] }, admin_rows(),
			Rows{ channels: [Channel{ id: 3, parent_path: '1/2/' }] }]
	}
	if _ := move_channel_in_transaction(2, 3, 9, &Transaction{}, mut h) {
		assert false
	} else {
		assert err.msg() == 'CircularNesting'
	}
	mut other := ScriptHost{
		responses: [Rows{ channels: [child_channel()] }, admin_rows(),
			Rows{ channels: [Channel{ id: 8 }] }]
	}
	if _ := move_channel_in_transaction(2, 8, 9, &Transaction{}, mut other) {
		assert false
	} else {
		assert err.msg() == 'WrongMoveTarget'
	}
}

fn test_descendant_query_and_empty_shortcut() {
	mut h := ScriptHost{}
	assert get_channel_descendants_excluding_self([], &Transaction{}, mut h)!.len == 0
	assert h.index == 0
	mut h2 := ScriptHost{ responses: [Rows{}] }
	get_channel_descendants_excluding_self([root_channel(), child_channel()], &Transaction{}, mut h2)!
	assert h2.queries[0].parameters == [SqlValue('1/%'), SqlValue('1/2/%')]
	assert h2.queries[0].sql.contains(' OR ')
}

fn test_channel_collection_filters_visibility_and_builds_versions() {
	mut h := ScriptHost{
		responses: [
			Rows{
				member_channels: [
					MemberChannel{ membership: Membership{ channel_id: 1, accepted: true, role: .guest }, channel: root_channel() },
					MemberChannel{ membership: Membership{ channel_id: 9 }, channel: Channel{ id: 9 } },
				]
			},
			Rows{
				channels: [
					child_channel(),
					Channel{ id: 3, parent_path: '1/', visibility: .members },
				]
			},
			Rows{
				participants: [
					Participant{ channel_id: 2, user_id: 7 },
					Participant{ channel_id: 2, user_id: 8 },
				]
			},
			Rows{
				buffers: [
					BufferVersionRow{ id: 4, channel_id: 2, epoch: i64(3), lamport_timestamp: i64(19), replica_id: i64(5) },
					BufferVersionRow{ id: 8, channel_id: 1 },
				]
			},
		]
	}
	result := get_user_channels(7, none, true, &Transaction{}, mut h)!
	assert result.channels.len == 2 && result.invited_channels.len == 1
	assert result.channel_participants[2] == [i64(7), 8]
	assert result.latest_buffer_versions[0].epoch == 3
	assert result.latest_buffer_versions[0].version == [VectorClockEntry{ timestamp: 19, replica_id: 5 }]
	assert result.latest_buffer_versions[1].epoch == 0 && result.latest_buffer_versions[1].version.len == 0
}

fn test_unicode_whitespace_is_trimmed_like_rust_str() {
	name := '　 ###hello'
	assert sanitize_channel_name(&name)! == 'hello'
	whitespace := '　 ## '
	if _ := sanitize_channel_name(&whitespace) {
		assert false
	} else {
		assert err.msg() == "channel name can't be blank"
	}
	interior := '#　hello'
	assert sanitize_channel_name(&interior)! == '　hello'
}
