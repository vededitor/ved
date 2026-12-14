module agentregistrystore

import sync.arc

const fixture_text_0 = 'macos'
const fixture_text_1 = 'aarch64'
const fixture_text_2 = 'windows'
const fixture_text_3 = 'x86_64'
const fixture_text_4 = 'linux'
const fixture_text_5 = 'freebsd'
const fixture_text_6 = 'riscv64'
const fixture_text_7 = '/agents/registry/icons'
const fixture_text_8 = 'absent'
const fixture_text_9 = 'one'
const fixture_text_10 = '/cache'
const fixture_text_11 = '\0\n\r\t"\\'
const fixture_text_12 = 'a\u0301'
const fixture_text_13 = '\u007f'
const fixture_text_14 = '🙂'

#include "@VMODROOT/modules/project/agentregistrystore/ownership_checks/resources.h"
fn C.agentregistrystore_reset()
fn C.agentregistrystore_release(u64)
fn C.agentregistrystore_release_count(int) int

struct FakeResponse implements IClone {
	status int = 200
	body []u8
	header_delay i64
	body_delay i64
	request_error string
	read_error string
}
struct RequestRecord { url string follow_redirects bool deadline i64 }
struct LogRecord { level LogLevel message string }
struct IconBatch { mut: jobs []IconJob }

struct FakeHost {
mut:
	now i64
	os_name string = 'linux'
	arch string = 'x86_64'
	musl bool
	probe_count int
	files map[string][]u8
	created []string
	writes []string
	loads []string
	requests []RequestRecord
	responses map[string]FakeResponse
	inflight map[u64]FakeResponse
	next_response u64
	failures map[string]string
	logs []LogRecord
	completion_order []int
}

fn (mut host FakeHost) now_ms() i64 { return host.now }
fn (mut _ FakeHost) external_agents_dir() !string { return '/agents'.to_owned() }
fn (mut host FakeHost) platform() !Platform { return Platform{os: host.os_name.clone(), arch: host.arch.clone()} }
fn (mut host FakeHost) is_musl() !bool { host.probe_count++; return host.musl }
fn (mut host FakeHost) is_file(_ &Fs, path &string) !bool {
	key := 'exists:${*path}'
	if reason := host.failures[key] { return error(reason) }
	return *path in host.files
}
fn (mut host FakeHost) load_bytes(_ &Fs, path &string) ![]u8 {
	host.loads << path.clone()
	key := 'load:${*path}'
	if reason := host.failures[key] { return error(reason) }
	return host.files[*path].clone()
}
fn (mut host FakeHost) create_dir(_ &Fs, path &string) ! {
	key := 'mkdir:${*path}'
	if reason := host.failures[key] { return error(reason) }
	host.created << path.clone()
}
fn (mut host FakeHost) write(_ &Fs, path &string, bytes &[]u8) ! {
	key := 'write:${*path}'
	if reason := host.failures[key] { return error(reason) }
	host.writes << path.clone()
	host.files[*path] = bytes.clone()
}
fn fake_response_release(_ u64) {}
fn (mut host FakeHost) get(_ &HttpClient, url &string, follow bool, deadline i64) !ResponseHead {
	host.requests << RequestRecord{url: url.clone(), follow_redirects: follow, deadline: deadline}
	response := if item := host.responses[*url] { item.clone() } else { FakeResponse{status: 404, body: 'not found'.bytes()} }
	host.now += response.header_delay
	if response.request_error != '' { return error(response.request_error) }
	if host.now >= deadline { return error('request deadline') }
	host.next_response++
	status := response.status
	host.inflight[host.next_response] = response
	return ResponseHead{status: status, resource: NativeResource{id: host.next_response, release: fake_response_release}}
}
fn (mut host FakeHost) read_body(response ResponseHead, deadline i64) ![]u8 {
	value := host.inflight[response.resource.id].clone()
	host.inflight.delete(response.resource.id)
	host.now += value.body_delay
	if value.read_error != '' { return error(value.read_error) }
	if host.now >= deadline { return error('body deadline') }
	return value.body
}
fn (mut host FakeHost) join_icon_jobs(jobs []IconJob) ![]IconResult {
	mut pending := IconBatch{jobs: jobs}
	mut result := []IconResult{}
	// Exercise out-of-order completion: the local resolver must keep source order.
	for pending.jobs.len > 0 {
		job := pending.jobs.pop()
		host.completion_order << job.index
		result << run_icon_job(job, mut host)
	}
	return result
}
fn (mut host FakeHost) log(level LogLevel, message string) { host.logs << LogRecord{level: level, message: message} }

