// vtest vflags: -ownership -gc none
module collabuserservice

import json2
import sync.arc

__global (
	service_requests = []Request{}
	service_responses = []Response{}
	service_build_failure = false
	service_send_failure = false
	service_releases = 0
)

fn fixture_build(_ &HttpLease, request Request) !Request {
	if service_build_failure { return error('invalid URL') }
	return request
}
fn fixture_execute(_ &HttpLease, request Request) !Response {
	service_requests << request
	if service_send_failure { return error('connection failed') }
	return service_responses.pop_left()
}
fn release_fixture(_ u64) { service_releases++ }
fn fixture_client() HttpClient {
	return HttpClient{owner: arc.new(HttpLease{id: 7, release: release_fixture}), build: fixture_build, execute: fixture_execute}
}
fn reset_fixture() {
	service_requests.clear()
	service_responses.clear()
	service_build_failure = false
	service_send_failure = false
}
fn user_json() string {
	return '{"legacy_user_id":42,"username":"alice","avatar_url":"https://avatar","github_login":"a-li-ce","name":"Alice","admin":true,"connected_once":true}'
}

fn test_user_request_routes_bodies_headers_and_field_conversion() {
	reset_fixture()
	service_responses << Response{status: 200, body: '{"users":[${user_json()}]}'}
	service_responses << Response{status: 200, body: '{"user":${user_json()}}'}
	service_responses << Response{status: 200, body: '{"user":null}'}
	service_responses << Response{status: 200, body: '{"users":[]}'}
	service := new(fixture_client(), 'https://cloud.example/', 'secret')
	users := service.get_users_by_ids([UserId{42}, UserId{7}]) or { panic(err) }
	assert users.len == 1 && users[0].id.value == 42
	assert users[0].username == 'alice' && users[0].avatar_url == 'https://avatar'
	assert users[0].github_login == 'a-li-ce' && users[0].name == ?string('Alice')
	assert users[0].admin && users[0].connected_once
	query := 'a"li'
	assert (service.get_user_by_github_login(&query) or { panic(err) }).user != none
	assert (service.get_user_by_github_login(&query) or { panic(err) }).user == none
	assert (service.fuzzy_search_users(&query, 9) or { panic(err) }).len == 0
	assert service_requests[0].url == 'https://cloud.example//internal/users/look_up_by_legacy_id'
	assert (json2.decode[LookupIdsBody](service_requests[0].body) or { panic(err) }).legacy_user_ids == [i32(42), 7]
	assert (json2.decode[LookupLoginBody](service_requests[1].body) or { panic(err) }).github_login == query
	search := json2.decode[SearchUsersBody](service_requests[3].body) or { panic(err) }
	assert search.query == query && search.limit == 9
	for request in service_requests {
		assert request.method == 'POST'
		assert request.headers['Content-Type'] == 'application/json'
		assert request.headers['Authorization'] == 'Bearer secret'
	}
}

fn test_channel_root_and_all_member_kinds_and_roles() {
	reset_fixture()
	service_responses << Response{status: 200, body: '{"channel_members":[{"legacy_user_id":42,"kind":"invitee","role":"guest"}],"users":[${user_json()}]}'}
	service := new(fixture_client(), 'https://cloud.example', 'secret')
	channel := Channel{root_id: UserId{77}}
	query := 'alice'
	result := service.search_channel_members(&channel, &query, 3) or { panic(err) }
	assert result.members == [ChannelMember{user_id: 42, kind: .invitee, role: .guest}]
	assert result.users[0].id.value == 42
	body := json2.decode[SearchMembersBody](service_requests[0].body) or { panic(err) }
	assert body.channel_id == 77 && body.query == query && body.limit == 3
	for role in [MemberRole.admin, .member, .talker, .guest, .banned] {
		member := channel_member_to_proto(InternalChannelMember{legacy_user_id: 5, role: role})
		assert member.kind == .member && member.user_id == 5
		assert member.role.str() == role.str()
	}
}

fn test_build_transport_status_and_json_error_boundaries() {
	reset_fixture()
	service := new(fixture_client(), 'https://cloud.example', 'secret')
	query := 'alice'
	service_build_failure = true
	service.fuzzy_search_users(&query, 1) or { assert err.msg() == 'failed to build request: invalid URL' }
	assert service_requests.len == 0
	service_build_failure = false
	service_send_failure = true
	service.fuzzy_search_users(&query, 1) or { assert err.msg() == 'failed to send request to Cloud: connection failed' }
	service_send_failure = false
	service_responses << Response{status: 403, status_text: '403 Forbidden', body_error: 'ignored'}
	service.fuzzy_search_users(&query, 1) or { assert err.msg() == 'request to Cloud failed with status 403 Forbidden' }
	service_responses << Response{status: 302, body: '{"users":[]}'}
	assert (service.fuzzy_search_users(&query, 1) or { panic(err) }).len == 0
	service_responses << Response{status: 200, body_error: 'invalid UTF-8'}
	service.fuzzy_search_users(&query, 1) or { assert err.msg() == 'failed to parse response body: invalid UTF-8' }
	service_responses << Response{status: 200, body: 'invalid JSON'}
	service.fuzzy_search_users(&query, 1) or { assert err.msg().starts_with('failed to parse response body:') }
}

fn service_scope() arc.Weak[HttpLease] {
	client := fixture_client()
	weak := client.owner.downgrade()
	service := new(client, 'https://cloud.example'.to_owned(), 'secret'.to_owned())
	assert service.zed_cloud_url == 'https://cloud.example'
	return weak
}
fn test_native_client_is_released_with_service_owner() {
	service_releases = 0
	weak := service_scope()
	assert weak.upgrade() == none
	assert service_releases == 1
}
