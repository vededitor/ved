// SPDX-License-Identifier: GPL-3.0-or-later
module userstore

import modules.project.lsplogstore as native
import os
import strconv

pub fn new_user_store(client native.Entity, identity &native.Entity, mut host Host) UserStore {
	watch := host.watch_channel()
	sign_out := host.channel()
	updates := host.channel()
	subscriptions := [host.register_rpc(&client, identity.downgrade(), false),
		host.register_rpc(&client, identity.downgrade(), true)]
	host.set_sign_out_sender(&client, sign_out.sender.clone())
	host.register_cloud(&client, identity.downgrade())
	contacts_task := host.spawn_worker(Worker{ kind: .contacts, store: identity.downgrade(), client: client.downgrade(), receiver: updates.receiver.clone(), subscriptions: subscriptions })
	current_task := host.spawn_worker(Worker{ kind: .current_user, store: identity.downgrade(), client: client.downgrade(), receiver: host.status_stream(&client), watch_senders: [watch.sender.clone()] })
	sign_out_task := host.spawn_worker(Worker{ kind: .sign_out, store: identity.downgrade(), client: client.downgrade(), receiver: sign_out.receiver.clone() })
	return UserStore{ weak_self: identity.downgrade(), client: client.downgrade(), update_contacts_tx: updates.sender.clone(), current_user_rx: watch.receiver.clone(), maintenance_tasks: [
		contacts_task,
		current_task,
		sign_out_task,
	] }
}

pub fn (store &UserStore) handle_show_contacts(mut host Host) {
	host.emit(Event{ kind: .show_contacts })
}

pub fn (store &UserStore) handle_update_contacts(message ContactsUpdate, mut host Host) {
	host.send_contacts(&store.update_contacts_tx, UpdateContacts{ updates: [message] })
}

pub fn (mut store UserStore) update_contacts(incoming UpdateContacts, mut host Host) UserTask {
	mut message := incoming
	if message.clear {
		store.contacts_ = []ContactRef{}
		store.incoming_contact_requests_ = []UserRef{}
		store.outgoing_contact_requests_ = []UserRef{}
		message.barriers = []native.Entity{}
		return store.ready_task()
	}
	assert message.updates.len == 1
	update := message.updates.pop()
	mut ids := []u64{}
	for contact in update.contacts { if contact.user_id !in ids { ids << contact.user_id } }
	for request in update.incoming_requests {
		if request.requester_id !in ids { ids << request.requester_id }
	}
	for id in update.outgoing_requests { if id !in ids { ids << id } }
	mut missing := []u64{}
	for id in ids { if id !in store.users { missing << id } }
	return UserTask{ kind: .update_contacts, store: store.weak_self.clone(), client: store.client.clone(), request: Request{ kind: .get_users, user_ids: missing }, wanted_ids: ids, updates: [update] }
}

fn (store &UserStore) ready_task() UserTask {
	return UserTask{ kind: .ready, store: store.weak_self.clone(), client: store.client.clone(), done: true }
}

pub fn (store &'a UserStore) contacts['a]() &'a []ContactRef { return &store.contacts_ }

pub fn (store &'a UserStore) incoming_contact_requests['a]() &'a []UserRef {
	return &store.incoming_contact_requests_
}

pub fn (store &'a UserStore) outgoing_contact_requests['a]() &'a []UserRef {
	return &store.outgoing_contact_requests_
}

pub fn (store &UserStore) has_contact(user &UserRef) bool {
	return contact_position(&store.contacts_, user.get().username).found
}

pub fn (store &UserStore) is_contact_request_pending(user &User) bool {
	return user.legacy_id in store.pending_contact_requests
}

pub fn (store &UserStore) contact_request_status(user &User) ContactRequestStatus {
	if contact_position(&store.contacts_, user.username).found { return .request_accepted }
	if user_position(&store.outgoing_contact_requests_, user.username).found {
		return .request_sent
	}
	if user_position(&store.incoming_contact_requests_, user.username).found {
		return .request_received
	}
	return .no_request
}

pub fn (mut store UserStore) request_contact(id u64, mut host Host) UserTask {
	return store.perform_contact_request(id, Request{ kind: .contact_request, user_id: id }, mut host)
}