fn fake_fs() arc.Arc[Fs] { return arc.new(Fs{}) }
fn fake_http() arc.Arc[HttpClient] { return arc.new(HttpClient{}) }

fn index_bytes() []u8 {
	return '{"version":"1","agents":[{"id":"one","name":"One","version":"2","description":"First","repository":"https://example.test/repo","website":"https://example.test","license_url":"https://example.test/license","distribution":{"npx":{"package":"one","args":["--acp"],"env":{"A":"B"}}}}]}'.bytes()
}

fn entry(id string, icon ?string) RegistryEntry {
	return RegistryEntry{id: id, name: 'Name', version: '1', description: 'Desc', icon: icon,
		distribution: RegistryDistribution{npx: RegistryNpxDistribution{package: 'package'}}}
}

fn old_agent() RegistryAgent {
	return RegistryAgent(RegistryNpxAgent{metadata_value: RegistryAgentMetadata{id: 'old', name: 'Old'}, package: 'old-package'})
}

fn test_platform_keys() {
	assert platform_keys(&fixture_text_0, &fixture_text_1, false) == ['darwin-aarch64']
	assert platform_keys(&fixture_text_2, &fixture_text_3, false) == ['windows-x86_64']
	assert platform_keys(&fixture_text_4, &fixture_text_3, false) == ['linux-x86_64']
	assert platform_keys(&fixture_text_4, &fixture_text_1, true) == ['linux-aarch64-musl', 'linux-aarch64']
	assert platform_keys(&fixture_text_0, &fixture_text_1, true) == ['darwin-aarch64']
	assert platform_keys(&fixture_text_5, &fixture_text_3, false).len == 0
	assert platform_keys(&fixture_text_4, &fixture_text_6, false).len == 0
	assert platform_keys(&fixture_text_4, &fixture_text_3, true) == ['linux-x86_64-musl', 'linux-x86_64']
	assert platform_keys(&fixture_text_2, &fixture_text_1, false) == ['windows-aarch64']
	mut host := FakeHost{musl: true}
	assert current_platform_keys(true, mut host)! == ['linux-x86_64']
	assert host.probe_count == 0
	assert current_platform_keys(false, mut host)! == ['linux-x86_64-musl', 'linux-x86_64']
	assert host.probe_count == 1
}

fn test_required_json_fields_defaults_and_strict_types() {
	bytes := index_bytes()
	index := parse_registry(&bytes)!
	assert index.version == '1' && index.agents.len == 1
	assert index.agents[0].icon == none
	npx := index.agents[0].distribution.npx or { panic('missing npx') }
	assert npx.args == ['--acp'] && npx.env['A'] == 'B'
	for text in ['{}', '{"version":"1"}', '{"agents":[]}', '{"version":null,"agents":[]}',
		'{"version":1,"agents":[]}', '{"version":"1","agents":[{"id":"x"}]}',
		'{"version":"1","agents":null}'] {
		data := text.bytes()
		if _ := parse_registry(&data) { assert false, text }
	}
	invalid_utf8 := [u8(0xff)]
	if _ := parse_registry(&invalid_utf8) { assert false } else { assert err.msg().contains('UTF-8') }
	minimal := '{"version":"1","ignored":true,"agents":[{"id":"x","name":"X","version":"1","description":"","distribution":{"npx":{"package":"x"}}}]}'.bytes()
	parsed := parse_registry(&minimal)!
	distribution := parsed.agents[0].distribution.npx or { panic('missing npx') }
	assert distribution.args.len == 0 && distribution.env.len == 0
}

