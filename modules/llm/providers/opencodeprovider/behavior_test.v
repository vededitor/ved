module opencodeprovider

import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire
import sync.arc

__global released_resources int
__global released_native_requests int
fn release_native_request(id u64) { assert id == 777; released_native_requests++ }
struct BackgroundProducer implements Owned {
mut:
 receiver arc.Weak[Resource]
 stream CompletionStream
}
fn release_resource(_ u64) { released_resources++ }

struct Scheduled {
mut:
	token arc.Weak[Resource]
	work Work
}

enum OperationKind { key_load key_store cache_load fetch cache_store timer permit completion http }
struct Operation {
	kind OperationKind
	url string
	key Text
}

struct CompletionRecord {
	model Model
	url string
	key string
	pid string
	pname string
	headers []wire.Header
}

struct Fixture {
mut:
	next_id u64 = 100
	configuration OpenCodeSettings = OpenCodeSettings{ show_zen_models: true, show_go_models: true }
	key_url string = opencode_api_url
	keys []core.SharedString
	from_env bool
	jobs []Scheduled
	detached_tasks []Task
	detached_native []arc.Arc[Resource]
	settings_observers []WeakCell[State]
	state_observers []WeakCell[State]
	view_observers []WeakCell[ConfigurationView]
	operations map[u64]Operation
	notifications []u64
	warnings []string
	errors []string
	events []string
	cached CachedCatalog
	catalog string = 'network'
	cache_load_error bool
	fetch_error bool
	store_error bool
	decode_error bool
	encode_error bool
	key_error bool
	hold_keys bool
	hold_cache bool
	hold_fetch bool
	hold_store bool
	hold_permit bool
	hold_completion bool
	completion_error bool
	stream_ends bool
	ready_timers map[u64]bool
	timers []u64
	timer_wakes []u64
	task_wakes []u64
	stored_objects []map[string]wire.JsonValue
	stored_paths []string
	fetch_urls []string
	parsed []string
	key_changes []Text
	completion_records []CompletionRecord
	completion_requests []string
	limiter_ids []string
	background_calls int
	background_producers []BackgroundProducer
	forwarded_requests []HttpRequest
	random_calls int
	random_value u64 = 123456789
	input string
	input_placeholder string
	input_label string
	patches []SettingsPatch
	sent_headers [][]wire.Header
	stream_weaks []arc.Weak[Resource]
	permit_weaks []arc.Weak[Resource]
}

fn (mut fixture Fixture) native() arc.Arc[Resource] {
	fixture.next_id++
	return resource(fixture.next_id, release_resource)
}

fn (mut fixture Fixture) operation(kind OperationKind, url string, key Text) arc.Arc[Resource] {
	owner := fixture.native()
	fixture.operations[owner.get().id] = Operation{ kind: kind, url: url, key: key }
	return owner
}

fn (mut fixture Fixture) settings() OpenCodeSettings { return fixture.configuration.clone() }
fn (mut fixture Fixture) global_fs() arc.Arc[Resource] { return fixture.native() }
fn (mut fixture Fixture) temp_dir() string { return '/tmp/root'.clone() }
fn (mut fixture Fixture) join_path(base &string, component &string) string { return *base + '/' + *component }
fn (mut fixture Fixture) background_executor() arc.Arc[Resource] { return fixture.native() }
fn (mut fixture Fixture) new_entity_id() u64 { fixture.next_id++; return fixture.next_id }

fn (mut fixture Fixture) new_api_key_state(url &string, env_name &string) arc.Arc[Resource] {
	assert *env_name == 'OPENCODE_API_KEY'
	fixture.key_url = url.clone()
	return fixture.native()
}

fn (mut fixture Fixture) key_snapshot(_ &arc.Arc[Resource]) KeySnapshot {
	return KeySnapshot{ has_key: fixture.keys.len > 0, from_env: fixture.from_env }
}

fn (mut fixture Fixture) key_for_url(_ &arc.Arc[Resource], url &string) KeyValues {
	mut keys := []core.SharedString{}
	if *url == fixture.key_url { for key in fixture.keys { keys << key.clone() } }
	return KeyValues{ keys: keys }
}

fn (mut fixture Fixture) store_api_key(_ &arc.Arc[Resource], credentials arc.Arc[Resource], url string, key Text) arc.Arc[Resource] {
	drop_owned(credentials)
	fixture.events << 'store-key'
	fixture.key_changes << key.clone()
	return fixture.operation(.key_store, url, key)
}

fn (mut fixture Fixture) load_api_key_if_needed(_ &arc.Arc[Resource], credentials arc.Arc[Resource], url string) arc.Arc[Resource] {
	drop_owned(credentials)
	fixture.events << 'load-key'
	return fixture.operation(.key_load, url, Text{})
}

