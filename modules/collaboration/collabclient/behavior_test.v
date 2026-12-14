// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

import modules.remote.remoteclient
import net.urllib

#include "collabclient_fixture.h"

fn C.zct_reset()
fn C.zct_alloc() voidptr
fn C.zct_release(u64, voidptr)
fn C.zct_released(int) int
fn C.zct_call(int)
fn C.zct_count(int) int
fn C.zct_set(int, int)
fn C.zct_get(int) int
fn C.zct_new_op()
fn C.zct_drop_op()
fn C.zct_active_ops() int
fn C.zct_now() u64
fn C.zct_time(u64)

fn release_fixture(value &remoteclient.NativeResource) { C.zct_release(value.id, value.pointer) }

fn tracked(id int) remoteclient.NativeHandle {
	return remoteclient.native_handle(remoteclient.NativeResource{ id: u64(id), name: 'tracked native service', pointer: C.zct_alloc(), release: release_fixture })
}

fn quiet(_ &remoteclient.NativeResource, message &string) {
	if *message == 'got server hello' { C.zct_set(25, C.zct_get(25) + 1) }
	if message.starts_with('rpc stream request start.') { C.zct_set(27, C.zct_get(27) + 1) }
	if message.starts_with('rpc message handled. client_id:7,') { C.zct_set(28, C.zct_get(28) + 1) }
}

fn clock_now(_ &remoteclient.NativeResource) u64 { return C.zct_now() }

fn no_jitter(_ &remoteclient.NativeResource, _ u64) u64 { return 0 }

fn fixture_backend(resource remoteclient.NativeHandle) Backend {
	return Backend{ resource: resource, raw_call: fixture_call, raw_begin: fixture_begin }
}

fn fixture_host() Host {
	return Host{ backend: fixture_backend(tracked(1)), settings: ClientSettings{ server_url: 'https://zed.test', credentials_url: 'keychain-slot' }, environment: Environment{}, release_channel: .preview, app_version: '1.2.3', protocol_version: 47, user_agent: 'zed-fixture', now_ms: clock_now, random_below: no_jitter, write_log: quiet }
}

fn fixture_client(app &Application) Client {
	return new_client(tracked(2), tracked(3), app) or { panic(err) }
}

fn fixture_call(_ &remoteclient.NativeResource, request NativeRequest) !Reply {
	mut input := request
	defer { input.drop() }
	C.zct_call(int(input.kind))
	match input.kind {
		.new_peer { return Reply{ resources: [tracked(20)] } }
		.new_telemetry { return Reply{ resources: [tracked(21)] } }
		.new_cloud { return Reply{ resources: [tracked(22)] } }
		.credentials_provider {
			if C.zct_get(26) != 0 { return error('provider unavailable') }
			return Reply{ resources: [tracked(23)] }
		}
		.http_with_url { return Reply{ resources: [tracked(2), tracked(3)] } }
		.parse_url {
			parsed := urllib.parse(input.text) or { return Reply{ failure: 'invalid URL' } }
			if parsed.scheme.len == 0 { return Reply{ failure: 'missing scheme' } }
			port := parsed.port()
			return Reply{
				urls: [ParsedUrl{
					text:   input.text.clone()
					scheme: parsed.scheme.clone()
					host:   if parsed.host.len > 0 {
						?string(parsed.hostname().clone())
					} else {
						none
					}
					port:   if port.len > 0 { ?u16(u16(port.int())) } else { none }
					query:  parsed.raw_query.clone()
				}]
			}
		}
		.build_url, .build_cloud_url { return Reply{ texts: ['https://zed.test' + input.text] } }
		.read_proxy_environment {
			return Reply{ urls: [ParsedUrl{ text: 'http://env.proxy:80', scheme: 'http', host: 'env.proxy', port: u16(80) }] }
		}
		.excluded_from_proxy { return Reply{ flag: C.zct_get(15) != 0 } }
		.telemetry_system_id { return Reply{ texts: ['system-id'] } }
		.telemetry_metrics_id { return Reply{ texts: ['metrics-id'] } }
		.websocket_request {
			return Reply{
				headers: {
					'Sec-WebSocket-Key': 'fixture-key'
				}
			}
		}
		.peer_add_connection {
			return Reply{
				connection_id: 77
				resources:     [
					tracked(50),
					tracked(51),
				]
			}
		}
		.cloud_spawn {
			return Reply{ resources: [tracked(80)], operations: [fixture_begin(&remoteclient.NativeResource{}, NativeRequest{ kind: .peer_io })!] }
		}
		.auth_callback_decode {
			params := urllib.parse_query(input.text)!
			user := params.get('user_id') or { return error('missing user id') }
			token := params.get('access_token') or { return error('missing token') }
			return Reply{ texts: [user.clone(), token.clone()] }
		}
		.admin_decode {
			return Reply{ credentials: [Credentials{ user_id: 9, access_token: 'admin-access' }] }
		}
		.build_llm_request {
			if C.zct_count(int(NativeKind.build_llm_request)) == 1 {
				assert input.text == 'cached'
			} else {
				assert input.text == 'fresh'
			}
			return Reply{ resources: [tracked(70)] }
		}
		.peer_send_response {
			assert input.message.responding_to != none
			return Reply{ resources: [tracked(90)] }
		}
		.cloud_message_handler {
			C.zct_set(20, C.zct_get(20) + 1)
			return Reply{ resources: [tracked(90)] }
		}
		.open_url {
			assert input.text.contains('native_app_port=4111')
			assert input.text.contains('native_app_public_key=public+%2B+key')
			assert input.text.ends_with('&system_id=system-id')
			return Reply{ resources: [tracked(90)] }
		}
		.activate {
			assert input.flag
			return Reply{ resources: [tracked(90)] }
		}
		.register_action, .cloud_set_credentials, .cloud_clear_credentials, .telemetry_clear,
		.peer_disconnect, .peer_teardown, .peer_send, .peer_unhandled {
			return Reply{ resources: [tracked(90)] }
		}
		else { return error('unexpected synchronous fixture operation ${input.kind}') }
	}
}