fn test_binary_preference_npx_fallback_and_unavailable_binary_retention() {
	bytes := '{"version":"1","agents":[
	{"id":"both","name":"Both","version":"1","description":"d","distribution":{"binary":{"linux-x86_64":{"archive":"a","cmd":"c","sha256":"hash","args":["arg"],"env":{"X":"Y"}}},"npx":{"package":"p"}}},
	{"id":"fallback","name":"Fallback","version":"1","description":"d","distribution":{"binary":{"darwin-aarch64":{"archive":"a","cmd":"c"}},"npx":{"package":"p"}}},
	{"id":"unsupported","name":"Unsupported","version":"1","description":"d","distribution":{"binary":{"darwin-aarch64":{"archive":"a","cmd":"c"}}}},
	{"id":"empty","name":"Empty","version":"1","description":"d","distribution":{"binary":{},"npx":{"package":"p"}}},
	{"id":"skip","name":"Skip","version":"1","description":"d","distribution":{}}
	]}'.bytes()
	mut host := FakeHost{}
	index := parse_registry(&bytes)!
	agents := build_registry_agents(fake_fs(), fake_http(), index, bytes.clone(), true, true, mut host)!
	assert agents.len == 4
	assert *agents[0].id() == 'both' && agents[0] is RegistryBinaryAgent
	assert agents[0].supports_current_platform()
	assert *agents[1].id() == 'fallback' && agents[1] is RegistryNpxAgent
	assert *agents[2].id() == 'unsupported' && !agents[2].supports_current_platform()
	assert agents[2] is RegistryBinaryAgent
	assert *agents[3].id() == 'empty' && agents[3] is RegistryNpxAgent
	assert host.files['/agents/registry/registry.json'] == bytes
	assert host.created == ['/agents/registry', '/agents/registry/icons']
	assert host.completion_order == [4, 3, 2, 1, 0]
	assert host.requests.len == 0
	binary := &agents[0]
	{
		target := binary.targets['linux-x86_64'].clone()
		assert target.archive == 'a' && target.cmd == 'c' && target.args == ['arg']
		assert target.sha256 or { '' } == 'hash' && target.env['X'] == 'Y'
	}
}

fn test_metadata_borrows_and_independent_clone() {
	bytes := index_bytes()
	mut host := FakeHost{}
	agents := build_registry_agents(fake_fs(), fake_http(), parse_registry(&bytes)!, bytes.clone(), false, true, mut host)!
	agent := &agents[0]
	assert *agent.id() == 'one' && *agent.name() == 'One'
	assert *agent.description() == 'First' && *agent.version() == '2'
	assert *(agent.repository() or { panic('repository') }) == 'https://example.test/repo'
	assert *(agent.website() or { panic('website') }) == 'https://example.test'
	assert *(agent.license_url() or { panic('license') }) == 'https://example.test/license'
	assert agent.icon_path() == none && agent.supports_current_platform()
	copy := agent.clone()
	assert *copy.id() == *agent.id()
	assert host.writes.len == 0 && host.created == ['/agents/registry']
}

fn test_icon_url_resolution_preserves_literal_prefix_rules() {
	for original, expected in {
		'https://example/icon': 'https://example/icon'
		'http://example/icon': 'http://example/icon'
		'././icons/a.svg': 'https://raw.githubusercontent.com/agentclientprotocol/registry/main/one/icons/a.svg'
		'/a.svg': 'https://raw.githubusercontent.com/agentclientprotocol/registry/main/one//a.svg'
		'.../a.svg': 'https://raw.githubusercontent.com/agentclientprotocol/registry/main/one/.../a.svg'
		'': 'https://raw.githubusercontent.com/agentclientprotocol/registry/main/one/'
	} {
		item := entry('one', original.clone())
		assert resolve_icon_url(&item) or { 'missing' } == expected
	}
	missing := entry('none', none)
	assert resolve_icon_url(&missing) == none
}

