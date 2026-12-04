// SPDX-License-Identifier: GPL-3.0-or-later
module sandbox

pub fn resolve_restricted_network(domains &[]string, ports &[]u16, allow_services bool, host &NativeHost) !NetSetup {
	mut patterns := []HostPattern{cap: domains.len}
	for domain in domains {
		pattern := host.parse_host(domain.clone()) or {
			return failure(.invalid_request, "invalid network host '${*domain}': ${err.msg()}")
		}
		patterns << pattern
	}
	if u16(0) in ports {
		return failure(.invalid_request, 'TCP port 0 is not a valid destination port')
	}
	return NetSetup{
		mode:                          .restricted
		allowlist:                     patterns
		allowed_tcp_ports:             ports.clone()
		allow_system_network_services: allow_services
	}
}

pub fn linux_probe_network(network &SandboxNetPolicy) NetworkAccess {
	// A restricted probe only needs the namespace flag, never a live proxy port.
	return NetworkAccess{ mode: network.mode, port: 0 }
}

// The source's borrowed map value is copied at this private adapter boundary;
// callers cannot retain an alias into a subsequently rewritten environment.
pub fn first_nonempty_env_value(env &map[string]string, names &[]string) ?string {
	for name in names {
		if value := env[*name] {
			if has_non_whitespace(&value) {
				return value.clone()
			}
		}
	}
	return none
}

// Rust str::trim uses Unicode White_Space; V trim_space is ASCII-only.
// Only emptiness is tested, so preserve the original bytes for proxy parsing.
fn has_non_whitespace(text &string) bool {
	for scalar in text.runes() {
		if !((scalar >= 0x09 && scalar <= 0x0d) || scalar == 0x20
			|| scalar == 0x85 || scalar == 0xa0 || scalar == 0x1680
			|| (scalar >= 0x2000 && scalar <= 0x200a) || scalar == 0x2028
			|| scalar == 0x2029 || scalar == 0x202f || scalar == 0x205f || scalar == 0x3000) {
			return true
		}
	}
	return false
}

pub fn upstream_proxy_from_env(env &map[string]string, host &NativeHost) ?UpstreamProxy {
	names := ['HTTPS_PROXY', 'https_proxy', 'ALL_PROXY', 'all_proxy', 'HTTP_PROXY', 'http_proxy']
	no_proxy_names := ['NO_PROXY', 'no_proxy']
	url := first_nonempty_env_value(env, &names)
	no_proxy := first_nonempty_env_value(env, &no_proxy_names)
	parsed := host.parse_upstream(url, no_proxy) or {
		eprintln('[sandbox/network] ignoring upstream proxy env: ${err.msg()}')
		return none
	}
	return parsed.value
}

// Both casings are set on Unix. On Windows every old case variant is removed,
// preventing an inherited lowercase variable from winning in the environment.
pub fn apply_proxy_env(mut env map[string]string, port u16, platform Platform) {
	url := 'http://127.0.0.1:${port}'
	for name in ['HTTPS_PROXY', 'HTTP_PROXY', 'ALL_PROXY', 'NO_PROXY'] {
		value := if name == 'NO_PROXY' { '' } else { url.clone() }
		if platform == .windows {
			keys := env.keys()
			for key in keys {
				if key.to_lower() == name.to_lower() {
					env.delete(key)
				}
			}
		} else {
			env[name.to_lower()] = value.clone()
		}
		// Blanking NO_PROXY ensures all egress reaches the in-process proxy.
		env[name] = value.clone()
	}
}

pub enum ProxyEventKind {
	ready
	request_attempt
	request_completed
}

// Owned payloads stand in for the missing http_proxy crate's exported types.
// Native adapters provide the original method spelling and denial description.
pub struct DenyReason implements IClone {
pub:
	description string
}

pub struct RequestMethod implements IClone {
pub:
	name string
}

pub fn (method &RequestMethod) as_str() string {
	return method.name.clone()
}

pub struct RequestOutcome implements IClone {
pub:
	allowed bool
	reason  DenyReason
	detail  string
}

pub struct ProxyEvent implements IClone {
pub:
	kind              ProxyEventKind
	host              string
	port              u16
	method            RequestMethod
	outcome           RequestOutcome
	bytes_to_remote   u64
	bytes_from_remote u64
	duration_ms       u64
}

pub fn log_proxy_event(event &ProxyEvent) {
	match event.kind {
		.ready {}
		.request_attempt {
			eprintln('[sandbox/network] ${event.method.as_str()} ${event.host}:${event.port} → ${event.outcome}')
		}
		.request_completed {
			eprintln('[sandbox/network] completed ${event.method.as_str()} ${event.host}:${event.port} sent=${event.bytes_to_remote} recv=${event.bytes_from_remote} duration=${event.duration_ms}ms')
		}
	}
}

struct EventForwarding {
mut:
	sinks []EventSink
}

fn drain_proxy_events(events ProxyEventStream, sinks []EventSink) {
	mut forward := EventForwarding{ sinks: sinks }
	for {
		next := events.next(events.resource.id) or { break }
		if event := next.value {
			log_proxy_event(&event)
			if forward.sinks.len > 0 {
				forward.sinks[0].send(event) or {
					// Once the destination disconnects, retain logging but release
					// the failed sender and stop forwarding subsequent events.
					forward.sinks.clear()
				}
			}
		} else {
			break
		}
	}
}

pub fn spawn_proxy_event_logger(events ProxyEventStream, forward_to []EventSink) {
	// The stream owner is transferred to the thread and dropped when it closes.
	spawn drain_proxy_events(events, forward_to)
}
