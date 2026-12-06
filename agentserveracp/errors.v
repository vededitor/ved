// SPDX-License-Identifier: GPL-3.0-or-later
module agentserveracp

import x.json2

pub const internal_error_code = -32603
pub const invalid_params_code = -32602
pub const parse_error_code = -32700
pub const resource_not_found_code = -32002
pub const request_cancelled_code = -32800

pub enum ErrorKind {
	other
	rpc
	unsupported_version
	invalid_initialize_response
	exited
	auth_required
}

pub struct ErrorFrame implements IClone {
pub:
	kind     ErrorKind
	message  string
	rpc_code int
	// Serialized JSON value; an empty string represents absent SDK error data.
	data                      string
	incoming_transport_closed bool
	connection_terminated     bool
	exit_code                 int
	exit_signal               ?int
	stderr                    ?string
}

// Innermost typed error stays first. Context preserves all original frames,
// including a typed final v1 failure beneath negotiation diagnostics.
pub struct AcpError implements IError, IClone {
pub:
	frames []ErrorFrame
}

pub fn acp_error(code int, message string, data string) AcpError {
	return AcpError{ frames: [ErrorFrame{ kind: .rpc, message: message, rpc_code: code, data: data }] }
}

// SDK Error::data(string) stores a JSON string, while acp_error preserves a
// pre-serialized SDK JSON value without reinterpreting strings as objects.
pub fn acp_text_error(code int, message string, data string) AcpError {
	return acp_error(code, message, json2.encode(data))
}

pub fn failure(message string) AcpError {
	return AcpError{ frames: [ErrorFrame{ message: message }] }
}

pub fn (value &AcpError) msg() string {
	return if value.frames.len > 0 { value.frames.last().message.clone() } else { '' }
}

pub fn (value &AcpError) chain() string {
	mut out := []string{}
	for i := value.frames.len - 1; i >= 0; i-- { out << value.frames[i].message.clone() }
	return out.join(': ')
}

pub fn (value &AcpError) code() int {
	for i := value.frames.len - 1; i >= 0; i-- {
		if value.frames[i].kind == .rpc { return value.frames[i].rpc_code }
	}
	return 0
}

pub fn (value &AcpError) is_kind(kind ErrorKind) bool { return value.frames.any(it.kind == kind) }

pub fn (value &AcpError) context(frame ErrorFrame) AcpError {
	mut frames := value.frames.clone()
	frames << frame
	return AcpError{ frames: frames }
}

pub fn take_error(value IError) AcpError {
	result := borrow_error(&value)
	drop_owned(value)
	return result
}

fn borrow_error(value &IError) AcpError {
	if value is AcpError { return AcpError{ frames: value.frames.clone() } }
	return failure(value.msg().clone())
}

pub fn dispatch_queue_closed_error() AcpError {
	return acp_text_error(internal_error_code, 'Internal error', 'ACP foreground dispatch queue closed')
}

pub fn fallback_failure(failed AcpError, negotiation AcpError) AcpError {
	return failed.context(ErrorFrame{ message: 'ACP v1 fallback failed: ${failed.chain()}; v2 negotiation: ${negotiation.chain()}' })
}

pub fn v1_only_mismatch(error &AcpError) bool {
	if error.code() != -32022 { return false }
	mut data := ''
	for i := error.frames.len - 1; i >= 0; i-- {
		if error.frames[i].kind == .rpc {
			data = error.frames[i].data.clone()
			break
		}
	}
	value := json2.decode[VersionMismatchData](data) or {
		drop_owned(err)
		return false
	}
	if !value.requested.present || value.requested.value != 2 { return false }
	mut has_one := false
	for i in 0 .. value.supported.len {
		if !value.supported[i].present || value.supported[i].value == 0 { return false }
		if value.supported[i].value == 2 { return false }
		if value.supported[i].value == 1 { has_one = true }
	}
	return has_one
}

struct VersionMismatchData {
	requested JsonUnsigned
	supported []JsonUnsigned
}

struct JsonUnsigned {
mut:
	present bool @[skip]
	value   u64  @[skip]
}

// Numeric hooks retain exact tokens. Bookkeeping fields are skipped by the
// legacy object decoder, so objects cannot impersonate numeric JSON values.
// serde_json::Value::as_u64 rejects floating-point spellings, negative values,
// booleans and strings. json2.Any prefers f64, so retain the number token here.
pub fn (mut number JsonUnsigned) from_json_number(raw string) ! {
	if raw.len == 0 { return error('unsigned integer expected') }
	mut value := u64(0)
	for byte in raw.bytes() {
		if byte < `0` || byte > `9` { return error('unsigned integer expected') }
		digit := u64(byte - `0`)
		if value > (~u64(0) - digit) / 10 { return error('unsigned integer overflow') }
		value = value * 10 + digit
	}
	number.value = value
	number.present = true
}

