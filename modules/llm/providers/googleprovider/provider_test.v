// vtest vflags: -ownership
module googleprovider

import modules.llm.providers.googleaiclient as google
import modules.llm.providers.googlecompletion as completion
import sync.arc

#include "@VMODROOT/modules/llm/providers/googleprovider/lifetime_probe.h"

fn C.zed_google_provider_alloc() u64
fn C.zed_google_provider_release(u64)
fn C.zed_google_provider_live() u64

fn native_release(id u64) { C.zed_google_provider_release(id) }

fn native_owner() arc.Arc[Resource] {
	return resource(C.zed_google_provider_alloc(), native_release)
}

struct StoreOperation implements IClone {
	url string
	key ?string
}

struct Fixture implements Drop {
mut:
	current        GoogleSettings
	key            ?string
	key_url        string
	from_env       bool
	calls          []string
	notifications  []u64
	logs           []string
	fetches        []FetchTask
	keys           []KeyTask
	observers      []SettingsObserver
	stores         map[u64]StoreOperation
	catalog        []google.Model
	limiters       map[string]arc.Arc[Resource]
	permit_weaks   []arc.Weak[Resource]
	requests       []completion.GenerateContentRequest
	urls           []string
	request_keys   []string
	headers        []map[string]string
	key_pending    int
	list_pending   int
	stream_pending int
	permit_pending int
	key_failure    bool
	list_failure   bool
	stream_failure bool
	released       bool
}

fn fixture(models []AvailableModel, key ?string) Fixture {
	return Fixture{ current: GoogleSettings{ api_url: 'https://initial', available_models: models, custom_headers: {
		'X-Test': 'one'
	} }, key: key, key_url: 'https://initial' }
}

fn (mut host Fixture) settings() GoogleSettings { return host.current.clone() }

fn (mut host Fixture) new_state_id() u64 { return 7 }

fn (mut host Fixture) new_key_state(url &string, env_vars &[]string) arc.Arc[Resource] {
	host.calls << 'new_key:${*url}'
	assert *env_vars == ['GEMINI_API_KEY', 'GOOGLE_AI_API_KEY']
	return native_owner()
}

fn (mut host Fixture) key_snapshot(_ &Resource, url &string) KeySnapshot {
	return KeySnapshot{
		has_key:         host.key != none
		is_from_env_var: host.from_env
		env_var_name:    'GEMINI_API_KEY'
		key:             if *url == host.key_url { fixture_key(host) } else { none }
	}
}

fn fixture_key(host &Fixture) ?string {
	if key := host.key { return key.clone() }
	return none
}

fn (mut host Fixture) key_info(_ &Resource) KeySnapshot {
	return KeySnapshot{ has_key: host.key != none, is_from_env_var: host.from_env, env_var_name: 'GEMINI_API_KEY' }
}

fn (mut host Fixture) store_key(state arc.Arc[Resource], credentials arc.Arc[Resource], url string, key ?string) arc.Arc[Resource] {
	host.calls << 'store'
	drop_owned(state)
	drop_owned(credentials)
	owner := native_owner()
	host.stores[owner.get().id] = StoreOperation{ url: url, key: key }
	return owner
}

fn (mut host Fixture) load_key(state arc.Arc[Resource], credentials arc.Arc[Resource], url string) arc.Arc[Resource] {
	host.calls << 'load:${url}'
	drop_owned(state)
	drop_owned(credentials)
	return native_owner()
}

fn (mut host Fixture) handle_url_change(state arc.Arc[Resource], credentials arc.Arc[Resource], url string) {
	host.calls << 'url:${url}'
	drop_owned(state)
	drop_owned(credentials)
}

fn (mut host Fixture) poll_key(operation &Resource) !KeyPoll {
	if host.key_failure { return error('key operation failed') }
	if host.key_pending > 0 {
		host.key_pending--
		return KeyPoll{}
	}
	if change := host.stores[operation.id] {
		host.key = if value := change.key { value.clone() } else { none }
		host.key_url = change.url.clone()
		host.stores.delete(operation.id)
	}
	return KeyPoll{ state: .ready }
}

