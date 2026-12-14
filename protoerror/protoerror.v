// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/proto/src/error.rs.
module protoerror

pub struct RpcError implements Owned {
	request ?string
	kind ErrorCode
mut:
	text string
	tags []string
}

pub fn rpc_from_code(code ErrorCode) RpcError {
	return RpcError{kind: code, text: code.debug_name()}
}

pub fn anyhow_from_code(code ErrorCode) AnyError {
	return rpc_from_code(code).anyhow()
}

pub fn (code ErrorCode) anyhow() AnyError {
	return anyhow_from_code(code)
}

pub fn (code ErrorCode) message(text string) RpcError {
	return rpc_from_code(code).message(text)
}

pub fn (code ErrorCode) with_tag(key string, value string) RpcError {
	return rpc_from_code(code).with_tag(key, value)
}

pub fn (e &'a RpcError) raw_message['a]() &'a string {
	return &e.text
}

pub fn from_proto(wire &ProtoError, request &string) AnyError {
	return from_response(wire.code, &wire.message, &wire.tags, request)
}

// The peer already holds the decoded fields. Borrow them directly so it
// need not allocate an intermediate wire message.
pub fn from_response(code int, text &string, tags &[]string, request &string) AnyError {
	return RpcError{
		request: request.clone()
		kind: ProtoError{code: code}.error_code()
		text: text.clone()
		tags: tags.clone()
	}.anyhow()
}

pub fn (e RpcError) message(text string) RpcError {
	mut result := e
	result.text = text
	return result
}

pub fn (e RpcError) with_tag(key string, value string) RpcError {
	mut result := e
	result.tags << '${key}=${value}'
	return result
}

pub fn (e RpcError) anyhow() AnyError {
	return AnyError{rpc: e}
}

pub fn (e &RpcError) error_tag(key &string) ?string {
	for tag in e.tags {
		parts := tag.split('=')
		if parts[0] == *key {
			if parts.len < 2 { return none }
			return parts[1].clone()
		}
	}
	return none
}

pub fn (e &RpcError) error_code() ErrorCode { return e.kind }

pub fn (e &RpcError) to_proto() ProtoError {
	return ProtoError{code: int(e.kind), message: e.text.clone(), tags: e.tags.clone()}
}

pub fn (e &RpcError) cloned() AnyError {
	mut request := ?string(none)
	if name := e.request { request = name.clone() }
	return RpcError{request: request, kind: e.kind, text: e.text.clone(), tags: e.tags.clone()}.anyhow()
}

pub fn (e &RpcError) source() ?IError { return none }

pub fn (e &RpcError) fmt() string {
	mut result := if name := e.request { 'RPC request ${name} failed: ${e.text}' } else { e.text.clone() }
	for tag in e.tags { result += ' ' + tag }
	return result
}

pub fn (e &RpcError) msg() string { return e.fmt() }
pub fn (e &RpcError) code() int { return int(e.kind) }

// The host supplies I/O causes in outermost-first order, skipping non-I/O
// contexts. Only the first I/O kind participates in wire classification.
pub enum IoKind {
	other
	already_exists
}

pub struct AnyError implements Owned {
	rpc ?RpcError
	io_causes []IoKind
mut:
	detail string
}

pub fn untyped(detail string, io_causes []IoKind) AnyError {
	return AnyError{detail: detail, io_causes: io_causes}
}

pub fn (e AnyError) context(label string) AnyError {
	mut result := e
	result.detail = '${label}: ${result.msg()}'
	return result
}

pub fn (e &AnyError) msg() string {
	if e.detail.len == 0 {
		if rpc := e.rpc { return rpc.fmt() }
	}
	return e.detail.clone()
}

// Context labels change the display text but preserve the underlying RPC cause.
pub fn (e &AnyError) raw_rpc_message() ?string {
	if rpc := e.rpc { return rpc.raw_message().clone() }
	return none
}

pub fn (e &AnyError) code() int { return int(e.error_code()) }

pub fn (e &AnyError) error_code() ErrorCode {
	if rpc := e.rpc { return rpc.error_code() }
	return .internal
}

pub fn (e &AnyError) error_tag(key &string) ?string {
	if rpc := e.rpc { return rpc.error_tag(key) }
	return none
}

fn code_for_untyped_error(e &AnyError) ErrorCode {
	if e.io_causes.len > 0 && e.io_causes[0] == .already_exists { return .already_exists }
	return .internal
}

pub fn (e &AnyError) to_proto() ProtoError {
	if rpc := e.rpc { return rpc.to_proto() }
	// Rust lines() removes CR only in CRLF pairs and skips a terminal LF.
	lines := e.detail.replace('\r\n', '\n').split('\n')
	mut message := ''
	for i, line in lines {
		if i == lines.len - 1 && line.len == 0 { break }
		if message.len != 0 { message += ' ' }
		message += line
	}
	return ProtoError{code: int(code_for_untyped_error(e)), message: message}
}

pub fn (e &AnyError) cloned() AnyError {
	if rpc := e.rpc { return rpc.cloned() }
	return untyped(e.detail.clone(), [])
}