struct FixtureOperation implements Owned, Drop {
mut:
	request NativeRequest
}

@[markused]
fn (mut value FixtureOperation) drop() { value.request.drop() }

fn release_operation(value &remoteclient.NativeResource) {
	mut operation := unsafe { &FixtureOperation(value.pointer) }
	operation.drop()
	unsafe { free(operation) }
	C.zct_drop_op()
}

fn fixture_begin(_ &remoteclient.NativeResource, request NativeRequest) !Operation {
	C.zct_call(int(request.kind))
	C.zct_new_op()
	context := &FixtureOperation{ request: request }
	return operation(remoteclient.native_handle(remoteclient.NativeResource{ name: 'fixture pending operation', pointer: context, release: release_operation }), fixture_poll)
}

fn fixture_poll(resource &remoteclient.NativeResource) !NativePoll {
	context := unsafe { &FixtureOperation(resource.pointer) }
	request := &context.request
	match request.kind {
		.read_credentials {
			C.zct_set(21, int(request.text == 'keychain-slot'))
			if C.zct_get(1) == 0 { return NativePoll{ ready: true } }
			return NativePoll{
				ready: true
				reply: Reply{
					texts: [if C.zct_get(1) == 2 {
						'bad id'
					} else {
						'7'
					}]
					bytes: if C.zct_get(1) == 3 { [u8(255)] } else { 'stored'.bytes() }
				}
			}
		}
		.write_credentials {
			assert request.second == '8' || request.second == '9'
			assert request.bytes.len > 0
			return NativePoll{ ready: true }
		}
		.delete_credentials { return NativePoll{ ready: true } }
		.validate_credentials {
			if C.zct_get(3) != 0 {
				return NativePoll{ ready: true, reply: Reply{ failure: 'validation unavailable' } }
			}
			return NativePoll{
				ready: true
				reply: Reply{
					flag: if request.text == 'stored' {
						C.zct_get(2) != 0
					} else {
						true
					}
				}
			}
		}
		.auth_keypair {
			if C.zct_get(22) == 1 {
				return NativePoll{ ready: true, reply: Reply{ failure: 'key generation failed' } }
			}
			return NativePoll{ ready: true, reply: Reply{ resources: [tracked(63), tracked(60)] } }
		}
		.auth_serialize_public_key {
			if C.zct_get(22) == 2 {
				return NativePoll{ ready: true, reply: Reply{ failure: 'key serialization failed' } }
			}
			return NativePoll{ ready: true, reply: Reply{ texts: ['public + key'] } }
		}
		.auth_bind {
			return NativePoll{ ready: true, reply: Reply{ number: 4111, resources: [tracked(61)] } }
		}
		.auth_receive {
			if C.zct_get(4) == 1 { return NativePoll{} }
			if C.zct_get(4) == 2 { return NativePoll{ ready: true } }
			return NativePoll{ ready: true, reply: Reply{ flag: true, texts: ['/cb?user_id=8&access_token=encrypted'], resources: [tracked(62)] } }
		}
		.auth_respond {
			assert C.zct_count(int(NativeKind.auth_decrypt)) == 0
			assert request.user_id == 302
			assert request.headers['Location'] == 'https://zed.test/native_app_signin_succeeded'
			return NativePoll{ ready: true }
		}
		.auth_decrypt {
			assert C.zct_count(int(NativeKind.auth_respond)) == 1
			assert request.text == 'encrypted'
			return NativePoll{ ready: true, reply: Reply{ texts: ['browser-access'] } }
		}
		.http_get {
			assert request.text == 'https://zed.test/rpc?preview=1'
			return NativePoll{
				ready: true
				reply: Reply{
					status_code: if C.zct_get(16) > 0 {
						C.zct_get(16)
					} else {
						302
					}
					headers:     {
						'Location': 'https://collab.test:8443/rpc'
					}
				}
			}
		}
		.connect_tcp, .connect_proxy {
			assert request.port == 8443
			return NativePoll{ ready: true, reply: Reply{ resources: [tracked(40)] } }
		}
		.websocket_handshake {
			if C.zct_get(5) == -1 { return NativePoll{} }
			if C.zct_get(5) > 0 {
				return NativePoll{
					ready: true
					reply: Reply{
						failure:     if C.zct_get(5) == 401 {
							'unauthorized'
						} else {
							'upgrade required'
						}
						status_code: C.zct_get(5)
					}
				}
			}
			assert request.text.starts_with('wss://')
			assert request.headers['Sec-WebSocket-Key'] == 'fixture-key'
			assert request.headers['x-zed-protocol-version'] == '47'
			assert request.headers['x-zed-app-version'] == '1.2.3'
			assert request.headers['x-zed-release-channel'] == 'preview'
			assert request.headers['Authorization'].starts_with('7 ') || request.headers['Authorization'].starts_with('8 ')
			assert request.headers['x-zed-system-id'] == 'system-id'
			assert request.headers['x-zed-metrics-id'] == 'metrics-id'
			return NativePoll{ ready: true, reply: Reply{ resources: [tracked(41)] } }
		}
		.peer_io {
			if C.zct_get(7) == 0 { return NativePoll{} }
			return NativePoll{
				ready: true
				reply: Reply{
					failure: if C.zct_get(7) == 2 {
						'I/O failure'
					} else {
						''
					}
				}
			}
		}
		.peer_next {
			if C.zct_count(int(NativeKind.peer_next)) > 1 { return NativePoll{} }
			if C.zct_get(6) == 1 { return NativePoll{ ready: true, reply: Reply{ ended: true } } }
			return NativePoll{
				ready: true
				reply: Reply{
					messages: [Envelope{
						type_name: if C.zct_get(6) == 2 {
							'NotHello'
						} else {
							'Hello'
						}
						peer_id:   if C.zct_get(6) == 3 {
							none
						} else {
							?PeerId(PeerId{ owner_id: 1, id: 2 })
						}
					}]
				}
			}
		}
		.flags_ready {
			if C.zct_get(10) == -1 { return NativePoll{} }
			return NativePoll{ ready: true, reply: Reply{ flag: C.zct_get(10) == 1 } }
		}
		.cloud_connect {
			if C.zct_get(8) != 0 {
				return NativePoll{ ready: true, reply: Reply{ failure: 'cloud failed' } }
			}
			return NativePoll{ ready: true, reply: Reply{ resources: [tracked(81)] } }
		}
		.cloud_next {
			if C.zct_get(9) == 1 {
				C.zct_set(9, 0)
				return NativePoll{ ready: true, reply: Reply{ messages: [Envelope{ type_name: 'CloudEvent', resources: [tracked(82)] }] } }
			}
			if C.zct_get(9) == 2 {
				C.zct_set(9, 0)
				return NativePoll{ ready: true, reply: Reply{ ended: true } }
			}
			return NativePoll{}
		}
		.llm_cached {
			if C.zct_get(11) == 401 {
				return NativePoll{ ready: true, reply: Reply{ failure: 'unauthorized token', error_kind: .unauthorized } }
			}
			return NativePoll{ ready: true, reply: Reply{ texts: ['cached'] } }
		}
		.llm_refresh, .llm_clear_refresh {
			if C.zct_get(13) == 401 {
				return NativePoll{ ready: true, reply: Reply{ failure: 'unauthorized refresh', error_kind: .unauthorized } }
			}
			return NativePoll{ ready: true, reply: Reply{ texts: ['fresh'] } }
		}
		.http_send {
			if request.method == 'POST' {
				assert request.headers['Authorization'] == 'Bearer admin-token'
				assert request.bytes.clone().bytestr().contains('github_login')
				return NativePoll{ ready: true, reply: Reply{ status_code: 200, bytes: '{"user_id":9,"access_token":"admin-access"}'.bytes() } }
			}
			return NativePoll{
				ready: true
				reply: Reply{
					status_code: if C.zct_get(12) == 1 && C.zct_count(int(NativeKind.http_send)) == 1 {
						401
					} else {
						200
					}
					resources:   [tracked(71)]
				}
			}
		}
		.peer_request, .peer_request_envelope, .peer_request_dynamic {
			if C.zct_get(17) == 1 { return NativePoll{} }
			return NativePoll{ ready: true, reply: Reply{ messages: [Envelope{ type_name: 'Reply', body: 'payload'.bytes(), resources: [tracked(83)] }], resources: [tracked(84)] } }
		}
		.peer_request_stream, .peer_request_stream_dynamic {
			return NativePoll{ ready: true, reply: Reply{ resources: [tracked(85)] } }
		}
		.invoke_handler {
			if C.zct_get(18) == 1 { return NativePoll{} }
			return NativePoll{
				ready: true
				reply: Reply{
					messages: [Envelope{ type_name: 'Ack', resources: [tracked(86)] }]
					failure:  if C.zct_get(18) == 2 {
						'handler failed'
					} else {
						''
					}
				}
			}
		}
		else { return error('unexpected asynchronous fixture operation ${request.kind}') }
	}
}