fn (mut host Fixture) start_list_models(_ &Resource, url &string, key &string, headers &map[string]string) !arc.Arc[Resource] {
	host.calls << 'list:${*url}:${*key}:${headers['X-Test'] or { '' }}'
	return native_owner()
}

fn (mut host Fixture) poll_list_models(_ &Resource) !ModelsPoll {
	if host.list_failure { return error('catalog failed') }
	if host.list_pending > 0 {
		host.list_pending--
		return ModelsPoll{}
	}
	return ModelsPoll{ state: .ready, models: host.catalog.clone() }
}

fn (mut host Fixture) schedule_fetch(task FetchTask) arc.Arc[Resource] {
	host.calls << 'schedule'
	host.fetches << task
	return native_owner()
}

fn (mut host Fixture) detach_key(task KeyTask) {
	host.calls << 'detach_key'
	host.keys << task
}

fn (mut host Fixture) observe_settings(observer SettingsObserver) {
	host.calls << 'observe'
	host.observers << observer
}

fn (mut host Fixture) notify(id u64) { host.notifications << id }

fn (mut host Fixture) log_error(message &string) { host.logs << message.clone() }

fn (mut host Fixture) new_limiter_registry() arc.Arc[Resource] {
	host.calls << 'registry'
	return native_owner()
}

fn (mut host Fixture) limiter_for_model(_ &Resource, model_id &string) arc.Arc[Resource] {
	if existing := host.limiters[*model_id] { return existing.clone() }
	owner := native_owner()
	host.limiters[*model_id] = owner.clone()
	return owner
}

fn (mut host Fixture) acquire_stream_permit(_ &Resource) !PermitPoll {
	if host.permit_pending > 0 {
		host.permit_pending--
		return PermitPoll{}
	}
	owner := native_owner()
	host.permit_weaks << owner.downgrade()
	return PermitPoll{ state: .ready, owners: [owner] }
}

fn (mut host Fixture) start_google_stream(http arc.Arc[Resource], url &string, key &string, request completion.GenerateContentRequest, headers &map[string]string) !arc.Arc[Resource] {
	drop_owned(http)
	host.calls << 'stream'
	host.urls << url.clone()
	host.request_keys << key.clone()
	host.headers << headers.clone()
	host.requests << request
	return native_owner()
}

fn (mut host Fixture) poll_google_stream(_ &Resource) !StreamPoll {
	if host.stream_failure { return error('stream failed') }
	if host.stream_pending > 0 {
		host.stream_pending--
		return StreamPoll{}
	}
	return StreamPoll{ state: .ready, streams: [native_owner()] }
}

fn (mut host Fixture) map_google_stream(stream arc.Arc[Resource]) arc.Arc[Resource] {
	host.calls << 'map_google'
	return stream
}

fn (mut host Fixture) drop() {
	if host.released { return }
	host.released = true
	for host.fetches.len > 0 { drop_owned(host.fetches.pop()) }
	for host.keys.len > 0 { drop_owned(host.keys.pop()) }
	for host.observers.len > 0 { drop_owned(host.observers.pop()) }
	for host.permit_weaks.len > 0 {
		mut weak := host.permit_weaks.pop()
		weak.drop()
	}
	for host.requests.len > 0 { drop_owned(host.requests.pop()) }
	for host.catalog.len > 0 { drop_owned(host.catalog.pop()) }
	for host.calls.len > 0 { drop_owned(host.calls.pop()) }
	for host.logs.len > 0 { drop_owned(host.logs.pop()) }
	for host.urls.len > 0 { drop_owned(host.urls.pop()) }
	for host.request_keys.len > 0 { drop_owned(host.request_keys.pop()) }
	for host.headers.len > 0 { drop_owned(host.headers.pop()) }
	host.limiters.clear()
	host.stores.clear()
	drop_owned(host.current)
	drop_owned(host.key)
	unsafe {
		host.key_url.free()
		host.calls.free()
		host.notifications.free()
		host.logs.free()
		host.fetches.free()
		host.keys.free()
		host.observers.free()
		host.stores.free()
		host.catalog.free()
		host.limiters.free()
		host.permit_weaks.free()
		host.requests.free()
		host.urls.free()
		host.request_keys.free()
		host.headers.free()
	}
}

