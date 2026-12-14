// vtest vflags: -ownership -gc none
module xaisubscribed

import encoding.base64
import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire
import sync.arc

__global released_resources int

fn release_resource(_ u64) { released_resources++ }

struct ScheduledAuth {
mut:
	token arc.Weak[Resource]
	work  AuthWork
}

struct ScheduledCompletion {
mut:
	token arc.Weak[Resource]
	work  CompletionWork
}

struct MappedStreamOwner implements Owned {
	id u64
mut:
	token arc.Weak[Resource]
	stream CompletionStream
}

struct BackgroundProducer implements Owned {
mut:
	receiver arc.Weak[Resource]
	mapped arc.Arc[Resource]
	executor arc.Arc[Resource]
}

struct BackgroundReceiver implements Copy {
mut:
	buffered int
	ended bool
}

enum OperationKind {
	read
	write
	delete
	http
	permit
	stream
}

struct Operation {
	kind  OperationKind
	bytes []u8
}

struct Fixture {
mut:
	next_id              u64 = 100
	auth                 []ScheduledAuth
	completions          []ScheduledCompletion
	operations           map[u64]Operation
	stored               StoredCredentials
	requests             []HttpRequest
	events               []string
	notifications        int
	time_ms              u64 = 1000000
	clock_before_epoch   bool
	hold_read            bool
	hold_http            bool
	hold_write           bool
	hold_permit          bool
	hold_stream          bool
	read_error           bool
	write_error          bool
	delete_error         bool
	http_start_error     bool
	http_error           bool
	callback_start_error bool
	callback_state       CallbackState = .ready
	mismatch_state       bool
	http_status          u16    = 200
	http_body            string = '{"access_token":"fresh_access","refresh_token":"fresh_refresh","expires_in":3600}'
	convert_error        bool
	stream_error         bool
	stream_weak          []arc.Weak[Resource]
	permit_weak          []arc.Weak[Resource]
	conversion           []RequestConversion
	mapped_streams       []MappedStreamOwner
	background_producers []BackgroundProducer
	background_receivers map[u64]BackgroundReceiver
	mapper_weak          []arc.Weak[Resource]
	receiver_weak        []arc.Weak[Resource]
	executor_weak        []arc.Weak[Resource]
	hold_events          bool
	raw_items            int
}

fn (mut fixture Fixture) native() arc.Arc[Resource] {
	fixture.next_id++
	return resource(fixture.next_id, release_resource)
}

fn (mut fixture Fixture) operation(kind OperationKind, bytes []u8) arc.Arc[Resource] {
	owner := fixture.native()
	fixture.operations[owner.get().id] = Operation{ kind: kind, bytes: bytes }
	return owner
}

fn (fixture &Fixture) capabilities(_ XaiModel) ModelCapabilities {
	return ModelCapabilities{ max_token_count: 1000000, images: true, tools: true, parallel_tool_calls: true, reasoning_effort: true }
}

fn (fixture &Fixture) new_language_model(id string, name string, pid string, pname string, telemetry string, max_input u64) LanguageModel {
	return LanguageModel{ id: id, name: name, provider_id: pid, provider_name: pname, telemetry_id: telemetry, max_input_tokens: max_input, native_defaults: fixture_json('{"native":true}') }
}

fn (mut fixture Fixture) now() ClockReading {
	return ClockReading{ valid: !fixture.clock_before_epoch, milliseconds: fixture.time_ms, error_value: failure('before epoch') }
}

fn (mut fixture Fixture) random_bytes(count int) []u8 { return []u8{len: count, init: u8(42)} }

fn (mut fixture Fixture) new_state_id() u64 { return 7 }

fn (mut fixture Fixture) notify(id u64) {
	assert id == 7
	fixture.notifications++
}

fn (mut fixture Fixture) log(level LogLevel, message string) {
	fixture.events << '${level}:${message}'
}

fn (mut fixture Fixture) spawn_auth(work AuthWork) arc.Arc[Resource] {
	token := fixture.native()
	fixture.auth << ScheduledAuth{ token: token.downgrade(), work: work }
	return token
}

fn (mut fixture Fixture) spawn_completion(work CompletionWork) arc.Arc[Resource] {
	token := fixture.native()
	fixture.completions << ScheduledCompletion{ token: token.downgrade(), work: work }
	return token
}

fn (mut fixture Fixture) read_credentials(_ &arc.Arc[Resource], key &string) arc.Arc[Resource] {
	assert *key == credentials_key
	fixture.events << 'read'
	return fixture.operation(.read, []u8{})
}

fn (mut fixture Fixture) poll_read_credentials(_ &arc.Arc[Resource]) Poll[StoredCredentials] {
	if fixture.hold_read { return Poll[StoredCredentials]{} }
	if fixture.read_error { return failed[StoredCredentials](failure('read failed')) }
	return ready(fixture.stored.clone())
}