pub enum InitializationRecordKind {
	none
	value
	protocol_error
}

pub struct InitializationRecord implements IClone {
pub:
	kind  InitializationRecordKind
	value string
	error AcpError
}

pub enum InitializeDecodeKind {
	accepted
	lower_version
	failure
}

pub struct InitializeDecode implements IClone {
pub:
	kind     InitializeDecodeKind
	error    AcpError
	mismatch string
}

pub fn initialization_error(error AcpError, debug_log &Entity, mut host Host) AcpError {
	if error.is_kind(.unsupported_version) { return error }
	record := host.initialization_response(debug_log)
	result := initialization_from_record(&error, &record, mut host)
	drop_owned(record)
	drop_owned(error)
	return result
}

fn initialization_from_record(original &AcpError, record &InitializationRecord, mut host Host) AcpError {
	if record.kind == .value {
		decoded := host.decode_initialize(&record.value)
		result := initialization_from_decoded(original, &decoded, mut host)
		drop_owned(decoded)
		return result
	}
	if record.kind == .protocol_error && !original.is_kind(.rpc) {
		mut frames := record.error.frames.clone()
		frames << ErrorFrame{ message: 'ACP initialization failed: ${original.msg()}' }
		if v1_only_mismatch(&record.error) {
			frames << ErrorFrame{ kind: .unsupported_version, message: 'Unsupported version' }
		}
		return AcpError{ frames: frames }
	}
	return original.clone()
}

fn initialization_from_decoded(original &AcpError, decoded &InitializeDecode, mut host Host) AcpError {
	if decoded.kind == .lower_version {
		mut frames := original.frames.clone()
		frames << ErrorFrame{ message: decoded.mismatch.clone() }
		frames << ErrorFrame{ kind: .unsupported_version, message: 'Unsupported version' }
		return AcpError{ frames: frames }
	}
	if decoded.kind == .failure && decoded.error.code() in [parse_error_code, invalid_params_code] {
		mut frames := original.frames.clone()
		if !same_rpc_error(original, &decoded.error, mut host) {
			for i in 0 .. decoded.error.frames.len { frames << decoded.error.frames[i].clone() }
		}
		frames << ErrorFrame{ kind: .invalid_initialize_response, message: 'Could not parse the ACP initialize response' }
		return AcpError{ frames: frames }
	}
	return original.clone()
}

fn same_rpc_error(a &AcpError, b &AcpError, mut host Host) bool {
	for i := a.frames.len - 1; i >= 0; i-- {
		if a.frames[i].kind != .rpc { continue }
		for j := b.frames.len - 1; j >= 0; j-- {
			if b.frames[j].kind == .rpc { return host.rpc_errors_equal(&a.frames[i], &b.frames[j]) }
		}
	}
	return false
}

pub fn is_disconnect_error(error &AcpError) bool {
	for i := error.frames.len - 1; i >= 0; i-- {
		frame := &error.frames[i]
		if frame.kind == .rpc {
			return frame.incoming_transport_closed || frame.connection_terminated
		}
	}
	return false
}

pub fn is_resource_not_found(error &AcpError) bool {
	return error.is_kind(.rpc) && error.code() == resource_not_found_code
}

pub fn map_acp_error(error AcpError, mut host Host) AcpError {
	if auth := host.auth_required(&error) {
		return error.context(ErrorFrame{ kind: .auth_required, message: auth })
	}
	return error
}

// Rust's FlattenAcpResult declaration and implementation are represented by
// this typed nested result carrier; both error branches preserve AcpError.
pub interface FlattenAcpResult[T] {
	flatten_acp() !T
}

pub struct NestedAcpResult[T] {
pub mut:
	values      []T
	inner_error []AcpError
	outer_error []AcpError
}

pub fn (result NestedAcpResult[T]) flatten_acp[T]() !T {
	mut nested := result
	if nested.outer_error.len > 0 { return nested.outer_error.pop() }
	if nested.inner_error.len > 0 { return nested.inner_error.pop() }
	if nested.values.len != 1 { return failure('Malformed nested ACP result') }
	return nested.values.pop()
}