fn test_cached_icons_skip_network_and_fanout_keeps_original_order() {
	mut host := FakeHost{}
	host.files['/agents/registry/icons/second.svg'] = '<svg>cached</svg>'.bytes()
	items := [entry('first', 'https://example.test/first'), entry('second', './second.svg'), entry('none', none)]
	paths := resolve_icon_paths(&items, &fixture_text_7, false, fake_fs(), fake_http(), mut host)
	assert paths.len == 3 && paths[0].value == none && paths[2].value == none
	assert paths[1].value or { '' } == '/agents/registry/icons/second.svg'
	assert host.requests.len == 0 && host.completion_order == [2, 1, 0]
	assert host.writes.len == 0
}

fn test_icon_errors_are_isolated_and_server_errors_are_written() {
	mut host := FakeHost{}
	host.responses['https://example.test/first'] = FakeResponse{status: 404, body: 'missing'.bytes()}
	host.responses['https://example.test/second'] = FakeResponse{status: 503, body: '<svg>server body</svg>'.bytes()}
	host.failures['exists:/agents/registry/icons/third.svg'] = 'disk failure'
	items := [entry('first', 'https://example.test/first'), entry('second', 'https://example.test/second'), entry('third', './third.svg')]
	paths := resolve_icon_paths(&items, &fixture_text_7, true, fake_fs(), fake_http(), mut host)
	assert paths[0].value == none && paths[2].value == none
	assert paths[1].value or { '' } == '/agents/registry/icons/second.svg'
	assert host.files['/agents/registry/icons/second.svg'].bytestr() == '<svg>server body</svg>'
	assert host.logs.len == 2
	assert host.logs.any(it.level == .error && it.message == 'disk failure')
	assert host.logs.any(it.level == .warn && it.message.contains('icon status error 404'))
	assert host.requests[0].deadline == registry_icon_fetch_timeout_ms
	assert host.requests[0].follow_redirects
	before := host.requests.len
	second := entry('second', 'https://example.test/second')
	assert resolve_icon_path(&second, &fixture_text_7, true, fake_fs(), fake_http(), mut host)!.value != none
	assert host.requests.len == before
}

fn test_fetch_status_and_parse_error_context() {
	mut host := FakeHost{}
	host.responses[registry_url] = FakeResponse{status: 503, body: index_bytes()}
	accepted := fetch_registry_index(fake_http(), mut host)!
	assert accepted.index.agents.len == 1
	assert host.requests[0].url == registry_url && host.requests[0].deadline == registry_fetch_timeout_ms
	host.responses[registry_url] = FakeResponse{status: 400, body: [u8(0xff), `x`]}
	if _ := fetch_registry_index(fake_http(), mut host) { assert false }
	else { assert err.msg().contains('registry status error 400') && err.msg().contains('�x') }
	host.responses[registry_url] = FakeResponse{body: '{'.bytes()}
	if _ := fetch_registry_index(fake_http(), mut host) { assert false }
	else { assert err.msg().starts_with('parsing ACP registry:') }
}

fn test_request_and_response_read_share_one_deadline() {
	url := 'https://example.test/resource'
	mut host := FakeHost{}
	host.responses[url] = FakeResponse{header_delay: 10_000, body_delay: 20_001, body: 'x'.bytes()}
	if _ := fetch_url_body(fake_http(), &url, 30_000, mut host) { assert false }
	else { assert err.msg() == 'timed out after 30s while fetching ${url}' }
	assert host.requests[0].deadline == 30_000 && host.inflight.len == 0
	host.responses[url] = FakeResponse{header_delay: 30_001, body: 'x'.bytes()}
	if _ := fetch_url_body(fake_http(), &url, 30_000, mut host) { assert false }
	else { assert err.msg().contains('timed out after 30s') }
	host.responses[url] = FakeResponse{request_error: 'connect failed'}
	if _ := fetch_url_body(fake_http(), &url, 30_000, mut host) { assert false }
	else { assert err.msg() == 'requesting ${url}: connect failed' }
	host.responses[url] = FakeResponse{read_error: 'truncated body'}
	if _ := fetch_url_body(fake_http(), &url, 30_000, mut host) { assert false }
	else { assert err.msg() == 'reading response from ${url}: truncated body' }
	host.responses[url] = FakeResponse{header_delay: 4_000, body_delay: 5_999, body: 'ok'.bytes()}
	assert fetch_url_body(fake_http(), &url, 10_000, mut host)!.body.bytestr() == 'ok'
}