fn poll_fetch(mut host Fixture) bool {
	mut task := host.fetches.pop_left()
	ready := task.poll(mut host)
	if !ready { host.fetches << task } else { drop_owned(task) }
	return ready
}

fn poll_key_task(mut host Fixture) !bool {
	mut task := host.keys.pop_left()
	assert task.should_fetch_models
	mut alive := task.state.upgrade() or { panic('detached key state expired') }
	alive.drop()
	ready := task.poll(mut host)!
	if !ready { host.keys << task } else { drop_owned(task) }
	return ready
}

fn changed(mut host Fixture) {
	mut observer := host.observers.pop()
	observer.changed(mut host)
	host.observers << observer
}

fn permit_alive(weak &arc.Weak[Resource]) bool {
	if mut owner := weak.upgrade() {
		owner.drop()
		return true
	}
	return false
}

fn sample_google(id string) google.Model {
	return google.Model{
		id:                        id
		display_name:              'Catalog name'
		max_input_tokens:          1000
		max_output_tokens:         100
		mode:                      google.GoogleModelMode{ kind: .thinking }
		supported_thinking_levels: [.low, .medium, .high]
		default_thinking_level:    .medium
	}
}

fn sample_request(maximum ?u64, effort ?string) completion.LanguageModelRequest {
	return completion.LanguageModelRequest{ messages: [completion.Message{ role: .user, content: [completion.MessageContent{ kind: .text, text: 'hello' }] }], max_output_tokens: maximum, thinking_allowed: true, thinking_effort: effort }
}

fn seed_catalog(provider &GoogleLanguageModelProvider, models []google.Model) {
	mut guard := provider.state.read()
	mut state := unsafe { guard.get() }
	state.fetched_models = models
	guard.drop()
}

fn test_model_mode_wire_tags_optional_budget_and_api_url() {
	assert ModelMode{}.encode() == '{"type":"default"}'
	assert ModelMode{ kind: .thinking }.encode() == '{"type":"thinking","budget_tokens":null}'
	wire := '{"type":"thinking","budget_tokens":17}'
	mode := decode_model_mode(&wire) or { panic(err) }
	assert mode.kind == .thinking && mode.budget_tokens or { 0 } == 17
	for text in ['{"type":"thinking","budget_tokens":-1}',
		'{"type":"thinking","budget_tokens":4294967296}', '{"type":"thinking","budget_tokens":1.5}'] {
		if _ := decode_model_mode(&text) {
			assert false
		}
	}
	ignored := '{"type":"default","budget_tokens":"ignored"}'
	assert (decode_model_mode(&ignored) or { panic(err) }).kind == .default_mode
	invalid := '{"type":"adaptive"}'
	if _ := decode_model_mode(&invalid) {
		assert false
	}
	empty := GoogleSettings{}
	assert api_url(&empty) == google.api_url
	spaces := GoogleSettings{ api_url: ' ' }
	assert api_url(&spaces) == ' '
}