fn (mut fixture Fixture) poll_unit(operation &arc.Arc[Resource]) Poll[Unit] {
	id := operation.get().id
	kind := fixture.operations[id].kind
	if kind == .timer {
		fixture.timer_wakes << id
		if !fixture.ready_timers[id] { return Poll[Unit]{} }
		return ready(Unit{})
	}
	if kind == .key_store || kind == .key_load {
		if fixture.hold_keys { return Poll[Unit]{} }
		if fixture.key_error { return Poll[Unit]{ state: .failed, error_value: Failure{ message: 'key failure', chain: 'credentials: key failure' } } }
		fixture.key_url = fixture.operations[id].url.clone()
		if kind == .key_store {
			for fixture.keys.len > 0 { drop_owned(fixture.keys.pop()) }
			if fixture.operations[id].key.present { fixture.keys << core.shared_string(fixture.operations[id].key.value.clone()) }
		}
		return ready(Unit{})
	}
	if kind == .cache_store {
		if fixture.hold_store { return Poll[Unit]{} }
		if fixture.store_error { return Poll[Unit]{ state: .failed, error_value: Failure{ message: 'disk full', chain: 'cache: disk full' } } }
		return ready(Unit{})
	}
	return ready(Unit{})
}

fn (mut fixture Fixture) observe_settings(state WeakCell[State]) { fixture.settings_observers << state }
fn (mut fixture Fixture) observe_state(state WeakCell[State], view WeakCell[ConfigurationView]) { fixture.state_observers << state; fixture.view_observers << view }
fn (mut fixture Fixture) notify(id u64) { fixture.notifications << id }
fn (mut fixture Fixture) spawn(work Work) arc.Arc[Resource] {
	token := fixture.native()
	fixture.jobs << Scheduled{ token: token.downgrade(), work: work }
	return token
}
fn (mut fixture Fixture) spawn_in_window(work Work) arc.Arc[Resource] { fixture.events << 'window-spawn'; return fixture.spawn(work) }
fn (mut fixture Fixture) detach_native(task arc.Arc[Resource]) { fixture.detached_native << task }
fn (mut fixture Fixture) detach(task Task, log_errors bool) { assert !log_errors; fixture.detached_tasks << task }
fn (mut fixture Fixture) register_task_wake(task &arc.Arc[Resource]) { fixture.task_wakes << task.get().id }

