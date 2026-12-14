// vtest vflags: -ownership
module channelstore

import sync.arc
import modules.collaboration.dbbuffers

struct TestHost {
mut:
	global_entities []arc.Arc[NativeStore]
	jobs            []Work
	detached        []arc.Arc[NativeTask]
	responses       []Response
	ready_buffers   []arc.Arc[NativeBuffer]
	users           []arc.Arc[User]
	sent            []Request
	events          []ChannelEvent
	trace           []string
	logs            []string
	current_status  Status = .other
	notifications   int
	subscriptions   int
	task_id         u64
	send_error      bool
	rpc_error       string
	apply_error     bool
	lookup_error    bool
	loaded_values   []bool
	latest_snapshot BufferSnapshot
}

fn (mut h TestHost) task() arc.Arc[NativeTask] {
	h.task_id++
	return arc.new(NativeTask{ id: h.task_id })
}

fn (mut h TestHost) server_url() string { return 'https://zed.dev'.to_owned() }

fn (mut h TestHost) set_global(store arc.Arc[NativeStore]) { h.global_entities << store }

fn (mut h TestHost) global_store() ?arc.Arc[NativeStore] {
	if h.global_entities.len == 0 { return none }
	return h.global_entities.last().clone()
}

fn (mut h TestHost) register_handler(store &arc.Weak[NativeStore], user_channels bool) Subscription {
	h.subscriptions++
	return Subscription{ id: u64(h.subscriptions) }
}

fn (mut h TestHost) schedule(work Work) arc.Arc[NativeTask] {
	h.jobs << work
	return h.task()
}

fn (mut h TestHost) detach(task arc.Arc[NativeTask]) { h.detached << task }

fn (mut h TestHost) ready_ok() arc.Arc[NativeTask] { return h.task() }

fn (mut h TestHost) ready_error(message string) arc.Arc[NativeTask] {
	h.logs << message
	return h.task()
}

fn (mut h TestHost) ready_buffer(buffer arc.Arc[NativeBuffer]) arc.Arc[NativeTask] {
	h.ready_buffers << buffer
	return h.task()
}

fn (mut h TestHost) wrap_open(task arc.Arc[NativeTask], resource_name string) arc.Arc[NativeTask] {
	return task
}

fn (mut h TestHost) watch_open(task arc.Arc[NativeTask], store arc.Weak[NativeStore], channel_id u64) {
	h.detached << task
}

fn (mut h TestHost) status(client &arc.Arc[NativeClient]) Status { return h.current_status }

fn (mut h TestHost) send(client &arc.Arc[NativeClient], request Request) ! {
	if h.send_error { return error('send failed') }
	h.sent << request
}

fn (mut h TestHost) rpc(client &arc.Arc[NativeClient], request &Request) !Response {
	if h.rpc_error.len > 0 { return error(h.rpc_error.clone()) }
	if h.responses.len == 0 { return Response{} }
	return h.responses.pop_left()
}

fn (mut h TestHost) wait(task &arc.Arc[NativeTask]) ! {}

fn (mut h TestHost) load_buffer(channel arc.Arc[Channel], client arc.Arc[NativeClient], users arc.Arc[NativeUserStore], store arc.Weak[NativeStore]) !arc.Arc[NativeBuffer] {
	return arc.new(NativeBuffer{ id: 99, channel_id: channel.get().id })
}

fn (mut h TestHost) lookup_channel(store &arc.Weak[NativeStore], channel_id u64) !arc.Arc[Channel] {
	if h.lookup_error { return error('no channel for id: ${channel_id}') }
	return arc.new(Channel{ id: channel_id })
}

fn (mut h TestHost) get_users(users &arc.Arc[NativeUserStore], ids []u64) ![]arc.Arc[User] {
	mut result := []arc.Arc[User]{}
	for user in h.users { if user.get().legacy_id in ids { result << user.clone() } }
	return result
}

fn (mut h TestHost) insert_users(users &arc.Arc[NativeUserStore], values []User) ! {
	for user in values { h.users << arc.new(user.clone()) }
}

fn (mut h TestHost) cached_user(users &arc.Arc[NativeUserStore], id u64) ?arc.Arc[User] {
	for user in h.users { if user.get().legacy_id == id { return user.clone() } }
	return none
}

fn (mut h TestHost) buffer_snapshot(buffer &arc.Arc[NativeBuffer]) BufferSnapshot {
	h.trace << 'snapshot'
	return h.latest_snapshot.clone()
}

fn (mut h TestHost) set_rejoining(buffer &arc.Arc[NativeBuffer], value bool) {
	h.trace << 'rejoining:${buffer.get().channel_id}:${value}'
}

fn (mut h TestHost) disconnect(buffer &arc.Arc[NativeBuffer]) {
	h.trace << 'disconnect:${buffer.get().channel_id}'
}