pub fn (mut store UserStore) remove_contact(id u64, mut host Host) UserTask {
	return store.perform_contact_request(id, Request{ kind: .remove_contact, user_id: id }, mut host)
}

pub fn (mut store UserStore) respond_to_contact_request(id u64, accept bool, mut host Host) UserTask {
	return store.perform_contact_request(id, Request{ kind: .respond_contact, user_id: id, accept: accept }, mut host)
}

pub fn (mut store UserStore) perform_contact_request(id u64, request Request, mut host Host) UserTask {
	mut clients := []native.Entity{}
	if client := store.client.upgrade() { clients << client }
	store.pending_contact_requests[id] = (store.pending_contact_requests[id] or { 0 }) + 1
	host.notify()
	return UserTask{ kind: .contact_request, store: store.weak_self.clone(), client: store.client.clone(), client_owners: clients, user_id: id, request: request }
}

pub fn (store &UserStore) clear_contacts(mut host Host) UserTask {
	barrier := host.barrier_channel()
	host.send_contacts(&store.update_contacts_tx, UpdateContacts{ clear: true, barriers: [barrier.sender.clone()] })
	return UserTask{ kind: .clear_contacts, store: store.weak_self.clone(), client: store.client.clone(), native_tasks: [barrier.receiver.clone()] }
}

pub fn (store &UserStore) get_users(ids []u64) UserTask {
	mut missing := []u64{}
	for id in ids { if id !in store.users { missing << id } }
	return UserTask{ kind: .get_users, store: store.weak_self.clone(), client: store.client.clone(), request: Request{ kind: .get_users, user_ids: missing }, wanted_ids: ids }
}

pub fn (store &UserStore) load_users(request Request) UserTask {
	return UserTask{ kind: .load_users, store: store.weak_self.clone(), client: store.client.clone(), request: request }
}

pub fn (store &UserStore) fuzzy_search_users(query string) UserTask {
	return store.load_users(Request{ kind: .fuzzy_search, query: query })
}

pub fn (store &UserStore) get_cached_user(id u64) ?UserRef {
	if user := store.users[id] { return user.clone() }
	return none
}

pub fn (store &UserStore) get_user(id u64) UserTask {
	if user := store.get_cached_user(id) {
		return UserTask{ kind: .ready, store: store.weak_self.clone(), client: store.client.clone(), results: [user], done: true }
	}
	return UserTask{ kind: .get_user, store: store.weak_self.clone(), client: store.client.clone(), wanted_ids: [id], request: Request{ kind: .get_users, user_ids: [id] }, user_id: id }
}

pub fn (store &UserStore) current_user() ?UserRef {
	if store.current_user_.len == 0 { return none }
	return store.current_user_[0].clone()
}

pub fn (store &UserStore) current_organization() ?OrganizationRef {
	if store.current_organization_.len == 0 { return none }
	return store.current_organization_[0].clone()
}

pub fn (mut store UserStore) set_current_organization(organization OrganizationRef, mut host Host) UserTask {
	if store.current_organization_.len > 0 && store.current_organization_[0].get().id == organization.get().id {
		return store.ready_task()
	}
	id := organization.id()
	store.current_organization_ = [organization]
	host.emit(Event{ kind: .organization_changed })
	host.notify()
	client := store.client.upgrade() or { return store.ready_task() }
	system_id := host.system_id(&client) or {
		// Without a system ID we have no addressable target row on the
		// server, so the selection stays purely session-local.
		return store.ready_task()
	}
	return UserTask{ kind: .persist_organization, store: store.weak_self.clone(), client: store.client.clone(), client_owners: [client], request: Request{ kind: .persist_organization, system_id: system_id, organization_id: id } }
}

pub fn (store &'a UserStore) organizations['a]() &'a []OrganizationRef {
	return &store.organizations_
}

pub fn (store &UserStore) plan_for_organization(id &string) ?Plan {
	return store.plans_by_organization[*id] or { return none }
}

pub fn (store &'a UserStore) current_organization_configuration['a]() ?&'a OrganizationConfiguration {
	if store.current_organization_.len == 0 { return none }
	id := store.current_organization_[0].id()
	for i in 0 .. store.configuration_by_organization.len {
		if store.configuration_by_organization[i].id == id {
			return &store.configuration_by_organization[i].value
		}
	}
	return none
}