fn exercise_catalog() {
	mut host := fixture([AvailableModel{ name: 'gemini-3-flash-lite', display_name: '', max_tokens: 77, mode: google.GoogleModelMode{ kind: .thinking, budget_tokens: 9 } }], 'key')
	host.from_env = true
	provider := new_provider(native_owner(), native_owner(), mut host)
	assert host.calls == ['observe', 'new_key:https://initial', 'registry']
	assert provider.id() == 'google' && provider.name() == 'Google AI' && provider.icon() == 'AiGoogle'
	assert provider.is_authenticated(mut host)
	page := provider.settings_view(mut host) or { panic('page') }
	assert page.has_key && page.is_from_env_var && page.env_var_name == 'GEMINI_API_KEY'
	assert page.key_url == 'https://aistudio.google.com/app/apikey'
	seed_catalog(&provider, [sample_google('gemini-2-flash-lite'),
		sample_google('gemini-3-flash-lite'), sample_google('gemini-9-flash')])
	models := provider.provided_models(mut host)
	assert models.len == 3 && models[0].id == 'gemini-2-flash-lite' && models[2].id == 'gemini-9-flash'
	assert models[1].name == '' && models[1].max_token_count == 77 && models[1].max_output_tokens == none
	assert models[1].supports_thinking && models[1].supported_effort_levels.len == 0
	assert models[0].supports_tools && models[0].supports_images && models[0].tool_choice_auto && models[0].tool_choice_any && models[0].tool_choice_none
	assert models[0].supported_effort_levels[1].is_default && models[0].telemetry_id == 'google/gemini-2-flash-lite'
	assert (provider.default_model(mut host) or { panic('default') }).id == 'gemini-3-flash-lite'
	assert (provider.default_fast_model(mut host) or { panic('fast') }).id == 'gemini-3-flash-lite'
	seed_catalog(&provider, [sample_google('gemini-9-flash')])
	host.current = GoogleSettings{}
	assert (provider.preferred_model(mut host) or { panic('flash') }).id == 'gemini-9-flash'
	seed_catalog(&provider, [sample_google('gemini-4-pro')])
	assert provider.preferred_model(mut host) == none
	if _ := provider.config(&models[0], mut host) {
		assert false
	} else {
		assert err is CompletionError
	}
	mut observed := provider.observable_entity() or { panic('state') }
	assert observed.strong_count() == 2
	observed.drop()
}

fn test_catalog_overrides_sorting_preferred_family_and_provider_identity() {
	exercise_catalog()
	assert C.zed_google_provider_live() == 0
}

fn exercise_authentication() {
	mut host := fixture([], 'initial')
	provider := new_provider(native_owner(), native_owner(), mut host)
	seed_catalog(&provider, [sample_google('old-flash')])
	host.key_pending = 1
	mut auth := provider.authenticate(mut host)
	assert provider.provided_models(mut host).len == 1
	assert !(auth.poll(mut host) or { panic(err) })
	assert host.fetches.len == 0
	assert auth.poll(mut host) or { panic(err) }
	assert host.fetches.len == 1
	host.catalog = [sample_google('new-flash')]
	host.list_pending = 1
	assert !poll_fetch(mut host)
	assert poll_fetch(mut host)
	assert provider.provided_models(mut host)[0].id == 'new-flash'
	assert host.notifications == [u64(7)]
	mut stored := provider.set_api_key('replacement', mut host)
	assert provider.provided_models(mut host).len == 0
	assert stored.poll(mut host) or { panic(err) }
	assert host.fetches.len == 1
	assert poll_fetch(mut host)
	assert host.calls.contains('list:https://initial:replacement:one')
	mut cleared := provider.set_api_key(none, mut host)
	assert cleared.poll(mut host) or { panic(err) }
	assert host.fetches.len == 0 && !provider.is_authenticated(mut host)
	assert provider.provided_models(mut host).len == 0
}

fn test_authentication_awaits_success_refreshes_catalog_and_clearing_key_does_not_fetch() {
	exercise_authentication()
	assert C.zed_google_provider_live() == 0
}

fn exercise_observer_and_cancellation() {
	mut host := fixture([], 'key')
	provider := new_provider(native_owner(), native_owner(), mut host)
	seed_catalog(&provider, [sample_google('old-flash')])
	provider.refresh_models(mut host)
	assert host.fetches.len == 1
	changed(mut host)
	assert provider.provided_models(mut host).len == 1 && host.keys.len == 0
	host.current = GoogleSettings{ api_url: 'https://initial', custom_headers: {
		'X-Test': 'two'
	} }
	changed(mut host)
	assert provider.provided_models(mut host).len == 0 && host.keys.len == 1
	assert poll_fetch(mut host) // The old scheduled fetch was cancelled before it could start.
	assert !host.calls.contains('list:https://initial:key:one')
	assert poll_key_task(mut host) or { panic(err) }
	assert host.fetches.len == 1, host.calls.str()
	assert poll_fetch(mut host)
	assert host.calls.contains('list:https://initial:key:two')
	seed_catalog(&provider, [sample_google('kept-flash')])
	host.key = none
	provider.refresh_models(mut host)
	assert provider.provided_models(mut host).len == 1 // No-key restart only cancels the task.
	host.current = GoogleSettings{ api_url: 'https://changed' }
	changed(mut host)
	assert provider.provided_models(mut host).len == 0 && host.keys.len == 1
	assert host.calls.contains('url:https://changed')
	assert host.notifications.len == 4
}

