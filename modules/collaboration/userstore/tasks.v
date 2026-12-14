// SPDX-License-Identifier: GPL-3.0-or-later
module userstore

import modules.project.lsplogstore as native

struct Position {
	index int
	found bool
}

fn user_position(users &[]UserRef, username string) Position {
	mut low := 0
	mut high := users.len
	for low < high {
		middle := low + (high - low) / 2
		name := users[middle].username()
		if name < username {
			low = middle + 1
		} else if name > username {
			high = middle
		} else {
			return Position{ index: middle, found: true }
		}
	}
	return Position{ index: low }
}

fn contact_position(contacts &[]ContactRef, username string) Position {
	mut low := 0
	mut high := contacts.len
	for low < high {
		middle := low + (high - low) / 2
		name := contacts[middle].username()
		if name < username {
			low = middle + 1
		} else if name > username {
			high = middle
		} else {
			return Position{ index: middle, found: true }
		}
	}
	return Position{ index: low }
}

fn (mut store UserStore) apply_contacts(message &ContactsUpdate, mut host Host) ! {
	// Users are fetched in parallel above and cached in call to get_users
	// No need to parallelize here
	mut updated := []ContactRef{}
	for contact in message.contacts {
		user := store.get_cached_user(contact.user_id) or { return error('user ${contact.user_id} not found') }
		updated << own_contact(Contact{ user: user, online: contact.online, busy: contact.busy })
	}
	mut incoming := []UserRef{}
	for request in message.incoming_requests {
		incoming << store.get_cached_user(request.requester_id) or { return error('user ${request.requester_id} not found') }
	}
	mut outgoing := []UserRef{}
	for id in message.outgoing_requests {
		outgoing << store.get_cached_user(id) or { return error('user ${id} not found') }
	}
	// Remove contacts
	mut i := 0
	for i < store.contacts_.len {
		if store.contacts_[i].id() in message.remove_contacts {
			store.contacts_.delete(i)
		} else {
			i++
		}
	}
	// Update existing contacts and insert new ones
	for value in updated {
		at := contact_position(&store.contacts_, value.username())
		if at.found {
			store.contacts_[at.index] = value.clone()
		} else {
			store.contacts_.insert(at.index, value.clone())
		}
	}
	// Remove incoming contact requests
	i = 0
	for i < store.incoming_contact_requests_.len {
		if store.incoming_contact_requests_[i].id() in message.remove_incoming_requests {
			host.emit(Event{ kind: .contact, contact_kind: .cancelled, users: [store.incoming_contact_requests_[i].clone()] })
			store.incoming_contact_requests_.delete(i)
		} else {
			i++
		}
	}
	// Update existing incoming requests and insert new ones
	for user in incoming {
		at := user_position(&store.incoming_contact_requests_, user.username())
		if at.found {
			store.incoming_contact_requests_[at.index] = user.clone()
		} else {
			store.incoming_contact_requests_.insert(at.index, user.clone())
		}
	}
	// Remove outgoing contact requests
	i = 0
	for i < store.outgoing_contact_requests_.len {
		if store.outgoing_contact_requests_[i].id() in message.remove_outgoing_requests {
			store.outgoing_contact_requests_.delete(i)
		} else {
			i++
		}
	}
	// Update existing incoming requests and insert new ones
	for user in outgoing {
		at := user_position(&store.outgoing_contact_requests_, user.username())
		if at.found {
			store.outgoing_contact_requests_[at.index] = user.clone()
		} else {
			store.outgoing_contact_requests_.insert(at.index, user.clone())
		}
	}
	host.notify()
}

fn (mut task UserTask) finish(error_message string) PollState {
	task.error_message = error_message
	task.done = true
	task.native_tasks = []native.Entity{}
	task.client_owners = []native.Entity{}
	task.watch_senders = []native.Entity{}
	return .ready
}

fn (mut task UserTask) collect_cached(store &UserStore) ! {
	task.results = []UserRef{}
	for id in task.wanted_ids {
		task.results << store.get_cached_user(id) or { return error('user ${id} not found') }
	}
}