fn (mut fixture Fixture) load_cached(fs arc.Arc[Resource], path string, executor arc.Arc[Resource]) arc.Arc[Resource] {
	drop_owned(fs); drop_owned(executor)
	fixture.events << 'load-cache:${path}'
	return fixture.operation(.cache_load, path, Text{})
}
fn (mut fixture Fixture) poll_cached(_ &arc.Arc[Resource]) Poll[CachedCatalog] {
	if fixture.hold_cache { return Poll[CachedCatalog]{} }
	if fixture.cache_load_error { return failed[CachedCatalog]('cache read failed') }
	return ready(CachedCatalog{ present: fixture.cached.present, catalog: fixture.cached.catalog.clone(), fresh: fixture.cached.fresh })
}
fn (mut fixture Fixture) fetch_catalog(_ &arc.Arc[Resource], _ &arc.Arc[Resource], url &string) arc.Arc[Resource] {
	fixture.fetch_urls << url.clone()
	return fixture.operation(.fetch, url.clone(), Text{})
}
fn (mut fixture Fixture) poll_catalog(_ &arc.Arc[Resource]) Poll[string] {
	if fixture.hold_fetch { return Poll[string]{} }
	if fixture.fetch_error { return Poll[string]{ state: .failed, error_value: Failure{ message: 'network failed', chain: 'fetch: network failed' } } }
	return ready(fixture.catalog.clone())
}
fn (mut fixture Fixture) parse_model_catalog(catalog &string, subscription Subscription, available_models ?[]string) ![]DiscoveredModel {
	assert available_models == none
	fixture.parsed << '${*catalog}:${subscription.id_prefix()}'
	if *catalog == 'bad' || (*catalog == 'bad-go' && subscription == .go) { return Failure{ message: 'bad catalog', chain: 'catalog: ${subscription.display_name()} invalid' } }
	return [discovered('${*catalog}-${subscription.id_prefix()}', .open_ai_chat, [wire.ReasoningEffort.none, .low, .high], true)]
}
fn (mut fixture Fixture) decode_catalog_object(_ &string) !map[string]wire.JsonValue {
	if fixture.decode_error { return error('decode catalog failed') }
	return { 'opencode': fixture_json('{"source":"zen"}'), 'opencode-go': fixture_json('{"source":"go"}'), 'unrelated': fixture_json('{"private":true}') }
}
fn (mut fixture Fixture) encode_catalog_object(catalog &map[string]wire.JsonValue) !string {
	if fixture.encode_error { return error('encode catalog failed') }
	fixture.stored_objects << catalog.clone()
	return '{"encoded":true}'
}
fn (mut fixture Fixture) store_cached(_ &arc.Arc[Resource], path string, catalog string) arc.Arc[Resource] {
	assert catalog == '{"encoded":true}'
	fixture.stored_paths << path.clone()
	return fixture.operation(.cache_store, path, Text{})
}
fn (mut fixture Fixture) timer(_ &arc.Arc[Resource], seconds u64) arc.Arc[Resource] {
	assert seconds == 3600
	timer := fixture.operation(.timer, '', Text{})
	fixture.timers << timer.get().id
	return timer
}
fn (mut fixture Fixture) log_warning(message string) { fixture.warnings << message }
fn (mut fixture Fixture) log_error(message string) { fixture.errors << message }
fn (mut fixture Fixture) new_rate_limiters() arc.Arc[Resource] { return fixture.native() }
fn (mut fixture Fixture) limiter_for_model(_ &arc.Arc[Resource], id &string) arc.Arc[Resource] { fixture.limiter_ids << id.clone(); return fixture.native() }
fn (mut fixture Fixture) acquire_limiter(_ &arc.Arc[Resource]) arc.Arc[Resource] { return fixture.operation(.permit, '', Text{}) }
fn (mut fixture Fixture) poll_permit(_ &arc.Arc[Resource]) Poll[Granted] {
	if fixture.hold_permit { return Poll[Granted]{} }
	permit := fixture.native()
	fixture.permit_weaks << permit.downgrade()
	return ready(Granted{ owners: [permit] })
}
fn (mut fixture Fixture) new_language_model(init ModelInit) LanguageModel {
	return LanguageModel{ id: init.id, name: init.name, provider_id: init.provider_id, provider_name: init.provider_name, telemetry_id: init.telemetry_id, max_token_count: init.max_tokens, native_defaults: fixture_json('{"retained":true}') }
}
fn (mut fixture Fixture) random_u64() u64 { fixture.random_calls++; return fixture.random_value }
fn (mut fixture Fixture) user_agent(_ &arc.Arc[Resource]) Text { return some_text('test-user-agent'.clone()) }
fn (mut fixture Fixture) proxy(_ &arc.Arc[Resource]) Text { return some_text('http://proxy.test'.clone()) }
fn (mut fixture Fixture) send_http(_ &arc.Arc[Resource], request HttpRequest) arc.Arc[Resource] {
	fixture.sent_headers << request.headers.clone()
	uri := request.uri.clone()
	fixture.forwarded_requests << request
	return fixture.operation(.http, uri, Text{})
}
fn (mut fixture Fixture) start_completion(client arc.Arc[InjectHeaderClient], config CompletionConfig, request LanguageModelRequest) arc.Arc[Resource] {
	fixture.completion_records << CompletionRecord{ model: config.model.model.clone(), url: config.api_url.clone(), key: config.api_key.str(), pid: config.provider_id.clone(), pname: config.provider_name.clone(), headers: config.custom_headers.clone() }
	fixture.completion_requests << request.native.to_json()
	native := client.get().send(HttpRequest{ method: 'POST', uri: config.api_url.clone(), headers: config.custom_headers.clone() }, mut fixture)
	drop_owned(native)
	drop_owned(client)
	return fixture.operation(.completion, '', Text{})
}
fn (mut fixture Fixture) poll_completion(_ &arc.Arc[Resource]) StreamStartPoll {
	if fixture.hold_completion { return StreamStartPoll{} }
	if fixture.completion_error { return StreamStartPoll{ state: .failed, error_value: core.LanguageModelCompletionError{ kind: .http_send, provider: provider_name, host: 'upstream', cause: 'offline' } } }
	stream := fixture.native()
	fixture.stream_weaks << stream.downgrade()
	return StreamStartPoll{ state: .ready, streams: [stream] }
}
fn (mut fixture Fixture) stream_in_background(stream CompletionStream, executor arc.Arc[Resource]) arc.Arc[Resource] {
	fixture.background_calls++
	drop_owned(executor)
	receiver := fixture.native()
	fixture.background_producers << BackgroundProducer{ receiver: receiver.downgrade(), stream: stream }
	return receiver
}
fn (mut fixture Fixture) poll_stream(_ &arc.Arc[Resource]) EventPoll { return EventPoll{ state: if fixture.stream_ends { .ended } else { .pending } } }
fn (mut fixture Fixture) new_input_field(placeholder &string, label &string) arc.Arc[Resource] { fixture.input_placeholder = placeholder.clone(); fixture.input_label = label.clone(); return fixture.native() }
fn (mut fixture Fixture) input_text(_ &arc.Arc[Resource]) string { return fixture.input.clone() }
fn (mut fixture Fixture) set_input_text(_ &arc.Arc[Resource], text string) { fixture.input = text }
fn (mut fixture Fixture) update_subscription_setting(fs arc.Arc[Resource], patch SettingsPatch) { drop_owned(fs); fixture.patches << patch }
fn (mut fixture Fixture) entity_dropped_error() Failure { return Failure{ message: 'entity dropped' } }