fn (mut fixture Fixture) write_credentials(_ &arc.Arc[Resource], key &string, username &string, bytes []u8) arc.Arc[Resource] {
	assert *key == credentials_key && *username == 'Bearer'
	fixture.events << 'write'
	return fixture.operation(.write, bytes)
}

fn (mut fixture Fixture) delete_credentials(_ &arc.Arc[Resource], key &string) arc.Arc[Resource] {
	assert *key == credentials_key
	fixture.events << 'delete'
	return fixture.operation(.delete, []u8{})
}

fn (mut fixture Fixture) poll_unit(operation &arc.Arc[Resource]) Poll[Unit] {
	kind := fixture.operations[operation.get().id].kind
	if kind == .write {
		if fixture.hold_write { return Poll[Unit]{} }
		if fixture.write_error { return failed[Unit](failure('write failed')) }
		fixture.stored = StoredCredentials{ present: true, bytes: fixture.operations[operation.get().id].bytes.clone() }
	} else {
		assert kind == .delete
		if fixture.delete_error { return failed[Unit](failure('delete failed')) }
		fixture.stored = StoredCredentials{}
	}
	return ready(Unit{})
}

fn (mut fixture Fixture) start_callback_server(config CallbackConfig) !CallbackBinding {
	assert config.host == '127.0.0.1' && config.preferred_port == 56121 && !config.has_fallback && config.path == '/callback'
	if fixture.callback_start_error { return failure('bind failed') }
	fixture.events << 'callback'
	return CallbackBinding{ redirect_uri: 'http://127.0.0.1:56121/callback', receiver: fixture.native() }
}

fn (mut fixture Fixture) poll_callback(_ &arc.Arc[Resource]) CallbackPoll {
	return CallbackPoll{ state: fixture.callback_state, values: [Callback{ code: 'code +/&', state: if fixture.mismatch_state {
		'wrong'
	} else {
		'2a'.repeat(16)
	} }], error_value: failure('callback failed') }
}

fn (mut fixture Fixture) open_url(url &string) { fixture.events << 'open:${*url}' }

fn (mut fixture Fixture) start_http(_ &arc.Arc[Resource], request HttpRequest) !arc.Arc[Resource] {
	assert request.url == token_url && request.method == 'POST'
	assert request.headers['Content-Type'] == 'application/x-www-form-urlencoded'
	fixture.requests << request
	if fixture.http_start_error { return failure('HTTP build/send failed') }
	return fixture.operation(.http, []u8{})
}

fn (mut fixture Fixture) poll_http(_ &arc.Arc[Resource]) Poll[HttpResponse] {
	if fixture.hold_http { return Poll[HttpResponse]{} }
	if fixture.http_error { return failed[HttpResponse](failure('HTTP read failed')) }
	return ready(HttpResponse{ status: fixture.http_status, status_display: fixture.http_status.str(), body: fixture.http_body.clone() })
}

fn (mut fixture Fixture) convert_openai(_ LanguageModelRequest, conversion RequestConversion) !wire.Request {
	fixture.conversion << conversion
	if fixture.convert_error {
		return core.LanguageModelCompletionError{ kind: .serialize_request, provider: provider_name }
	}
	return wire.Request{ model: fixture.conversion.last().model.clone() }
}

fn (mut fixture Fixture) acquire_limiter(_ &arc.Arc[Resource]) arc.Arc[Resource] {
	fixture.events << 'acquire'
	return fixture.operation(.permit, []u8{})
}

fn (mut fixture Fixture) poll_permit(_ &arc.Arc[Resource]) Poll[PermitGranted] {
	if fixture.hold_permit { return Poll[PermitGranted]{} }
	permit := fixture.native()
	fixture.permit_weak << permit.downgrade()
	return ready(PermitGranted{ permits: [permit] })
}

fn (mut fixture Fixture) start_openai_stream(_ &arc.Arc[Resource], provider &string, url &string, token &string, request wire.Request, headers map[string]string) arc.Arc[Resource] {
	assert *provider == provider_name && *url == xai_api_url && token.len > 0 && headers.len == 0
	fixture.events << 'stream:${request.model}'
	return fixture.operation(.stream, []u8{})
}

fn (mut fixture Fixture) poll_openai_stream(_ &arc.Arc[Resource]) StreamStartPoll {
	if fixture.hold_stream { return StreamStartPoll{} }
	if fixture.stream_error {
		return StreamStartPoll{ state: .failed, error_value: core.LanguageModelCompletionError{ kind: .provider_rejection, provider: provider_name, status: 403, message: 'Forbidden', category: core.ProviderErrorCategory{ kind: .permission } } }
	}
	stream := fixture.native()
	fixture.stream_weak << stream.downgrade()
	return StreamStartPoll{ state: .ready, streams: [stream] }
}

