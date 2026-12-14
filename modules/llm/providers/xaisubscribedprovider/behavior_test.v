// vtest vflags: -ownership -gc none
module xaisubscribedprovider

import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire
import sync.arc
import modules.llm.providers.xaisubscribed as xai

fn release_native(_ u64) {}

struct Fixture {
mut:
	next_id u64 = 100
	works []xai.AuthWork
	stored xai.StoredCredentials
	hold_read bool
	events []string
	conversions []xai.RequestConversion
}

fn (mut host Fixture) native() arc.Arc[xai.Resource] {
	host.next_id++
	return xai.resource(host.next_id, release_native)
}

fn (host &Fixture) capabilities(_ xai.XaiModel) xai.ModelCapabilities {
	return xai.ModelCapabilities{max_token_count: 1000000, max_output_tokens: u64(32000), images: true, tools: true, parallel_tool_calls: true, reasoning_effort: true}
}
fn (host &Fixture) new_language_model(id string, name string, pid string, pname string, telemetry string, max_input u64) xai.LanguageModel {
	return xai.LanguageModel{id: id, name: name, provider_id: pid, provider_name: pname, telemetry_id: telemetry, max_input_tokens: max_input}
}
fn (mut host Fixture) now() xai.ClockReading { return xai.ClockReading{valid: true, milliseconds: 1000} }
fn (mut host Fixture) random_bytes(count int) []u8 { return []u8{len: count, init: u8(42)} }
fn (mut host Fixture) new_state_id() u64 { return 7 }
fn (mut host Fixture) notify(id u64) { assert id == 7; host.events << 'notify'.to_owned() }
fn (mut host Fixture) log(level xai.LogLevel, message string) { host.events << '${level}:${message}' }
fn (mut host Fixture) spawn_auth(work xai.AuthWork) arc.Arc[xai.Resource] {
	host.works << work
	return host.native()
}
fn (mut host Fixture) spawn_completion(_ xai.CompletionWork) arc.Arc[xai.Resource] { panic('unexpected completion scheduling after failed conversion') }
fn (mut host Fixture) read_credentials(_ &arc.Arc[xai.Resource], key &string) arc.Arc[xai.Resource] {
	assert *key == xai.credentials_key
	return host.native()
}
fn (mut host Fixture) poll_read_credentials(_ &arc.Arc[xai.Resource]) xai.Poll[xai.StoredCredentials] {
	if host.hold_read { return xai.Poll[xai.StoredCredentials]{} }
	return xai.ready(host.stored.clone())
}
fn (mut host Fixture) write_credentials(_ &arc.Arc[xai.Resource], _ &string, _ &string, _ []u8) arc.Arc[xai.Resource] { panic('unexpected credential write') }
fn (mut host Fixture) delete_credentials(_ &arc.Arc[xai.Resource], key &string) arc.Arc[xai.Resource] {
	assert *key == xai.credentials_key
	host.events << 'delete'.to_owned()
	return host.native()
}
fn (mut host Fixture) poll_unit(_ &arc.Arc[xai.Resource]) xai.Poll[xai.Unit] { return xai.ready(xai.Unit{}) }
fn (mut host Fixture) start_callback_server(_ xai.CallbackConfig) !xai.CallbackBinding { return error('fixture callback failure') }
fn (mut host Fixture) poll_callback(_ &arc.Arc[xai.Resource]) xai.CallbackPoll { panic('unexpected callback poll') }
fn (mut host Fixture) open_url(_ &string) { panic('unexpected browser launch') }
fn (mut host Fixture) start_http(_ &arc.Arc[xai.Resource], _ xai.HttpRequest) !arc.Arc[xai.Resource] { return error('unexpected HTTP request') }
fn (mut host Fixture) poll_http(_ &arc.Arc[xai.Resource]) xai.Poll[xai.HttpResponse] { panic('unexpected HTTP poll') }
fn (mut host Fixture) convert_openai(_ xai.LanguageModelRequest, conversion xai.RequestConversion) !wire.Request {
	host.conversions << conversion
	return core.LanguageModelCompletionError{kind: .serialize_request, provider: xai.provider_name}
}
fn (mut host Fixture) acquire_limiter(_ &arc.Arc[xai.Resource]) arc.Arc[xai.Resource] { panic('unexpected permit acquisition') }
fn (mut host Fixture) poll_permit(_ &arc.Arc[xai.Resource]) xai.Poll[xai.PermitGranted] { panic('unexpected permit poll') }
fn (mut host Fixture) start_openai_stream(_ &arc.Arc[xai.Resource], _ &string, _ &string, _ &string, _ wire.Request, _ map[string]string) arc.Arc[xai.Resource] { panic('unexpected stream') }
fn (mut host Fixture) poll_openai_stream(_ &arc.Arc[xai.Resource]) xai.StreamStartPoll { panic('unexpected stream poll') }
fn (mut host Fixture) background_executor() arc.Arc[xai.Resource] { panic('unexpected background executor') }
fn (mut host Fixture) map_chat_events(_ xai.CompletionStream) arc.Arc[xai.Resource] { panic('unexpected event mapper') }
fn (mut host Fixture) stream_in_background(_ arc.Arc[xai.Resource], _ arc.Arc[xai.Resource]) arc.Arc[xai.Resource] { panic('unexpected background stream') }
fn (mut host Fixture) poll_stream(_ &arc.Arc[xai.Resource]) xai.EventPoll { panic('unexpected stream event') }

