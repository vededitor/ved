// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

import os
import encoding.utf8
import sync.arc
import modules.remote.remoteclient

#flag -I @VMODROOT/modules/collaboration/collabclient
#include "collabclient_native.h"

fn C.zcc_lock()
fn C.zcc_unlock()

pub const initial_reconnection_delay_ms = u64(500)
pub const max_reconnection_delay_ms = u64(30000)
pub const connection_timeout_ms = u64(20000)
pub const zed_url_scheme = 'zed'

pub enum Action {
	sign_in
	sign_out
	reconnect
}

pub enum ReleaseChannel {
	stable
	preview
	nightly
	dev
}

pub enum StatusKind {
	signed_out
	upgrade_required
	authenticating
	authenticated
	authentication_error
	connecting
	connection_error
	connected
	connection_lost
	reauthenticating
	reauthenticated
	reconnecting
	reconnection_error
}

pub struct PeerId implements Copy {
pub:
	owner_id u32
	id       u32
}

pub struct Status implements Copy {
pub:
	kind              StatusKind
	peer_id           PeerId
	connection_id     u64
	next_reconnection u64
}

pub fn (value Status) is_connected() bool { return value.kind == .connected }

pub fn (value Status) was_connected() bool {
	return value.kind in [.connection_lost, .reauthenticating, .reauthenticated, .reconnecting]
}

pub fn (value Status) is_or_was_connected() bool {
	return value.is_connected() || value.was_connected()
}

pub fn (value Status) is_signing_in() bool {
	return value.kind in [.authenticating, .reauthenticating, .connecting, .reconnecting]
}

pub fn (value Status) is_signed_out() bool { return value.kind in [.signed_out, .upgrade_required] }

pub enum EstablishErrorKind {
	none
	upgrade_required
	unauthorized
	other
	invalid_header
	io
	websocket
}

pub struct EstablishConnectionError implements IError {
pub:
	kind    EstablishErrorKind
	message string
}

pub fn (value EstablishConnectionError) msg() string {
	return match value.kind {
		.upgrade_required { 'upgrade required' }
		.unauthorized { 'unauthorized' }
		else { value.message.clone() }
	}
}

pub fn (value EstablishConnectionError) code() int { return int(value.kind) }

pub fn websocket_error(status ?int, message string) EstablishConnectionError {
	return EstablishConnectionError{ kind: if status == ?int(401) {
		.unauthorized
	} else if status == ?int(426) {
		.upgrade_required
	} else {
		.other
	}, message: message }
}

pub fn other_error(message string) EstablishConnectionError {
	return EstablishConnectionError{ kind: .other, message: message }
}

pub enum ConnectionResultKind {
	result
	timeout
	connection_reset
}

pub struct Credentials implements Owned, IClone, Drop {
pub mut:
	user_id      u64
	access_token string
}

@[markused]
pub fn (mut value Credentials) drop() { value.access_token = '' }

pub fn (value &Credentials) authorization_header() string {
	return '${value.user_id} ${value.access_token}'
}

pub fn (value &'a Credentials) token['a]() &'a string { return &value.access_token }

pub struct ClientSettings implements Owned, IClone {
pub:
	server_url      string
	credentials_url ?string
}

pub struct SettingsContent implements Owned, IClone {
pub:
	server_url          ?string
	credentials_url     ?string
	proxy               ?string
	diagnostics         ?bool
	metrics             ?bool
	anthropic_retention ?bool
}

pub struct TelemetrySettings implements Copy {
pub:
	diagnostics         bool
	metrics             bool
	anthropic_retention bool
}

pub fn telemetry_settings(content &SettingsContent) TelemetrySettings {
	return TelemetrySettings{ diagnostics: content.diagnostics or { panic('missing telemetry diagnostics') }, metrics: content.metrics or { panic('missing telemetry metrics') }, anthropic_retention: content.anthropic_retention or { panic('missing telemetry anthropic_retention') } }
}

pub struct Environment implements Owned, IClone {
pub:
	server_url        ?string
	rpc_url           ?string
	impersonate_login ?string
	use_web_login     bool
	admin_api_token   ?string
	app_path          ?string
	always_active     bool
}

fn utf8_environment(name string) ?string {
	value := os.getenv_opt(name) or { return none }
	if !utf8.validate_str(value) { return none }
	return value
}

pub fn environment_from_process() Environment {
	impersonate := utf8_environment('ZED_IMPERSONATE')
	admin := utf8_environment('ZED_ADMIN_API_TOKEN')
	always := utf8_environment('ZED_ALWAYS_ACTIVE')
	return Environment{ server_url: utf8_environment('ZED_SERVER_URL'), rpc_url: utf8_environment('ZED_RPC_URL'), impersonate_login: if text := impersonate {
		if text.len > 0 { ?string(text.clone()) } else { none }
	} else {
		none
	}, use_web_login: utf8_environment('ZED_WEB_LOGIN') != none, admin_api_token: if text := admin {
		if text.len > 0 { ?string(text.clone()) } else { none }
	} else {
		none
	}, app_path: utf8_environment('ZED_APP_PATH'), always_active: if text := always {
		text.len > 0
	} else {
		false
	} }
}