fn (mut fixture Fixture) background_executor() arc.Arc[Resource] {
	fixture.events << 'executor'
	executor := fixture.native()
	fixture.executor_weak << executor.downgrade()
	return executor
}

fn (mut fixture Fixture) map_chat_events(stream CompletionStream) arc.Arc[Resource] {
	fixture.events << 'map'
	assert stream.native_stream().id > 0
	mapped := fixture.native()
	fixture.mapper_weak << mapped.downgrade()
	fixture.mapped_streams << MappedStreamOwner{
		id: mapped.get().id
		token: mapped.downgrade()
		stream: stream
	}
	return mapped
}

fn (mut fixture Fixture) stream_in_background(stream arc.Arc[Resource], executor arc.Arc[Resource]) arc.Arc[Resource] {
	assert executor.get().id > 0
	fixture.events << 'background'
	receiver := fixture.native()
	fixture.receiver_weak << receiver.downgrade()
	fixture.background_receivers[receiver.get().id] = BackgroundReceiver{}
	fixture.background_producers << BackgroundProducer{
		receiver: receiver.downgrade()
		mapped: stream
		executor: executor
	}
	return receiver
}

fn (mut fixture Fixture) poll_native_stream(id u64) EventPoll {
	if id in fixture.background_receivers {
		if fixture.background_receivers[id].buffered > 0 {
			fixture.background_receivers[id].buffered--
			return EventPoll{ state: .item, event: core.LanguageModelCompletionEvent{ kind: .text, text: 'mapped item' } }
		}
		return EventPoll{ state: if fixture.background_receivers[id].ended { .ended } else { .pending } }
	}
	if fixture.hold_events { return EventPoll{} }
	if fixture.raw_items > 0 {
		fixture.raw_items--
		return EventPoll{ state: .item, event: core.LanguageModelCompletionEvent{ kind: .text, text: 'raw item' } }
	}
	return EventPoll{ state: .ended }
}

fn (mut fixture Fixture) poll_stream(stream &arc.Arc[Resource]) EventPoll {
	return fixture.poll_native_stream(stream.get().id)
}

fn (fixture &Fixture) mapped_native_id(id u64) u64 {
	for index in 0 .. fixture.mapped_streams.len {
		if fixture.mapped_streams[index].id == id {
			return fixture.mapped_streams[index].stream.native_stream().id
		}
	}
	panic('mapped stream is not retained')
}

fn (mut fixture Fixture) step_background() {
	count := fixture.background_producers.len
	for _ in 0 .. count {
		mut producer := fixture.background_producers.pop_left()
		mut receiver := producer.receiver.upgrade() or { drop_owned(producer); continue }
		id := receiver.get().id
		native_id := fixture.mapped_native_id(producer.mapped.get().id)
		mut pending := false
		for {
			outcome := fixture.poll_native_stream(native_id)
			if outcome.state == .pending { pending = true; break }
			if outcome.state == .ended {
				fixture.background_receivers[id].ended = true
				break
			}
			assert outcome.state == .item
			fixture.background_receivers[id].buffered++
		}
		receiver.drop()
		if pending { fixture.background_producers << producer } else { drop_owned(producer) }
	}
	mappers := fixture.mapped_streams.len
	for _ in 0 .. mappers {
		mapped := fixture.mapped_streams.pop_left()
		if weak_alive(&mapped.token) { fixture.mapped_streams << mapped } else { drop_owned(mapped) }
	}
}

fn (mut fixture Fixture) step() {
	count := fixture.auth.len
	for _ in 0 .. count {
		mut scheduled := fixture.auth.pop_left()
		if mut token := scheduled.token.upgrade() {
			done := scheduled.work.poll(mut fixture)
			token.drop()
			if !done { fixture.auth << scheduled } else { drop_owned(scheduled) }
		} else {
			drop_owned(scheduled)
		}
	}
	completions := fixture.completions.len
	for _ in 0 .. completions {
		mut scheduled := fixture.completions.pop_left()
		if mut token := scheduled.token.upgrade() {
			done := scheduled.work.poll(mut fixture)
			token.drop()
			if !done { fixture.completions << scheduled } else { drop_owned(scheduled) }
		} else {
			drop_owned(scheduled)
		}
	}
	fixture.step_background()
}

fn (mut fixture Fixture) drain() {
	for _ in 0 .. 8 { fixture.step() }
}

fn fixture_state(mut fixture Fixture, credentials []Credentials) StateHandle {
	state := new_state(fixture.native(), fixture.native(), mut fixture)
	fixture.drain()
	mut cell := acquire(&state)
	clear_credentials(mut cell.value.credentials)
	for index in 0 .. credentials.len { cell.value.credentials << credentials[index].clone() }
	cell.release()
	return state
}

