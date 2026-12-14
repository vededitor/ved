// vtest vflags: -ownership -gc none
module cloudprovider

import sync.arc

fn no_release(_ u64) {}

fn count_release(id u64) {
	unsafe {
		mut n := &int(voidptr(id))
		*n += 1
	}
}

struct FakeRuntime {
mut:
	status           Status       = Status{ kind: .connected }
	user             UserSnapshot = UserSnapshot{ current_user: true }
	notifications    int
	refreshes        int
	clears           int
	sign_ins         int
	detached_signins []SignInTask
	delays           []u64
	waits            []int
	timer_fired      bool
	sign_in_ready    bool
	jitter           u64  = 1234
	releases         &int = unsafe { nil }
	retained_tokens  []arc.Arc[ClientTokenProvider]
	token_calls      []string
	requests         []RequestKind
	urls             []string
	consent          bool
	token_ready      bool
}

fn (r &FakeRuntime) lease() NativeLease {
	if !isnil(r.releases) {
		return NativeLease{ id: u64(voidptr(r.releases)), release: count_release }
	}
	return NativeLease{ id: 1, release: no_release }
}

fn (mut r FakeRuntime) client_status(_ &Handle) Status { return r.status }

fn (mut r FakeRuntime) status_debug(status Status) string { return status.kind.str() }

fn (mut r FakeRuntime) user_snapshot(_ &Handle) UserSnapshot { return r.user.clone() }

fn (mut r FakeRuntime) retention_consent() bool { return r.consent }

fn (mut r FakeRuntime) global_llm_token() Handle { return handle(3, no_release) }

fn (mut r FakeRuntime) app_version() string { return '0.0.test' }

fn (mut r FakeRuntime) create_cloud_provider(token arc.Arc[ClientTokenProvider], _ &Handle, version string) Handle {
	assert version == '0.0.test'
	r.retained_tokens << token
	return handle(4, no_release)
}

fn (mut r FakeRuntime) cached_llm_token(_ &Handle, _ &Handle, organization string) NativeLease {
	r.token_calls << 'cached:${organization}'
	return r.lease()
}

fn (mut r FakeRuntime) refresh_llm_token(_ &Handle, _ &Handle, organization string) NativeLease {
	r.token_calls << 'refresh:${organization}'
	return r.lease()
}

fn (mut r FakeRuntime) poll_token(_ &NativeLease) !TokenPoll {
	return TokenPoll{ state: if r.token_ready { .complete } else { .pending }, value: if r.token_ready {
		'token'
	} else {
		''
	} }
}

fn (mut r FakeRuntime) watch(_ &Handle, _ WaitKind) NativeLease { return r.lease() }

fn (mut r FakeRuntime) watch_status(_ &NativeLease) Status { return r.status }

fn (mut r FakeRuntime) watch_current_user(_ &NativeLease) bool { return r.user.current_user }

fn (mut r FakeRuntime) subscribe(_ &Handle, _ SubscriptionKind) NativeLease { return r.lease() }

fn (mut r FakeRuntime) settings_subscription() NativeLease { return r.lease() }

fn (mut r FakeRuntime) llm_token_subscription() NativeLease { return r.lease() }

fn (mut r FakeRuntime) register_wait(watches &[]u64) { r.waits << watches.len }

fn (mut r FakeRuntime) start_sign_in(_ &Handle, connect bool) NativeLease {
	assert connect
	r.sign_ins++
	return r.lease()
}

fn (mut r FakeRuntime) poll_sign_in(_ &NativeLease) !bool { return r.sign_in_ready }

fn (mut r FakeRuntime) detach_sign_in(task SignInTask) { r.detached_signins << task }

fn (mut r FakeRuntime) timer(delay u64) NativeLease {
	r.delays << delay
	return r.lease()
}

fn (mut r FakeRuntime) timer_ready(_ &NativeLease) bool { return r.timer_fired }

