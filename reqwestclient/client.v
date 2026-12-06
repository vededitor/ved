// SPDX-License-Identifier: Apache-2.0
// Modified translation of crates/reqwest_client/src/reqwest_client.rs.
module reqwestclient

import net.urllib
import os

pub struct Duration {
pub:
	seconds     u64
	nanoseconds u32
}

pub struct Url implements IClone {
pub:
	text string
}

pub fn parse_url(text &string) !Url {
	parsed := urllib.parse(text.clone())!
	if parsed.scheme.len == 0 { return error('relative URL without a base') }
	if parsed.scheme in ['http', 'https'] && parsed.host.len == 0 { return error('empty URL host') }
	return Url{ text: parsed.str() }
}

pub struct ClientBuilder implements IClone {
pub mut:
	rustls_tls                  bool     = true
	connect_timeout             Duration = Duration{ seconds: 10 }
	tcp_keepalive               Duration = Duration{ seconds: 30 }
	pool_idle_timeout           Duration = Duration{ seconds: 30 }
	http2_keep_alive_interval   Duration = Duration{ seconds: 15 }
	http2_keep_alive_timeout    Duration = Duration{ seconds: 10 }
	http2_keep_alive_while_idle bool     = true
	read_timeout                ?Duration
	default_headers             map[string]string
	proxy                       ?Url
	no_proxy                    ?string
	preconfigured_tls           bool
}

/// Shared connection-management configuration for every client this type
/// builds. `read_timeout` sets an idle timeout on each body read (see
/// [`ReqwestClient::proxy_user_agent_and_read_timeout`]); `None` leaves
/// reads without a timeout.
pub fn builder(read_timeout ?Duration) ClientBuilder {
	// Detect and drop connections that have silently gone bad on a
	// flaky path (NAT timeouts, resets) instead of reusing them. A
	// stale reused HTTP/2 connection is a common source of
	// `BadRecordMac` TLS errors against long-lived endpoints.
	return ClientBuilder{ read_timeout: read_timeout }
}

pub struct ClientFactoryApi {
pub:
	build           fn (u64, &ClientBuilder) !NativeClient = missing_client_build
	validate_proxy  fn (u64, &Url) !                       = missing_proxy_validation
	no_proxy        fn (u64) ?string                       = process_no_proxy
	log_proxy_error fn (u64, &Url, &string)                = ignore_proxy_error
}

fn missing_client_build(_ u64, _ &ClientBuilder) !NativeClient {
	return error('reqwest ClientBuilder adapter is not connected')
}

fn missing_proxy_validation(_ u64, _ &Url) ! {
	return error('reqwest Proxy::all adapter is not connected')
}

fn process_no_proxy(_ u64) ?string {
	if value := os.getenv_opt('NO_PROXY') { return value }
	return os.getenv_opt('no_proxy')
}

fn ignore_proxy_error(_ u64, _ &Url, _ &string) {}

pub struct ClientFactory implements Drop {
	context NativeHandle
	api     ClientFactoryApi
}

pub fn (factory &ClientFactory) clone() ClientFactory {
	return ClientFactory{ context: factory.context.clone(), api: factory.api }
}

pub fn (mut factory ClientFactory) drop() { factory.context.drop() }

pub struct Services {
	registry        RuntimeRegistry
	client_factory  ClientFactory
	runtime_factory RuntimeFactory
}

pub fn services(context NativeHandle, client_api ClientFactoryApi, runtime_api RuntimeFactoryApi) Services {
	return Services{ registry: new_runtime_registry(), client_factory: ClientFactory{ context: context.clone(), api: client_api }, runtime_factory: RuntimeFactory{ context: context, api: runtime_api } }
}

pub fn (service &Services) clone() Services {
	return Services{ registry: service.registry.clone(), client_factory: service.client_factory.clone(), runtime_factory: service.runtime_factory.clone() }
}

pub struct ReqwestClient {
	native  NativeClient
	runtime NativeHandle
mut:
	proxy_value      ?Url
	user_agent_value ?string
}

pub fn new(service &Services) ReqwestClient {
	configuration := builder(none)
	native := service.client_factory.api.build(service.client_factory.context.id(), &configuration) or { panic('Failed to initialize HTTP client: ${err.msg()}') }
	return from_client(native, service) or { panic('Failed to initialize HTTP client: ${err.msg()}') }
}

fn validate_header(value &string) ! {
	for byte in value.bytes() {
		if (byte < 32 && byte != 9) || byte == 127 { return error('invalid HTTP header value') }
	}
}