fn expired() Credentials {
	return Credentials{ access_token: 'old_access', refresh_token: 'old_refresh', email: some_text('old@example.com') }
}

fn fresh() Credentials {
	return Credentials{ access_token: 'fresh_access', refresh_token: 'fresh_refresh', expires_at_ms: 100000000, email: some_text('new@example.com') }
}

fn fresh_future(state &StateHandle) FreshCredentialsFuture {
	mut guard := state.read()
	http := guard.get().http_client()
	guard.drop()
	weak := state.downgrade()
	return get_fresh_credentials(&weak, &http)
}

fn authenticated(state &StateHandle) bool {
	mut guard := state.read()
	defer { guard.drop() }
	return guard.get().is_authenticated()
}

fn email_of(state &StateHandle) string {
	mut guard := state.read()
	defer { guard.drop() }
	email := guard.get().email() or { return '' }
	return email.clone()
}

fn access_of(state &StateHandle) string {
	mut cell := acquire(state)
	defer { cell.release() }
	return if cell.value.credentials.len > 0 {
		cell.value.credentials[0].access_token.clone()
	} else {
		''.to_owned()
	}
}

fn weak_alive(value &arc.Weak[Resource]) bool {
	if mut owner := value.upgrade() {
		owner.drop()
		return true
	}
	return false
}

fn test_pkce_rfc_vector_authorize_form_and_token_json() {
	verifier := 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'
	assert pkce_challenge(&verifier) == 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM'
	uri := 'http://127.0.0.1:56121/callback'
	oauth_state := 'state +/&~'
	url := build_authorize_request(&uri, &verifier, &oauth_state)!
	assert url.starts_with(authorize_url + '?client_id=' + client_id)
	assert url.contains('redirect_uri=http%3A%2F%2F127.0.0.1%3A56121%2Fcallback')
	assert url.contains('scope=openid+profile+email+offline_access+grok-cli%3Aaccess+api%3Aaccess')
	assert url.ends_with('state=state+%2B%2F%26%7E&nonce=state+%2B%2F%26%7E')
	original := fresh()
	bytes := credentials_to_bytes(&original)
	copy := credentials_from_bytes(&bytes)!
	assert copy.access_token == original.access_token && copy.email.value == 'new@example.com'
	valid_json := '{"access_token":"x","expires_in":3}'
	parsed := parse_token_response(&valid_json)!
	assert !parsed.refresh_token.present && !parsed.id_token.present && !parsed.email.present
	missing_json := '{"access_token":"x"}'
	parse_token_response(&missing_json) or {
		assert err.msg().contains('expires_in')
		return
	}
	assert false
}

fn test_jwt_email_strict_base64_and_body_truncation() {
	payload := base64.url_encode_str('{"email":"member@example.com"}')
	jwt := 'ignored.${payload}.ignored'
	assert extract_email_claim(&jwt) or { '' } == 'member@example.com'
	for bad in ['none', 'a.@@@.b', 'a.${payload}=.b', 'a.${base64.url_encode_str('{"email":42}')}.b',
		'a.A.b'] {
		assert extract_email_claim(&bad) == none
	}
	short := 'a'.repeat(240)
	long := 'a'.repeat(260)
	assert redact_token_body(&short) == short
	assert redact_token_body(&long) == short + '…'
}

fn test_model_catalog_capabilities_efforts_and_error_mapping() {
	host := Fixture{}
	assert all_models() == [SuperGrokModel.grok47, .grok46, .grok45, .grok_build01]
	for model in all_models() {
		descriptor := language_model(model, &host)
		assert descriptor.id == model.id() && descriptor.name == model.display_name()
		assert descriptor.provider_id == provider_id && descriptor.provider_name == provider_name
		assert descriptor.supports_tools && descriptor.supports_images && descriptor.supports_streaming_tools && descriptor.supports_split_token_display
		assert descriptor.tool_choice_support.auto && descriptor.tool_choice_support.none && descriptor.tool_choice_support.any
		assert model.max_token_count(&host) == if model == .grok_build01 {
			u64(256000)
		} else {
			u64(1000000)
		}
		if model == .grok_build01 {
			assert descriptor.max_output_tokens or { u64(0) } == 64000
			assert !descriptor.supports_thinking
		} else {
			assert descriptor.max_output_tokens == none
			assert descriptor.supports_thinking
		}
	}
	for model in [SuperGrokModel.grok47, .grok46] {
		levels := supported_thinking_effort_levels(model)
		assert levels.len == 4 && levels[3].value.str() == 'xhigh' && levels[2].is_default
		assert reasoning_effort_for_request(&LanguageModelRequest{ thinking_allowed: true, thinking_effort: some_text('xhigh') }, model) or { wire.ReasoningEffort.none } == .xhigh
	}
	assert supported_thinking_effort_levels(.grok45).len == 3
	assert reasoning_effort_for_request(&LanguageModelRequest{ thinking_allowed: true, thinking_effort: some_text('xhigh') }, .grok45) or { wire.ReasoningEffort.none } == .high
	assert reasoning_effort_for_request(&LanguageModelRequest{ thinking_allowed: true, thinking_effort: some_text('none') }, .grok47) or { wire.ReasoningEffort.none } == .high
	assert reasoning_effort_for_request(&LanguageModelRequest{}, .grok47) == none
	assert reasoning_effort_for_request(&LanguageModelRequest{ thinking_allowed: true }, .grok_build01) == none
	problem := map_completion_error(core.LanguageModelCompletionError{ kind: .provider_rejection, provider: provider_name, status: 403, raw_code: 'denied', retry_after: 2.5, category: core.ProviderErrorCategory{ kind: .permission } })
	assert problem.message == inference_forbidden_message && problem.raw_code or { '' } == 'denied' && problem.retry_after or { 0.0 } == 2.5
	unchanged := map_completion_error(core.LanguageModelCompletionError{ kind: .provider_rejection, provider: 'other', message: 'original', category: core.ProviderErrorCategory{ kind: .permission } })
	assert unchanged.message == 'original'
}