fn test_settings_observation_cancels_stale_fetches_and_compares_url_and_headers() {
	exercise_observer_and_cancellation()
	assert C.zed_google_provider_live() == 0
}

fn exercise_failed_tasks_and_weak_state() {
	mut host := fixture([], 'key')
	provider := new_provider(native_owner(), native_owner(), mut host)
	seed_catalog(&provider, [sample_google('kept-flash')])
	host.key_failure = true
	mut auth := provider.authenticate(mut host)
	if _ := auth.poll(mut host) {
		assert false
	} else {
		assert err.msg() == 'key operation failed'
	}
	assert host.fetches.len == 0 && provider.provided_models(mut host).len == 1
	host.key_failure = false
	host.list_failure = true
	provider.refresh_models(mut host)
	assert poll_fetch(mut host)
	assert host.logs == ['catalog failed'] && host.notifications.len == 0
	assert provider.provided_models(mut host).len == 1
	provider.refresh_models(mut host)
	drop_owned(provider)
	assert poll_fetch(mut host)
	changed(mut host)
	assert host.notifications.len == 0
}

fn test_authentication_and_catalog_errors_preserve_models_and_weak_tasks_do_not_keep_state_alive() {
	exercise_failed_tasks_and_weak_state()
	assert C.zed_google_provider_live() == 0
}

fn exercise_streaming() {
	mut host := fixture([], 'first-key')
	provider := new_provider(native_owner(), native_owner(), mut host)
	seed_catalog(&provider, [sample_google('gemini-4-neon')])
	model := provider.provided_models(mut host)[0].clone()
	host.permit_pending = 1
	host.stream_pending = 1
	mut future := provider.stream_completion(&model, sample_request(none, 'high'.to_owned()), mut host)
	host.current = GoogleSettings{ api_url: 'https://new' }
	host.key = 'new-key'
	assert !(future.poll(mut host) or { panic(err) }).ready
	assert host.requests.len == 0
	assert !(future.poll(mut host) or { panic(err) }).ready
	assert host.urls == ['https://initial'] && host.request_keys == ['first-key']
	assert host.headers[0]['X-Test'] or { '' } == 'one'
	assert host.requests[0].generation_config.max_output_tokens == ?u64(1000)
	assert host.requests[0].contents[0].parts[0].text == 'hello'
	assert (host.requests[0].generation_config.thinking_config or { panic('thinking') }).thinking_level == ?completion.ThinkingLevel(.high)
	mut ready := future.poll(mut host) or { panic(err) }
	assert ready.ready && ready.streams.len == 1 && host.calls.contains('map_google')
	weak := host.permit_weaks[0].clone()
	assert permit_alive(&weak)
	mut stream := ready.take_stream()
	assert stream.native().id != 0
	stream.drop()
	assert !permit_alive(&weak)
}

fn test_streaming_captures_credentials_uses_long_decode_budget_and_retains_limiter_permit() {
	exercise_streaming()
	assert C.zed_google_provider_live() == 0
}