pub fn (mut task UserTask) poll(mut store UserStore, mut host Host) PollState {
	if task.done { return .ready }
	if task.kind == .clear_contacts {
		state := host.poll_signal(&task.native_tasks[0])
		if state == .pending { return .pending }
		return task.finish('')
	}
	if task.kind != .persist_organization {
		owner := task.store.upgrade() or { return task.finish("can't upgrade user store handle") }
		if owner.id() != store.weak_self.id { return task.finish('wrong user store') }
	}
	if task.stage == 0 {
		if task.kind in [.get_users, .get_user, .update_contacts] && task.request.user_ids.len == 0 {
			task.stage = 2
		} else {
			if task.client_owners.len == 0 {
				if task.kind == .contact_request {
					return task.finish("can't upgrade client reference")
				}
				if client := task.client.upgrade() {
					task.client_owners << client
				} else {
					if task.kind == .authenticated_user {
						return task.finish('Failed to get Cloud client')
					}
					if task.kind in [.get_users, .get_user, .update_contacts] {
						task.stage = 2
					} else {
						return task.finish('')
					}
				}
			}
			if task.stage == 0 {
				client := task.client_owners[0].clone()
				request := if task.kind in [.authenticated_user, .status_authenticated] {
					Request{ kind: .authenticated_user, system_id: host.system_id(&client) }
				} else {
					task.request.clone()
				}
				task.native_tasks << host.start_request(&client, request)
				task.stage = 1
			}
		}
	}
	if task.stage == 1 {
		request_owner := task.native_tasks[0].clone()
		mut response := host.poll_request(&request_owner)
		if response.state == .pending { return .pending }
		if task.kind == .contact_request {
			if count := store.pending_contact_requests[task.user_id] {
				if count <= 1 {
					store.pending_contact_requests.delete(task.user_id)
				} else {
					store.pending_contact_requests[task.user_id] = count - 1
				}
			}
			host.notify()
			return task.finish(response.error_message.clone())
		}
		if task.kind == .persist_organization {
			return task.finish(if response.error_message.len > 0 {
				'failed to persist selected organization: ${response.error_message}'
			} else {
				''
			})
		}
		if task.kind == .sign_out { return task.finish(response.error_message.clone()) }
		if task.kind in [.authenticated_user, .status_authenticated] {
			if response.error_message.len > 0 || response.responses.len == 0 {
				if task.kind == .status_authenticated {
					host.log_error(&response.error_message)
					store.current_user_ = []UserRef{}
					if task.watch_senders.len > 0 {
						sender := task.watch_senders[0].clone()
						host.set_current_user(&sender, []UserRef{})
					}
					host.notify()
					return task.finish('')
				}
				return task.finish(response.error_message.clone())
			}
			payload := response.responses.pop()
			if task.kind == .status_authenticated {
				name := if value := payload.user.name { ?string(value.clone()) } else { none }
				user := own_user(User{ legacy_id: task.user_id, username: payload.user.username.clone(), avatar_uri: payload.user.avatar_url.clone(), name: name })
				store.current_user_ = [user.clone()]
				if task.watch_senders.len > 0 {
					sender := task.watch_senders[0].clone()
					host.set_current_user(&sender, [user.clone()])
				}
				store.users[task.user_id] = user
			}
			store.update_authenticated_user(payload, mut host)
			if task.kind == .status_authenticated { host.notify() }
			return task.finish('')
		}
		if response.error_message.len > 0 {
			return task.finish('error loading users: ${response.error_message}')
		}
		task.results = store.insert(response.users.clone())
		if task.kind == .load_users { return task.finish('') }
		task.stage = 2
	}
	if task.stage == 2 {
		task.collect_cached(&store) or { return task.finish(err.msg()) }
		if task.kind == .update_contacts {
			assert task.updates.len == 1
			message := task.updates.pop()
			store.apply_contacts(&message, mut host) or { return task.finish(err.msg()) }
		}
		return task.finish('')
	}
	return .pending
}