fn test_clock_expiry_inclusive_buffer_and_before_epoch() {
	mut host := Fixture{}
	assert Credentials{ expires_at_ms: 1120000 }.is_expired(mut host)
	assert !Credentials{ expires_at_ms: 1120001 }.is_expired(mut host)
	host.clock_before_epoch = true
	assert now_ms(mut host) == 0
	assert host.events == ['error:System clock is before UNIX epoch: before epoch']
}

fn test_initial_load_restore_stale_and_malformed_data() {
	mut host := Fixture{ stored: StoredCredentials{ present: true, bytes: fresh_bytes() } }
	state := new_state(host.native(), host.native(), mut host)
	mut guard := state.read()
	mut tasks := guard.get().load_task()
	guard.drop()
	assert tasks.len == 1 && tasks[0].poll().state == .pending
	host.drain()
	assert tasks[0].poll().state == .ready && authenticated(&state)
	assert email_of(&state) == 'new@example.com'
	mut state_guard := state.read()
	assert state_guard.get().load_task().len == 0
	assert state_guard.get().generation() == 1
	state_guard.drop()
	mut stale := Fixture{ stored: StoredCredentials{ present: true, bytes: fresh_bytes() }, hold_read: true }
	stale_state := new_state(stale.native(), stale.native(), mut stale)
	stale.step()
	mut deletion := stale_state.sign_out(mut stale)
	stale.hold_read = false
	stale.drain()
	assert !authenticated(&stale_state) && deletion.poll().state == .ready
	mut invalid := Fixture{ stored: StoredCredentials{ present: true, bytes: 'not json'.bytes() } }
	invalid_state := new_state(invalid.native(), invalid.native(), mut invalid)
	invalid.drain()
	assert !authenticated(&invalid_state)
	assert invalid.events.any(it.starts_with('warning:Failed to deserialize SuperGrok credentials:'))
}

fn test_load_failure_is_logged_and_shared_load_completes() {
	mut host := Fixture{ read_error: true }
	state := new_state(host.native(), host.native(), mut host)
	mut guard := state.read()
	mut tasks := guard.get().load_task()
	guard.drop()
	host.drain()
	assert tasks[0].poll().state == .ready && !authenticated(&state)
	assert 'error:Failed to load SuperGrok credentials: read failed' in host.events
}

fn test_fresh_credentials_skip_refresh_and_missing_credentials_fail() {
	mut host := Fixture{}
	state := fixture_state(mut host, [fresh()])
	mut future := fresh_future(&state)
	result := future.poll(mut host)
	assert result.state == .ready && result.values[0].access_token == 'fresh_access' && host.requests.len == 0
	missing := fixture_state(mut host, []Credentials{})
	mut no_key := fresh_future(&missing)
	assert no_key.poll(mut host).error_value.kind == .no_api_key
}

fn test_concurrent_refresh_is_shared_and_fallbacks_preserve_tokens_email() {
	mut host := Fixture{ hold_http: true, http_body: '{"access_token":"next","expires_in":10}' }
	state := fixture_state(mut host, [expired()])
	mut first := fresh_future(&state)
	mut second := fresh_future(&state)
	assert first.poll(mut host).state == .pending
	assert second.poll(mut host).state == .pending
	host.drain()
	assert host.requests.len == 1
	host.hold_http = false
	host.drain()
	a := first.poll(mut host)
	b := second.poll(mut host)
	assert a.state == .ready && b.state == .ready
	assert a.values[0].access_token == 'next' && b.values[0].refresh_token == 'old_refresh'
	assert a.values[0].email.value == 'old@example.com' && a.values[0].expires_at_ms == 1010000
	assert host.events.filter(it == 'write').len == 1 && authenticated(&state)
	assert host.requests[0].body == 'grant_type=refresh_token&client_id=${client_id}&refresh_token=old_refresh'
}