pub fn client_settings(content &SettingsContent, environment &Environment) ClientSettings {
	return ClientSettings{ server_url: if url := environment.server_url {
		url.clone()
	} else {
		content.server_url or { panic('missing server_url setting') }
	}, credentials_url: if url := content.credentials_url { url.clone() } else { none } }
}

pub struct ProxySettings implements Owned, IClone {
pub:
	proxy ?string
}

pub fn proxy_settings(content &SettingsContent) ProxySettings {
	if proxy := content.proxy {
		text := rust_trim(&proxy)
		if text.len > 0 { return ProxySettings{ proxy: text } }
	}
	return ProxySettings{}
}

pub struct ParsedUrl implements Owned, IClone {
pub:
	text   string
	scheme string
	host   ?string
	port   ?u16
	query  string
}

pub fn (value &ProxySettings) proxy_url(host &Host) ?ParsedUrl {
	if proxy := value.proxy {
		text := rust_trim(&proxy)
		if text.len > 0 {
			if parsed := host.parse_url(&text) {
				return parsed
			} else {
				host.log('Error parsing proxy settings: ${err.msg()}')
			}
		}
	}
	mut reply := host.call(NativeRequest{ kind: .read_proxy_environment }) or {
		host.log(err.msg())
		return none
	}
	defer { reply.drop() }
	if reply.urls.len > 0 { return reply.urls[0].clone() }
	return none
}

fn rust_trim(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && whitespace(runes[start]) { start++ }
	for end > start && whitespace(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

fn whitespace(value rune) bool {
	return value in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (value >= 0x2000 && value <= 0x200a)
}

fn strict_u64(text &string) !u64 {
	bytes := text.bytes()
	mut index := 0
	mut number := u64(0)
	if bytes.len > 0 && bytes[0] == `+` { index++ }
	if index == bytes.len { return error('cannot parse integer from empty string') }
	for index < bytes.len {
		byte := bytes[index]
		if byte < `0` || byte > `9` { return error('invalid digit found in string') }
		digit := u64(byte - `0`)
		if number > (u64(-1) - digit) / 10 {
			return error('number too large to fit in target type')
		}
		number = number * 10 + digit
		index++
	}
	return number
}

pub enum ZedLinkKind {
	channel
	channel_notes
}

pub struct ZedLink implements Owned, IClone {
pub:
	kind       ZedLinkKind
	channel_id u64
	heading    ?string
}

pub fn parse_zed_link(link &string, settings &ClientSettings) ?ZedLink {
	mut path := ''
	if link.starts_with(settings.server_url) && link[settings.server_url.len..].starts_with('/') {
		path = link[settings.server_url.len + 1..].clone()
	} else if link.starts_with('zed://') {
		path = link[6..].clone()
	} else {
		return none
	}
	parts := path.split('/')
	if parts.len < 2 || parts[0] != 'channel' { return none }
	slug := parts[1].split('-')
	number := slug.last()
	id := strict_u64(&number) or { return none }
	if parts.len == 2 { return ZedLink{ kind: .channel, channel_id: id } }
	if parts[2].starts_with('notes#') {
		return ZedLink{ kind: .channel_notes, channel_id: id, heading: parts[2][6..].clone() }
	}
	if parts[2] == 'notes' { return ZedLink{ kind: .channel_notes, channel_id: id } }
	return none
}

pub struct Envelope implements Owned, IClone, Drop {
pub mut:
	id               u32
	responding_to    ?u32
	type_name        string
	entity_type      string
	remote_entity_id u64
	sender           PeerId
	original_sender  ?PeerId
	peer_id          ?PeerId
	body             []u8
	resources        []remoteclient.NativeHandle
}

@[markused]
pub fn (mut value Envelope) drop() {
	value.type_name = ''
	value.entity_type = ''
	value.body = []u8{}
	for i in 0 .. value.resources.len { value.resources[i].drop() }
	value.resources = []remoteclient.NativeHandle{}
}

struct WatchData[T] implements Owned {
mut:
	values  []T
	version u64
	closed  bool
}

pub struct Watch[T] implements Owned, IClone, Drop {
	owner arc.Arc[WatchData[T]]
mut:
	seen        u64
	initialized bool
}

pub fn watch[T](value T) Watch[T] {
	return Watch[T]{ owner: arc.new(WatchData[T]{ values: [value] }) }
}

pub fn (value &Watch[T]) clone() Watch[T] {
	return Watch[T]{ owner: value.owner.clone(), seen: value.seen, initialized: value.initialized }
}

@[markused]
pub fn (mut value Watch[T]) drop() { value.owner.drop() }

pub fn (value &Watch[T]) current() T {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	return value.owner.get().values[0]
}

pub fn (value &Watch[T]) version() u64 {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	return value.owner.get().version
}

pub fn (mut value Watch[T]) next() ?T {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	data := value.owner.get()
	if !value.initialized || value.seen != data.version {
		value.initialized = true
		value.seen = data.version
		return data.values[0]
	}
	return none
}

fn (value &Watch[T]) update(item T) {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { value.owner.get() }
	data.values = [item]
	data.version++
}

fn (value &Watch[T]) close() {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { value.owner.get() }
	data.closed = true
}

pub fn (value &Watch[T]) is_closed() bool { return value.owner.get().closed }