fn complete(task &Task) Reply {
	for _ in 0 .. 10 {
		mut result := task.poll()
		defer { result.drop() }
		if result.ready { return result.reply.clone() }
	}
	panic('fixture task remained pending')
}

fn assert_core_closed() {
	assert C.zct_released(1) == 1
	assert C.zct_released(2) == 1
	assert C.zct_released(3) == 1
	for id in [20, 21, 22, 23] {
		assert C.zct_released(id) == 1
	}
	assert C.zct_active_ops() == 0
}

fn test_settings_status_links_and_strict_ids() {
	env := Environment{ server_url: '' }
	settings := client_settings(&SettingsContent{ server_url: 'ignored', credentials_url: 'slot' }, &env)
	assert settings.server_url == ''
	proxy := proxy_settings(&SettingsContent{ proxy: '\u2003 http://proxy \u3000' })
	assert proxy.proxy == ?string('http://proxy')
	assert Status{ kind: .connection_lost }.was_connected()
	assert !Status{ kind: .reconnection_error }.was_connected()
	assert Status{ kind: .upgrade_required }.is_signed_out()
	links := ClientSettings{ server_url: 'https://zed.dev' }
	link := 'zed://channel/name-18446744073709551615/notes#'
	parsed := parse_zed_link(&link, &links) or { panic('not parsed') }
	assert parsed.channel_id == u64(-1)
	assert parsed.heading == ?string('')
	for input in ['zed://channel/x-18446744073709551616', 'zed://channel/x-1/other',
		'https://zed.dev.evil/channel/x-1', 'zed://channel/x- 1'] {
		assert parse_zed_link(&input, &links) == none
	}
	valid := 'https://zed.dev/channel/x-+12/notes/ignored'
	assert (parse_zed_link(&valid, &links) or { panic('link') }).channel_id == 12
}