fn (mut host Fixture) pump() {
	mut pending := []xai.AuthWork{}
	for host.works.len > 0 {
		mut work := host.works.pop()
		if work.poll(mut host) { work.drop() } else { pending << work }
	}
	for pending.len > 0 { host.works << pending.pop() }
}

fn (mut host Fixture) cancel() {
	for host.works.len > 0 {
		mut work := host.works.pop()
		work.drop()
	}
}

fn credentials(email string) xai.StoredCredentials {
	return xai.StoredCredentials{present: true, bytes: ('{"access_token":"access","refresh_token":"refresh","expires_at_ms":18446744073709551615,"email":' + email + '}').bytes()}
}

struct Services {
mut:
	keys []string
	detached []xai.SignOutTask
}

fn (mut services Services) new_limiters() arc.Arc[xai.Resource] { return xai.resource(90, release_native) }
fn (mut services Services) limiter_for_model(limiters &arc.Arc[xai.Resource], model_id &string) arc.Arc[xai.Resource] {
	assert limiters.get().id == 90
	services.keys << model_id.clone()
	return xai.resource(91, release_native)
}
fn (mut services Services) detach_and_log_error(task xai.SignOutTask) { services.detached << task }

fn provider_for(mut host Fixture, mut services Services) XAiSubscribedProvider {
	return new(xai.resource(1, release_native), xai.resource(2, release_native), mut host, mut services)
}

fn test_catalog_defaults_and_authentication_gating() {
	mut host := Fixture{stored: credentials('null')}
	mut services := Services{}
	provider := provider_for(mut host, mut services)
	assert provider.id() == 'x_ai_subscribed' && provider.name() == 'SuperGrok' && provider.icon() == 'AiXAi'
	assert provider.provided_models(&host).len == 0
	regular := provider.default_model(&host) or { panic('default missing') }
	fast := provider.default_fast_model(&host) or { panic('fast default missing') }
	assert regular.id == 'grok-4.7' && fast.id == 'grok-build-0.1'
	assert fast.max_input_tokens == 256000 && (fast.max_output_tokens or { u64(0) }) == 64000
	assert provider.recommended_models(&host)[0].id == regular.id
	host.pump()
	assert provider.is_authenticated()
	settings := provider.settings_view() or { panic('settings missing') }
	view := settings.create_view()
	assert view.render().configured_label == 'Signed in'
	models := provider.provided_models(&host)
	assert models.len == 4
	assert models[0].id == 'grok-4.7' && models[1].id == 'grok-4.6' && models[2].id == 'grok-4.5' && models[3].id == 'grok-build-0.1'
	assert (provider.config(&models[3]) or { panic(err) }) == .grok_build01
	assert provider.authentication_error_message() == 'Your SuperGrok session is invalid or has expired. Sign in again via Settings > AI > LLM Providers to continue.'
	assert provider.missing_credentials_error_message() == 'You are not signed in to SuperGrok. Sign in via Settings > AI > LLM Providers to continue.'
}

fn test_authenticate_waits_for_shared_initial_load() {
	mut host := Fixture{stored: credentials('null'), hold_read: true}
	mut services := Services{}
	provider := provider_for(mut host, mut services)
	mut first := provider.authenticate()
	mut second := provider.authenticate()
	assert first.poll().status == .pending && second.poll().status == .pending
	host.pump()
	assert first.poll().status == .pending
	host.hold_read = false
	host.pump()
	assert first.poll().status == .succeeded && second.poll().status == .succeeded
	mut immediate := provider.authenticate()
	assert immediate.poll().status == .succeeded
}