fn (mut fixture Fixture) step() {
	mut old := []Scheduled{}
	for fixture.jobs.len > 0 { old << fixture.jobs.pop() }
	mut completed := []u64{}
	for old.len > 0 {
		mut job := old.pop()
		mut running := job.token.upgrade() or { drop_owned(job); continue }
		id := running.get().id
		done := job.work.poll(mut fixture)
		running.drop()
		if done { completed << id; drop_owned(job) } else { fixture.jobs << job }
	}
	mut natives := []arc.Arc[Resource]{}
	for fixture.detached_native.len > 0 {
		mut owner := fixture.detached_native.pop()
		if owner.get().id in completed { owner.drop() } else { natives << owner }
	}
	fixture.detached_native = natives
	mut tasks := []Task{}
	for fixture.detached_tasks.len > 0 {
		mut task := fixture.detached_tasks.pop()
		if task.poll(mut fixture).state == .pending { tasks << task } else { task.drop() }
	}
	fixture.detached_tasks = tasks
}

fn (mut fixture Fixture) cleanup() {
	for fixture.jobs.len > 0 { drop_owned(fixture.jobs.pop()) }
	for fixture.detached_tasks.len > 0 { drop_owned(fixture.detached_tasks.pop()) }
	release_resources(mut fixture.detached_native)
	for fixture.keys.len > 0 { drop_owned(fixture.keys.pop()) }
	for fixture.background_producers.len > 0 { drop_owned(fixture.background_producers.pop()) }
	for fixture.forwarded_requests.len > 0 { drop_owned(fixture.forwarded_requests.pop()) }
}

fn fixture_json(raw string) wire.JsonValue { return wire.json_value(&raw) or { panic(err) } }

fn (mut fixture Fixture) drive_background() {
	mut pending := []BackgroundProducer{}
	for fixture.background_producers.len > 0 {
		mut producer := fixture.background_producers.pop()
		mut receiver := producer.receiver.upgrade() or { drop_owned(producer); continue }
		ended := producer.stream.poll_next(mut fixture).state == .ended
		receiver.drop()
		if ended { drop_owned(producer) } else { pending << producer }
	}
	fixture.background_producers = pending
}
fn discovered(name string, protocol ApiProtocol, levels []wire.ReasoningEffort, thinking bool) DiscoveredModel {
	return DiscoveredModel{ model: Model{ name: name, max_tokens: 100000, max_output_tokens: 8192, protocol: protocol, reasoning_effort_levels: levels }, supports_images: true, supports_thinking: thinking }
}
fn provider_for(mut host Fixture) Provider { return new_provider(host.native(), host.native(), mut host) }
fn authorize(mut host Fixture) { host.keys << core.shared_string('key'.clone()) }
fn install(provider &Provider, discovered_model DiscoveredModel, subscription Subscription) {
	mut guard := provider.state.read()
	mut state := unsafe { guard.get() }
	apply_discovery_results(mut state.discovered_models, DiscoveryResults{ entries: [DiscoveryResult{ subscription: subscription, ok: true, models: [discovered_model] }] })
	guard.drop()
}
fn is_alive(weak &arc.Weak[Resource]) bool {
	mut owner := weak.upgrade() or { return false }
	owner.drop()
	return true
}

fn test_effort_defaults_capabilities_and_model_identity() {
	mut host := Fixture{}
	for efforts in [[wire.ReasoningEffort.none, .low, .max, .high, .medium], [wire.ReasoningEffort.max], [wire.ReasoningEffort.low, .medium], [wire.ReasoningEffort.none]] {
		remote := discovered('claude'.clone(), .anthropic, efforts.clone(), true)
		model := language_model(&remote, .go, mut host)
		assert model.id == 'go/claude' && model.name == 'Go: claude' && model.telemetry_id == 'opencode/go/claude'
		assert model.provider_id == 'opencode' && model.provider_name == 'OpenCode'
		assert model.supports_tools && model.supports_images && model.supports_thinking
		assert model.supports_disabling_thinking == (wire.ReasoningEffort.none in efforts)
		assert model.native_defaults.to_json() == '{"retained":true}'
		if efforts.len == 5 { assert model.supported_effort_levels[2].is_default && model.supported_effort_levels[2].value.str() == 'high' }
		if efforts.len == 1 && efforts[0] == .max { assert model.supported_effort_levels[0].is_default }
		if efforts.len == 1 && efforts[0] == .none { assert model.supported_effort_levels.len == 0 }
	}
	google := discovered('gemini', .google, [], false)
	model := language_model(&google, .zen, mut host)
	assert model.tool_choice_auto && model.tool_choice_any && !model.tool_choice_none
	name, value := reasoning_effort_display(.xhigh)
	assert name == 'XHigh' && value == 'xhigh'
}