fn test_provider_credentials_live_keychain_key_and_owner_cleanup() {
	C.zct_reset()
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	mut task := client.has_credentials()
	mut result := complete(&task)
	assert result.flag
	assert C.zct_get(21) == 1
	result.drop()
	task.drop()
	app.set_settings(ClientSettings{ server_url: 'new-server', credentials_url: none })
	assert client.credentials_url() == 'new-server'
	C.zct_set(1, 2)
	mut invalid := client.has_credentials()
	mut bad := complete(&invalid)
	assert !bad.flag
	bad.drop()
	invalid.drop()
	C.zct_set(1, 3)
	mut utf8 := client.has_credentials()
	mut invalid_utf8 := complete(&utf8)
	assert !invalid_utf8.flag
	invalid_utf8.drop()
	utf8.drop()
	client.drop()
	app.drop()
	assert_core_closed()
}

fn test_sign_in_stored_credentials_and_watch_values() {
	C.zct_reset()
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	mut watcher := client.status()
	assert (watcher.next() or { panic('initial') }).kind == .signed_out
	mut signed := client.sign_in(true)
	mut result := complete(&signed)
	assert result.failure == ''
	assert result.credentials[0].user_id == 7
	assert client.id() == 7
	assert client.user_id() == ?u64(7)
	assert client.owner.get().status.current().kind == .authenticated
	assert C.zct_count(int(NativeKind.auth_keypair)) == 0
	assert (watcher.next() or { panic('changed') }).kind == .authenticated
	result.drop()
	signed.drop()
	watcher.drop()
	client.drop()
	app.drop()
	assert_core_closed()
}

fn test_invalid_stored_credentials_browser_redirect_and_sign_out() {
	C.zct_reset()
	C.zct_set(2, 0)
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	mut signed := client.sign_in(true)
	mut result := complete(&signed)
	assert result.failure == ''
	assert result.credentials[0].user_id == 8
	assert result.credentials[0].access_token == 'browser-access'
	assert C.zct_count(int(NativeKind.delete_credentials)) == 1
	assert C.zct_count(int(NativeKind.write_credentials)) == 1
	assert C.zct_count(int(NativeKind.auth_respond)) == 1
	assert C.zct_count(int(NativeKind.activate)) == 1
	result.drop()
	signed.drop()
	for id in [60, 61, 62, 63] {
		assert C.zct_released(id) == 1
	}
	mut signout := client.sign_out()
	mut out := complete(&signout)
	assert out.failure == ''
	assert client.user_id() == none
	assert client.owner.get().status.current().kind == .signed_out
	assert C.zct_count(int(NativeKind.delete_credentials)) == 2
	out.drop()
	signout.drop()
	assert C.zct_released(90) == C.zct_count(int(NativeKind.open_url)) + C.zct_count(int(NativeKind.activate)) + C.zct_count(int(NativeKind.cloud_set_credentials)) + C.zct_count(int(NativeKind.cloud_clear_credentials)) + C.zct_count(int(NativeKind.telemetry_clear)) + C.zct_count(int(NativeKind.peer_teardown))
	client.drop()
	app.drop()
	assert_core_closed()
}

fn test_browser_cancellation_timeout_and_key_errors() {
	C.zct_reset()
	C.zct_set(1, 0)
	C.zct_set(4, 1)
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	mut signed := client.sign_in(false)
	mut pending := signed.poll()
	assert !pending.ready
	pending.drop()
	assert client.owner.get().status.current().kind == .authenticating
	client.set_status(Status{ kind: .signed_out }) or { panic(err) }
	mut cancelled := complete(&signed)
	assert cancelled.failure == 'authentication canceled'
	assert client.owner.get().status.current().kind == .signed_out
	cancelled.drop()
	signed.drop()
	assert C.zct_released(60) == 1
	assert C.zct_released(61) == 1
	assert C.zct_active_ops() == 0
	client.drop()
	app.drop()
	assert_core_closed()
	C.zct_reset()
	C.zct_set(4, 2)
	mut timeout_app := application(fixture_host())
	mut timeout_client := fixture_client(&timeout_app)
	mut login := timeout_client.authenticate_with_browser()
	mut timeout := complete(&login)
	assert timeout.failure == "didn't receive login redirect"
	assert C.zct_count(int(NativeKind.auth_receive)) == 100
	assert C.zct_count(int(NativeKind.auth_decrypt)) == 0
	timeout.drop()
	login.drop()
	timeout_client.drop()
	timeout_app.drop()
	assert_core_closed()
	for failing_stage in [1, 2] {
		C.zct_reset()
		C.zct_set(22, failing_stage)
		mut app2 := application(fixture_host())
		mut client2 := fixture_client(&app2)
		mut task2 := client2.authenticate()
		mut error_result := complete(&task2)
		assert error_result.failure.contains(if failing_stage == 1 {
			'generate keypair'
		} else {
			'serialize public key'
		})
		error_result.drop()
		task2.drop()
		assert C.zct_count(int(NativeKind.auth_bind)) == 0
		client2.drop()
		app2.drop()
		assert_core_closed()
	}
}