pub fn (task &UserTask) result_users() ![]UserRef {
	if !task.done { return error('task pending') }
	if task.error_message.len > 0 { return error(task.error_message.clone()) }
	mut result := []UserRef{}
	for i in 0 .. task.results.len { result << task.results[i].clone() }
	return result
}

pub struct ContactTask {
pub:
	contact ProtoContact
pub mut:
	user          UserTask @[required]
	result        []ContactRef
	done          bool
	error_message string
}

pub fn contact_from_proto(contact ProtoContact, store &UserStore) ContactTask {
	return ContactTask{ contact: contact, user: store.get_user(contact.user_id) }
}

pub fn (mut task ContactTask) poll(mut store UserStore, mut host Host) PollState {
	if task.done { return .ready }
	if task.user.poll(mut store, mut host) == .pending { return .pending }
	task.done = true
	if task.user.error_message.len > 0 {
		task.error_message = task.user.error_message.clone()
		return .ready
	}
	if task.user.results.len == 0 {
		task.error_message = 'server responded with no users'
		return .ready
	}
	task.result = [own_contact(Contact{ user: task.user.results[0].clone(), online: task.contact.online, busy: task.contact.busy })]
	return .ready
}

pub fn (mut worker Worker) poll(mut store UserStore, mut host Host) PollState {
	if worker.done { return .closed }
	if worker.active.len > 0 {
		mut active := worker.active.pop()
		if active.poll(mut store, mut host) == .pending {
			worker.active << active
			return .pending
		}
		if active.error_message.len > 0 { host.log_error(&active.error_message) }
	}
	if worker.kind == .contacts {
		mut next := host.poll_contacts(&worker.receiver)
		if next.state == .pending { return .pending }
		if next.state == .closed {
			worker.done = true
			return .closed
		}
		owner := worker.store.upgrade() or {
			worker.done = true
			return .closed
		}
		assert owner.id() == store.weak_self.id
		assert next.messages.len == 1
		worker.active << store.update_contacts(next.messages.pop(), mut host)
		return .ready
	}
	if worker.kind == .sign_out {
		state := host.poll_signal(&worker.receiver)
		if state == .pending { return .pending }
		if state == .closed {
			worker.done = true
			return .closed
		}
		owner := worker.store.upgrade() or {
			worker.done = true
			return .closed
		}
		assert owner.id() == store.weak_self.id
		client := store.client.upgrade() or {
			worker.done = true
			return .closed
		}
		worker.active << UserTask{ kind: .sign_out, store: worker.store.clone(), client: worker.client.clone(), client_owners: [client], request: Request{ kind: .sign_out } }
		return .ready
	}
	next := host.poll_status(&worker.receiver)
	if next.state == .pending { return .pending }
	if next.state == .closed {
		worker.done = true
		return .closed
	}
	// If the client is dropped, the app is shutting down.
	client := worker.client.upgrade() or {
		worker.done = true
		return .closed
	}
	match next.status {
		.authenticated, .reauthenticated, .connected {
			if id := host.user_id(&client) {
				mut senders := []native.Entity{}
				for i in 0 .. worker.watch_senders.len {
					senders << worker.watch_senders[i].clone()
				}
				worker.active << UserTask{ kind: .status_authenticated, store: worker.store.clone(), client: worker.client.clone(), client_owners: [client.clone()], watch_senders: senders, user_id: id, request: Request{ kind: .authenticated_user } }
			}
		}
		.signed_out {
			store.current_user_ = []UserRef{}
			if worker.watch_senders.len > 0 {
				sender := worker.watch_senders[0].clone()
				host.set_current_user(&sender, []UserRef{})
			}
			store.clear_organizations()
			store.clear_plan_and_usage()
			host.emit(Event{ kind: .private_user_info_updated })
			host.notify()
			worker.active << store.clear_contacts(mut host)
		}
		.connection_lost {
			host.notify()
			worker.active << store.clear_contacts(mut host)
		}
		.other {}
	}
	return .ready
}