pub fn (store &UserStore) plan() ?Plan {
	$if debug {
		if value := os.getenv_opt('ZED_SIMULATE_PLAN') {
			return match value {
				'free' { Plan.zed_free }
				'trial' { Plan.zed_pro_trial }
				'pro' { Plan.zed_pro }
				else { panic("ZED_SIMULATE_PLAN must be one of 'free', 'trial', or 'pro'") }
			}
		}
	}
	if store.current_organization_.len > 0 {
		id := store.current_organization_[0].id()
		return store.plan_for_organization(&id)
	}
	if store.plan_info.len == 0 { return none }
	return store.plan_info[0].plan or { Plan.zed_free }
}

pub fn (store &UserStore) current_organization_has_no_active_subscription() bool {
	return store.plan_info.len > 0 && store.current_organization_.len > 0 && !store.current_organization_[0].get().is_personal && store.current_organization_[0].get().id !in store.plans_by_organization
}

pub fn (store &UserStore) subscription_period() ?SubscriptionPeriod {
	if store.plan_info.len == 0 { return none }
	return store.plan_info[0].subscription_period
}

pub fn (store &UserStore) trial_started_at() ?i64 {
	if store.plan_info.len == 0 { return none }
	return store.plan_info[0].trial_started_at
}

/// Returns whether the user's account is too new to use the service.
///
/// This only applies when operating under the user's personal organization,
/// not a business organization.
pub fn (store &UserStore) account_too_young() bool {
	if store.current_organization_.len > 0 && !store.current_organization_[0].get().is_personal {
		return false
	}
	return store.plan_info.len > 0 && store.plan_info[0].is_account_too_young
}

/// Returns whether the current user has overdue invoices and usage should be blocked.
pub fn (store &UserStore) has_overdue_invoices() bool {
	return store.plan_info.len > 0 && store.plan_info[0].has_overdue_invoices
}

pub fn (store &UserStore) edit_prediction_usage() ?EditPredictionUsage {
	return store.edit_prediction_usage_
}

/// Returns whether the current plan doesn't include Zed's hosted edit predictions. This is
/// decided by plan rather than by the usage limit Cloud reports, because Cloud may still
/// report a nonzero Free allowance while it denies requests.
pub fn (store &UserStore) edit_predictions_excluded_from_plan() bool {
	return store.plan() == ?Plan(Plan.zed_free)
}

pub fn (mut store UserStore) update_edit_prediction_usage(usage EditPredictionUsage, mut host Host) {
	store.edit_prediction_usage_ = usage
	host.notify()
}

pub fn (mut store UserStore) clear_organizations() {
	store.organizations_ = []OrganizationRef{}
	store.current_organization_ = []OrganizationRef{}
}

pub fn (mut store UserStore) clear_plan_and_usage() {
	store.plan_info = []PlanInfo{}
	store.edit_prediction_usage_ = none
}

pub fn (mut store UserStore) update_authenticated_user(response AuthResponse, mut host Host) {
	staff := response.user.is_staff && !host.disable_staff()
	host.update_flags(staff, response.feature_flags.clone())
	if client := store.client.upgrade() {
		host.authenticated_telemetry(&client, response.user.metrics_id.clone(), staff)
	}
	previous := if store.current_organization_.len > 0 {
		?string(store.current_organization_[0].id())
	} else {
		none
	}
	store.organizations_ = []OrganizationRef{}
	for organization in response.organizations {
		store.organizations_ << own_organization(organization.clone())
	}
	store.current_organization_ = []OrganizationRef{}
	if default_id := response.default_organization_id {
		for i in 0 .. store.organizations_.len {
			if store.organizations_[i].get().id == default_id {
				store.current_organization_ << store.organizations_[i].clone()
				break
			}
		}
	}
	if store.current_organization_.len == 0 && store.organizations_.len > 0 {
		store.current_organization_ << store.organizations_[0].clone()
	}
	store.plans_by_organization = map[string]Plan{}
	for id, plan in response.plans_by_organization {
		// If we get a plan that we don't recognize, fall back to the Free plan.
		store.plans_by_organization[id] = plan or { Plan.zed_free }
	}
	store.configuration_by_organization = []OrganizationConfigEntry{}
	for id, value in response.configuration_by_organization {
		store.configuration_by_organization << OrganizationConfigEntry{ id: id.clone(), value: value.clone() }
	}
	store.edit_prediction_usage_ = EditPredictionUsage{ value: RequestUsage{ limit: response.plan.edit_predictions_limit, amount: i32(response.plan.edit_predictions_used) } }
	store.plan_info = [response.plan]
	host.emit(Event{ kind: .private_user_info_updated })
	// A reload replaces the selection when the user loses access to it, for example after
	// being removed from that organization. Listeners such as the LLM token must follow it.
	// The first load after sign-in is not a change, so it does not announce one.
	if id := previous {
		if store.current_organization_.len == 0 || store.current_organization_[0].get().id != id {
			host.emit(Event{ kind: .organization_changed })
		}
	}
}

