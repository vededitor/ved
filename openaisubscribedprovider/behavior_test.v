// vtest vflags: -ownership
module openaisubscribedprovider

import sync.arc

struct FakeRuntime { loads arc.Atomic[int] }
fn (host &FakeRuntime) initial_state() StateData { return StateData{load_pending: true} }
fn (host &FakeRuntime) load_initial() !StateData {
	host.loads.add(1)
	return StateData{authenticated: true, email: 'user@example.test', models: [Model{id: 'default', name: 'Default'}], default_id: 'default'}
}
fn (host &FakeRuntime) action(kind ActionKind) !StateData {
	return match kind {
		.sign_out { StateData{} }
		.sign_in { StateData{is_signing_in: true, is_sign_in_cancellable: true} }
		.cancel_sign_in { StateData{} }
	}
}
fn (host &FakeRuntime) stream_completion(model &Model, request Request, limiter_id &string) !Completion {
	assert model.id == *limiter_id
	return Completion{events: [request.text]}
}
fn (host &FakeRuntime) compact(model &Model, request Request, limiter_id &string) !Compaction {
	assert model.id == *limiter_id
	return Compaction{text: request.text}
}

fn test_authenticate_waits_for_shared_initial_load() {
	loads := arc.new_atomic(0)
	provider := new_provider(FakeRuntime{loads: loads.clone()})
	first := provider.authenticate()
	second := provider.authenticate()
	assert !provider.is_authenticated() && loads.load() == 0
	first.run() or { panic(err) }
	second.run() or { panic(err) }
	assert provider.is_authenticated() && loads.load() == 1
	assert provider.provided_models().len == 1
	assert provider.recommended_models().len == 1
	model := provider.default_model() or { panic('missing default') }
	assert model.id == 'default'
	completion := provider.stream_completion(&model, Request{text: 'hello'}).run() or { panic(err) }
	assert completion.events == ['hello']
	compact := provider.compact(&model, Request{text: 'short'}).run() or { panic(err) }
	assert compact.text == 'short'
}

fn pending_after_owner_drops() AuthenticationTask {
	provider := new_provider(FakeRuntime{loads: arc.new_atomic(0)})
	return provider.authenticate()
}
fn test_weak_authentication_owner_and_missing_credentials() {
	task := pending_after_owner_drops()
	if _ := task.run() { assert false }
	provider := new_provider(UnavailableRuntime{})
	if _ := provider.authenticate().run() { assert false }
	missing := Model{id: 'missing'}
	if _ := provider.stream_completion(&missing, Request{}).run() { assert false }
}

fn test_configuration_states_and_retained_callbacks() {
	provider := new_provider(FakeRuntime{loads: arc.new_atomic(0)})
	settings := provider.settings_view() or { panic('missing settings') }
	assert settings.title == ?string('Configure ChatGPT')
	unsigned := settings.view.render()
	assert unsigned.button_label == 'Sign In' && unsigned.description == none
	unsigned.action.run() or { panic(err) }
	signing := settings.view.render()
	assert signing.loading && signing.disabled && signing.show_cancel
	signing.cancel.run() or { panic(err) }
	assert !settings.view.render().loading
	provider.authenticate().run() or {}
	assert provider.fast_mode_confirmation() != none
	assert provider.authentication_error_message().contains('expired')
}

fn test_late_authentication_does_not_restore_signed_out_credentials() {
 provider := new_provider(FakeRuntime{loads: arc.new_atomic(0)})
 first := provider.authenticate()
 late := provider.authenticate()
 first.run() or { panic(err) }
 settings := provider.settings_view() or { panic('missing') }
 settings.view.render().action.run() or { panic(err) }
 assert !provider.is_authenticated()
 if _ := late.run() { assert false, 'initial credentials were restored after sign out' }
 assert !provider.is_authenticated()
}