fn test_admin_authentication_shortcut_and_validation_failure() {
	C.zct_reset()
	mut host := fixture_host()
	host.environment = Environment{ impersonate_login: 'staff-login', admin_api_token: 'admin-token' }
	mut app := application(host)
	mut client := fixture_client(&app)
	mut signed := client.sign_in(true)
	mut result := complete(&signed)
	assert result.failure == ''
	assert result.credentials[0].user_id == 9
	assert result.credentials[0].access_token == 'admin-access'
	assert C.zct_count(int(NativeKind.read_credentials)) == 0
	assert C.zct_count(int(NativeKind.write_credentials)) == 0
	assert C.zct_count(int(NativeKind.auth_keypair)) == 1
	assert C.zct_count(int(NativeKind.auth_serialize_public_key)) == 1
	assert C.zct_count(int(NativeKind.auth_bind)) == 0
	assert C.zct_count(int(NativeKind.activate)) == 1
	result.drop()
	signed.drop()
	client.drop()
	app.drop()
	assert_core_closed()
	C.zct_reset()
	C.zct_set(3, 1)
	mut failed_app := application(fixture_host())
	mut failed_client := fixture_client(&failed_app)
	mut attempt := failed_client.sign_in(true)
	mut failed := complete(&attempt)
	assert failed.failure == 'failed to validate credentials: validation unavailable'
	assert failed_client.owner.get().status.current().kind == .authentication_error
	failed.drop()
	attempt.drop()
	failed_client.drop()
	failed_app.drop()
	assert_core_closed()
}

fn test_connect_hello_headers_io_guard_and_task_retention() {
	C.zct_reset()
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	mut connecting := client.connect(true)
	mut connected := complete(&connecting)
	assert connected.failure == ''
	assert client.connection_id() or { panic(err) } == 77
	assert client.peer_id() == ?PeerId(PeerId{ owner_id: 1, id: 2 })
	assert app.owner.get().executor.get().tasks.len == 2
	connected.drop()
	connecting.drop()
	assert C.zct_released(40) == 1
	assert C.zct_released(41) == 1
	// A clean old IO task cannot overwrite a newer connection's status.
	client.set_status(Status{ kind: .connected, connection_id: 99, peer_id: PeerId{ id: 9 } }) or { panic(err) }
	C.zct_set(7, 1)
	app.poll()
	assert client.connection_id() or { panic(err) } == 99
	client.drop()
	assert C.zct_released(20) == 0
	app.drop()
	assert_core_closed()
	assert C.zct_released(50) == 1
	assert C.zct_released(51) == 1
}

fn test_connect_hello_rejection_error_statuses_and_timeout() {
	for bad_hello in [1, 2, 3] {
		C.zct_reset()
		C.zct_set(6, bad_hello)
		mut app := application(fixture_host())
		mut client := fixture_client(&app)
		mut task := client.connect(true)
		mut result := complete(&task)
		assert result.failure.contains(match bad_hello {
			1 { 'no hello message received' }
			2 { 'invalid hello message received' }
			else { 'invalid peer id' }
		})
		assert C.zct_count(int(NativeKind.peer_disconnect)) == 1
		assert C.zct_get(25) == if bad_hello == 1 { 0 } else { 1 }
		assert client.owner.get().status.current().kind == .connection_error
		result.drop()
		task.drop()
		client.drop()
		app.drop()
		assert_core_closed()
		assert C.zct_released(50) == 1
		assert C.zct_released(51) == 1
	}
	for status in [401, 426] {
		C.zct_reset()
		C.zct_set(5, status)
		mut app := application(fixture_host())
		mut client := fixture_client(&app)
		mut task := client.connect(true)
		mut result := complete(&task)
		assert result.error_kind == if status == 401 {
			EstablishErrorKind.unauthorized
		} else {
			EstablishErrorKind.upgrade_required
		}
		assert client.owner.get().status.current().kind == if status == 401 {
			StatusKind.connection_error
		} else {
			StatusKind.upgrade_required
		}
		assert C.zct_count(int(NativeKind.peer_add_connection)) == 0
		result.drop()
		task.drop()
		client.drop()
		app.drop()
		assert_core_closed()
	}
	C.zct_reset()
	C.zct_set(5, -1)
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	mut task := client.connect(true)
	mut waiting := task.poll()
	assert !waiting.ready
	waiting.drop()
	C.zct_time(19999)
	mut still := task.poll()
	assert !still.ready
	still.drop()
	C.zct_time(20000)
	mut timeout := complete(&task)
	assert timeout.result_kind == .timeout
	assert client.owner.get().status.current().kind == .connection_error
	timeout.drop()
	task.drop()
	client.drop()
	app.drop()
	assert_core_closed()
}