pub fn (store &UserStore) handle_message_to_client(message CloudMessage, mut host Host) {
	if message != .user_updated { return }
	host.spawn_task(UserTask{ kind: .authenticated_user, store: store.weak_self.clone(), client: store.client.clone(), request: Request{ kind: .authenticated_user } })
}

pub fn (store &UserStore) watch_current_user() native.Entity {
	return store.current_user_rx.clone()
}

pub fn (mut store UserStore) insert(users []ProtoUser) []UserRef {
	mut result := []UserRef{cap: users.len}
	for proto in users {
		user := new_user(proto.clone())
		store.users[user.id()] = user.clone()
		result << user
	}
	return result
}

pub fn (mut store UserStore) set_participant_indices(indices map[u64]ParticipantIndex, mut host Host) {
	if indices != store.participant_indices_ {
		store.participant_indices_ = indices
		host.emit(Event{ kind: .participant_indices_changed })
	}
}

pub fn (store &'a UserStore) participant_indices['a]() &'a map[u64]ParticipantIndex {
	return &store.participant_indices_
}

pub fn (store &UserStore) participant_names(ids []u64, mut host Host) map[u64]string {
	mut result := map[u64]string{}
	mut missing := []u64{}
	for id in ids {
		if user := store.get_cached_user(id) { result[id] = user.username() } else { missing << id }
	}
	if missing.len > 0 { host.spawn_task(store.get_users(missing)) }
	return result
}

pub fn (usage &RequestUsage) over_limit() bool {
	return !usage.limit.unlimited && usage.amount >= usage.limit.limited
}

fn parse_i32(value &string) !i32 {
	if value.len == 0 { return error('cannot parse integer from empty string') }
	mut start := 0
	if (*value)[0] in [u8(`+`), `-`] { start = 1 }
	if start == value.len { return error('invalid digit found in string') }
	for b in (*value)[start..] {
		if b < `0` || b > `9` { return error('invalid digit found in string') }
	}
	parsed := strconv.parse_int(*value, 10, 64)!
	if parsed < -2147483648 || parsed > 2147483647 {
		return error('number too large to fit in target type')
	}
	return i32(parsed)
}

fn header_value(name &string, headers &map[string]string) !string {
	for key, value in headers {
		if key.to_lower() != name.to_lower() { continue }
		for b in value.bytes() {
			if b != `\t` && (b < 32 || b > 126) {
				return error('failed to convert header to a str')
			}
		}
		return value.clone()
	}
	return error('missing "${*name}" header')
}

pub fn request_usage_from_headers(limit_name &string, amount_name &string, headers &map[string]string) !RequestUsage {
	limit_text := header_value(limit_name, headers)!
	limit := if limit_text == 'unlimited' {
		UsageLimit{ unlimited: true }
	} else {
		UsageLimit{ limited: parse_i32(&limit_text) or { return error('failed to parse limit: ${err}') } }
	}
	amount_text := header_value(amount_name, headers)!
	return RequestUsage{ limit: limit, amount: parse_i32(&amount_text)! }
}

pub fn edit_prediction_usage_from_headers(headers &map[string]string) !EditPredictionUsage {
	limit := 'x-zed-edit-predictions-usage-limit'
	amount := 'x-zed-edit-predictions-usage-amount'
	return EditPredictionUsage{ value: request_usage_from_headers(&limit, &amount, headers)! }
}
