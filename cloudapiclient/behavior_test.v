// vtest vflags: -ownership -gc none
module cloudapiclient

import sync.arc

__global (
	cloud_requests = []Request{}
	cloud_responses = []Response{}
	cloud_transport_failure = false
	cloud_url_failure = false
	cloud_releases = 0
)
fn fixture_url(client &HttpClientWithUrl, path &string) !string {
	if cloud_url_failure { return error('URL construction failed') }
	return default_build_url(client, path)
}
fn fixture_send(_ &HttpClientWithUrl, request Request) !Response {
	cloud_requests << request
	if cloud_transport_failure { return error('native connection failed') }
	return cloud_responses.pop_left()
}
fn fixture_release(_ u64) { cloud_releases++ }
fn fixture_http() arc.Arc[HttpClientWithUrl] {
	return arc.new(HttpClientWithUrl{id: 9, cloud_url: 'https://cloud.example:7443/base'.to_owned(), build_url: fixture_url, send: fixture_send, release: fixture_release})
}
fn reset_fixture() {
	cloud_requests.clear()
	cloud_responses.clear()
	cloud_transport_failure = false
	cloud_url_failure = false
}
fn header_values(index int, name string) []string {
	mut result := []string{}
	for header in cloud_requests[index].headers { if header.name == name { result << header.value.clone() } }
	return result
}
fn assert_kind(failure IError, expected ErrorKind) {
	if failure is ClientApiError { assert failure.kind == expected } else { assert false, failure.msg() }
}

fn test_credentials_session_headers_replacement_and_owned_snapshot() {
	reset_fixture()
	client := new(fixture_http())
	assert !client.has_credentials()
	client.get_authenticated_user(none) or { assert_kind(err, .not_signed_in) }
	assert cloud_requests.len == 0
	client.set_credentials(123, 'first'.to_owned())
	assert client.has_credentials()
	cloud_responses << Response{status: 200, body: '{}'.bytes()}
	_ := client.get_authenticated_user('system-1') or { panic(err) }
	assert cloud_requests[0].method == 'GET' && cloud_requests[0].url == 'https://cloud.example:7443/client/users/me'
	assert header_values(0, 'Authorization') == ['123 first']
	assert header_values(0, system_id_header) == ['system-1']
	client.set_credentials(456, 'second'.to_owned())
	assert header_values(0, 'Authorization') == ['123 first']
	client.clear_credentials()
	assert !client.has_credentials()
	session := new_with_session_authentication(fixture_http())
	session.set_credentials(12, 'ignored'.to_owned())
	cloud_responses << Response{status: 204}
	response := session.send_authenticated_request(RequestBuilder{url: 'https://cloud.example/path', headers: [Header{name: 'Content-Type', value: 'custom'}]}, '') or { panic(err) }
	assert response.status == 204
	assert header_values(1, 'Authorization').len == 0
	assert header_values(1, 'Content-Type') == ['custom', 'application/json']
}

fn test_url_build_transport_and_typed_error_details() {
	reset_fixture()
	client := new_with_session_authentication(fixture_http())
	assert client.cloud_host() == 'cloud.example'
	cloud_url_failure = true
	assert client.cloud_host() == 'cloud.zed.dev'
	client.get_authenticated_user(none) or { assert_kind(err, .request_build_failed) }
	cloud_url_failure = false
	client.send_authenticated_request(RequestBuilder{url: 'bad', build_error: 'invalid header'}, '') or { assert_kind(err, .request_build_failed) }
	assert cloud_requests.len == 0
	cloud_transport_failure = true
	client.send_authenticated_request(RequestBuilder{url: 'https://cloud.example/path'}, '') or {
		assert_kind(err, .connection_failed)
		if err is ClientApiError {
			assert err.host == 'cloud.example'
			assert err.msg() == 'connection to cloud.example failed'
			assert *(err.source() or { panic('missing cause') }) == 'native connection failed'
		}
	}
}