fn test_rpc_redirect_proxy_selection_and_header_validation() {
	C.zct_reset()
	mut host := fixture_host()
	host.proxy = ParsedUrl{ text: 'http://proxy:8080', scheme: 'http', host: 'proxy', port: u16(8080) }
	mut app := application(host)
	mut client := fixture_client(&app)
	mut attempt := client.establish_websocket_connection(Credentials{ user_id: 7, access_token: 'stored' })
	mut result := complete(&attempt)
	assert result.failure == ''
	assert C.zct_count(int(NativeKind.connect_proxy)) == 1
	assert C.zct_count(int(NativeKind.connect_tcp)) == 0
	result.drop()
	attempt.drop()
	C.zct_set(15, 1)
	mut direct := client.establish_websocket_connection(Credentials{ user_id: 7, access_token: 'stored' })
	mut direct_result := complete(&direct)
	assert direct_result.failure == ''
	assert C.zct_count(int(NativeKind.connect_tcp)) == 1
	direct_result.drop()
	direct.drop()
	mut invalid := client.establish_websocket_connection(Credentials{ user_id: 7, access_token: 'bad\r\nvalue' })
	mut invalid_result := complete(&invalid)
	assert invalid_result.error_kind == .invalid_header
	assert C.zct_count(int(NativeKind.websocket_handshake)) == 2
	invalid_result.drop()
	invalid.drop()
	client.drop()
	app.drop()
	assert_core_closed()
	C.zct_reset()
	C.zct_set(16, 200)
	mut app2 := application(fixture_host())
	mut client2 := fixture_client(&app2)
	mut rpc := client2.rpc_url()
	mut response := complete(&rpc)
	assert response.failure.contains('unexpected /rpc response status 200')
	response.drop()
	rpc.drop()
	client2.drop()
	app2.drop()
	assert_core_closed()
}

fn test_optional_staff_cloud_delivery_backoff_and_cancellation() {
	C.zct_reset()
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	client.add_message_to_client_handler(fixture_backend(tracked(91)))
	mut changes := client.cloud_connection_id()
	assert changes.current() == 0
	mut signed := client.sign_in_with_optional_connect(true)
	mut result := complete(&signed)
	assert result.failure == ''
	result.drop()
	signed.drop()
	app.poll()
	assert C.zct_count(int(NativeKind.cloud_connect)) == 1
	assert changes.current() == 1
	assert C.zct_count(int(NativeKind.websocket_handshake)) == 0
	C.zct_set(9, 1)
	app.poll()
	assert C.zct_get(20) == 1
	assert C.zct_released(82) == 1
	C.zct_set(9, 2)
	app.poll()
	C.zct_time(499)
	app.poll()
	assert C.zct_count(int(NativeKind.cloud_connect)) == 1
	C.zct_time(500)
	app.poll()
	assert C.zct_count(int(NativeKind.cloud_connect)) == 2
	assert changes.current() == 2
	client.set_status(Status{ kind: .signed_out }) or { panic(err) }
	app.poll()
	assert app.owner.get().executor.get().tasks.len == 0
	assert C.zct_released(80) == 2
	assert C.zct_released(81) == 2
	changes.drop()
	client.drop()
	app.drop()
	assert_core_closed()
	assert C.zct_released(91) == 1
	// Failed connection attempts double the delay; a clean stream close resets it.
	C.zct_reset()
	C.zct_set(8, 1)
	mut app2 := application(fixture_host())
	mut client2 := fixture_client(&app2)
	client2.connect_to_cloud() or { panic(err) }
	app2.poll()
	C.zct_time(499)
	app2.poll()
	assert C.zct_count(int(NativeKind.cloud_connect)) == 1
	C.zct_time(500)
	app2.poll()
	assert C.zct_count(int(NativeKind.cloud_connect)) == 2
	C.zct_time(1499)
	app2.poll()
	assert C.zct_count(int(NativeKind.cloud_connect)) == 2
	C.zct_time(1500)
	C.zct_set(8, 0)
	C.zct_set(9, 2)
	app2.poll()
	assert C.zct_count(int(NativeKind.cloud_connect)) == 3
	C.zct_time(1999)
	app2.poll()
	assert C.zct_count(int(NativeKind.cloud_connect)) == 3
	C.zct_time(2000)
	app2.poll()
	assert C.zct_count(int(NativeKind.cloud_connect)) == 4
	client2.drop()
	app2.drop()
	assert_core_closed()
	C.zct_reset()
	C.zct_set(10, 1)
	mut staff_app := application(fixture_host())
	mut staff_client := fixture_client(&staff_app)
	mut signin := staff_client.sign_in_with_optional_connect(true)
	mut staff_signed := complete(&signin)
	assert staff_signed.failure == ''
	staff_signed.drop()
	signin.drop()
	staff_app.poll()
	assert C.zct_count(int(NativeKind.websocket_handshake)) == 1
	assert staff_client.owner.get().status.current().kind == .connected
	staff_client.drop()
	staff_app.drop()
	assert_core_closed()
}

fn test_reconnect_backoff_status_capping_and_weak_actions() {
	C.zct_reset()
	C.zct_set(5, 500)
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	init(&client, &app) or { panic(err) }
	assert C.zct_count(int(NativeKind.register_action)) == 3
	app.dispatch(.reconnect) or { panic(err) }
	assert C.zct_count(int(NativeKind.peer_teardown)) == 0
	app.poll()
	assert C.zct_count(int(NativeKind.peer_teardown)) == 1
	assert client.owner.get().status.current().kind == .connection_lost
	mut now := u64(0)
	for delay in [u64(500), 1000, 2000, 4000, 8000, 16000, 30000, 30000] {
		app.poll()
		status := client.owner.get().status.current()
		assert status.kind == .reconnection_error
		assert status.next_reconnection == now + delay
		now += delay
		C.zct_time(now)
	}
	client.set_status(Status{ kind: .signed_out }) or { panic(err) }
	app.poll()
	assert app.owner.get().executor.get().tasks.len == 0
	client.drop()
	assert C.zct_released(20) == 1
	app.dispatch(.sign_in) or { panic(err) }
	assert app.owner.get().executor.get().tasks.len == 0
	app.drop()
	assert_core_closed()
}

