// vtest vflags: -ownership
module userstore

import modules.project.lsplogstore as native

fn native_release(_ u64) {}

fn entity(id u64) native.Entity { return native.new_entity(id, native_release) }

struct TestHost {
mut:
	workers             []Worker
	tasks               []UserTask
	requests            []Request
	replies             []RequestPoll
	statuses            []StatusPoll
	updates             []UpdateContacts
	signals             []PollState
	events              []Event
	notifications       int
	watch_values        []UserRef
	flags               []string
	staff               bool
	disable_staff_value bool
	system              ?string = 'system'
	legacy_id           ?u64    = 5
	metrics             string
	errors              []string
	next_id             u64 = 100
}

fn (mut host TestHost) next() native.Entity {
	host.next_id++
	return entity(host.next_id)
}

fn (mut host TestHost) channel() Channel {
	return Channel{ sender: host.next(), receiver: host.next() }
}

fn (mut host TestHost) watch_channel() Channel { return host.channel() }

fn (mut host TestHost) barrier_channel() Channel { return host.channel() }

fn (mut host TestHost) register_rpc(_ &native.Entity, _ native.WeakEntity, _ bool) native.Entity {
	return host.next()
}

fn (mut host TestHost) register_cloud(_ &native.Entity, _ native.WeakEntity) {}

fn (mut host TestHost) set_sign_out_sender(_ &native.Entity, _ native.Entity) {}

fn (mut host TestHost) status_stream(_ &native.Entity) native.Entity { return host.next() }

fn (mut host TestHost) spawn_worker(worker Worker) native.Entity {
	host.workers << worker
	return host.next()
}

fn (mut host TestHost) spawn_task(task UserTask) { host.tasks << task }

fn (mut host TestHost) start_request(_ &native.Entity, request Request) native.Entity {
	host.requests << request
	return host.next()
}

fn (mut host TestHost) poll_request(_ &native.Entity) RequestPoll {
	if host.replies.len == 0 { return RequestPoll{ state: .pending } }
	return host.replies.pop_left()
}

fn (mut host TestHost) poll_status(_ &native.Entity) StatusPoll {
	if host.statuses.len == 0 { return StatusPoll{ state: .pending } }
	return host.statuses.pop_left()
}

fn (mut host TestHost) poll_contacts(_ &native.Entity) ContactsPoll {
	if host.updates.len == 0 { return ContactsPoll{ state: .pending } }
	return ContactsPoll{ state: .ready, messages: [host.updates.pop_left()] }
}

fn (mut host TestHost) poll_signal(_ &native.Entity) PollState {
	if host.signals.len == 0 { return .pending }
	return host.signals.pop_left()
}

fn (mut host TestHost) send_contacts(_ &native.Entity, message UpdateContacts) {
	host.updates << message
}

fn (mut host TestHost) set_current_user(_ &native.Entity, users []UserRef) {
	host.watch_values = users
}

fn (mut host TestHost) user_id(_ &native.Entity) ?u64 { return host.legacy_id }

fn (mut host TestHost) system_id(_ &native.Entity) ?string {
	if value := host.system { return value.clone() }
	return none
}

fn (mut host TestHost) disable_staff() bool { return host.disable_staff_value }

fn (mut host TestHost) update_flags(staff bool, flags []string) {
	host.staff = staff
	host.flags = flags
}

fn (mut host TestHost) authenticated_telemetry(_ &native.Entity, metrics_id string, _ bool) {
	host.metrics = metrics_id
}

fn (mut host TestHost) emit(event Event) { host.events << event }

fn (mut host TestHost) notify() { host.notifications++ }

fn (mut host TestHost) log_error(message &string) { host.errors << message.clone() }

fn store_fixture(identity &native.Entity, client &native.Entity, mut host TestHost) UserStore {
	return new_user_store(client.clone(), identity, mut host)
}