fn (mut h TestHost) connected(buffer &arc.Arc[NativeBuffer]) {
	h.trace << 'connected:${buffer.get().channel_id}'
}

fn (mut h TestHost) channel_changed(buffer &arc.Arc[NativeBuffer]) {
	h.trace << 'changed:${buffer.get().channel_id}'
}

fn (mut h TestHost) replace_collaborators(buffer &arc.Arc[NativeBuffer], collaborators []dbbuffers.Collaborator) {
	h.trace << 'collaborators'
}

fn (mut h TestHost) serialize_operations(buffer &arc.Arc[NativeBuffer], version dbbuffers.GlobalVersion) arc.Arc[NativeTask] {
	h.trace << 'serialize'
	return h.task()
}

fn (mut h TestHost) decode_apply_operations(buffer &arc.Arc[NativeBuffer], operations []dbbuffers.Operation) ! {
	h.trace << 'apply'
	if h.apply_error { return error('bad operation') }
}

fn (mut h TestHost) await_operations(task &arc.Arc[NativeTask]) ![]dbbuffers.Operation {
	return [dbbuffers.Operation{ kind: .edit }]
}

fn (mut h TestHost) split_operations(operations []dbbuffers.Operation) [][]dbbuffers.Operation {
	return [operations]
}

fn (mut h TestHost) notify() { h.notifications++ }

fn (mut h TestHost) emit(event ChannelEvent) { h.events << event }

fn (mut h TestHost) loaded(value bool) ! { h.loaded_values << value }

fn (mut h TestHost) log_error(message string) { h.logs << message }

fn make_store(mut h TestHost) ChannelStore {
	return init(arc.new(NativeClient{ id: 1 }), arc.new(NativeUserStore{ id: 2 }), arc.new(NativeStore{ id: 3 }), mut h)
}

fn make_channel(id u64) Channel {
	return Channel{ id: id, name: 'channel${id}', visibility: .public }
}

fn test_links_slug_unicode_and_membership_key() {
	mut h := TestHost{}
	channel := Channel{ id: 7, name: ' #日本語 hello! ' }
	assert channel.link(mut h) == 'https://zed.dev/channel/日本語-hello-7'
	assert channel.notes_link(' #Heading! ', mut h).ends_with('/notes#Heading')
	empty := ''
	assert slug(&empty) == ''
	text := 'a\u0305b'
	assert slug(&text) == 'a-b'
	membership := ChannelMembership{ user: arc.new(User{ username: 'name' }), role: .banned, kind: .invitee }
	key := membership.sort_key()
	assert key.role_order == 2 && key.kind_order == 1 && *key.username_order == 'name'
}

fn test_initialization_subscription_and_wait_retry() {
	mut h := TestHost{ send_error: true, current_status: .connected }
	mut store := make_store(mut h)
	assert h.subscriptions == 2 && h.jobs.len == 2
	store.initialize(mut h)
	assert !store.did_subscribe
	h.send_error = false
	store.initialize(mut h)
	store.initialize(mut h)
	assert store.did_subscribe && h.sent.len == 1
	_ := store.wait_for_channels(20, mut h)
	assert h.jobs.last().wait_ms == 20
	wait := WaitChannels{ timeout_ms: 20 }
	assert !wait.poll(mut store, WaitEvent{ kind: .other }, mut h)!
	assert wait.poll(mut store, WaitEvent{ kind: .loaded }, mut h)!
	if _ := wait.poll(mut store, WaitEvent{ kind: .timeout }, mut h) {
		assert false
	} else {
		assert err.msg().contains('elapsed without receiving channels')
	}
}

fn test_favorites_and_borrowed_read() {
	mut h := TestHost{}
	mut store := make_store(mut h)
	store.toggle_favorite_channel(2, mut h)
	store.toggle_favorite_channel(3, mut h)
	store.toggle_favorite_channel(2, mut h)
	assert store.is_channel_favorited(3) && !store.is_channel_favorited(2)
	assert *store.favorite_channel_ids() == [u64(3)]
	store.set_favorite_channel_ids([u64(4), 4], mut h)
	assert store.favorites.len == 2
}

fn test_notes_versions_join_and_epoch_replacement() {
	mut state := ChannelState{}
	mut version := dbbuffers.GlobalVersion{}
	version.observe(8, 4)
	state.update_latest_notes_version(1, &version)
	assert state.has_channel_buffer_changed()
	state.acknowledge_notes_version(1, &version)
	assert !state.has_channel_buffer_changed()
	version.observe(9, 2)
	state.update_latest_notes_version(1, &version)
	assert state.has_channel_buffer_changed()
	state.acknowledge_notes_version(2, &dbbuffers.GlobalVersion{})
	assert !state.has_channel_buffer_changed()
}