fn test_pending_entity_delivery_subscription_consumption_and_request_handlers() {
	C.zct_reset()
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	client.set_status(Status{ kind: .connected, connection_id: 77, peer_id: PeerId{ id: 2 } }) or { panic(err) }
	mut route := client.add_entity_route(Handler{ backend: fixture_backend(tracked(92)), entity_type: 'Document', message_type: 'Edit', is_request: true })
	pending := client.subscribe_to_entity('Document', 5) or { panic(err) }
	assert client.owner.strong_count() == 2
	client.handle_message(Envelope{ id: 101, type_name: 'Edit', remote_entity_id: 5, resources: [tracked(93)] }) or { panic(err) }
	client.handle_message(Envelope{ id: 102, type_name: 'Edit', remote_entity_id: 5, resources: [tracked(94)] }) or { panic(err) }
	assert C.zct_count(int(NativeKind.peer_unhandled)) == 2
	assert C.zct_count(int(NativeKind.invoke_handler)) == 0
	assert C.zct_released(93) == 0
	mut entity := entity(EntityData{ type_name: 'Document', resource: tracked(91) })
	mut subscription := pending.set_entity(&entity) or { panic(err) }
	assert C.zct_count(int(NativeKind.invoke_handler)) == 2
	assert client.owner.strong_count() == 3 // caller plus two detached handler jobs, pending owner consumed
	route.drop()
	assert C.zct_released(92) == 0
	entity.drop()
	assert C.zct_released(91) == 0
	app.poll()
	assert C.zct_count(int(NativeKind.peer_send_response)) == 2
	assert C.zct_released(86) == 2
	assert C.zct_released(92) == 1
	assert C.zct_released(91) == 1
	assert C.zct_released(93) == 1
	assert C.zct_released(94) == 1
	assert client.owner.strong_count() == 1
	subscription.drop()
	// Dropping a pending subscriber drops its actual queued message and client hold.
	mut pending2 := client.subscribe_to_entity('Document', 8) or { panic(err) }
	mut route2 := client.add_entity_route(Handler{ backend: fixture_backend(tracked(95)), entity_type: 'Document', message_type: 'Change' })
	client.handle_message(Envelope{ type_name: 'Change', remote_entity_id: 8, resources: [tracked(96)] }) or { panic(err) }
	pending2.drop()
	assert C.zct_released(96) == 1
	assert client.owner.strong_count() == 1
	route2.drop()
	client.drop()
	app.drop()
	assert_core_closed()
	assert C.zct_released(95) == 1
}

fn test_direct_handler_weak_entity_and_error_response_cleanup() {
	C.zct_reset()
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	client.set_status(Status{ kind: .connected, connection_id: 77 }) or { panic(err) }
	mut target := entity(EntityData{ type_name: 'Workspace', resource: tracked(91) })
	mut subscription := client.add_request_handler(target.downgrade(), Handler{ backend: fixture_backend(tracked(92)), entity_type: 'Workspace', message_type: 'Request' })
	C.zct_set(18, 2)
	client.handle_message(Envelope{ id: 103, type_name: 'Request' }) or { panic(err) }
	app.poll()
	assert C.zct_count(int(NativeKind.peer_send_response)) == 1
	assert C.zct_released(86) == 1
	target.drop()
	client.handle_message(Envelope{ id: 104, type_name: 'Request' }) or { panic(err) }
	assert C.zct_count(int(NativeKind.peer_unhandled)) == 1
	subscription.drop()
	assert C.zct_released(92) == 1
	client.drop()
	app.drop()
	assert_core_closed()
	assert C.zct_released(91) == 1
}

fn test_llm_retry_once_raw_response_and_unauthorized_signout() {
	C.zct_reset()
	C.zct_set(12, 1)
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	mut request := client.authenticated_llm_request(tracked(97), 'org-id', fixture_backend(tracked(98)))
	mut response := complete(&request)
	assert response.failure == ''
	assert response.status_code == 200
	assert response.resources.len == 1
	assert C.zct_count(int(NativeKind.llm_cached)) == 1
	assert C.zct_count(int(NativeKind.llm_refresh)) == 1
	assert C.zct_count(int(NativeKind.build_llm_request)) == 2
	assert C.zct_count(int(NativeKind.http_send)) == 2
	assert C.zct_released(70) == 2
	assert C.zct_released(71) == 1
	request.drop()
	assert C.zct_released(71) == 1
	response.drop()
	assert C.zct_released(71) == 2
	assert C.zct_released(97) == 1
	assert C.zct_released(98) == 1
	mut sender, mut receiver := remoteclient.channel(0)
	client.install_sign_out_sender(sender.clone())
	C.zct_set(11, 401)
	mut token := client.cached_llm_token(tracked(99), 'org-id')
	mut error_result := complete(&token)
	assert error_result.error_kind == .unauthorized
	mut notice := receiver.poll()
	assert notice.items.len == 1
	notice.drop()
	error_result.drop()
	token.drop()
	sender.drop()
	receiver.drop()
	assert C.zct_released(99) == 1
	client.drop()
	app.drop()
	assert_core_closed()
}