fn test_catalog_merges_subscriptions_in_sorted_order_and_settings_override() {
	mut host := Fixture{ configuration: OpenCodeSettings{ show_zen_models: true, show_go_models: true, available_models: [AvailableModel{ name: 'same', max_tokens: 7 }, AvailableModel{ name: 'same', max_tokens: 9, reasoning_effort_levels: [wire.ReasoningEffort.none, .high] }, AvailableModel{ name: 'custom', subscription: Subscription.go, protocol: ApiProtocol.google, max_tokens: 11 }] } }
	defer { host.cleanup() }
	provider := provider_for(mut host)
	install(&provider, discovered('same', .anthropic, [], false), .zen)
	install(&provider, discovered('same', .anthropic, [], false), .go)
	models := provider.opencode_models(mut host)
	assert models.map(it.id) == ['go/custom', 'go/same', 'zen/same']
	assert models[2].model.model.max_tokens == 9 && models[2].model.model.protocol == .open_ai_chat
	assert models[2].model.supports_images && models[2].model.supports_thinking
	assert models[0].model.model.protocol == .google
	assert provider.provided_models(mut host).map(it.id) == ['go/custom', 'go/same', 'zen/same']
	host.configuration = OpenCodeSettings{ show_zen_models: true, show_go_models: false }
	assert provider.opencode_models(mut host).map(it.id) == ['zen/same']
	missing := LanguageModel{ id: 'go/same', provider_name: 'Retained provider' }
	if _ := provider.config(&missing, mut host) { assert false } else {
		assert err is core.LanguageModelCompletionError
		if err is core.LanguageModelCompletionError { assert err.kind == .model_unavailable && err.provider == 'Retained provider' && err.model_name == 'go/same' }
	}
}

fn test_provider_metadata_custom_url_suffix_and_current_key_scope() {
	mut host := Fixture{}
	defer { host.cleanup() }
	authorize(mut host)
	provider := provider_for(mut host)
	assert provider.id() == 'opencode' && provider.name() == 'OpenCode' && provider.icon() == 'AiOpenCode'
	assert provider.default_model() == none && provider.default_fast_model() == none
	remote := discovered('m', .google, [], false)
	assert provider.base_api_url(&remote, .zen, mut host) == opencode_api_url
	assert provider.base_api_url(&remote, .go, mut host) == opencode_api_url + '/go'
	host.configuration = OpenCodeSettings{ api_url: 'https://custom.test///', show_zen_models: true }
	assert provider.base_api_url(&remote, .go, mut host) == 'https://custom.test/go'
	override := DiscoveredModel{ model: Model{ custom_model_api_url: some_text('https://override.test///') } }
	assert provider.base_api_url(&override, .go, mut host) == 'https://override.test///'
	assert provider.current_api_key(mut host).keys.len == 0
	assert provider.is_authenticated(mut host)
	host.configuration = OpenCodeSettings{ show_zen_models: true }
	keys := provider.current_api_key(mut host)
	assert keys.keys[0].str() == 'key'
	mut entity := provider.observable_entity() or { panic('entity') }
	assert entity.strong_count() == 2
	entity.drop()
}

fn test_set_key_clears_discovery_then_restarts_only_after_success() {
	mut host := Fixture{ hold_keys: true }
	defer { host.cleanup() }
	authorize(mut host)
	provider := provider_for(mut host)
	install(&provider, discovered('old', .anthropic, [], false), .zen)
	mut task := set_api_key(&provider.state, some_text('replacement'.clone()), mut host)
	assert host.key_changes[0].value == 'replacement' && host.notifications.len == 1
	assert provider.opencode_models(mut host).len == 0
	assert task.poll(mut host).state == .pending && host.task_wakes.len == 1
	host.step()
	assert host.fetch_urls.len == 0
	host.hold_keys = false
	host.step()
	assert task.poll(mut host).state == .ready
	mut guard := provider.state.read()
	assert guard.get().fetch_models_task.len == 1 && guard.get().refresh_models_task.len == 1
	guard.drop()
	assert host.keys[0].str() == 'replacement'
	task.drop()
}

fn test_authentication_failure_preserves_discovery_and_error_identity() {
	mut host := Fixture{ key_error: true }
	defer { host.cleanup() }
	provider := provider_for(mut host)
	install(&provider, discovered('old', .anthropic, [], false), .zen)
	mut task := provider.authenticate(mut host)
	host.step()
	outcome := task.poll(mut host)
	assert outcome.state == .failed && outcome.error_value.full() == 'credentials: key failure'
	assert provider.opencode_models(mut host)[0].id == 'zen/old'
	assert host.fetch_urls.len == 0 && host.timers.len == 0
	task.drop()
}

fn test_settings_observer_reauthenticates_only_when_effective_url_changes() {
	mut host := Fixture{ hold_keys: true }
	defer { host.cleanup() }
	provider := provider_for(mut host)
	install(&provider, discovered('old', .anthropic, [], false), .zen)
	settings_changed(&provider.state, mut host)
	assert host.events.len == 0 && host.notifications.len == 1
	host.configuration = OpenCodeSettings{ api_url: 'https://changed.test', show_zen_models: true }
	settings_changed(&provider.state, mut host)
	assert host.events == ['load-key'] && host.detached_tasks.len == 1
	assert provider.opencode_models(mut host).len == 0 && host.notifications.len == 2
	mut guard := provider.state.read()
	assert guard.get().last_api_url == 'https://changed.test'
	guard.drop()
}

