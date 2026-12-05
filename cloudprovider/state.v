// SPDX-License-Identifier: GPL-3.0-or-later
module cloudprovider

import sync.arc

pub struct ZedDotDevSettings implements IClone {
pub:
	available_models []Model
}

pub struct State implements Owned {
mut:
	client                 Handle
	user_store             Handle
	observer_client        Handle
	reconnect_client       Handle
	status                 Status
	provider               Handle
	pending_models_refresh []NativeLease
	subscriptions          []NativeLease
	reconnect_watch        NativeLease
	self_weak              []WeakState
}

pub fn new_state(client Handle, user_store Handle, status Status, mut runtime Runtime) State {
	token_provider := arc.new(ClientTokenProvider{ client: client.clone(), llm_api_token: runtime.global_llm_token(), user_store: user_store.clone() })
	version := runtime.app_version()
	provider := runtime.create_cloud_provider(token_provider, &client, version)
	reconnect := runtime.watch(&client, .cloud_reconnect)
	subscriptions := [runtime.subscribe(&provider, .provider),
		runtime.subscribe(&user_store, .user_store), runtime.settings_subscription(),
		runtime.llm_token_subscription()]
	return State{ observer_client: client.clone(), reconnect_client: client.clone(), client: client, user_store: user_store, status: status, provider: provider, reconnect_watch: reconnect, subscriptions: subscriptions }
}

pub fn (s &State) is_signed_out(mut runtime Runtime) bool {
	return s.status.is_signed_out() || !runtime.user_snapshot(&s.user_store).current_user
}

pub fn (s &State) sign_in(mut runtime Runtime) SignInTask {
	current_user := runtime.watch(&s.user_store, .current_user)
	mut targets := []WeakState{}
	if s.self_weak.len > 0 { targets << s.self_weak[0].clone() }
	return SignInTask{ targets: targets, client: s.client.clone(), current_user_watch: current_user, sign_in: runtime.start_sign_in(&s.client, true) }
}

pub fn (mut s State) refresh_models(mut runtime Runtime) {
	runtime.detach_and_log(runtime.refresh_models(&s.provider))
}

pub fn (mut s State) schedule_debounced_models_refresh(mut runtime Runtime) {
	for s.pending_models_refresh.len > 0 {
		mut previous := s.pending_models_refresh.pop()
		previous.drop()
	}
	jitter := runtime.random_below(models_refresh_debounce_ms)
	assert jitter < models_refresh_debounce_ms
	s.pending_models_refresh << runtime.timer(models_refresh_debounce_ms + jitter)
}

pub fn (mut s State) on_reconnect(connection_id u64, mut runtime Runtime) {
	if connection_id == 0 { return }
	s.schedule_debounced_models_refresh(mut runtime)
}

pub fn (mut s State) on_user_event(event UserEvent, mut runtime Runtime) {
	if event == .private_user_info_updated {
		if runtime.client_status(&s.observer_client).is_signed_out() { return }
		s.refresh_models(mut runtime)
	}
}

pub fn (mut s State) on_token_refresh(mut runtime Runtime) { s.refresh_models(mut runtime) }

pub fn (s &State) on_settings_changed(mut runtime Runtime) { runtime.notify() }

pub fn (s &State) on_provider_changed(mut runtime Runtime) { runtime.notify() }

pub fn (mut s State) poll_refresh(mut runtime Runtime) TaskState {
	if s.pending_models_refresh.len == 0 { return .complete }
	if !runtime.timer_ready(&s.pending_models_refresh[0]) {
		runtime.register_wait(&[s.pending_models_refresh[0].id])
		return .pending
	}
	for s.pending_models_refresh.len > 0 {
		mut timer := s.pending_models_refresh.pop()
		timer.drop()
	}
	s.refresh_models(mut runtime)
	return .complete
}

pub struct SignInTask implements Owned {
	targets            []WeakState
	client             Handle
	current_user_watch NativeLease
	sign_in            NativeLease
mut:
	sign_in_done bool
	complete     bool
}

pub fn (mut task SignInTask) poll(mut runtime Runtime) !TaskState {
	if task.complete { return .complete }
	if !task.sign_in_done {
		if !runtime.poll_sign_in(&task.sign_in)! {
			runtime.register_wait(&[task.sign_in.id])
			return .pending
		}
		task.sign_in_done = true
	}
	if !runtime.watch_current_user(&task.current_user_watch) {
		runtime.register_wait(&[task.current_user_watch.id])
		return .pending
	}
	if task.targets.len == 0 { return error('entity has been released') }
	mut target := task.targets[0].upgrade() or { return error('entity has been released') }
	defer { target.drop() }
	task.complete = true
	runtime.notify()
	return .complete
}

pub struct AuthenticateTask implements Owned {
	watches []NativeLease
mut:
	complete        bool
	signing_in_done bool
}