pub fn user_agent(agent &string, service &Services) !ReqwestClient {
	validate_header(agent)!
	mut configuration := builder(none)
	configuration.default_headers['user-agent'] = agent.clone()
	native := service.client_factory.api.build(service.client_factory.context.id(), &configuration)!
	return from_client(native, service)
}

pub fn proxy_and_user_agent(proxy ?Url, user_agent &string, service &Services) !ReqwestClient {
	return proxy_user_agent_and_read_timeout(proxy, user_agent, none, service)
}

/// Like [`ReqwestClient::proxy_and_user_agent`], but also applies a
/// per-read idle timeout. `read_timeout` fires only after that long with no
/// bytes received on a response body and resets on every chunk, so it
/// aborts a silently stalled stream without disturbing a healthy one that
/// merely goes quiet between chunks. Callers streaming long-lived responses
/// (e.g. LLM completions, which can pause for tens of seconds during
/// provider-side reasoning while keep-alive bytes still flow) should size
/// it comfortably above the provider's keep-alive interval.
///
/// Note: on macOS the timeout is measured against a monotonic clock that
/// pauses during system sleep, so it does not fire from a suspend alone;
/// callers that need prompt detection of a connection killed while
/// suspended must re-validate the stream on wake themselves.
pub fn proxy_user_agent_and_read_timeout(proxy ?Url, agent &string, read_timeout ?Duration, service &Services) !ReqwestClient {
	validate_header(agent)!
	mut configuration := builder(read_timeout)
	configuration.default_headers['user-agent'] = agent.clone()
	mut accepted_proxy := ?Url(none)
	if url := proxy {
		mut valid := true
		service.client_factory.api.validate_proxy(service.client_factory.context.id(), &url) or {
			message := err.msg()
			service.client_factory.api.log_proxy_error(service.client_factory.context.id(), &url, &message)
			valid = false
		}
		if valid {
			configuration.proxy = url.clone()
			// Respect NO_PROXY env var
			configuration.no_proxy = service.client_factory.api.no_proxy(service.client_factory.context.id())
			accepted_proxy = url.clone()
		}
	}
	configuration.preconfigured_tls = true
	native := service.client_factory.api.build(service.client_factory.context.id(), &configuration)!
	mut client := from_client(native, service)!
	client.proxy_value = accepted_proxy
	client.user_agent_value = agent.clone()
	return client
}

pub fn from_client(native NativeClient, service &Services) !ReqwestClient {
	mut owned := native
	mut handle := []NativeHandle{}
	if current := service.runtime_factory.api.try_current(service.runtime_factory.context.id()) {
		handle << current
	} else {
		service.runtime_factory.api.log_fallback(service.runtime_factory.context.id())
		value := runtime(&service.registry, &service.runtime_factory) or {
			owned.drop()
			return err
		}
		handle << value
	}
	return ReqwestClient{ native: owned, runtime: handle.pop() }
}

pub fn (client &ReqwestClient) proxy() ?Url {
	if value := client.proxy_value { return value.clone() }
	return none
}

pub fn (client &ReqwestClient) user_agent() ?string {
	if value := client.user_agent_value { return value.clone() }
	return none
}

pub struct HttpError {
pub:
	message string
	url     ?Url
}

pub fn (err &HttpError) code() int { return 1 }

pub fn (err &HttpError) msg() string {
	if url := err.url { return '${err.message} (${url.text})' }
	return err.message.clone()
}

pub fn redact_error(source &HttpError) HttpError {
	if value := source.url {
		mut parsed := urllib.parse(value.text.clone()) or { return HttpError{ message: source.message.clone(), url: value.clone() } }
		query := parsed.raw_query
		mut output := ''
		mut cursor := 0
		mut changed := false
		for cursor < query.len {
			if query[cursor..].starts_with('key=') && cursor + 4 < query.len && query[cursor + 4] != `&` {
				output += 'key=REDACTED'
				cursor += 4
				for cursor < query.len && query[cursor] != `&` { cursor++ }
				changed = true
			} else {
				output += query[cursor].ascii_str()
				cursor++
			}
		}
		if changed {
			parsed.raw_query = output
			return HttpError{ message: source.message.clone(), url: Url{ text: parsed.str() } }
		}
		return HttpError{ message: source.message.clone(), url: value.clone() }
	}
	return HttpError{ message: source.message.clone() }
}