fn test_fresh_cache_populates_both_subscriptions_without_network() {
	mut host := Fixture{ cached: CachedCatalog{ present: true, catalog: 'cached'.clone(), fresh: true } }
	defer { host.cleanup() }
	authorize(mut host)
	provider := provider_for(mut host)
	provider.refresh_models(mut host)
	assert host.events.len == 0 && host.fetch_urls.len == 0 && host.timers.len == 0
	host.step()
	assert provider.opencode_models(mut host).map(it.id) == ['go/cached-go', 'zen/cached-zen']
	assert host.fetch_urls.len == 0 && host.timers.len == 1
	assert host.parsed.filter(it == 'cached:zen').len == 2 && host.parsed.filter(it == 'cached:go').len == 2
	mut guard := provider.state.read()
	assert guard.get().fetch_models_task.len == 0 && guard.get().refresh_models_task.len == 1
	assert guard.get().cache_path == '/tmp/root/opencode/models.json'
	guard.drop()
	assert host.notifications.len == 1
}

fn test_stale_cache_survives_refresh_failure_and_records_both_errors() {
	mut host := Fixture{ cached: CachedCatalog{ present: true, catalog: 'cached', fresh: false }, fetch_error: true }
	defer { host.cleanup() }
	authorize(mut host)
	provider := provider_for(mut host)
	provider.refresh_models(mut host)
	host.step()
	assert provider.opencode_models(mut host).map(it.id) == ['go/cached-go', 'zen/cached-zen']
	assert host.fetch_urls == [rich_model_catalog_url] && host.stored_paths.len == 0
	assert host.warnings == ['Failed to fetch OpenCode Zen models: fetch: network failed', 'Failed to fetch OpenCode Go models: fetch: network failed']
	mut guard := provider.state.read()
	assert guard.get().discovered_models[0].errors[0].str() == 'fetch: network failed'
	assert guard.get().discovered_models[1].errors[0].str() == 'fetch: network failed'
	guard.drop()
	assert host.notifications.len == 2
}

fn test_invalid_fresh_cache_is_ignored_and_success_cache_keeps_only_opencode() {
	mut host := Fixture{ cached: CachedCatalog{ present: true, catalog: 'bad-go', fresh: true } }
	defer { host.cleanup() }
	authorize(mut host)
	provider := provider_for(mut host)
	provider.refresh_models(mut host)
	host.step()
	assert provider.opencode_models(mut host).map(it.id) == ['go/network-go', 'zen/network-zen']
	assert host.fetch_urls.len == 1 && host.warnings.len == 0
	assert host.stored_objects.len == 1 && host.stored_objects[0].len == 2
	assert 'opencode' in host.stored_objects[0] && 'opencode-go' in host.stored_objects[0]
	assert 'unrelated' !in host.stored_objects[0]
	assert host.stored_paths == ['/tmp/root/opencode/models.json']
}

fn test_partial_catalog_failure_updates_success_and_preserves_failed_subscription() {
	mut host := Fixture{ catalog: 'bad-go' }
	defer { host.cleanup() }
	authorize(mut host)
	provider := provider_for(mut host)
	install(&provider, discovered('old-go', .anthropic, [], false), .go)
	provider.refresh_models(mut host)
	host.step()
	assert provider.opencode_models(mut host).map(it.id) == ['go/old-go', 'zen/bad-go-zen']
	assert host.stored_paths.len == 0
	assert host.warnings == ['Failed to fetch OpenCode Go models: catalog: Go invalid']
}

fn test_cache_store_failures_are_warnings_and_do_not_hide_success() {
	for mode in ['decode', 'encode', 'store'] {
		mut host := Fixture{ decode_error: mode == 'decode', encode_error: mode == 'encode', store_error: mode == 'store' }
		authorize(mut host)
		provider := provider_for(mut host)
		provider.refresh_models(mut host)
		host.step()
		assert provider.opencode_models(mut host).len == 2
		assert host.warnings.len == 1 && host.warnings[0].starts_with('Failed to cache OpenCode model catalog: ')
		if mode == 'store' { assert host.warnings[0].ends_with('cache: disk full') }
		host.cleanup()
	}
}

fn test_periodic_refresh_arms_and_polls_every_next_timer_before_pending() {
	mut host := Fixture{}
	defer { host.cleanup() }
	authorize(mut host)
	provider := provider_for(mut host)
	provider.refresh_models(mut host)
	host.step()
	assert host.timers.len == 1 && host.timers[0] in host.timer_wakes
	assert host.fetch_urls.len == 1
	for index in 0 .. 2 {
		host.ready_timers[host.timers[index]] = true
		host.step()
		assert host.timers.len == index + 2
		assert host.timers[index + 1] in host.timer_wakes
		assert host.fetch_urls.len == index + 2
	}
	assert host.events.filter(it.starts_with('load-cache:')).len == 1
}