fn test_refresh_email_precedence_and_empty_refresh_token_is_preserved() {
	claim := base64.url_encode_str('{"email":"claim@example.com"}')
	mut host := Fixture{ http_body: '{"access_token":"next","refresh_token":"","expires_in":1,"id_token":"a.${claim}.b","email":"response@example.com"}' }
	state := fixture_state(mut host, [expired()])
	mut future := fresh_future(&state)
	_ = future.poll(mut host)
	host.drain()
	result := future.poll(mut host)
	assert result.values[0].refresh_token == '' && result.values[0].email.value == 'claim@example.com'
}

fn test_fatal_refresh_clears_auth_and_deletes_persistence() {
	for status in [u16(400), 401, 403] {
		mut host := Fixture{ http_status: status, http_body: '{"error":"invalid_grant"}', stored: StoredCredentials{ present: true, bytes: expired_bytes() } }
		state := fixture_state(mut host, [expired()])
		mut future := fresh_future(&state)
		_ = future.poll(mut host)
		host.drain()
		assert future.poll(mut host).state == .failed && !authenticated(&state) && !host.stored.present
		mut guard := state.read()
		errors := guard.get().last_auth_error()
		guard.drop()
		assert errors[0].str() == 'Your SuperGrok session has expired. Sign in again.'
	}
}

fn test_transient_refresh_keeps_credentials_and_can_retry() {
	mut host := Fixture{ http_status: 500, http_body: 'server busy' }
	state := fixture_state(mut host, [expired()])
	mut future := fresh_future(&state)
	_ = future.poll(mut host)
	host.drain()
	assert future.poll(mut host).state == .failed && authenticated(&state) && access_of(&state) == 'old_access'
	assert 'delete' !in host.events
	host.http_status = 200
	host.http_body = '{"access_token":"retry","expires_in":1}'
	mut retry := fresh_future(&state)
	_ = retry.poll(mut host)
	host.drain()
	assert retry.poll(mut host).values[0].access_token == 'retry' && host.requests.len == 2
}

fn test_refresh_persist_failure_retains_old_session() {
	mut host := Fixture{ write_error: true }
	state := fixture_state(mut host, [expired()])
	mut future := fresh_future(&state)
	_ = future.poll(mut host)
	host.drain()
	result := future.poll(mut host)
	assert result.state == .failed && result.error_value.message == 'write failed'
	assert access_of(&state) == 'old_access' && 'delete' !in host.events
}

fn test_sign_out_during_refresh_discards_http_result() {
	mut host := Fixture{ hold_http: true }
	state := fixture_state(mut host, [expired()])
	mut future := fresh_future(&state)
	_ = future.poll(mut host)
	host.drain()
	mut deleted := state.sign_out(mut host)
	host.drain()
	assert deleted.poll().state == .ready
	host.hold_http = false
	host.drain()
	result := future.poll(mut host)
	assert result.state == .failed && result.error_value.message == 'Sign-out occurred during token refresh'
	assert !authenticated(&state) && 'write' !in host.events
}

fn test_stale_fatal_refresh_does_not_remove_new_session() {
	mut host := Fixture{ hold_http: true, http_status: 401, http_body: 'invalid' }
	state := fixture_state(mut host, [expired()])
	mut future := fresh_future(&state)
	_ = future.poll(mut host)
	host.drain()
	mut deleted := state.sign_out(mut host)
	host.drain()
	assert deleted.poll().state == .ready
	mut cell := acquire(&state)
	cell.value.auth_generation++
	cell.value.credentials << fresh()
	cell.release()
	host.stored = StoredCredentials{ present: true, bytes: fresh_bytes() }
	host.hold_http = false
	host.drain()
	assert future.poll(mut host).state == .failed && authenticated(&state)
	assert access_of(&state) == 'fresh_access' && host.stored.present
	assert host.events.filter(it == 'delete').len == 1
}

fn test_sign_in_pkce_flow_persistence_and_duplicate_guard() {
	mut host := Fixture{ callback_state: .pending }
	state := fixture_state(mut host, []Credentials{})
	state.sign_in(mut host)
	state.sign_in(mut host)
	host.drain()
	assert host.events.filter(it == 'callback').len == 1
	mut guard := state.read()
	assert guard.get().is_signing_in()
	guard.drop()
	host.callback_state = .ready
	host.drain()
	assert authenticated(&state) && access_of(&state) == 'fresh_access' && host.stored.present
	assert host.requests.len == 1
	assert host.requests[0].body.contains('grant_type=authorization_code') && host.requests[0].body.contains('code=code+%2B%2F%26')
	assert host.events[1] == 'callback'
}

