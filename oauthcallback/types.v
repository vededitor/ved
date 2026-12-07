// SPDX-License-Identifier: GPL-3.0-or-later
module oauthcallback

pub const callback_timeout_ms = u64(120000)
pub const cancel_path = '/cancel'
pub const bind_max_attempts = 10
pub const bind_retry_delay_ms = u64(200)
pub const cancel_request_timeout_ms = u64(2000)

// Rust's static strings become an owned configuration snapshot. Readers borrow
// it; the task copies only the callback path it retains after startup returns.
pub struct OAuthCallbackServerConfig implements IClone {
pub:
	host string = '127.0.0.1'
	preferred_port u16
	fallback_port ?u16
	path string = '/callback'
}
pub fn default_config() OAuthCallbackServerConfig { return OAuthCallbackServerConfig{} }
pub struct OAuthCallbackParams implements IClone { pub: code string state string }

// A descriptor is a unique owner; tasks move their listener and sender.
pub struct NativeHandle implements Drop {
pub:
	id u64
	@[required]
	release fn (u64)
mut:
	closed bool
}
pub fn (mut handle NativeHandle) drop() {
	if !handle.closed { handle.closed = true; handle.release(handle.id) }
}
pub struct BoundServer { pub: handle NativeHandle port ?u16 }
// One-element slots permit explicit move-out with pop(), preserving one-shot ownership.
pub struct CompletionChannel { pub mut: sender []NativeHandle receiver []NativeHandle }
pub struct StartedServer { pub: redirect_uri string receiver NativeHandle }
pub struct CallbackCompletion implements IClone { pub: params ?OAuthCallbackParams failure ?string }
pub struct Request { pub: handle NativeHandle url string }
pub struct ReceivedRequest { pub mut: requests []Request }
pub struct Header implements IClone { pub: name string value string }
pub struct Response implements IClone { pub: status int headers []Header body string }
pub struct ParsedUrl { pub: path string query ?string }
pub struct SocketAddress { pub: text string }
pub struct ResolvedAddress { pub: address ?SocketAddress }
pub enum BindFailure { other address_in_use }
pub struct BindError implements IError { pub: kind BindFailure detail string }
pub fn (failure &BindError) msg() string { return failure.detail.clone() }
pub fn (failure &BindError) code() int { return int(failure.kind) }

// Native tiny_http, URL, DNS/TCP, clock and executor integration boundaries.
// Binding must report address-in-use as BindError, not a platform errno.
pub interface Host {
mut:
	bind(host &string, port u16) !BoundServer
	completion_channel() CompletionChannel
	spawn(task CallbackTask)
	now_ms() u64
	sender_is_cancelled(sender u64) bool
	recv_timeout(server u64, timeout_ms u64) !ReceivedRequest
	respond(request u64, response Response) !
	send_completion(sender u64, completion CallbackCompletion)
	parse_url(url &string) !ParsedUrl
	resolve_first(host &string, port u16) !ResolvedAddress
	connect_timeout(address &SocketAddress, timeout_ms u64) !NativeHandle
	set_read_timeout(stream u64, timeout_ms u64) !
	set_write_timeout(stream u64, timeout_ms u64) !
	write_all(stream u64, bytes &[]u8) !
	read_discard(stream u64, max_bytes int) !int
	sleep_ms(duration u64)
	log_error(message &string)
	log_warning(message &string)
}
pub struct CallbackTask { pub: server BoundServer sender NativeHandle expected_path string }