fn test_restart_without_key_cancels_pending_discovery_and_notifies() {
	mut host := Fixture{ hold_fetch: true }
	defer { host.cleanup() }
	authorize(mut host)
	provider := provider_for(mut host)
	provider.refresh_models(mut host)
	host.step()
	mut guard := provider.state.read()
	old_fetch := guard.get().fetch_models_task[0].downgrade()
	old_timer := guard.get().refresh_models_task[0].downgrade()
	guard.drop()
	for host.keys.len > 0 { drop_owned(host.keys.pop()) }
	provider.refresh_models(mut host)
	assert !is_alive(&old_fetch) && !is_alive(&old_timer)
	host.step()
	assert host.jobs.len == 0 && host.notifications.len == 1
}

fn test_session_header_validation_and_injection_replace_reserved_header() {
	mut host := Fixture{}
	defer { host.cleanup() }
	for input in [Text{}, some_text(''), some_text('bad\nvalue'), some_text('bad\u007fvalue')] {
		assert opencode_session_header_value(&input, mut host).bytestr() == '123456789'
	}
	for input in [some_text('conversation-123'), some_text('\t spaced '), some_text('café')] {
		assert opencode_session_header_value(&input, mut host).bytestr() == input.value
	}
	assert host.random_calls == 4
	client := InjectHeaderClient{ inner: host.native(), name: session_header_name, value: 'chosen'.bytes() }
	assert client.user_agent(mut host).value == 'test-user-agent' && client.proxy(mut host).value == 'http://proxy.test'
	operation := client.send(HttpRequest{ uri: 'https://target', headers: [wire.header('X-OpenCode-Session', 'old'), wire.header('Other', 'kept'), wire.header('x-opencode-session', 'old2')] }, mut host)
	drop_owned(operation)
	assert host.sent_headers[0].len == 2
	assert host.sent_headers[0][0].name == 'Other' && host.sent_headers[0][1].value.bytestr() == 'chosen'
}

fn test_header_injection_preserves_exclusive_native_request_body_and_parts() {
	mut host := Fixture{}
	defer { host.cleanup() }
	before := released_native_requests
	client := InjectHeaderClient{ inner: host.native(), name: session_header_name, value: 'owned-session'.bytes() }
	request := HttpRequest{ method: 'POST', uri: 'https://native.test', native_requests: [native_request(777, release_native_request)] }
	operation := client.send(request, mut host)
	assert released_native_requests == before
	assert host.forwarded_requests[0].native_requests.len == 1
	assert host.forwarded_requests[0].native_requests[0].id == 777
	assert host.forwarded_requests[0].headers[0].value.bytestr() == 'owned-session'
	drop_owned(host.forwarded_requests.pop())
	assert released_native_requests == before + 1
	drop_owned(operation)
}

fn test_completion_captures_configuration_limiter_and_protocol_background_rule() {
	for protocol in [ApiProtocol.anthropic, .open_ai_responses, .open_ai_chat, .google] {
		mut host := Fixture{ configuration: OpenCodeSettings{ show_go_models: true, custom_headers: [wire.header('x-opencode-session', 'untrusted'), wire.header('Extra', 'yes')] } }
		authorize(mut host)
		provider := provider_for(mut host)
		install(&provider, discovered('remote'.clone(), protocol, [], false), .go)
		model := LanguageModel{ id: 'go/remote', provider_name: provider_name }
		mut future := provider.stream_completion(&model, LanguageModelRequest{ thread_id: some_text('thread-42'), native: fixture_json('{"question":"hello"}') }, mut host)
		assert host.completion_records.len == 0
		host.configuration = OpenCodeSettings{ api_url: 'https://later.test' }
		mut outcome := future.poll(mut host)
		assert outcome.state == .ready
		assert host.completion_records[0].url == opencode_api_url + '/go' && host.completion_records[0].key == 'key'
		assert host.completion_records[0].pid == provider_id && host.completion_records[0].pname == provider_name
		assert host.completion_requests == ['{"question":"hello"}']
		assert host.sent_headers[0].last().value.bytestr() == 'thread-42'
		assert host.limiter_ids == ['go/remote']
		assert host.background_calls == if protocol == .google { 0 } else { 1 }
		assert is_alive(&host.permit_weaks[0]) && is_alive(&host.stream_weaks[0])
		if protocol != .google {
			// Producer completion releases the permit before receiver consumption.
			host.stream_ends = true
			host.drive_background()
			assert !is_alive(&host.permit_weaks[0]) && !is_alive(&host.stream_weaks[0])
		}
		host.stream_ends = true
		assert outcome.streams[0].poll_next(mut host).state == .ended
		if protocol == .google { assert is_alive(&host.permit_weaks[0]) && is_alive(&host.stream_weaks[0]) }
		outcome.streams[0].drop()
		assert !is_alive(&host.permit_weaks[0]) && !is_alive(&host.stream_weaks[0])
		future.drop()
		host.cleanup()
	}
}