fn test_refresh_preserves_agents_on_error_and_throttles_from_start() {
	mut host := FakeHost{}
	mut store := new_store(fake_fs(), fake_http(), 7, true)
	store.set_agents([old_agent()])
	assert store.refresh(true, 100) == none
	assert store.last_refresh_time() == none && !store.is_fetching()
	job := store.refresh(false, 100) or { panic('refresh did not start') }
	assert store.is_fetching() && store.fetch_error() == none
	assert store.last_refresh_time() or { -1 } == 100
	assert store.refresh(false, 101) == none
	completion := run_job(job, mut host)
	assert store.complete(completion, mut host)
	assert !store.is_fetching() && store.fetch_error() != none
	assert store.agents().len == 1 && *(*store.agents())[0].id() == 'old'
	assert store.refresh_if_stale(false, 100 + refresh_throttle_ms - 1) == none
	host.responses[registry_url] = FakeResponse{body: index_bytes()}
	next := store.refresh_if_stale(false, 100 + refresh_throttle_ms) or { panic('stale refresh did not start') }
	assert store.fetch_error() == none
	assert store.complete(run_job(next, mut host), mut host)
	assert *(*store.agents())[0].id() == 'one' && store.fetch_error() == none
	assert store.notification_count() == 5
	assert store.agent(&fixture_text_8) == none
	found := store.agent(&fixture_text_9) or { panic('agent lookup failed') }
	assert *found.name() == 'One'
}

fn test_cached_job_absence_parse_failures_and_no_network() {
	mut host := FakeHost{}
	mut store := new_store(fake_fs(), fake_http(), 1, true)
	assert store.load_cached_registry(true) == none
	absent := store.load_cached_registry(false) or { panic('cache job') }
	assert store.complete(run_job(absent, mut host), mut host)
	assert store.notification_count() == 0
	host.files['/agents/registry/registry.json'] = '{'.bytes()
	invalid := store.load_cached_registry(false) or { panic('cache job') }
	assert store.complete(run_job(invalid, mut host), mut host)
	assert store.notification_count() == 0 && store.fetch_error() == none
	assert host.logs.last().message.starts_with('parsing cached registry:')
	host.files['/agents/registry/registry.json'] = index_bytes()
	valid := store.load_cached_registry(false) or { panic('cache job') }
	assert store.complete(run_job(valid, mut host), mut host)
	assert store.agents().len == 1 && store.notification_count() == 1
	assert host.created == ['/agents/registry'] && host.writes.len == 0 && host.requests.len == 0
}

fn test_global_initialization_shared_identity_and_late_completion() {
	mut host := FakeHost{}
	mut app := RegistryApp{}
	assert try_global(&app) == none
	first := init_global(mut app, fake_fs(), fake_http(), false, true, mut host)
	second := init_global(mut app, fake_fs(), fake_http(), false, true, mut host)
	third := global(&app)
	assert arc.ptr_eq(&first, &second) && arc.ptr_eq(&first, &third)
	assert app.pending_job_count() == 2
	assert !app.refresh(false, 2)
	cache_job := app.take_job() or { panic('cache') }
	refresh_job := app.take_job() or { panic('refresh') }
	assert cache_job.kind == .cached && refresh_job.kind == .refresh
	assert app.take_job() == none
	assert app.complete(run_job(cache_job, mut host), mut host)
	old_completion := run_job(refresh_job, mut host)
	app.clear_global()
	assert app.complete(old_completion, mut host)
	assert first.get().snapshot().fetch_error != none
	replacement := init_test_global(mut app, [old_agent()])
	assert replacement.get().generation != first.get().generation
	store := app.current_store() or { panic('store') }
	assert store.agents.len == 1 && *store.agents[0].id() == 'old'
}