pub fn (mut task AuthenticateTask) poll(mut runtime Runtime) !TaskState {
	if task.complete { return .complete }
	current_status := runtime.watch_status(&task.watches[0])
	if !task.signing_in_done && current_status.is_signing_in() {
		runtime.register_wait(&[task.watches[0].id])
		return .pending
	}
	task.signing_in_done = true
	if runtime.watch_current_user(&task.watches[1]) {
		task.complete = true
		return .complete
	}
	if current_status.kind !in [.authenticated, .reauthenticated, .connected] {
		return error('sign-in did not complete: ${runtime.status_debug(current_status)}')
	}
	// User-change is registered first, matching select_biased! in the source.
	runtime.register_wait(&[task.watches[1].id, task.watches[0].id])
	return .pending
}

pub struct CloudLanguageModelProvider implements Owned {
pub:
	state StateHandle
mut:
	status_watch  NativeLease
	status_target WeakState
}

pub fn new_provider(user_store Handle, client Handle, mut runtime Runtime) CloudLanguageModelProvider {
	status_watch := runtime.watch(&client, .client_status)
	status := runtime.client_status(&client)
	state := state_handle(new_state(client, user_store, status, mut runtime))
	target := state.downgrade()
	return CloudLanguageModelProvider{ state: state, status_watch: status_watch, status_target: target }
}

pub fn (p &CloudLanguageModelProvider) observable_entity() ?StateHandle { return p.state.clone() }

pub fn (p &CloudLanguageModelProvider) on_client_status(status Status, mut runtime Runtime) bool {
	mut target := p.status_target.upgrade() or { return false }
	defer { target.drop() }
	mut guard := target.borrow()
	defer { guard.drop() }
	mut s := guard.state()
	if s.status != status {
		s.status = status
		if status.is_signed_out() {
			runtime.clear_models(&s.provider)
			runtime.notify()
		}
		runtime.notify()
	}
	return true
}

pub fn (p &CloudLanguageModelProvider) id() string { return provider_id }

pub fn (p &CloudLanguageModelProvider) name() string { return provider_name }

pub fn (p &CloudLanguageModelProvider) icon() string { return 'AiZed' }

pub fn (p &CloudLanguageModelProvider) default_model(mut runtime Runtime) ?Model {
	mut g := p.state.borrow()
	defer { g.drop() }
	s := g.state()
	return runtime.default_model(&s.provider)
}

pub fn (p &CloudLanguageModelProvider) default_fast_model(mut runtime Runtime) ?Model {
	mut g := p.state.borrow()
	defer { g.drop() }
	s := g.state()
	return runtime.default_fast_model(&s.provider)
}

pub fn (p &CloudLanguageModelProvider) recommended_models(mut runtime Runtime) []Model {
	mut g := p.state.borrow()
	defer { g.drop() }
	s := g.state()
	return runtime.recommended_models(&s.provider)
}

pub fn (p &CloudLanguageModelProvider) provided_models(mut runtime Runtime) []Model {
	mut g := p.state.borrow()
	defer { g.drop() }
	s := g.state()
	return runtime.models(&s.provider)
}

pub fn (p &CloudLanguageModelProvider) is_authenticated(mut runtime Runtime) bool {
	mut g := p.state.borrow()
	defer { g.drop() }
	s := g.state()
	return !s.is_signed_out(mut runtime)
}

pub fn (p &CloudLanguageModelProvider) authenticate(mut runtime Runtime) AuthenticateTask {
	if p.is_authenticated(mut runtime) { return AuthenticateTask{ complete: true } }
	mut g := p.state.borrow()
	defer { g.drop() }
	s := g.state()
	status_watch := runtime.watch(&s.client, .client_status)
	user_watch := runtime.watch(&s.user_store, .current_user)
	if !runtime.watch_status(&status_watch).is_signing_in() {
		return AuthenticateTask{ complete: true }
	}
	return AuthenticateTask{ watches: [status_watch, user_watch] }
}

pub fn (p &CloudLanguageModelProvider) authentication_error_message() string {
	return 'Failed to sign in with your Zed account (401).'
}

pub fn (p &CloudLanguageModelProvider) missing_credentials_error_message() string {
	return 'You are not signed in to your Zed account. Sign in to continue.'
}

pub struct FastModeConfirmation {
pub:
	title   string
	message string
}

pub fn (p &CloudLanguageModelProvider) fast_mode_confirmation() ?FastModeConfirmation {
	return FastModeConfirmation{ title: 'Enable Fast Mode for Zed?', message: "Fast mode routes requests through the upstream provider's fast mode or priority tier. The upstream provider's premium per-token pricing applies and is passed through to your Zed billing." }
}

pub fn (p &CloudLanguageModelProvider) stream_completion(model &Model, request Request, mut runtime Runtime) NativeFuture {
	mut g := p.state.borrow()
	defer { g.drop() }
	s := g.state()
	return runtime.request(&s.provider, model, request, .stream_completion)
}

pub fn (p &CloudLanguageModelProvider) count_input_tokens(model &Model, request Request, mut runtime Runtime) NativeFuture {
	mut g := p.state.borrow()
	defer { g.drop() }
	s := g.state()
	return runtime.request(&s.provider, model, request, .count_input_tokens)
}

pub fn (p &CloudLanguageModelProvider) compact(model &Model, request Request, mut runtime Runtime) NativeFuture {
	mut g := p.state.borrow()
	defer { g.drop() }
	s := g.state()
	return runtime.request(&s.provider, model, request, .compact)
}
