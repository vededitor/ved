// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxendtoend

// The native adapter receives explicit parameters, never an executable script.
// This is the safe lowering of Action::script for the translated variants.
pub struct OperationRequest implements IClone {
pub:
	action Action
	expected Expected
	errno_names string
	open_flags int
	dns_record_type u16
	abstract_socket_name string
	operations []FileOperation
}

pub fn action_request(action &Action, expected &Expected) !OperationRequest {
	errnos := if expected.kind == .errno { net_errnos(&expected.errnos)! } else { '' }
	abstract_name := if action.kind == .abstract_unix_server { '\x00' + action.host } else { '' }
	return OperationRequest{ action: action.clone(), expected: expected.clone(), errno_names: errnos,
		open_flags: open_flags(action.open_mode), dns_record_type: if expected.kind == .empty_record { u16(28) } else { u16(1) },
		abstract_socket_name: abstract_name, operations: file_operations(action)! }
}

/// Quote a path for a shell script.
// This pure quoting utility does not execute its result.
pub fn shell(path &string) string {
	mut quote := false
	for ch in path.runes() {
		if ch in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000]
			|| (ch >= 0x2000 && ch <= 0x200a) || ch in '[]*?{}()<>|&;"\'`\\\$#'.runes() { quote = true; break }
	}
	return if quote { "'" + path.replace("'", "'\\''") + "'" } else { path.clone() }
}

/// The errno names the net client asserts (Python `errno` attributes).
pub fn net_errnos(errnos &[]int) !string {
	mut names := []string{}
	for number in errnos {
		names << match *number {
			13 { 'EACCES' }
			1 { 'EPERM' }
			111 { 'ECONNREFUSED' }
			30 { 'EROFS' }
			else { return error('unmapped errno in the scenario table') }
		}
	}
	return names.join(' ')
}

pub fn open_flags(mode OpenMode) int {
	return match mode {
		.read { 0 }
		.write { 1 | 512 }
		.create_write { 1 | 64 | 512 }
	}
}

pub fn denied_open_holds(error_code int) bool { return error_code in [13, 30] }

fn append_u16(mut bytes []u8, value u16) { bytes << u8(value >> 8); bytes << u8(value) }
fn read_u16(bytes &[]u8, at int) u16 { return (u16(bytes[at]) << 8) | bytes[at + 1] }

// Pure DNS message encoding from the source's client script. The adapter
// supplies the query ID and transmits it only inside the scenario sandbox.
pub fn dns_query(query_id u16, name &string, record_type u16) ![]u8 {
	mut query := []u8{}
	for value in [query_id, u16(0x0100), u16(1), u16(0), u16(0), u16(0)] {
		append_u16(mut query, value)
	}
	for label in name.split('.') {
		if label.len > 255 { return error('DNS label cannot fit in one byte') }
		query << u8(label.len)
		query << label.bytes()
	}
	query << u8(0)
	append_u16(mut query, record_type)
	append_u16(mut query, 1)
	return query
}

pub struct DnsReply {
pub:
	code u8
	has_address bool
	address [4]u8
}

pub fn dns_reply(response &[]u8, query_id u16, record_type u16) !DnsReply {
	if response.len < 12 { return error('truncated DNS response') }
	if read_u16(response, 0) != query_id { return error('DNS response ID mismatch') }
	code := response[3] & 15
	answers := read_u16(response, 6)
	if answers > 0 && record_type == 1 {
		end := response.len
		return DnsReply{ code: code, has_address: true,
			address: [response[end - 4], response[end - 3], response[end - 2], response[end - 1]]! }
	}
	return DnsReply{ code: code }
}

pub fn fake_address(address [4]u8) bool {
	return address[0] == 198 && address[1] in [u8(18), 19]
}

pub fn dns_holds(expected ExpectedKind, reply DnsReply) bool {
	return match expected {
		.nx_domain { reply.code == 3 }
		.empty_record { reply.code == 0 && !reply.has_address }
		else { reply.code == 0 && reply.has_address && fake_address(reply.address) }
	}
}

// Socket/native-call observations are data, not fabricated successful I/O.
// A concrete NativeSandbox adapter gathers them from the requested operation.
pub struct NetworkObservation implements IClone {
pub:
	error_code int
	second_error_code int
	echo []u8
	peer_port u16
	readable bool
	connection_reset bool
	source_host string
	source_port u16
	dns DnsReply
	addresses [][4]u8
}

fn checked_errno(code int, expected &Expected) !bool {
	if code != 0 {
		if code !in expected.errnos { return error('unexpected socket errno ${code}') }
		return true
	}
	if expected.errnos.len > 0 { return error('operation succeeded with an expected errno') }
	return false
}

pub fn network_holds(action &Action, expected &Expected, observed &NetworkObservation) !bool {
	match action.kind {
		.connect {
			if checked_errno(observed.error_code, expected)! { return true }
			return observed.echo == 'ping'.bytes() && observed.peer_port == action.port
		}
		.connect_nonblocking {
			if expected.kind == .reset {
				return observed.error_code == 0 && observed.readable && observed.connection_reset
			}
			if checked_errno(observed.error_code, expected)! { return true }
			return observed.echo == 'ping'.bytes()
		}
		.connect_by_name {
			if observed.dns.code != 0 { return error('name lookup failed') }
			if checked_errno(observed.error_code, expected)! { return true }
			return observed.echo == 'ping'.bytes()
		}
		.connect_unix {
			if checked_errno(observed.error_code, expected)! { return true }
			return observed.echo == 'ping'.bytes()
		}
		.bind_unix { checked_errno(observed.error_code, expected)!; return true }
		.local_server, .unix_server, .abstract_unix_server, .socket_pair {
			return observed.error_code == 0 && observed.echo == 'hi'.bytes()
		}
		.udp {
			if observed.error_code != 0 { return false }
			return observed.echo == 'ping'.bytes() && (action.connected
				|| (observed.source_host == action.host && observed.source_port == action.port))
		}
		.dns { return dns_holds(expected.kind, observed.dns) }
		.resolve { return observed.dns.has_address && fake_address(observed.dns.address) }
		.outward_address {
			for address in observed.addresses { if address[0] != 127 { return true } }
			return false
		}
		.ping {
			if observed.error_code == 0 { return error('ping socket allowed') }
			return checked_errno(observed.error_code, expected)!
		}
		.datagram_unix {
			// Both creation paths must fail with EPERM.
			return observed.error_code == 1 && observed.second_error_code == 1
		}
		else { return error('not a network action') }
	}
}
