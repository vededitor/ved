// SPDX-License-Identifier: GPL-3.0-or-later
module contextserveroauth

import sync.arc
import time

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? { $compile_error('contextserveroauth requires V -ownership') }
	return Host{core: arc.new(HostCore{id: id, api: api})}
}

pub fn (host &Host) clone() Host { return Host{core: host.core.clone()} }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() { core.api.release(core.id) }

pub fn host_count(host &Host) u64 { return host.core.strong_count() }

pub fn parse_url(host &Host, text &string) !Url {
	core := host.core.get()
	return core.api.parse_url(core.id, text)
}

fn decode(host &Host, kind DecodeKind, body &string) !Decoded {
	core := host.core.get()
	decoded := core.api.decode(core.id, kind, body)!
	if decoded.kind != kind { return error('OAuth decoder returned the wrong response type') }
	return decoded
}

pub fn serialize_session(host &Host, session &OAuthSession) !string {
	core := host.core.get()
	return core.api.encode_session(core.id, session)
}

pub fn deserialize_session(host &Host, encoded &string) !OAuthSession {
	decoded := decode(host, .session, encoded)!
	return decoded.session.clone()
}

fn send(host &Host, request HttpRequest) !HttpResponse {
	// The host blocks until the HTTP await resolves; a pending request is never
	// represented as a completed response. The request is owned for this call.
	core := host.core.get()
	return core.api.send(core.id, &request)
}

fn read_body(response &HttpResponse) !string {
	if response.body_error.present { return error(response.body_error.value.clone()) }
	return response.body.clone()
}

fn status_text(response &HttpResponse) string {
	if response.status_text.len > 0 { return response.status_text.clone() }
	return response.status.str()
}

fn now(host &Host) Instant {
	core := host.core.get()
	return core.api.now(core.id)
}

fn log_message(host &Host, warning bool, message string) {
	core := host.core.get()
	core.api.log(core.id, warning, &message)
}

fn missing_parse_url(_ u64, _ &string) !Url { return error('missing url::Url parsing adapter') }
fn missing_decode(_ u64, _ DecodeKind, _ &string) !Decoded { return error('missing serde_json OAuth response adapter') }
fn missing_encode_session(_ u64, _ &OAuthSession) !string { return error('missing OAuthSession serde serialization adapter') }
fn missing_send(_ u64, _ &HttpRequest) !HttpResponse { return error('missing http_client::HttpClient adapter') }
fn missing_parse_callback(_ u64, _ &string) !OAuthCallback { return error('missing oauth_callback_server query parser') }
fn missing_start_callback(_ u64) !CallbackBinding { return error('missing oauth_callback_server listener adapter') }
fn missing_poll_callback(_ u64, _ u64) !NativeCallback { return error('missing oauth_callback_server receiver adapter') }
fn missing_notify_session(_ u64, _ u64, _ &OAuthSession) ! { return error('missing refreshed-session sender adapter') }
fn ignore_resource(_ u64, _ u64) {}
fn ignore_release(_ u64) {}
fn ignore_log(_ u64, _ bool, _ &string) {}

fn system_now(_ u64) Instant {
	value := time.now()
	return Instant{seconds: value.unix(), nanoseconds: u32(value.nanosecond)}
}

pub fn consume_host(host Host) { _ = host_count(&host) }
pub fn consume_session(session OAuthSession) { _ = session.tokens.access_token.len }
pub fn consume_callback(future CallbackFuture) { _ = future.id }