fn test_update_index_order_memberships_and_default_role() {
	mut h := TestHost{}
	mut store := make_store(mut h)
	store.update_channels(UpdateChannels{
		channels: [
			Channel{ id: 2, parent_path: [u64(1)], channel_order: 5 },
			make_channel(1),
			Channel{ id: 3, parent_path: [u64(1)], channel_order: 2 },
		]
	}, mut h)
	assert store.channel_index.ordered == [u64(1), 3, 2]
	assert store.channel_count() == 3 && store.channels().len == 3
	assert store.ordered_channels()[1].depth == 1
	assert store.channel_role(2) == .guest
	store.handle_update_user_channels(UpdateUserChannels{
		channel_memberships: [
			MembershipUpdate{ channel_id: 1, role: 0 },
			MembershipUpdate{ channel_id: 2, role: 99 },
		]
	}, mut h)
	assert store.is_channel_admin(2) && store.channel_capability(3) == .read_write
	assert store.is_root_channel(1) && !store.is_root_channel(2)
	assert store.channel_at_index(9) == none
}

fn test_invitation_update_preserves_existing_metadata_and_shared_snapshot() {
	mut h := TestHost{}
	mut store := make_store(mut h)
	store.update_channels(UpdateChannels{ channel_invitations: [Channel{ id: 2, name: 'old', visibility: .members, channel_order: 8 }] }, mut h)
	previous := store.invitations[0].clone()
	store.update_channels(UpdateChannels{
		channel_invitations: [
			Channel{ id: 2, name: 'new', visibility: .public, channel_order: 1 },
			make_channel(1),
		]
	}, mut h)
	assert store.invitations[0].get().id == 1
	assert store.invitations[1].get().name == 'new'
	assert store.invitations[1].get().visibility == .members && store.invitations[1].get().channel_order == 8
	assert previous.get().name == 'old'
	assert !store.channels_loaded
}

fn test_membership_inflight_guard_clears_on_rpc_error() {
	mut h := TestHost{ rpc_error: 'network failure' }
	mut store := make_store(mut h)
	_ := store.invite_member(2, 7, .member, mut h)
	jobs := h.jobs.len
	_ := store.remove_member(2, 7, mut h)
	assert h.jobs.len == jobs && h.logs.last() == 'invite request already in progress'
	assert store.has_pending_channel_invite(2, 7)
	work := h.jobs.pop()
	delivery := work.perform(mut h)!
	if _ := delivery.apply(mut store, mut h) {
		assert false
	} else {
		assert err.msg() == 'network failure'
	}
	assert !store.has_pending_channel_invite(2, 7)
}

fn test_create_applies_channel_before_synchronous_event() {
	mut h := TestHost{ responses: [Response{ channel: Channel{ id: 8, name: 'made' } }] }
	mut store := make_store(mut h)
	name := '###made'
	_ := store.create_channel(&name, none, mut h)
	work := h.jobs.pop()
	assert work.request.name == 'made'
	delivery := work.perform(mut h)!
	result := delivery.apply(mut store, mut h)!
	assert result.channel_id == 8 && store.channel_for_id(8) != none
	assert h.events == [ChannelEvent{ kind: .channel_created, channel_id: 8 }]
}

fn test_open_resource_deduplicates_inflight_and_uses_live_weak() {
	mut h := TestHost{}
	mut store := make_store(mut h)
	store.channels_loaded = true
	_ := store.open_channel_buffer(2, mut h)
	count := h.jobs.len
	_ := store.open_channel_buffer(2, mut h)
	assert h.jobs.len == count && !store.has_open_channel_buffer(2)
	buffer := arc.new(NativeBuffer{ channel_id: 2 })
	store.complete_open(2, &buffer, mut h)
	assert store.has_open_channel_buffer(2)
	_ := store.open_channel_buffer(2, mut h)
	assert h.ready_buffers.len == 1 && h.jobs.len == count
	store.fail_open(2)
	assert 2 !in store.opened_buffers
}

fn test_disconnect_marks_rejoining_immediately_and_schedules_once() {
	mut h := TestHost{}
	mut store := make_store(mut h)
	buffer := arc.new(NativeBuffer{ channel_id: 2 })
	store.complete_open(2, &buffer, mut h)
	store.handle_disconnect(true, mut h)
	count := h.jobs.len
	store.handle_disconnect(false, mut h)
	assert h.jobs.len == count && h.jobs.last().wait_ms == 30000
	assert h.trace[0] == 'rejoining:2:true'
	store.finish_disconnect(mut h)
	assert h.trace.last() == 'disconnect:2'
}