fn exercise_stream_limits_and_effort() {
	mut host := fixture([], 'key')
	provider := new_provider(native_owner(), native_owner(), mut host)
	seed_catalog(&provider, [sample_google('gemini-3.5-flash')])
	model := provider.provided_models(mut host)[0].clone()
	for maximum in [?u64(none), ?u64(200), ?u64(50)] {
		mut future := provider.stream_completion(&model, sample_request(maximum, 'xhigh'), mut host)
		mut ready := future.poll(mut host) or { panic(err) }
		mut stream := ready.take_stream()
		stream.drop()
	}
	assert host.requests[0].generation_config.max_output_tokens == none
	assert host.requests[1].generation_config.max_output_tokens == ?u64(100)
	assert host.requests[2].generation_config.max_output_tokens == ?u64(50)
	assert (host.requests[0].generation_config.thinking_config or { panic('thinking') }).thinking_level == none
	seed_catalog(&provider, [sample_google('gemini-4-neon')])
	long_model := provider.provided_models(mut host)[0].clone()
	mut capped := provider.stream_completion(&long_model, sample_request(2000, 'HIGH'), mut host)
	mut result := capped.poll(mut host) or { panic(err) }
	mut stream := result.take_stream()
	stream.drop()
	assert host.requests[3].generation_config.max_output_tokens == ?u64(1000)
	assert (host.requests[3].generation_config.thinking_config or { panic('thinking') }).thinking_level == ?completion.ThinkingLevel(.high)
}

fn test_request_output_clamping_and_unsupported_inherited_effort_is_removed() {
	exercise_stream_limits_and_effort()
	assert C.zed_google_provider_live() == 0
}

fn exercise_stream_errors_and_cancel() {
	mut host := fixture([AvailableModel{ name: 'custom', max_tokens: 100 }], none)
	provider := new_provider(native_owner(), native_owner(), mut host)
	model := provider.provided_models(mut host)[0].clone()
	mut missing := provider.stream_completion(&model, sample_request(none, none), mut host)
	if _ := missing.poll(mut host) {
		assert false
	} else {
		assert err is CompletionError
		assert err.code() == int(CompletionErrorKind.no_api_key)
	}
	assert host.requests.len == 0 && !permit_alive(&host.permit_weaks[0])
	bad_request := completion.LanguageModelRequest{ tools: [completion.RequestTool{ kind: .custom, name: 'bad' }] }
	mut invalid := provider.stream_completion(&model, bad_request, mut host)
	if _ := invalid.poll(mut host) {
		assert false
	} else {
		assert err.msg().contains('custom')
	}
	host.key = 'key'
	host.stream_failure = true
	mut failed := provider.stream_completion(&model, sample_request(none, none), mut host)
	if _ := failed.poll(mut host) {
		assert false
	} else {
		assert err.msg() == 'stream failed'
	}
	assert !permit_alive(&host.permit_weaks[1])
	host.stream_failure = false
	host.stream_pending = 5
	mut pending := provider.stream_completion(&model, sample_request(none, none), mut host)
	assert !(pending.poll(mut host) or { panic(err) }).ready
	weak := host.permit_weaks[2].clone()
	assert permit_alive(&weak)
	drop_owned(pending)
	assert !permit_alive(&weak)
}

fn test_stream_errors_and_cancellation_release_all_native_owners() {
	exercise_stream_errors_and_cancel()
	assert C.zed_google_provider_live() == 0
}

fn test_mode_rejects_duplicate_known_fields_including_escaped_names() {
	for wire in [
		'{"type":"thinking","budget_tokens":"1"}',
		'{"type":"default","type":"thinking"}',
		r'{"type":"thinking","ty\u0070e":"thinking"}',
		'{"type":"thinking","budget_tokens":null,"budget_tokens":2}',
		r'{"budget_tokens":1,"budget_\u0074okens":2,"type":"thinking"}',
	] {
		if _ := decode_model_mode(&wire) { assert false, wire }
	}
}

fn test_mode_ignores_unrecognized_and_nested_fields() {
	wire := r'{"type":"thinking","extra":[{"type":"default","budget_tokens":1}],"extra":"\"type\":","budget_tokens":4294967295}'
	mode := decode_model_mode(&wire)!
	assert (mode.budget_tokens or { 0 }) == max_u32
	ignored := '{"budget_tokens":1,"type":"default","budget_tokens":2}'
	assert decode_model_mode(&ignored)!.kind == .default_mode
}

fn test_mode_accepts_escaped_known_fields() {
	wire := r'{"ty\u0070e":"thinking","budget_\u0074okens":17}'
	mode := decode_model_mode(&wire)!
	assert mode.kind == .thinking
	assert (mode.budget_tokens or { 0 }) == 17
}