fn auth_response() AuthResponse {
	return AuthResponse{
		user:                          AuthUser{ username: 'alex', avatar_url: 'avatar', is_staff: true, metrics_id: 'metrics' }
		feature_flags:                 ['one']
		organizations:                 [
			Organization{ id: 'personal', name: 'Personal', is_personal: true },
			Organization{ id: 'business', name: 'Business' },
		]
		default_organization_id:       'personal'
		plans_by_organization:         {
			'personal': ?Plan(Plan.zed_pro)
			'business': ?Plan(none)
		}
		configuration_by_organization: {
			'personal': OrganizationConfiguration{ json: '{}' }
		}
		plan:                          PlanInfo{ plan: .zed_pro, is_account_too_young: true, has_overdue_invoices: true, edit_predictions_limit: UsageLimit{ limited: 50 }, edit_predictions_used: 20, trial_started_at: 100, subscription_period: SubscriptionPeriod{ started_at: 1, ended_at: 2 } }
	}
}

fn test_user_order_equality_and_collaborator_conversion() {
	one := User{ legacy_id: 1, username: 'a', name: 'One' }
	two := User{ legacy_id: 1, username: 'a', name: 'Two' }
	assert one.equals(&two)
	assert one.cmp(&User{ username: 'b' }) < 0
	assert one.partial_cmp(&two)? == 0
	assert ChannelId{ value: 7 }.str() == '7' && ProjectId{ value: 8 }.to_proto() == 8
	converted := collaborator_from_proto(ProtoCollaborator{ peer_id: PeerId{ owner_id: 9, id: 4 }, replica_id: 65537, user_id: 9, is_host: true })!
	assert converted.replica_id == 1 && converted.peer_id.owner_id == 9 && converted.peer_id.id == 4
	if _ := collaborator_from_proto(ProtoCollaborator{}) {
		assert false
	}
}

fn test_usage_headers_limits_and_errors() {
	headers := {
		'X-Zed-Edit-Predictions-Usage-Limit':  '3'
		'x-zed-edit-predictions-usage-amount': '+3'
	}
	usage := edit_prediction_usage_from_headers(&headers)!
	assert usage.value.over_limit()
	unlimited := {
		'limit':  'unlimited'
		'amount': '-4'
	}
	limit := 'limit'
	amount := 'amount'
	assert !request_usage_from_headers(&limit, &amount, &unlimited)!.over_limit()
	for value in [' 1', '1 ', '2147483648', '1.0', '--1', '+', ''] {
		invalid := {
			'limit':  '1'
			'amount': value.clone()
		}
		if _ := request_usage_from_headers(&limit, &amount, &invalid) {
			assert false, 'accepted ${value}'
		}
	}
	missing := map[string]string{}
	if _ := request_usage_from_headers(&limit, &amount, &missing) {
		assert false
	} else {
		assert err.msg() == 'missing "limit" header'
	}
}

fn test_authenticated_organization_selection_and_plan_fallback() {
	identity := entity(1)
	client := entity(2)
	mut host := TestHost{}
	mut store := store_fixture(&identity, &client, mut host)
	store.update_authenticated_user(auth_response(), mut host)
	assert host.staff && host.metrics == 'metrics'
	assert store.current_organization()?.get().id == 'personal'
	assert store.plan()? == .zed_pro
	assert store.account_too_young() && store.has_overdue_invoices()
	assert store.edit_prediction_usage()?.value.amount == 20
	assert store.current_organization_configuration()?.json == '{}'
	assert store.subscription_period()?.ended_at == 2 && store.trial_started_at()? == 100
	assert host.events.len == 1
	mut task := store.set_current_organization(store.organizations_[1].clone(), mut host)
	assert store.plan()? == .zed_free && !store.account_too_young()
	assert store.edit_predictions_excluded_from_plan()
	assert task.poll(mut store, mut host) == .pending
	assert host.requests[0].organization_id == 'business'
	host.replies << RequestPoll{ state: .ready }
	assert task.poll(mut store, mut host) == .ready
	store.update_authenticated_user(auth_response(), mut host)
	assert host.events[host.events.len - 1].kind == .organization_changed
}