fn test_authentication_missing_cancelled_and_dropped_state() {
	mut host := Fixture{}
	mut services := Services{}
	mut provider := provider_for(mut host, mut services)
	mut pending := provider.authenticate()
	host.pump()
	result := pending.poll()
	assert result.status == .failed && result.error_value.kind == .credentials_not_found
	mut missing := provider.authenticate()
	assert missing.poll().error_value.kind == .credentials_not_found
	provider.drop()
	mut cancelled_provider := provider_for(mut host, mut services)
	mut cancelled := cancelled_provider.authenticate()
	host.cancel()
	failure := cancelled.poll()
	assert failure.status == .failed && failure.error_value.kind == .other && failure.error_value.detail == 'task was cancelled'
	cancelled_provider.drop()
	mut gone_provider := provider_for(mut host, mut services)
	mut gone := gone_provider.authenticate()
	mut observable := gone_provider.observable_entity() or { panic('state missing') }
	weak := observable.downgrade()
	observable.drop()
	gone_provider.drop()
	assert weak.upgrade() == none
	host.pump()
	dropped := gone.poll()
	assert dropped.status == .failed && dropped.error_value.kind == .other
}

fn test_signed_out_views_sign_in_progress_and_error() {
	mut host := Fixture{}
	mut services := Services{}
	provider := provider_for(mut host, mut services)
	host.pump()
	settings := provider.settings_view() or { panic('settings missing') }
	assert (settings.title or { '' }) == 'Configure SuperGrok'
	assert (settings.description or { '' }) == subscription_description
	compact := settings.create_view()
	initial := compact.render()
	assert !initial.configured_card && initial.description == none && !initial.button.full_width
	assert initial.direction == 'vertical' && initial.gap == 2
	assert initial.button.label == 'Sign In' && initial.button.id == 'sign-in' && initial.button.style == 'Outlined' && initial.button.size == 'Medium'
	initial.button.click(mut host, mut services)
	progress := compact.render()
	assert progress.button.label == 'Signing in…' && progress.button.loading && progress.button.disabled
	assert host.works.len == 1
	progress.button.click(mut host, mut services)
	assert host.works.len == 1
	host.pump()
	failed := compact.render()
	assert !failed.button.loading && failed.errors.len == 1
	assert failed.errors[0].text == 'Sign-in failed. Please try again.'
	assert failed.errors[0].icon == 'XCircle' && failed.errors[0].icon_color == 'Error' && failed.errors[0].icon_size == 'Small' && failed.errors[0].text_color == 'Muted'
	full := configuration_view(provider.observable_entity() or { panic('state missing') }, false)
	full_element := full.render()
	assert (full_element.description or { '' }) == subscription_description && full_element.button.full_width
}

fn callback_scope() xai.StateWeak {
	mut host := Fixture{stored: credentials('"user@example.test"')}
	mut services := Services{}
	mut provider := provider_for(mut host, mut services)
	host.pump()
	mut settings := provider.settings_view() or { panic('settings missing') }
	assert settings.title == none && settings.description == none
	mut view := settings.create_view()
	mut observable := provider.observable_entity() or { panic('state missing') }
	weak := observable.downgrade()
	observable.drop()
	element := view.render()
	assert element.configured_card && element.configured_label == 'Signed in as user@example.test'
	assert element.button.id == 'x-ai-subscribed-sign-out' && element.button.label == 'Sign Out'
	view.drop()
	settings.drop()
	provider.drop()
	mut retained := weak.upgrade() or { panic('button did not retain its state') }
	retained.drop()
	element.button.click(mut host, mut services)
	assert services.detached.len == 1
	host.pump()
	assert services.detached[0].poll().state == .ready
	return weak
}

fn test_signed_in_card_and_owning_callbacks() {
	weak := callback_scope()
	assert weak.upgrade() == none
}

fn test_completion_validates_model_before_limiter_and_delegates_config() {
	mut host := Fixture{}
	mut services := Services{}
	provider := provider_for(mut host, mut services)
	host.pump()
	unknown := xai.LanguageModel{id: 'removed'.to_owned(), name: 'Removed Model'.to_owned(), provider_name: 'SuperGrok'.to_owned()}
	mut unavailable := provider.stream_completion(&unknown, xai.LanguageModelRequest{}, mut host, mut services)
	failed := unavailable.poll(mut host)
	assert failed.state == .failed && failed.error_value.kind == .model_unavailable
	assert failed.error_value.provider == 'SuperGrok' && failed.error_value.model_name == 'removed'
	assert services.keys.len == 0 && host.conversions.len == 0
	model := provider.default_fast_model(&host) or { panic('model missing') }
	mut completion := provider.stream_completion(&model, xai.LanguageModelRequest{}, mut host, mut services)
	assert services.keys == ['grok-build-0.1'] && host.conversions.len == 1
	assert host.conversions[0].model == 'grok-build-0.1' && (host.conversions[0].max_output_tokens or { u64(0) }) == 64000
	assert host.conversions[0].parallel_tools && host.conversions[0].reasoning_effort == none
	assert completion.poll(mut host).error_value.kind == .serialize_request
}