fn test_status_errors_body_fallback_and_successful_json_failures() {
	reset_fixture()
	client := new_with_session_authentication(fixture_http())
	cloud_responses << Response{status: 401, read_error: 'must not read'}
	client.send_authenticated_request(RequestBuilder{}, '') or { assert_kind(err, .unauthorized); assert err.msg() == 'Unauthorized' }
	cloud_responses << Response{status: 503, status_text: '503 Service Unavailable', body: 'busy'.bytes()}
	client.send_authenticated_request(RequestBuilder{}, '') or {
		assert_kind(err, .server_error)
		if err is ClientApiError { assert err.body == 'busy'; assert err.msg() == 'cloud.example returned 503 Service Unavailable' }
	}
	cloud_responses << Response{status: 302, read_error: 'read failed'}
	client.send_authenticated_request(RequestBuilder{}, '') or {
		assert_kind(err, .server_error)
		if err is ClientApiError { assert err.body == 'failed to read response body: invalid response' }
	}
	cloud_responses << Response{status: 200, body: 'not JSON'.bytes()}
	client.get_authenticated_user(none) or { assert_kind(err, .invalid_response) }
	mut invalid := Response{status: 200, body: [u8(0xff)]}
	read_response_body(mut invalid) or { assert_kind(err, .invalid_response) }
	mut readable := Response{body: 'owned'.bytes()}
	assert read_response_body(mut readable) or { panic(err) } == 'owned'
	assert read_response_body(mut readable) or { panic(err) } == ''
}

fn test_credential_validation_reads_failed_body_including_401() {
	reset_fixture()
	client := new(fixture_http())
	key := 'provided'
	cloud_responses << Response{status: 200, read_error: 'unused'}
	assert client.validate_credentials(5, &key) or { panic(err) }
	assert header_values(0, 'Authorization') == ['5 provided']
	assert !client.has_credentials()
	cloud_responses << Response{status: 401, body: 'denied'.bytes()}
	assert !(client.validate_credentials(5, &key) or { panic(err) })
	cloud_responses << Response{status: 401, read_error: 'native read failed'}
	client.validate_credentials(5, &key) or { assert err.msg() == 'native read failed' }
	cloud_responses << Response{status: 500, body: 'failure'.bytes()}
	client.validate_credentials(5, &key) or { assert err.msg() == 'Failed to get authenticated user.\nStatus: 500\nBody: failure' }
}

fn test_typed_endpoint_bodies_and_feedback_routes() {
	reset_fixture()
	client := new_with_session_authentication(fixture_http())
	cloud_responses << Response{status: 200, body: '{}'.bytes()}
	_ := client.create_llm_token(none, OrganizationId{value: 'org-1'}) or { panic(err) }
	assert cloud_requests[0].body == '{"organization_id":"org-1"}'
	assert cloud_requests[0].url.ends_with('/client/llm_tokens')
	assert header_values(0, system_id_header).len == 0
	cloud_responses << Response{status: 200, body: '{}'.bytes()}
	_ := client.update_system_settings('system-2', UpdateSystemSettingsBody{json: '{"selected_organization_id":null}'}) or { panic(err) }
	assert cloud_requests[1].method == 'PATCH'
	assert header_values(1, system_id_header) == ['system-2']
	cloud_responses << Response{status: 204, read_error: 'ignored successful body'}
	client.submit_agent_feedback(SubmitAgentThreadFeedbackBody{json: '{"rating":"positive"}'}) or { panic(err) }
	cloud_responses << Response{status: 200}
	client.submit_agent_feedback_comments(SubmitAgentThreadFeedbackCommentsBody{json: '{}'}) or { panic(err) }
	cloud_responses << Response{status: 201}
	client.submit_edit_prediction_feedback(SubmitEditPredictionFeedbackBody{json: '{}'}) or { panic(err) }
	assert cloud_requests[2].url.ends_with('/client/feedback/agent_thread')
	assert cloud_requests[3].url.ends_with('/client/feedback/agent_thread_comments')
	assert cloud_requests[4].url.ends_with('/client/feedback/edit_prediction')
	for index in 2 .. 5 { assert cloud_requests[index].method == 'POST' }
	client.submit_agent_feedback(SubmitAgentThreadFeedbackBody{serialization_error: 'native serialization failed'}) or { assert err.msg() == 'native serialization failed' }
	assert cloud_requests.len == 5
}

fn client_scope() arc.Weak[HttpClientWithUrl] {
	http := fixture_http()
	weak := http.downgrade()
	client := new(http)
	client.set_credentials(1, 'owned'.to_owned())
	return weak
}
fn test_http_owner_drops_with_client_and_credentials_are_exclusive() {
	cloud_releases = 0
	weak := client_scope()
	assert weak.upgrade() == none
	assert cloud_releases == 1
}