fn test_sign_in_failure_state_mismatch_and_persist_error_messages() {
	mut mismatch := Fixture{ mismatch_state: true }
	state := fixture_state(mut mismatch, []Credentials{})
	state.sign_in(mut mismatch)
	mismatch.drain()
	assert mismatch.requests.len == 0 && !authenticated(&state)
	mut guard := state.read()
	errors := guard.get().last_auth_error()
	guard.drop()
	assert errors[0].str() == 'Sign-in failed. Please try again.'
	mut storage := Fixture{ write_error: true }
	storage_state := fixture_state(mut storage, []Credentials{})
	storage_state.sign_in(mut storage)
	storage.drain()
	mut stored_guard := storage_state.read()
	stored_errors := stored_guard.get().last_auth_error()
	stored_guard.drop()
	assert stored_errors[0].str() == 'Failed to save credentials. Please try again.' && !authenticated(&storage_state)
}

fn test_oauth_requires_refresh_token_and_callback_errors_preserve_context() {
	mut host := Fixture{ http_body: '{"access_token":"x","expires_in":1}' }
	mut flow := do_oauth_flow(host.native())
	assert flow.poll(mut host).error_value.message == 'Token response did not include a refresh_token'
	host.callback_state = .cancelled
	mut cancelled := do_oauth_flow(host.native())
	assert cancelled.poll(mut host).error_value.message == 'OAuth callback was cancelled'
	host.callback_start_error = true
	mut failed_flow := do_oauth_flow(host.native())
	error_value := failed_flow.poll(mut host).error_value
	assert error_value.message == 'Failed to start OAuth callback server' && error_value.details().contains('bind failed')
}

fn test_completion_converts_then_limits_and_holds_permit_through_stream() {
	mut host := Fixture{ hold_permit: true }
	state := fixture_state(mut host, [fresh()])
	limiter := host.native()
	mut future := stream_completion(.grok47, &state, &limiter, LanguageModelRequest{ thinking_allowed: true, thinking_effort: some_text('xhigh') }, mut host)
	host.drain()
	assert 'acquire' in host.events && !host.events.any(it.starts_with('stream:'))
	assert host.conversion[0].reasoning_effort or { wire.ReasoningEffort.none } == .xhigh && host.conversion[0].parallel_tools
	assert !host.conversion[0].supports_prompt_cache_key && !host.conversion[0].interleaved_reasoning && host.conversion[0].parameter == .max_completion_tokens
	host.hold_permit = false
	host.drain()
	mut result := future.poll(mut host)
	assert result.state == .ready
	assert host.events[host.events.len - 2..] == ['map', 'background']
	assert weak_alive(&host.permit_weak[0]) && weak_alive(&host.stream_weak[0])
	assert result.streams[0].poll_next(mut host).state == .pending
	host.step()
	assert result.streams[0].poll_next(mut host).state == .ended
	assert !weak_alive(&host.permit_weak[0]) && !weak_alive(&host.stream_weak[0])
	assert weak_alive(&host.receiver_weak[0])
	result.streams[0].drop()
	assert !weak_alive(&host.receiver_weak[0])
}

fn test_direct_completion_eof_keeps_permit_until_stream_owner_drops() {
	mut host := Fixture{}
	state := fixture_state(mut host, [fresh()])
	limiter := host.native()
	mut future := stream_open_ai_completion(&state, &limiter, wire.Request{ model: 'grok-4.7' }, mut host)
	host.drain()
	mut result := future.poll(mut host)
	assert result.state == .ready
	future.drop()
	assert result.streams[0].native_stream().id > 0
	assert result.streams[0].poll_next(mut host).state == .ended
	assert result.streams[0].poll_next(mut host).state == .ended
	assert weak_alive(&host.permit_weak[0]) && weak_alive(&host.stream_weak[0])
	assert host.mapper_weak.len == 0 && host.receiver_weak.len == 0
	releases := released_resources
	result.streams[0].drop()
	assert released_resources == releases + 2
	assert !weak_alive(&host.permit_weak[0]) && !weak_alive(&host.stream_weak[0])
	result.streams[0].drop()
	assert released_resources == releases + 2
}

