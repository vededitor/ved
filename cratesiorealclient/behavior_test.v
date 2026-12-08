module cratesiorealclient

import json2
import sync
import sync.arc

struct ScriptState implements Drop {
mut:
	lock &sync.Mutex = sync.new_mutex()
	requests []HttpRequest
	responses []HttpResponse
	deadlines []i64
	traces []string
	index int
	send_failure bool
}

fn (mut state ScriptState) drop() {
	state.requests = []HttpRequest{}
	state.responses = []HttpResponse{}
	state.deadlines = []i64{}
	state.traces = []string{}
	state.traces = []string{}
	state.lock.destroy()
	unsafe { free(state.lock) }
}

struct ScriptTransport { state arc.Arc[ScriptState] }
fn (_ &ScriptTransport) now() i64 { return 100 }
fn (transport &ScriptTransport) wait_until(deadline i64) ! {
	mut state := unsafe { &ScriptState(transport.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	state.deadlines << deadline
}
fn (transport &ScriptTransport) trace(message &string) {
	mut state := unsafe { &ScriptState(transport.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	state.traces << message.clone()
}
fn (transport &ScriptTransport) send(request HttpRequest) !HttpResponse { return scripted_send(&transport.state, request) }
fn scripted_send(owner &arc.Arc[ScriptState], request HttpRequest) !HttpResponse {
	mut state := unsafe { &ScriptState(owner.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	state.requests << request
	if state.send_failure { return error('offline') }
	if state.index >= state.responses.len { return error('unexpected request') }
	response := state.responses[state.index].clone()
	state.index++
	return response
}

fn fake_response(text string) HttpResponse { return HttpResponse{status: 200, body: text.bytes()} }
fn make_client(state &arc.Arc[ScriptState]) RealCratesIoClient { return new(shared_transport(ScriptTransport{state.clone()}), api_token('secret')) }
fn crate_json() string { return '{"name":"demo","created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-02T00:00:00Z","downloads":3,"num_versions":1,"yanked":false,"trustpub_only":false}' }
fn config_json() string { return '{"id":7,"crate":"demo","repository_owner":"zed-industries","repository_owner_id":5,"repository_name":"zed","workflow_filename":"release.yml","environment":null,"created_at":"2026-01-01T00:00:00Z"}' }

fn test_throttle_reserves_before_wait_and_catches_up_after_idle() {
	throttle := new_throttle()
	assert throttle.reserve(100) == 100
	assert throttle.reserve(100) == 100 + min_request_interval
	assert throttle.reserve(100) == 100 + 2 * min_request_interval
	assert throttle.reserve(10 * min_request_interval) == 10 * min_request_interval
	shared := throttle.clone()
	assert shared.reserve(10 * min_request_interval) == 11 * min_request_interval
}

fn reserve_one(throttle RequestThrottle) i64 { return throttle.reserve(0) }
fn test_concurrent_throttle_reservations_are_unique() {
	throttle := new_throttle()
	first := spawn reserve_one(throttle.clone())
	second := spawn reserve_one(throttle.clone())
	third := spawn reserve_one(throttle.clone())
	mut times := [first.wait(), second.wait(), third.wait()]
	times.sort()
	assert times == [i64(0), min_request_interval, 2 * min_request_interval]
}

fn test_pagination_headers_query_encoding_and_request_deadlines() {
	mut first_page := []string{}
	for _ in 0 .. 100 { first_page << crate_json() }
	body1 := '{"crates":[' + first_page.join(',') + '],"meta":{"next_page":"?page=2&q=filter"}}'
	body2 := '{"crates":[' + crate_json() + '],"meta":{"next_page":"?page=3"}}'
	state := arc.new(ScriptState{responses: [fake_response(body1), fake_response(body2)]})
	client := make_client(&state)
	query := CrateListQuery{search: 'a b', category: 'x/y', keyword: 'k&v', user_id: i32(4), team_id: i32(8), exclude_yanked: true}
	crates := client.list_crates(&query) or { panic(err) }
	assert crates.len == 101 && crates[0].name == 'demo'
	assert state.get().requests.len == 2
	assert state.get().requests[0].url.text == 'https://crates.io/api/v1/crates?per_page=100&q=a+b&category=x%2Fy&keyword=k%26v&user_id=4&team_id=8&include_yanked=no'
	assert state.get().requests[1].url.text == 'https://crates.io/api/v1/crates?page=2&q=filter'
	assert state.get().requests[0].headers['Authorization'] == 'secret'
	assert state.get().requests[0].headers['User-Agent'] == user_agent
	assert state.get().requests[0].headers['Accept'] == 'application/json'
	assert 'Content-Type' !in state.get().requests[0].headers
	assert state.get().deadlines == [i64(100), 100 + min_request_interval]
	assert state.get().traces.len == 2
}

fn test_site_metadata_crate_get_update_and_empty_versions() {
	state := arc.new(ScriptState{responses: [fake_response('{"deployed_sha":"sha","commit":"commit","cdn_base":"https://static.crates.io/","read_only":false}'),
		fake_response('{"crate":' + crate_json() + '}'), fake_response('{"crate":' + crate_json() + '}'), fake_response('{"crate":' + crate_json() + '}')]})
	client := make_client(&state)
	metadata := client.get_site_metadata() or { panic(err) }
	assert metadata.cdn_base.text == 'https://static.crates.io/' && metadata.banner_message == none
	name := crate_name('demo')
	details := client.get_crate(&name) or { panic(err) }
	assert details.versions.len == 0 && details.krate.created_at.unix_seconds == 1767225600
	assert state.get().requests[1].url.text.ends_with('/demo?include=versions%2Ckeywords%2Ccategories')
	changed := CrateUpdate{trustpub_only: false}
	_ = client.update_crate(&name, &changed) or { panic(err) }
	empty := CrateUpdate{}
	_ = client.update_crate(&name, &empty) or { panic(err) }
	assert state.get().requests[2].method == .patch
	assert state.get().requests[2].body.bytestr() == '{"crate":{"trustpub_only":false}}'
	assert state.get().requests[3].body.bytestr() == '{"crate":{}}'
	assert state.get().requests[2].headers['Content-Type'] == 'application/json'
}

fn test_owner_messages_keep_exact_comma_boundaries_and_wire_owner_logins() {
	name := crate_name('demo')
	message := 'Crates.io user alice has been invited to be an owner of crate demo,Crates.io user bob already has a pending invitation to be an owner of crate demo,team github:org:team has been added as an owner of crate demo, Crates.io user untrimmed has been invited to be an owner of crate demo'
	additions := parse_owner_additions(&message, &name)
	assert additions.len == 4 && additions[0].username == 'alice' && additions[0].kind == .user_invited
	assert additions[1].username == 'bob' && additions[1].kind == .user_already_invited
	assert additions[2].login == 'github:org:team' && additions[2].kind == .team_added
	assert additions[3].kind == .other && additions[3].message.starts_with(' ')
	state := arc.new(ScriptState{responses: [fake_response('{"users":[{"kind":"user","id":1,"login":"alice"},{"kind":"team","id":2,"login":"github:org:team"}]}'),
		fake_response('{"msg":"Crates.io user alice has been invited to be an owner of crate demo"}'), fake_response('{"msg":"removed"}')]})
	client := make_client(&state)
	owners := client.list_owners(&name) or { panic(err) }
	assert owners.len == 2 && owners[1].kind == .team
	logins := [OwnerLogin{username: 'alice'}, OwnerLogin{kind: .crates_io_user, username: 'bob'}, OwnerLogin{kind: .github_user, username: 'carol'}, OwnerLogin{kind: .github_team, organization: 'org', team: 'team'}]
	_ = client.add_owners(&name, &logins) or { panic(err) }
	client.remove_owners(&name, &logins) or { panic(err) }
	assert state.get().requests[1].method == .put && state.get().requests[2].method == .delete
	assert state.get().requests[1].body.bytestr() == '{"owners":["alice","crates.io:bob","github:carol","github:org:team"]}'
}

fn test_github_configuration_wire_shapes_cap_and_unread_delete_body() {
	mut hundred := []string{}
	for _ in 0 .. 100 { hundred << config_json() }
	state := arc.new(ScriptState{responses: [fake_response('{"github_configs":[' + config_json() + ']}'),
		fake_response('{"github_config":' + config_json() + '}'), HttpResponse{status: 204, read_error: 'must not read'},
		fake_response('{"github_configs":[' + hundred.join(',') + ']}')]})
	client := make_client(&state)
	name := crate_name('demo')
	configs := client.list_github_configs(&name) or { panic(err) }
	assert configs.len == 1 && i32(configs[0].id) == 7
	config := NewGitHubConfig{crate_name: 'demo', repository_owner: 'zed-industries', repository_name: 'zed', workflow_filename: 'release.yml'}
	created := client.create_github_config(&config) or { panic(err) }
	assert created.crate_name == 'demo'
	client.delete_github_config(7) or { panic(err) }
	assert state.get().requests[0].url.text.ends_with('/trusted_publishing/github_configs?per_page=100&crate=demo')
	assert state.get().requests[1].method == .post
	assert state.get().requests[1].body.bytestr().contains('"crate":"demo"')
	assert state.get().requests[1].body.bytestr().contains('"environment":null')
	assert state.get().requests[2].url.text.ends_with('/github_configs/7')
	mut rejected := false
	client.list_github_configs(&name) or { rejected = true; assert err.msg().contains('more GitHub Trusted Publishing configurations') }
	assert rejected
}

fn test_status_errors_read_failures_parse_failures_and_send_context() {
	state := arc.new(ScriptState{responses: [HttpResponse{status: 403, body: '{"errors":[{"detail":"scope"},{"detail":"owner"}]}'.bytes()},
		HttpResponse{status: 404, body: 'missing'.bytes()}, HttpResponse{status: 200, read_error: 'read failed'},
		fake_response('{invalid'), HttpResponse{status: 500, body: [u8(0xff)]}]})
	client := make_client(&state)
	mut failures := []string{}
	for _ in 0 .. 5 { client.get_site_metadata() or { failures << err.msg() } }
	assert failures.len == 5
	assert failures[0] == 'crates.io denied permission (403): scope; owner'
	assert failures[1] == 'crates.io could not find the requested resource: missing'
	assert failures[2].contains('Failed to read crates.io response from https://crates.io/api/v1/site_metadata: read failed')
	assert failures[3].contains('Failed to parse crates.io response')
	assert failures[4].contains('Failed to read crates.io response')
	offline := arc.new(ScriptState{send_failure: true})
	other := make_client(&offline)
	mut failed := false
	other.get_site_metadata() or { failed = true; assert err.msg().contains('Failed to send crates.io request to https://crates.io/api/v1/site_metadata: offline') }
	assert failed
}

fn test_wire_validation_path_segments_and_invalid_header_do_not_send() {
	name := crate_name('a/b')
	segments := ['owners']
	endpoint := crate_url(&name, &segments) or { panic(err) }
	assert endpoint.text == 'https://crates.io/api/v1/crates/a%2Fb/owners'
	for text in ['1.0', '01.0.0', '1.0.0-01'] {
		mut invalid := false
		json2.decode[SemVer](json2.encode(text), strict: true) or { invalid = true }
		assert invalid
	}
	mut bad_integer := false
	json2.decode[SerdeU64]('1.5', strict: true) or { bad_integer = true }
	assert bad_integer
	state := arc.new(ScriptState{})
	client := new(shared_transport(ScriptTransport{state.clone()}), api_token('bad\r\ntoken'))
	mut failed := false
	client.get_site_metadata() or { failed = true; assert err.msg().contains('Failed to build crates.io request') }
	assert failed && state.get().requests.len == 0 && state.get().deadlines.len == 0
}

fn test_last_client_owner_releases_shared_transport() {
	weak := released_transport()
	assert weak.upgrade() == none
	nested := released_nested_transport()
	assert nested.upgrade() == none
}

fn released_transport() arc.Weak[SharedTransport] {
	client := new(shared_transport(MissingTransport{}), api_token('secret'))
	return client.transport_weak()
}

fn released_nested_transport() arc.Weak[ScriptState] {
	state := arc.new(ScriptState{})
	client := make_client(&state)
	assert client.http_client.strong_count() == 1
	assert state.strong_count() == 2
	return state.downgrade()
}