fn test_organization_change_without_system_id_and_unsubscribed_guard() {
	identity := entity(1)
	client := entity(2)
	mut host := TestHost{ system: none }
	mut store := store_fixture(&identity, &client, mut host)
	store.plan_info = [PlanInfo{}]
	task := store.set_current_organization(own_organization(Organization{ id: 'org' }), mut host)
	assert task.done && host.requests.len == 0
	assert store.current_organization_has_no_active_subscription()
	assert store.plan() == none
	before := host.events.len
	_ = store.set_current_organization(own_organization(Organization{ id: 'org', name: 'replacement' }), mut host)
	assert host.events.len == before
	store.clear_organizations()
	store.clear_plan_and_usage()
	assert !store.current_organization_has_no_active_subscription()
}

fn test_get_users_caches_preserves_requested_order_and_missing_error() {
	identity := entity(1)
	client := entity(2)
	mut host := TestHost{}
	mut store := store_fixture(&identity, &client, mut host)
	_ = store.insert([ProtoUser{ id: 1, username: 'a' }])
	mut task := store.get_users([u64(2), 1, 2])
	assert task.poll(mut store, mut host) == .pending
	assert host.requests[0].user_ids == [u64(2), 2]
	host.replies << RequestPoll{ state: .ready, users: [ProtoUser{ id: 2, username: 'b' }] }
	assert task.poll(mut store, mut host) == .ready
	users := task.result_users()!
	assert users.len == 3 && users[0].id() == 2 && users[1].id() == 1
	assert store.get_user(2).done
	mut missing := store.get_users([u64(3)])
	host.replies << RequestPoll{ state: .ready }
	assert missing.poll(mut store, mut host) == .ready
	assert missing.error_message == 'user 3 not found'
}

fn test_contact_updates_sort_replace_and_emit_cancelled() {
	identity := entity(1)
	client := entity(2)
	mut host := TestHost{}
	mut store := store_fixture(&identity, &client, mut host)
	_ = store.insert([ProtoUser{ id: 1, username: 'z' }, ProtoUser{ id: 2, username: 'a' },
		ProtoUser{ id: 3, username: 'm' }])
	update := ContactsUpdate{
		contacts:          [ProtoContact{ user_id: 1 }, ProtoContact{ user_id: 2, online: true }]
		incoming_requests: [IncomingRequest{ requester_id: 3 }]
		outgoing_requests: [u64(1)]
	}
	mut task := store.update_contacts(UpdateContacts{ updates: [update] }, mut host)
	assert task.poll(mut store, mut host) == .ready
	assert store.contacts_[0].id() == 2 && store.contacts_[1].id() == 1
	assert store.contact_request_status(store.users[1].get()) == .request_accepted
	assert store.contact_request_status(store.users[3].get()) == .request_received
	update2 := ContactsUpdate{ contacts: [ProtoContact{ user_id: 2, busy: true }], remove_contacts: [u64(1)], remove_incoming_requests: [u64(3)] }
	mut next := store.update_contacts(UpdateContacts{ updates: [update2] }, mut host)
	assert next.poll(mut store, mut host) == .ready
	assert store.contacts_.len == 1 && store.contacts_[0].get().busy
	assert store.contact_request_status(store.users[1].get()) == .request_sent
	assert host.events[0].contact_kind == .cancelled && host.events[0].users[0].id() == 3
}

fn test_update_fetch_before_apply_and_contact_future() {
	identity := entity(1)
	client := entity(2)
	mut host := TestHost{}
	mut store := store_fixture(&identity, &client, mut host)
	mut task := store.update_contacts(UpdateContacts{ updates: [ContactsUpdate{ contacts: [ProtoContact{ user_id: 8 }], incoming_requests: [IncomingRequest{ requester_id: 8 }], outgoing_requests: [u64(8)] }] }, mut host)
	assert task.poll(mut store, mut host) == .pending
	assert host.requests[0].user_ids == [u64(8)] && store.contacts_.len == 0
	host.replies << RequestPoll{ state: .ready, users: [ProtoUser{ id: 8, username: 'user' }] }
	assert task.poll(mut store, mut host) == .ready
	mut contact_task := contact_from_proto(ProtoContact{ user_id: 8, online: true }, &store)
	assert contact_task.poll(mut store, mut host) == .ready
	assert contact_task.result[0].get().online
}