fn test_completion_unavailable_missing_key_failure_and_cancellation_cleanup() {
	mut host := Fixture{}
	defer { host.cleanup() }
	provider := provider_for(mut host)
	model := LanguageModel{ id: 'zen/remote', provider_name: provider_name }
	mut unavailable := provider.stream_completion(&model, LanguageModelRequest{}, mut host)
	assert unavailable.poll(mut host).error_value.kind == .model_unavailable
	assert host.limiter_ids.len == 0
	install(&provider, discovered('remote', .anthropic, [], false), .zen)
	mut missing := provider.stream_completion(&model, LanguageModelRequest{}, mut host)
	assert missing.poll(mut host).error_value.kind == .no_api_key
	assert host.completion_records.len == 0
	authorize(mut host)
	host.hold_permit = true
	mut cancelled := provider.stream_completion(&model, LanguageModelRequest{}, mut host)
	assert cancelled.poll(mut host).state == .pending
	cancelled.drop()
	assert host.completion_records.len == 0
	host.hold_permit = false
	host.completion_error = true
	mut failed_future := provider.stream_completion(&model, LanguageModelRequest{}, mut host)
	outcome := failed_future.poll(mut host)
	assert outcome.state == .failed && outcome.error_value.kind == .http_send
	assert !is_alive(&host.permit_weaks[0])
}

fn test_background_receiver_cancellation_releases_producer_owned_permit() {
	mut host := Fixture{}
	defer { host.cleanup() }
	authorize(mut host)
	provider := provider_for(mut host)
	install(&provider, discovered('remote', .anthropic, [], false), .zen)
	model := LanguageModel{ id: 'zen/remote', provider_name: provider_name }
	mut future := provider.stream_completion(&model, LanguageModelRequest{}, mut host)
	mut outcome := future.poll(mut host)
	assert outcome.state == .ready && host.background_producers.len == 1
	assert is_alive(&host.permit_weaks[0])
	outcome.streams[0].drop()
	host.drive_background()
	assert host.background_producers.len == 0
	assert !is_alive(&host.permit_weaks[0]) && !is_alive(&host.stream_weaks[0])
}

fn test_provider_drop_cancels_weak_captured_tasks_and_releases_native_client() {
	mut host := Fixture{ hold_fetch: true }
	defer { host.cleanup() }
	authorize(mut host)
	client := host.native()
	weak_client := client.downgrade()
	provider := new_provider(client, host.native(), mut host)
	weak_state := provider.state.downgrade()
	provider.refresh_models(mut host)
	host.step()
	assert is_alive(&weak_client)
	drop_owned(provider)
	assert weak_state.upgrade() == none
	host.step()
	assert host.jobs.len == 0 && !is_alive(&weak_client)
}

fn test_configuration_load_task_registers_wake_and_render_preserves_controls() {
	mut host := Fixture{ hold_keys: true }
	defer { host.cleanup() }
	provider := provider_for(mut host)
	mut view := new_configuration_view(provider.state.clone(), mut host)
	assert host.input_placeholder == 'sk-00000000000000000000000000000000' && host.input_label == 'API key'
	mut guard := view.read()
	loading := render(guard.get(), mut host)
	assert loading.kind == .label && loading.text == 'Loading Credentials…'
	guard.drop()
	host.step()
	assert host.task_wakes.len > 0
	host.hold_keys = false
	for _ in 0 .. 4 { host.step() }
	mut read := view.read()
	ui := render(read.get(), mut host)
	assert ui.kind == .v_flex && ui.size_full && ui.gap == 2.5
	assert ui.children[0].text == 'OpenCode'
	assert ui.children[1].confirm == .save_key
	assert ui.children[1].children[2].kind == .input
	assert ui.children[3].children[1].click == .toggle_zen && ui.children[3].children[3].click == .toggle_go
	read.drop()
	view.drop()
}

fn test_configuration_save_reset_toggles_and_environment_card() {
	mut host := Fixture{ from_env: true, configuration: OpenCodeSettings{} }
	defer { host.cleanup() }
	authorize(mut host)
	provider := provider_for(mut host)
	mut view := new_configuration_view(provider.state.clone(), mut host)
	for _ in 0 .. 4 { host.step() }
	mut guard := view.read()
	ui := render(guard.get(), mut host)
	assert ui.children[1].children[2].kind == .configured_card && ui.children[1].children[2].disabled
	assert ui.children[1].children[2].text == 'API key set in OPENCODE_API_KEY environment variable'
	assert ui.children[1].children[2].tooltip.contains('unset the OPENCODE_API_KEY')
	assert ui.children[4].severity == .warning
	guard.drop()
	host.input = '\u00a0  '
	before := host.key_changes.len
	save_api_key(&view, mut host)
	assert host.key_changes.len == before && host.input != ''
	host.input = ' \u00a0 pasted-key \u3000'
	save_api_key(&view, mut host)
	assert host.input == '' && host.key_changes.len == before
	for _ in 0 .. 4 { host.step() }
	assert host.key_changes.last().value == 'pasted-key'
	reset_api_key(&view, mut host)
	for _ in 0 .. 4 { host.step() }
	assert !host.key_changes.last().present
	dispatch_action(&view, .toggle_go, true, mut host)
	assert host.patches[0].subscription == .go && host.patches[0].enabled
	assert host.patches[0].create_language_models && host.patches[0].create_opencode
	view.drop()
}