fn (mut r FakeRuntime) random_below(limit u64) u64 {
	assert limit == 300000
	return r.jitter
}

fn (mut r FakeRuntime) refresh_models(_ &Handle) NativeLease {
	r.refreshes++
	return r.lease()
}

fn (mut r FakeRuntime) detach_and_log(task NativeLease) {
	assert task.id != 0
}

fn (mut r FakeRuntime) clear_models(_ &Handle) { r.clears++ }

fn (mut r FakeRuntime) notify() { r.notifications++ }

fn (mut r FakeRuntime) default_model(_ &Handle) ?Model { return Model{ id: 'default' } }

fn (mut r FakeRuntime) default_fast_model(_ &Handle) ?Model { return Model{ id: 'fast' } }

fn (mut r FakeRuntime) recommended_models(_ &Handle) []Model { return [Model{ id: 'recommended' }] }

fn (mut r FakeRuntime) models(_ &Handle) []Model { return [Model{ id: 'all' }] }

fn (mut r FakeRuntime) request(_ &Handle, model &Model, request Request, kind RequestKind) NativeFuture {
	assert model.id == 'model'
	assert request.messages == ['message']
	r.requests << kind
	return NativeFuture{ lease: r.lease(), kind: kind }
}

fn (mut r FakeRuntime) open_account_url() { r.urls << 'account' }

fn (mut r FakeRuntime) open_start_trial_url() { r.urls << 'trial' }

fn (mut r FakeRuntime) open_upgrade_url() { r.urls << 'upgrade' }

fn make_provider(mut runtime Runtime) CloudLanguageModelProvider {
	return new_provider(handle(2, no_release), handle(1, no_release), mut runtime)
}

fn test_token_tasks_own_captures_and_missing_org() {
	mut runtime := FakeRuntime{ token_ready: true, consent: true, user: UserSnapshot{ organization_id: 'org' } }
	token := ClientTokenProvider{ client: handle(1, no_release), llm_api_token: handle(3, no_release), user_store: handle(2, no_release) }
	assert token.auth_context(mut runtime) or { panic('organization') } == 'org'
	assert token.has_data_retention_consent(mut runtime)
	mut missing := token.cached_token(none)
	missing.poll(mut runtime) or { assert err.msg() == 'NotSignedIn' }
	assert runtime.token_calls.len == 0
	mut cached := token.cached_token('org')
	mut refresh := token.refresh_token('org')
	assert token.client.strong_count() == 4
	assert (cached.poll(mut runtime) or { panic(err) }).value == 'token'
	assert (refresh.poll(mut runtime) or { panic(err) }).value == 'token'
	assert runtime.token_calls == ['cached:org', 'refresh:org']
}

fn test_authenticate_waits_for_signin_then_user_or_fails() {
	mut runtime := FakeRuntime{ status: Status{ kind: .authenticating }, user: UserSnapshot{} }
	p := make_provider(mut runtime)
	mut auth := p.authenticate(mut runtime)
	assert (auth.poll(mut runtime) or { panic(err) }) == .pending
	assert runtime.waits.last() == 1
	runtime.status = Status{ kind: .authenticated }
	assert (auth.poll(mut runtime) or { panic(err) }) == .pending
	assert runtime.waits.last() == 2
	runtime.user = UserSnapshot{ current_user: true }
	assert (auth.poll(mut runtime) or { panic(err) }) == .complete
	mut failed_runtime := FakeRuntime{ status: Status{ kind: .reauthenticating }, user: UserSnapshot{} }
	p2 := make_provider(mut failed_runtime)
	mut failure := p2.authenticate(mut failed_runtime)
	failed_runtime.status = Status{ kind: .signed_out }
	failure.poll(mut failed_runtime) or { assert err.msg().contains('sign-in did not complete') }
	assert failed_runtime.sign_ins == 0
}