fn test_global_disabled_ai_stays_idle() {
	mut app := RegistryApp{}
	mut host := FakeHost{}
	entity := init_global(mut app, fake_fs(), fake_http(), true, true, mut host)
	assert entity.get().generation == 1
	assert app.pending_job_count() == 0
	assert !app.refresh_if_stale(true, 0)
	assert app.refresh_if_stale(false, 0)
	assert app.pending_job_count() == 1
}

fn record_release(id u64) { C.agentregistrystore_release(id) }

fn shared_service_scope() {
	fs := arc.new(Fs{resource: NativeResource{id: 1, release: record_release}})
	http := arc.new(HttpClient{resource: NativeResource{id: 2, release: record_release}})
	mut store := new_store(fs.clone(), http.clone(), 1, true)
	assert fs.strong_count() == 2 && http.strong_count() == 2
	job := store.refresh(false, 0) or { panic('job') }
	assert fs.strong_count() == 3 && http.strong_count() == 3
	mut host := FakeHost{}
	_ := run_job(job, mut host)
	assert fs.strong_count() == 2 && http.strong_count() == 2
	assert C.agentregistrystore_release_count(1) == 0
}

fn test_shared_service_drop_occurs_once_after_last_owner() {
	C.agentregistrystore_reset()
	shared_service_scope()
	assert C.agentregistrystore_release_count(1) == 1
	assert C.agentregistrystore_release_count(2) == 1
}

fn test_missing_dependencies_are_explicit() {
	mut host := MissingHost{}
	if _ := registry_cache_dir(mut host) { assert false }
	else { assert err.msg().contains('missing agentregistrystore dependency:') }
	if _ := host.create_dir(&Fs{}, &fixture_text_10) { assert false }
	else { assert err.msg().contains('Fs::create_dir') }
	if _ := host.join_icon_jobs([]IconJob{}) { assert false }
	else { assert err.msg().contains('join_all') }
}

fn test_shared_entity_retains_complete_state_after_global_replacement() {
 C.agentregistrystore_reset()
 mut host := FakeHost{}
 mut app := RegistryApp{}
 first := init_global(mut app,
  arc.new(Fs{resource: NativeResource{id: 3, release: record_release}}),
  arc.new(HttpClient{resource: NativeResource{id: 4, release: record_release}}),
  true, true, mut host)
 assert first.strong_count() == 2
 app.set_agents([old_agent()])!
 assert first.strong_count() == 2
 second := global(&app)
 assert first.strong_count() == 3
 replacement := init_test_global(mut app, []RegistryAgent{})
 assert first.strong_count() == 2
 assert replacement.get().generation != first.get().generation
 retained := first.get().snapshot()
 assert retained.agents.len == 1 && *retained.agents[0].id() == 'old'
 assert C.agentregistrystore_release_count(3) == 0
 drop_owned(first)
 assert C.agentregistrystore_release_count(3) == 0
 assert second.get().snapshot().agents.len == 1
 drop_owned(second)
 assert C.agentregistrystore_release_count(3) == 1
 assert C.agentregistrystore_release_count(4) == 1
 assert replacement.get().snapshot().agents.len == 0
}

fn test_rust_debug_escapes_and_utf8_lossy_diagnostics() {
 assert quoted_debug(&fixture_text_11) == r'"\0\n\r\t\"\\"'
 assert quoted_debug(&fixture_text_12) == r'"a\u{301}"'
 assert quoted_debug(&fixture_text_13) == r'"\u{7f}"'
 assert quoted_debug(&fixture_text_14) == '"🙂"'
 incomplete := [u8(0xe2), 0x82]
 interrupted := [u8(0xe2), 0x82, `a`]
 overlong := [u8(0xf0), 0x80, 0x80, 0x80]
 assert lossy_utf8(&incomplete) == '�'
 assert lossy_utf8(&interrupted) == '�a'
 assert lossy_utf8(&overlong) == '����'
}
