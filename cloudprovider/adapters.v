// SPDX-License-Identifier: GPL-3.0-or-later
module cloudprovider

import sync.arc

pub const provider_id = 'zed.dev'
pub const provider_name = 'Zed'
pub const models_refresh_debounce_ms = u64(300000)

pub enum StatusKind {
	signed_out
	authenticating
	connecting
	authenticated
	reauthenticated
	connected
	connection_lost
	connection_error
	upgrade_required
	authentication_error
	reauthenticating
	reconnecting
	reconnection_error
}

pub struct Status implements Copy {
pub:
	kind                  StatusKind
	peer_owner_id         u32
	peer_id               u32
	connection_owner_id   u32
	connection_id         u32
	reconnect_seconds     i64
	reconnect_nanoseconds u32
}

pub fn (s Status) is_signed_out() bool { return s.kind in [.signed_out, .upgrade_required] }

pub fn (s Status) is_signing_in() bool {
	return s.kind in [.authenticating, .reauthenticating, .connecting, .reconnecting]
}

pub enum Plan {
	zed_free
	zed_pro
	zed_pro_trial
	zed_student
	zed_business
	zed_vip
}

pub struct UserSnapshot implements IClone {
pub:
	current_user      bool
	organization_id   ?string
	provider_enabled  ?bool
	plan              ?Plan
	trial_started     bool
	account_too_young bool
}

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut lease NativeLease) drop() {
	if !lease.released {
		lease.released = true
		lease.release(lease.id)
	}
}

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[NativeLease]
}