fn test_authenticate_ready_does_not_start_signin() {
	mut runtime := FakeRuntime{ status: Status{ kind: .signed_out }, user: UserSnapshot{} }
	p := make_provider(mut runtime)
	mut task := p.authenticate(mut runtime)
	assert (task.poll(mut runtime) or { panic(err) }) == .complete
	assert runtime.sign_ins == 0
}

fn test_signin_waits_for_user_and_notifies_once() {
	mut runtime := FakeRuntime{ status: Status{ kind: .signed_out }, user: UserSnapshot{} }
	p := make_provider(mut runtime)
	mut task := make_signin(&p, mut runtime)
	assert runtime.sign_ins == 1
	assert (task.poll(mut runtime) or { panic(err) }) == .pending
	runtime.sign_in_ready = true
	assert (task.poll(mut runtime) or { panic(err) }) == .pending
	runtime.user = UserSnapshot{ current_user: true }
	assert (task.poll(mut runtime) or { panic(err) }) == .complete
	assert (task.poll(mut runtime) or { panic(err) }) == .complete
	assert runtime.notifications == 1
}

fn make_signin(p &CloudLanguageModelProvider, mut runtime Runtime) SignInTask {
	mut guard := p.state.borrow()
	defer { guard.drop() }
	return guard.state().sign_in(mut runtime)
}

fn test_status_change_and_observers() {
	mut runtime := FakeRuntime{}
	p := make_provider(mut runtime)
	assert p.on_client_status(Status{ kind: .connected }, mut runtime)
	assert runtime.notifications == 0
	assert p.on_client_status(Status{ kind: .signed_out }, mut runtime)
	assert runtime.clears == 1
	assert runtime.notifications == 2
	mut guard := p.state.borrow()
	defer { guard.drop() }
	mut s := guard.state()
	runtime.status = Status{ kind: .signed_out }
	s.on_user_event(.private_user_info_updated, mut runtime)
	assert runtime.refreshes == 0
	runtime.status = Status{ kind: .connected }
	s.on_user_event(.other, mut runtime)
	s.on_user_event(.private_user_info_updated, mut runtime)
	s.on_token_refresh(mut runtime)
	s.on_settings_changed(mut runtime)
	s.on_provider_changed(mut runtime)
	assert runtime.refreshes == 2
	assert runtime.notifications == 4
}

fn test_debounce_replacement_and_timer_cancellation() {
	mut released := 0
	mut runtime := FakeRuntime{ releases: &released }
	p := make_provider(mut runtime)
	mut guard := p.state.borrow()
	defer { guard.drop() }
	mut s := guard.state()
	s.on_reconnect(0, mut runtime)
	assert runtime.delays.len == 0
	s.on_reconnect(1, mut runtime)
	assert runtime.delays == [u64(301234)]
	before := released
	s.on_reconnect(2, mut runtime)
	assert released == before + 1
	assert s.poll_refresh(mut runtime) == .pending
	runtime.timer_fired = true
	assert s.poll_refresh(mut runtime) == .complete
	assert runtime.refreshes == 1
	assert s.poll_refresh(mut runtime) == .complete
	assert runtime.refreshes == 1
}

fn test_models_requests_and_settings_live_state() {
	mut runtime := FakeRuntime{ user: UserSnapshot{ current_user: true, plan: .zed_pro } }
	p := make_provider(mut runtime)
	assert p.id() == 'zed.dev'
	assert p.name() == 'Zed'
	assert (p.default_model(mut runtime) or { panic('model') }).id == 'default'
	assert (p.default_fast_model(mut runtime) or { panic('model') }).id == 'fast'
	assert p.recommended_models(mut runtime)[0].id == 'recommended'
	assert p.provided_models(mut runtime)[0].id == 'all'
	assert p.is_authenticated(mut runtime)
	model := Model{ id: 'model' }
	stream := p.stream_completion(&model, Request{ messages: ['message'] }, mut runtime)
	count := p.count_input_tokens(&model, Request{ messages: ['message'] }, mut runtime)
	compact := p.compact(&model, Request{ messages: ['message'] }, mut runtime)
	assert stream.kind == .stream_completion && count.kind == .count_input_tokens && compact.kind == .compact
	settings := p.settings_view(mut runtime) or { panic('settings') }
	assert settings.title or { panic('title') } == 'Subscribed to Pro'
	view := settings.create_view()
	runtime.user = UserSnapshot{ current_user: true, plan: .zed_business, provider_enabled: false, trial_started: true }
	config := view.render(mut runtime)
	assert !config.is_zed_model_provider_enabled
	assert config.compact
	assert !config.eligible_for_trial
	assert p.fast_mode_confirmation() != none
}