fn test_rpc_returned_future_owns_peer_not_client_and_payload_lifetimes() {
	C.zct_reset()
	C.zct_set(17, 1)
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	client.set_status(Status{ kind: .connected, connection_id: 77 }) or { panic(err) }
	mut request := client.request(Envelope{ type_name: 'Lookup', resources: [tracked(97)] })
	client.drop()
	assert C.zct_released(20) == 0
	assert C.zct_released(3) == 1
	assert C.zct_released(21) == 1
	assert C.zct_released(22) == 1
	assert C.zct_released(23) == 1
	mut pending := request.poll()
	assert !pending.ready
	pending.drop()
	C.zct_set(17, 0)
	mut response := complete(&request)
	assert response.bytes.bytestr() == 'payload'
	assert C.zct_released(20) == 1
	assert C.zct_released(97) == 1
	assert C.zct_released(84) == 1
	assert C.zct_released(83) == 0
	request.drop()
	assert C.zct_released(83) == 0
	response.drop()
	assert C.zct_released(83) == 1
	app.drop()
	assert_core_closed()
	C.zct_reset()
	mut app2 := application(fixture_host())
	mut client2 := fixture_client(&app2)
	client2.set_status(Status{ kind: .connected, connection_id: 77 }) or { panic(err) }
	mut dynamic := client2.request_dynamic(Envelope{}, 'Lookup')
	mut envelope := complete(&dynamic)
	assert envelope.messages[0].type_name == 'Reply'
	assert C.zct_released(84) == 1
	envelope.drop()
	dynamic.drop()
	assert C.zct_released(83) == 1
	mut stream := client2.request_stream_dynamic(Envelope{}, 'Stream')
	mut opened := complete(&stream)
	assert opened.resources.len == 1
	opened.drop()
	stream.drop()
	assert C.zct_released(85) == 1
	client2.drop()
	app2.drop()
	assert_core_closed()
}

fn test_default_adapter_errors_and_owned_request_cleanup() {
	C.zct_reset()
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	client.send(Envelope{ type_name: 'Disconnected', resources: [tracked(102)] }) or { assert err.msg() == 'not connected' }
	assert C.zct_released(102) == 1
	client.send_response(Envelope{ type_name: 'DisconnectedResponse', resources: [tracked(103)] }, 'DisconnectedResponse') or { assert err.msg() == 'not connected' }
	assert C.zct_released(103) == 1
	client.drop()
	app.drop()
	assert_core_closed()
	mut backend := Backend{ resource: tracked(100) }
	mut request := NativeRequest{ kind: .connect_tcp, resources: [tracked(101)] }
	if mut reply := backend.call(request) {
		reply.drop()
		assert false
	} else {
		assert err.msg() == 'collaboration backend unavailable: connect_tcp'
	}
	assert C.zct_released(101) == 1
	backend.drop()
	assert C.zct_released(100) == 1
	C.zct_reset()
	C.zct_set(26, 1)
	mut partial_app := application(fixture_host())
	if mut partial := new_client(tracked(2), tracked(3), &partial_app) {
		partial.drop()
		assert false
	} else {
		assert err.msg() == 'provider unavailable'
	}
	for id in [2, 3, 20, 21, 22] {
		assert C.zct_released(id) == 1
	}
	assert C.zct_released(23) == 0
	partial_app.drop()
	assert C.zct_released(1) == 1
	assert C.zct_active_ops() == 0
}

fn test_handler_future_captures_scalar_id_without_retaining_client() {
	C.zct_reset()
	C.zct_set(18, 1)
	mut app := application(fixture_host())
	mut client := fixture_client(&app)
	client.set_id(7)
	mut target := entity(EntityData{ type_name: 'Workspace', resource: tracked(91) })
	mut subscription := client.add_message_handler(target.downgrade(), Handler{ backend: fixture_backend(tracked(92)), entity_type: 'Workspace', message_type: 'Notification' })
	client.handle_message(Envelope{ id: 101, type_name: 'Notification', resources: [tracked(93)] }) or { panic(err) }
	assert client.owner.strong_count() == 1
	client.set_id(9)
	target.drop()
	client.drop()
	assert C.zct_released(20) == 1
	assert C.zct_released(21) == 1
	assert C.zct_released(91) == 0
	assert C.zct_released(92) == 0
	subscription.drop()
	app.poll()
	assert C.zct_get(28) == 0
	C.zct_set(18, 0)
	app.poll()
	assert C.zct_get(28) == 1
	assert C.zct_released(91) == 1
	assert C.zct_released(92) == 1
	assert C.zct_released(93) == 1
	assert C.zct_released(86) == 1
	app.drop()
	assert_core_closed()
	C.zct_reset()
	mut app2 := application(fixture_host())
	mut client2 := fixture_client(&app2)
	mut stream := client2.request_stream_dynamic(Envelope{}, 'NotConnected')
	assert C.zct_get(27) == 0
	mut failed := complete(&stream)
	assert failed.failure == 'not connected'
	assert C.zct_get(27) == 1
	failed.drop()
	stream.drop()
	client2.drop()
	app2.drop()
	assert_core_closed()
}