fn test_background_producer_releases_permit_before_receiver_drains_buffered_items() {
	mut host := Fixture{ hold_events: true, raw_items: 1 }
	state := fixture_state(mut host, [fresh()])
	limiter := host.native()
	mut future := stream_completion(.grok47, &state, &limiter, LanguageModelRequest{}, mut host)
	host.drain()
	mut result := future.poll(mut host)
	assert result.state == .ready
	future.drop()
	assert result.streams[0].poll_next(mut host).state == .pending
	host.step()
	assert host.background_producers.len == 1 && host.mapped_streams.len == 1
	assert weak_alive(&host.permit_weak[0]) && weak_alive(&host.stream_weak[0])
	host.hold_events = false
	releases := released_resources
	host.step()
	assert released_resources == releases + 4
	assert host.background_producers.len == 0 && host.mapped_streams.len == 0
	assert !weak_alive(&host.permit_weak[0]) && !weak_alive(&host.stream_weak[0])
	assert !weak_alive(&host.mapper_weak[0]) && !weak_alive(&host.executor_weak[0])
	assert weak_alive(&host.receiver_weak[0])
	item := result.streams[0].poll_next(mut host)
	assert item.state == .item && item.event.kind == .text && item.event.text == 'mapped item'
	assert result.streams[0].poll_next(mut host).state == .ended
	assert weak_alive(&host.receiver_weak[0])
	result.streams[0].drop()
	assert released_resources == releases + 5
	assert !weak_alive(&host.receiver_weak[0])
}

fn test_background_receiver_cancellation_releases_producer_mapper_and_permit() {
	mut host := Fixture{ hold_events: true }
	state := fixture_state(mut host, [fresh()])
	limiter := host.native()
	mut future := stream_completion(.grok45, &state, &limiter, LanguageModelRequest{}, mut host)
	host.drain()
	mut result := future.poll(mut host)
	assert result.state == .ready
	future.drop()
	host.step()
	assert weak_alive(&host.permit_weak[0]) && weak_alive(&host.stream_weak[0])
	assert weak_alive(&host.mapper_weak[0]) && weak_alive(&host.executor_weak[0])
	releases := released_resources
	result.streams[0].drop()
	assert !weak_alive(&host.receiver_weak[0])
	host.step()
	assert released_resources == releases + 5
	assert host.background_producers.len == 0 && host.mapped_streams.len == 0
	assert !weak_alive(&host.permit_weak[0]) && !weak_alive(&host.stream_weak[0])
	assert !weak_alive(&host.mapper_weak[0]) && !weak_alive(&host.executor_weak[0])
}

fn test_pending_completion_cancellation_releases_already_granted_permit() {
	mut host := Fixture{ hold_stream: true }
	state := fixture_state(mut host, [fresh()])
	limiter := host.native()
	mut future := stream_completion(.grok47, &state, &limiter, LanguageModelRequest{}, mut host)
	host.drain()
	assert future.poll(mut host).state == .pending
	assert weak_alive(&host.permit_weak[0]) && host.stream_weak.len == 0
	future.drop()
	host.step()
	assert !weak_alive(&host.permit_weak[0])
	assert !weak_alive(&host.executor_weak[0])
	assert host.completions.len == 0
}

fn test_completion_forbidden_mapping_and_conversion_error() {
	mut host := Fixture{ stream_error: true }
	state := fixture_state(mut host, [fresh()])
	limiter := host.native()
	mut future := stream_completion(.grok45, &state, &limiter, LanguageModelRequest{}, mut host)
	host.drain()
	result := future.poll(mut host)
	assert result.state == .failed && result.error_value.message == inference_forbidden_message
	assert !weak_alive(&host.permit_weak[0])
	host.convert_error = true
	mut conversion := stream_completion(.grok45, &state, &limiter, LanguageModelRequest{}, mut host)
	assert conversion.poll(mut host).error_value.kind == .serialize_request
}

fn test_native_state_weak_and_pending_work_cancellation_release() {
	mut host := Fixture{ hold_read: true }
	mut client := host.native()
	client_weak := client.downgrade()
	mut provider := host.native()
	provider_weak := provider.downgrade()
	mut state := new_state(client.clone(), provider.clone(), mut host)
	weak := state.downgrade()
	client.drop()
	provider.drop()
	host.step()
	state.drop()
	host.drain()
	assert weak.upgrade() == none && !weak_alive(&client_weak) && !weak_alive(&provider_weak)
	mut flow_host := Fixture{ callback_state: .pending }
	mut resource_owner := flow_host.native()
	weak_resource := resource_owner.downgrade()
	mut flow := do_oauth_flow(resource_owner.clone())
	resource_owner.drop()
	assert flow.poll(mut flow_host).state == .pending
	flow.drop()
	assert !weak_alive(&weak_resource)
}

fn fresh_bytes() []u8 {
	value := fresh()
	return credentials_to_bytes(&value)
}

fn expired_bytes() []u8 {
	value := expired()
	return credentials_to_bytes(&value)
}

fn fixture_json(raw string) wire.JsonValue { return wire.json_value(&raw) or { panic(err) } }
