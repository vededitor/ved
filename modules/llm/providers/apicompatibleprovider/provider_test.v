module apicompatibleprovider

import modules.llm.apikeystate
import sync.arc

struct FakeRuntime {
mut:
	settings Settings
	env ?string
	observations []SettingsObserver[Settings]
	states []ProviderState[Settings]
	tasks []apikeystate.StoreTask
	notifications int
	removed []string
	logs []string
}
fn (mut runtime FakeRuntime) resolve_settings(id &string) ?Settings { return runtime.settings.clone() }
fn (mut runtime FakeRuntime) environment(name &string) ?string { return runtime.env }
fn (mut runtime FakeRuntime) observe_settings(observer SettingsObserver[Settings]) { runtime.observations << observer }
fn (mut runtime FakeRuntime) observe_state(state ProviderState[Settings]) { runtime.states << state }
fn (mut runtime FakeRuntime) notify() { runtime.notifications++ }
fn (mut runtime FakeRuntime) detach_store(task apikeystate.StoreTask) { runtime.tasks << task }
fn (mut runtime FakeRuntime) remove_from_settings(id &string) { runtime.removed << id.clone() }
fn (mut runtime FakeRuntime) authentication_result(keys &apikeystate.ApiKeyState) ! {
	if keys.has_key() { return }
	return apikeystate.AuthenticateError{credentials_not_found: true, message: 'Credentials not found'}
}
fn (mut runtime FakeRuntime) log_error(message string) { runtime.logs << message }
fn credentials() arc.Arc[apikeystate.CredentialsProvider] {
	return arc.new(apikeystate.CredentialsProvider{id: 1, lease: apikeystate.NativeLease{id: 1, release: fn (_ u64) {}}})
}

fn test_environment_case_and_settings_updates() {
	for pair in [['openAI', 'OPEN_AI_API_KEY'], ['x-ai', 'X_AI_API_KEY'], ['provider2', 'PROVIDER_2_API_KEY']] {
		assert environment_name(&pair[0]) == pair[1]
	}
	mut runtime := FakeRuntime{settings: Settings{url: 'https://one'}}
	state := new_state[Settings](arc.new('provider'.to_owned()), credentials(), mut runtime)
	assert runtime.observations.len == 1
	assert !state.is_authenticated()
	state.update_settings(Settings{url: 'https://one'}, mut runtime)
	assert runtime.notifications == 0
	state.update_settings(Settings{url: 'https://two'}, mut runtime)
	assert state.settings().url == 'https://two'
	assert runtime.notifications == 1
}

fn test_editor_submission_and_removal_tree() {
	mut runtime := FakeRuntime{settings: Settings{url: ''}}
	state := new_state[Settings](arc.new('custom'.to_owned()), credentials(), mut runtime)
	mut view := new_configuration_view(state, 'OpenAI', 'API key', mut runtime)
	assert view.render().children[0].text == 'Loading credentials…'
	view.load_credentials_task.clear()
	assert view.should_render_editor()
	assert view.render().children[0].action == .confirm
	view.set_editor_text('   '.to_owned())
	view.save_api_key(mut runtime) or { panic(err) }
	assert runtime.tasks.len == 0
	view.set_editor_text('  secret  '.to_owned())
	view.save_api_key(mut runtime) or { panic(err) }
	assert runtime.tasks.len == 1 && view.editor_text == ''
	view.reset_api_key(mut runtime) or { panic(err) }
	assert runtime.tasks.len == 2
	view.remove_provider(mut runtime)
	assert runtime.removed == ['custom']
	mut openai := {'custom': Settings{url: 'a'}, 'keep': Settings{url: 'b'}}
	mut anthropic := {'custom': Settings{url: 'c'}}
	id := 'custom'
	remove_provider_entries(&id, mut openai, mut anthropic)
	assert 'custom' !in openai && 'custom' !in anthropic
	assert 'keep' in openai
}

fn test_environment_authentication_and_reset_tooltip() {
	mut runtime := FakeRuntime{settings: Settings{url: 'https://provider'}, env: 'secret'}
	state := new_state[Settings](arc.new('custom'.to_owned()), credentials(), mut runtime)
	mut view := new_configuration_view(state, 'Anthropic', 'key', mut runtime)
	view.load_credentials_task.clear()
	assert !view.should_render_editor()
	tree := view.render()
	assert tree.children[0].children[0].children[1].children[0].text == 'API key set in CUSTOM_API_KEY environment variable'
	reset := &tree.children[0].children[1].children[0]
	assert reset.action == .reset
	assert reset.style['tooltip'].contains('unset the CUSTOM_API_KEY')
	if _ := view.reset_api_key(mut runtime) { assert false }
}

struct CredentialHost {
mut:
	reads int
	writes int
	deletes int
	secret []u8
}
fn (mut host CredentialHost) install_gate(gate apikeystate.CredentialsReadGate) {}
fn (mut host CredentialHost) gate_disabled() bool { return false }
fn (mut host CredentialHost) subscribe_gate() !apikeystate.NativeLease { return error('unexpected gate subscription') }
fn (mut host CredentialHost) poll_gate(_ u64) !bool { return true }
fn (mut host CredentialHost) start_read(_ u64, url &string) !apikeystate.NativeLease {
	host.reads++
	return apikeystate.NativeLease{id: 10, release: fn (_ u64) {}}
}
fn (mut host CredentialHost) poll_read(_ u64) apikeystate.ReadPoll {
	return apikeystate.ReadPoll{state: .ready, present: host.secret.len > 0, secret: host.secret.clone()}
}
fn (mut host CredentialHost) start_write(_ u64, url &string, username &string, key &[]u8) !apikeystate.NativeLease {
	host.writes++
	host.secret = key.clone()
	return apikeystate.NativeLease{id: 11, release: fn (_ u64) {}}
}
fn (mut host CredentialHost) start_delete(_ u64, url &string) !apikeystate.NativeLease {
	host.deletes++
	host.secret.clear()
	return apikeystate.NativeLease{id: 12, release: fn (_ u64) {}}
}
fn (mut host CredentialHost) poll_mutation(_ u64) apikeystate.MutationPoll { return apikeystate.MutationPoll{state: .ready} }

fn test_loading_task_observation_and_detached_store_completion() {
	mut runtime := FakeRuntime{settings: Settings{url: 'https://one'}}
	state := new_state[Settings](arc.new('custom'.to_owned()), credentials(), mut runtime)
	mut view := new_configuration_view(state.clone(), 'OpenAI', 'key', mut runtime)
	mut host := CredentialHost{}
	view.poll_loading(mut host, mut runtime)
	assert view.load_credentials_task.len == 0 && host.reads == 1
	assert runtime.logs.len == 0
	assert view.should_render_editor()
	view.set_editor_text('  key  '.to_owned())
	view.dispatch(.confirm, mut runtime) or { panic(err) }
	mut task := runtime.tasks.pop()
	assert task.poll(mut host) or { panic(err) }
	assert host.secret.bytestr() == 'key'
	assert state.is_authenticated()
	runtime.settings = Settings{url: 'https://two'}
	observer := runtime.observations.pop()
	observer.changed(mut runtime)
	assert state.settings().url == 'https://two'
	assert !state.is_authenticated()
	view.dispatch(.remove, mut runtime) or { panic(err) }
	assert runtime.removed == ['custom']
}
