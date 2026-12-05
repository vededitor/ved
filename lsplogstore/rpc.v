// SPDX-License-Identifier: GPL-3.0-or-later
module lsplogstore

import x.json2

pub fn (kind MessageKind) opposite() MessageKind {
	return if kind == .send { .receive } else { .send }
}

pub fn (mut state RpcLogHeaderState) header_for_message(kind MessageKind, elapsed ?i64) ?string {
	starts_new_group := state.last_message_kind != ?MessageKind(kind) || state.last_message_had_elapsed || elapsed != none
	state.last_message_kind = kind
	state.last_message_had_elapsed = elapsed != none
	if !starts_new_group { return none }
	direction := if kind == .receive { 'Receive' } else { 'Send' }
	if duration := elapsed { return '\n// ${direction} (took ${format_duration(duration)}):' }
	return '\n// ${direction}:'
}

pub fn format_duration(duration_ns i64) string {
	seconds := f64(duration_ns) / 1_000_000_000.0
	if seconds < 0.001 { return '${seconds * 1_000_000.0:.0f}µs' }
	if seconds < 1.0 { return '${seconds * 1_000.0:.1f}ms' }
	return '${seconds:.2f}s'
}

// Serde RequestId accepts an integer or a string, never a null, bool or float.
// The type prefix keeps numeric 1 distinct from the string "1" in tracker keys.
type RequestIdValue = i32 | string

struct RpcEnvelope {
	id     ?RequestIdValue
	method ?string
}

fn parse_envelope(message &string) ?(string, bool) {
	value := json2.decode[RpcEnvelope](*message, strict: true) or { return none }
	id := value.id or { return none }
	id_key := match id {
		i32 { 'n:${id}' }
		string { 's:${id}' }
	}
	return id_key, value.method != none
}

pub fn (mut tracker RpcRequestTracker) observe(kind MessageKind, message &string, observed_at i64) ?i64 {
	id, has_method := parse_envelope(message) or { return none }
	if has_method {
		tracker.insert(PendingRequestKey{ kind: kind, id: id }, observed_at)
		return none
	}
	for i in 0 .. tracker.pending_requests.len {
		if tracker.pending_requests[i].key.kind == kind.opposite() && tracker.pending_requests[i].key.id == id {
			started := tracker.pending_requests[i].observed_at
			tracker.pending_requests.delete(i)
			if observed_at < started { return none }
			return observed_at - started
		}
	}
	return none
}

pub fn (mut tracker RpcRequestTracker) insert(key PendingRequestKey, observed_at i64) {
	for i in 0 .. tracker.pending_requests.len {
		if tracker.pending_requests[i].key.kind == key.kind && tracker.pending_requests[i].key.id == key.id {
			tracker.pending_requests[i].observed_at = observed_at
			return
		}
	}
	if tracker.pending_requests.len >= max_pending_requests {
		mut oldest := 0
		for i in 1 .. tracker.pending_requests.len {
			if tracker.pending_requests[i].observed_at < tracker.pending_requests[oldest].observed_at {
				oldest = i
			}
		}
		tracker.pending_requests.delete(oldest)
	}
	tracker.pending_requests << PendingRequest{ key: key, observed_at: observed_at }
}