fn test_pending_contact_counts_and_error_completion() {
	identity := entity(1)
	client := entity(2)
	mut host := TestHost{}
	mut store := store_fixture(&identity, &client, mut host)
	mut first := store.request_contact(3, mut host)
	mut second := store.respond_to_contact_request(3, false, mut host)
	assert store.pending_contact_requests[3] == 2
	assert first.poll(mut store, mut host) == .pending
	host.replies << RequestPoll{ state: .ready, error_message: 'denied' }
	assert first.poll(mut store, mut host) == .ready
	assert first.error_message == 'denied' && store.pending_contact_requests[3] == 1
	host.replies << RequestPoll{ state: .ready }
	assert second.poll(mut store, mut host) == .ready
	assert 3 !in store.pending_contact_requests
	assert host.requests[1].kind == .respond_contact && !host.requests[1].accept
}

fn test_clear_contacts_barrier_waits_for_consumer() {
	identity := entity(1)
	client := entity(2)
	mut host := TestHost{}
	mut store := store_fixture(&identity, &client, mut host)
	_ = store.insert([ProtoUser{ id: 1, username: 'a' }])
	store.incoming_contact_requests_ << store.users[1].clone()
	mut clear := store.clear_contacts(mut host)
	assert clear.poll(mut store, mut host) == .pending
	message := host.updates.pop()
	_ = store.update_contacts(message, mut host)
	assert store.incoming_contact_requests_.len == 0
	assert store.users.len == 1
	host.signals << .closed
	assert clear.poll(mut store, mut host) == .ready
}

fn test_status_worker_authentication_failure_and_sign_out() {
	identity := entity(1)
	client := entity(2)
	mut host := TestHost{}
	mut store := store_fixture(&identity, &client, mut host)
	mut worker := Worker{ kind: .current_user, store: identity.downgrade(), client: client.downgrade(), receiver: entity(3), watch_senders: [entity(4)] }
	host.statuses << StatusPoll{ state: .ready, status: .authenticated }
	assert worker.poll(mut store, mut host) == .ready
	assert worker.poll(mut store, mut host) == .pending
	host.replies << RequestPoll{ state: .ready, responses: [auth_response()] }
	assert worker.poll(mut store, mut host) == .pending
	assert store.current_user()?.id() == 5 && host.watch_values[0].id() == 5
	host.statuses << StatusPoll{ state: .ready, status: .reauthenticated }
	_ = worker.poll(mut store, mut host)
	host.replies << RequestPoll{ state: .ready, error_message: 'offline' }
	_ = worker.poll(mut store, mut host)
	assert store.current_user() == none && host.watch_values.len == 0
	assert store.organizations_.len == 2
	host.statuses << StatusPoll{ state: .ready, status: .signed_out }
	_ = worker.poll(mut store, mut host)
	assert store.organizations_.len == 0 && store.plan_info.len == 0
	assert host.updates.len == 1 && host.updates[0].clear
}

fn test_cloud_messages_and_participant_cache_loading() {
	identity := entity(1)
	client := entity(2)
	mut host := TestHost{}
	mut store := store_fixture(&identity, &client, mut host)
	store.handle_message_to_client(.settings_updated, mut host)
	assert host.tasks.len == 0
	store.handle_message_to_client(.user_updated, mut host)
	assert host.tasks.len == 1
	_ = store.insert([ProtoUser{ id: 1, username: 'a' }])
	names := store.participant_names([u64(1), 2], mut host)
	assert names[1] == 'a' && 2 !in names && host.tasks.len == 2
	store.set_participant_indices({
		u64(1): ParticipantIndex{ value: 3 }
	}, mut host)
	count := host.events.len
	store.set_participant_indices({
		u64(1): ParticipantIndex{ value: 3 }
	}, mut host)
	assert host.events.len == count
	assert (*store.participant_indices())[u64(1)].value == 3
}

fn test_owned_user_clone_survives_original_release() {
	mut user := new_user(ProtoUser{ id: 1, username: 'user'.to_owned() })
	copy := user.clone()
	user.release()
	assert copy.get().username == 'user'
}