pub fn handle(id u64, release fn (u64)) Handle {
	return Handle{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (h &Handle) id() u64 { return h.owner.get().id }

pub fn (h &Handle) clone() Handle { return Handle{ owner: h.owner.clone() } }

pub fn (mut h Handle) drop() { h.owner.drop() }

pub fn (h &Handle) strong_count() int { return h.owner.strong_count() }

pub struct Model implements IClone {
pub:
	id string
}

pub struct Request implements Owned {
pub:
	messages []string
}

pub enum RequestKind {
	stream_completion
	count_input_tokens
	compact
}

pub struct NativeFuture implements Owned {
pub:
	lease NativeLease
	kind  RequestKind
}

pub enum SubscriptionKind {
	provider
	user_store
	settings
	llm_token
}

pub enum UserEvent {
	private_user_info_updated
	other
}

pub enum WaitKind {
	client_status
	current_user
	cloud_reconnect
	sign_in
	timer
}

pub enum TaskState {
	pending
	complete
}

pub interface Runtime {
mut:
	client_status(client &Handle) Status
	status_debug(status Status) string
	user_snapshot(user_store &Handle) UserSnapshot
	retention_consent() bool
	global_llm_token() Handle
	app_version() string
	create_cloud_provider(token_provider arc.Arc[ClientTokenProvider], client &Handle, version string) Handle
	cached_llm_token(client &Handle, token &Handle, organization string) NativeLease
	refresh_llm_token(client &Handle, token &Handle, organization string) NativeLease
	poll_token(task &NativeLease) !TokenPoll
	detach_sign_in(task SignInTask)
	watch(handle &Handle, kind WaitKind) NativeLease
	watch_status(watch &NativeLease) Status
	watch_current_user(watch &NativeLease) bool
	subscribe(handle &Handle, kind SubscriptionKind) NativeLease
	settings_subscription() NativeLease
	llm_token_subscription() NativeLease
	register_wait(watches &[]u64)
	start_sign_in(client &Handle, connect bool) NativeLease
	poll_sign_in(task &NativeLease) !bool
	timer(delay_ms u64) NativeLease
	timer_ready(timer &NativeLease) bool
	random_below(exclusive u64) u64
	refresh_models(provider &Handle) NativeLease
	detach_and_log(task NativeLease)
	clear_models(provider &Handle)
	notify()
	default_model(provider &Handle) ?Model
	default_fast_model(provider &Handle) ?Model
	recommended_models(provider &Handle) []Model
	models(provider &Handle) []Model
	request(provider &Handle, model &Model, request Request, kind RequestKind) NativeFuture
	open_account_url()
	open_start_trial_url()
	open_upgrade_url()
}

// GPUI Entity owns one actual shared state allocation. The borrow guard is the
// dynamic exclusive check normally provided by GPUI's single UI-thread update.
pub struct StateCell {
mut:
	value    State
	borrowed bool
}

pub struct StateHandle implements Owned, IClone, Drop {
	owner arc.Arc[StateCell]
}

pub struct WeakState implements Owned, Drop {
	owner arc.Weak[StateCell]
}

pub struct StateGuard implements Owned, Drop {
mut:
	owner    arc.Arc[StateCell]
	released bool
}

pub fn state_handle(state State) StateHandle {
	owner := arc.new(StateCell{ value: state })
	mut cell := unsafe { &StateCell(owner.get()) }
	cell.value.self_weak << WeakState{ owner: owner.downgrade() }
	return StateHandle{ owner: owner }
}

pub fn (h &StateHandle) clone() StateHandle { return StateHandle{ owner: h.owner.clone() } }

pub fn (h &StateHandle) downgrade() WeakState { return WeakState{ owner: h.owner.downgrade() } }

pub fn (h &WeakState) clone() WeakState { return WeakState{ owner: h.owner.clone() } }

pub fn (h &WeakState) upgrade() ?StateHandle {
	owner := h.owner.upgrade() or { return none }
	return StateHandle{ owner: owner }
}

pub fn (mut h StateHandle) drop() { h.owner.drop() }

pub fn (mut h WeakState) drop() { h.owner.drop() }

pub fn (h &StateHandle) borrow() StateGuard {
	mut cell := unsafe { &StateCell(h.owner.get()) }
	assert !cell.borrowed, 'cloud provider state already borrowed'
	cell.borrowed = true
	return StateGuard{ owner: h.owner.clone() }
}

pub fn (mut guard StateGuard) drop() {
	if guard.released { return }
	guard.released = true
	mut cell := unsafe { &StateCell(guard.owner.get()) }
	cell.borrowed = false
	guard.owner.drop()
}

pub fn (mut guard StateGuard) state() &State { return unsafe { &State(&guard.owner.get().value) } }

pub fn (guard &'a StateGuard) read['a]() &'a State { return &guard.owner.get().value }

pub struct ClientTokenProvider implements Owned {
pub:
	client        Handle
	llm_api_token Handle
	user_store    Handle
}

pub fn (p &ClientTokenProvider) auth_context(mut runtime Runtime) ?string {
	snapshot := runtime.user_snapshot(&p.user_store)
	return if org := snapshot.organization_id { ?string(org.clone()) } else { none }
}

pub fn (p &ClientTokenProvider) cached_token(organization ?string) TokenTask {
	return TokenTask{ client: p.client.clone(), token: p.llm_api_token.clone(), organization: organization }
}

pub fn (p &ClientTokenProvider) refresh_token(organization ?string) TokenTask {
	return TokenTask{ client: p.client.clone(), token: p.llm_api_token.clone(), organization: organization, refresh: true }
}

pub struct TokenPoll {
pub:
	state TaskState
	value string
}

pub struct TokenTask implements Owned {
	client       Handle
	token        Handle
	organization ?string
	refresh      bool
mut:
	requests []NativeLease
}

pub fn (mut task TokenTask) poll(mut runtime Runtime) !TokenPoll {
	if task.requests.len == 0 {
		organization := task.organization or { return error('NotSignedIn') }
		if task.refresh {
			task.requests << runtime.refresh_llm_token(&task.client, &task.token, organization.clone())
		} else {
			task.requests << runtime.cached_llm_token(&task.client, &task.token, organization.clone())
		}
	}
	result := runtime.poll_token(&task.requests[0])!
	if result.state == .pending { runtime.register_wait(&[task.requests[0].id]) }
	return result
}

pub fn (p &ClientTokenProvider) has_data_retention_consent(mut runtime Runtime) bool {
	return runtime.retention_consent()
}