fn configuration(plan ?Plan, connected bool, eligible bool, young bool, compact bool) ZedAiConfiguration {
	return ZedAiConfiguration{ plan: plan, is_connected: connected, eligible_for_trial: eligible, account_too_young: young, compact: compact, sign_in_callback: arc.new(SignInCallback{}) }
}

fn test_configuration_buttons_and_all_preview_examples() {
	for plan in [Plan.zed_pro, .zed_student, .zed_business, .zed_vip] {
		node := configuration(plan, true, false, false, false).render()
		assert node.children[1].text == 'Manage Subscription'
		assert node.children[1].style.full_width
	}
	trial := configuration(Plan.zed_free, true, true, false, true).render()
	assert trial.children[0].text == 'Start Free Trial'
	assert trial.children[0].style.medium_button
	none_plan := configuration(none, true, false, false, false).render()
	assert none_plan.children[1].text == 'Start Free Trial'
	upgrade := configuration(Plan.zed_pro_trial, true, false, false, false).render()
	assert upgrade.children[1].text == 'Upgrade to Pro'
	young := configuration(Plan.zed_business, true, false, true, true).render()
	assert young.children[0].kind == .young_account_banner
	assert young.style.full_width
	signedout := configuration(none, false, false, false, true).render()
	assert signedout.children.len == 1
	assert signedout.children[0].action.kind == .sign_in
	mut runtime := FakeRuntime{}
	upgrade.children[1].action.invoke(mut runtime)
	assert runtime.urls == ['upgrade']
	assert configuration_preview().children.len == 9
	assert zed_ai_description(true, Plan.zed_business, false, false).contains('disabled')
}

fn weak_after_owner(mut runtime Runtime) WeakState {
	p := make_provider(mut runtime)
	return p.state.downgrade()
}

fn test_actual_weak_state_expires() {
	mut runtime := FakeRuntime{}
	weak := weak_after_owner(mut runtime)
	assert weak.upgrade() == none
}

fn signin_after_provider_drop(mut runtime Runtime) SignInTask {
	p := make_provider(mut runtime)
	return make_signin(&p, mut runtime)
}

fn test_signin_reports_released_state_after_await() {
	mut runtime := FakeRuntime{ status: Status{ kind: .signed_out }, user: UserSnapshot{}, sign_in_ready: false }
	mut task := signin_after_provider_drop(mut runtime)
	assert (task.poll(mut runtime) or { panic(err) }) == .pending
	runtime.sign_in_ready = true
	runtime.user = UserSnapshot{ current_user: true }
	task.poll(mut runtime) or { assert err.msg() == 'entity has been released' }
	assert runtime.notifications == 0
}

fn test_connected_payload_changes_notify() {
	mut runtime := FakeRuntime{ status: Status{ kind: .connected, peer_owner_id: 1, peer_id: 2, connection_owner_id: 3, connection_id: 4 } }
	p := make_provider(mut runtime)
	assert p.on_client_status(runtime.status, mut runtime)
	assert runtime.notifications == 0
	assert p.on_client_status(Status{ kind: .connected, peer_owner_id: 1, peer_id: 2, connection_owner_id: 3, connection_id: 5 }, mut runtime)
	assert runtime.notifications == 1
	assert runtime.clears == 0
}