fn test_connect_capture_order_and_rejoin_failure_clears_flag() {
	mut h := TestHost{}
	mut store := make_store(mut h)
	buffer := arc.new(NativeBuffer{ channel_id: 2 })
	store.complete_open(2, &buffer, mut h)
	store.handle_disconnect(true, mut h)
	_ := store.handle_connect(mut h)
	assert store.disconnect_task.len == 0
	assert h.trace[h.trace.len - 2] == 'rejoining:2:true' && h.trace.last() == 'snapshot'
	if _ := Delivery{ kind: .rejoin, error_message: 'failed' }.apply(mut store, mut h) {
		assert false
	}
	assert h.trace.last() == 'rejoining:2:false'
}

fn test_rejoin_serializes_before_apply_and_sends_offline_edits() {
	mut h := TestHost{}
	mut store := make_store(mut h)
	buffer := arc.new(NativeBuffer{ channel_id: 2 })
	store.complete_open(2, &buffer, mut h)
	Delivery{ kind: .rejoin, response: Response{ buffers: [dbbuffers.RejoinedBuffer{ channel_id: 2 }] } }.apply(mut store, mut h)!
	assert h.trace == ['collaborators', 'serialize', 'apply', 'connected:2']
	assert store.has_open_channel_buffer(2) && h.detached.len == 1
	work := h.jobs.pop()
	work.perform(mut h)!
	assert h.sent.last().kind == .update_buffer && h.sent.last().channel_id == 2
}

fn test_rejoin_decode_failure_disconnects_and_removes() {
	mut h := TestHost{ apply_error: true }
	mut store := make_store(mut h)
	buffer := arc.new(NativeBuffer{ channel_id: 2 })
	store.complete_open(2, &buffer, mut h)
	Delivery{ kind: .rejoin, response: Response{ buffers: [dbbuffers.RejoinedBuffer{ channel_id: 2 }] } }.apply(mut store, mut h)!
	assert !store.has_open_channel_buffer(2) && h.trace.last() == 'disconnect:2'
}

fn test_delete_reinsert_keeps_buffer_but_removes_favorite() {
	mut h := TestHost{}
	mut store := make_store(mut h)
	buffer := arc.new(NativeBuffer{ channel_id: 2 })
	store.complete_open(2, &buffer, mut h)
	store.favorites = [u64(2)]
	store.update_channels(UpdateChannels{ channels: [make_channel(2)], delete_channels: [u64(2)] }, mut h)
	assert store.has_open_channel_buffer(2) && store.favorites.len == 0
	store.update_channels(UpdateChannels{ delete_channels: [u64(2)] }, mut h)
	assert !store.has_open_channel_buffer(2) && h.trace.last() == 'disconnect:2'
}

fn test_participant_requests_deduplicate_ids_and_apply_sorted_users() {
	mut h := TestHost{ users: [arc.new(User{ legacy_id: 1 }), arc.new(User{ legacy_id: 2 })] }
	mut store := make_store(mut h)
	tasks := store.update_channels(UpdateChannels{
		channel_participants: [ParticipantEntry{
			channel_id:           7
			participant_user_ids: [
				u64(2),
				1,
				2,
				3,
			]
		}]
	}, mut h)
	assert tasks.len == 1 && h.jobs.last().user_ids == [u64(1), 2, 3]
	work := h.jobs.pop()
	delivery := work.perform(mut h)!
	delivery.apply(mut store, mut h)!
	people := store.channel_participants(7)
	assert people.len == 3 && people[0].get().legacy_id == 1 && people[2].get().legacy_id == 2
}

fn test_failed_open_removes_loading_cache_and_can_retry() {
	mut h := TestHost{ lookup_error: true }
	mut store := make_store(mut h)
	store.channels_loaded = true
	_ := store.open_channel_buffer(7, mut h)
	work := h.jobs.pop()
	delivery := work.perform(mut h)!
	if _ := delivery.apply(mut store, mut h) {
		assert false
	} else {
		assert err.msg().contains('no channel for id: 7')
	}
	assert 7 !in store.opened_buffers
	h.lookup_error = false
	_ := store.open_channel_buffer(7, mut h)
	assert h.jobs.last().kind == .load
}

fn test_duration_text_and_queue_order() {
	assert duration_debug(0) == '0ns'
	assert duration_debug(10000) == '10s'
	assert duration_debug(1001) == '1.001s'
	mut h := TestHost{}
	mut store := make_store(mut h)
	store.handle_update_channels(UpdateChannels{ channels: [make_channel(1)] })
	store.handle_update_channels(UpdateChannels{ delete_channels: [u64(1)] })
	store.process_next_update(mut h)
	assert store.channel_count() == 1 && store.update_queue.len == 1
	store.process_next_update(mut h)
	assert store.channel_count() == 0 && store.update_queue.len == 0
}
