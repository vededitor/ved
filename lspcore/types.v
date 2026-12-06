// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

import sync.arc
import x.json2

pub const json_rpc_version = '2.0'
pub const content_len_header = 'Content-Length: '
pub const default_lsp_request_timeout_secs = u64(120)
pub const default_lsp_request_timeout_ns = u64(120_000_000_000)
pub const server_shutdown_timeout_ns = u64(5_000_000_000)
pub const max_duration_ns = ~u64(0)

pub enum IoKind {
	stdout
	stdin
	stderr
}

pub struct LanguageServerId {
pub:
	value usize
}

pub fn language_server_id_from_proto(value u64) LanguageServerId {
	return LanguageServerId{ value: usize(value) }
}

pub fn (id LanguageServerId) to_proto() u64 { return u64(id.value) }

pub fn (id LanguageServerId) str() string { return id.value.str() }

struct NameStorage implements Drop {
mut:
	text string
}

@[markused]
fn (mut value NameStorage) drop() { value.text = '' }

pub struct LanguageServerName implements Owned, IClone, Drop {
mut:
	storage arc.Arc[NameStorage]
}

pub fn language_server_name_static(value string) LanguageServerName {
	return language_server_name_from_proto(value)
}

pub fn language_server_name_from_proto(value string) LanguageServerName {
	return LanguageServerName{ storage: arc.new(NameStorage{ text: value }) }
}

pub fn language_server_name_from(value &string) LanguageServerName {
	return language_server_name_from_proto(value.clone())
}

pub fn (name &LanguageServerName) clone() LanguageServerName {
	return LanguageServerName{ storage: name.storage.clone() }
}

pub fn (name &LanguageServerName) str() string { return name.storage.get().text.clone() }

pub fn (name &'a LanguageServerName) as_ref['a]() &'a string { return &name.storage.get().text }

pub fn (name &'a LanguageServerName) as_os_str['a]() &'a string { return &name.storage.get().text }

pub fn (name &LanguageServerName) equals(value &string) bool {
	return name.storage.get().text == *value
}

@[markused]
pub fn (mut name LanguageServerName) drop() { name.storage.drop() }

pub type LanguageServerSelector = LanguageServerId | LanguageServerName

pub struct Environment implements IClone {
pub:
	values map[string]string
}

pub struct LanguageServerBinary implements IClone {
pub mut:
	path      string
	arguments []string
	env       []Environment
}

pub struct LanguageServerBinaryOptions {
pub:
	allow_path_lookup     bool
	allow_binary_download bool
	pre_release           bool
}

pub struct WorkspaceFolder implements IClone {
pub:
	uri  string
	name string
}

pub struct WorkspaceFolders {
pub mut:
	uris []string
}

pub struct WorkspaceNotification {
pub:
	added   []WorkspaceFolder
	removed []WorkspaceFolder
}

pub enum RequestIdKind {
	integer
	text
}

pub struct RequestId implements IClone {
pub mut:
	kind    RequestIdKind
	integer int
	text    string
}

pub fn int_request_id(id int) RequestId { return RequestId{ integer: id } }

pub fn string_request_id(id string) RequestId { return RequestId{ kind: .text, text: id } }

pub fn (id &RequestId) equals(other &RequestId) bool {
	return id.kind == other.kind && if id.kind == .integer {
		id.integer == other.integer
	} else {
		id.text == other.text
	}
}

pub fn (id &RequestId) encode() string {
	return if id.kind == .integer { id.integer.str() } else { json2.encode(id.text) }
}

pub fn (id &RequestId) str() string {
	return if id.kind == .integer { id.integer.str() } else { id.text.clone() }
}

pub enum ResponseErrorKind {
	parse_error
	method_not_found
	request_failed
	server_cancelled
	content_modified
	other
}

pub struct ResponseErrorCode {
pub:
	kind  ResponseErrorKind
	other i64
}

pub fn response_error_code_from(code i64) ResponseErrorCode {
	return match code {
		-32700 { ResponseErrorCode{ kind: .parse_error } }
		-32601 { ResponseErrorCode{ kind: .method_not_found } }
		-32803 { ResponseErrorCode{ kind: .request_failed } }
		-32802 { ResponseErrorCode{ kind: .server_cancelled } }
		-32801 { ResponseErrorCode{ kind: .content_modified } }
		else { ResponseErrorCode{ kind: .other, other: code } }
	}
}

pub fn (code ResponseErrorCode) to_i64() i64 {
	return match code.kind {
		.parse_error { -32700 }
		.method_not_found { -32601 }
		.request_failed { -32803 }
		.server_cancelled { -32802 }
		.content_modified { -32801 }
		.other { code.other }
	}
}

pub struct ResponseError implements IError, IClone {
pub:
	error_code ResponseErrorCode
	message    string
	// Zero or one raw, serialized JSON values; JSON null remains distinct from absence.
	data []string
}

pub fn response_error_new(code ResponseErrorCode, message string) ResponseError {
	return ResponseError{ error_code: code, message: message }
}

pub fn server_cancelled() ResponseError {
	return response_error_new(response_error_code_from(-32802), 'server cancelled the request')
}

pub fn method_not_found(method &string) ResponseError {
	return response_error_new(response_error_code_from(-32601), 'Unrecognized method `${*method}`')
}

pub fn (error &ResponseError) is_request_denied() bool {
	return error.error_code.kind in [.server_cancelled, .content_modified]
}

struct DiagnosticCancellationData {
	retrigger_request bool @[json: 'retriggerRequest'; required]
}

pub fn (error &ResponseError) should_retrigger(executor &Executor) bool {
	if error.error_code.kind != .server_cancelled { return false }
	if error.data.len == 0 { return true }
	value := json2.decode[DiagnosticCancellationData](error.data[0]) or {
		log_error(executor, err)
		return true
	}
	return value.retrigger_request
}

pub fn (error &ResponseError) str() string { return error.message.clone() }

pub fn (error &ResponseError) msg() string { return error.message.clone() }

pub fn (error &ResponseError) code() int { return int(error.error_code.to_i64()) }

fn (error &ResponseError) encode() string {
	data := if error.data.len == 0 { 'null' } else { error.data[0].clone() }
	return '{"code":${error.error_code.to_i64()},"message":${json2.encode(error.message)},"data":${data}}'
}

pub struct ConnectionError implements IError, IClone {
pub:
	message string
	rpc     []ResponseError
}

pub fn (error &ConnectionError) msg() string { return error.message.clone() }

pub fn (error &ConnectionError) code() int {
	return if error.rpc.len > 0 { error.rpc[0].code() } else { 0 }
}

fn connection_error(message string) ConnectionError { return ConnectionError{ message: message } }

fn take_connection_error(error IError) ConnectionError {
	result := clone_connection_error(&error)
	drop_owned(error)
	return result
}

fn clone_connection_error(error &IError) ConnectionError {
	if error is ConnectionError {
		return ConnectionError{ message: error.message.clone(), rpc: error.rpc.clone() }
	}
	if error is ResponseError {
		return ConnectionError{ message: error.message.clone(), rpc: [ResponseError{ error_code: error.error_code, message: error.message.clone(), data: error.data.clone() }] }
	}
	return connection_error(error.msg())
}

pub enum PayloadKind {
	json
	unit
}

// A serde value is represented by lossless JSON plus real retained native owners.
// Decoder adapters are type-specific imported serde leaves, not source algorithms.
pub struct Payload implements Owned, IClone, Drop {
pub mut:
	kind     PayloadKind
	json     string = 'null'
	captures []Resource
}

pub fn unit_payload() Payload { return Payload{ kind: .unit } }

pub fn json_payload(json string) Payload { return Payload{ json: json } }

pub fn is_unit(value &Payload) bool { return value.kind == .unit }

pub fn deserialize_params(params Payload, decoder &Decoder) !Payload {
	raw := if decoder.is_unit() { 'null'.to_owned() } else { params.json.clone() }
	drop_owned(params)
	return decoder.decode(raw)
}

pub fn deserialize_result(result &string, decoder &Decoder) !Payload {
	return decoder.decode(if decoder.is_unit() { 'null' } else { result.clone() })
}

pub enum ConnectionResultKind {
	result
	timeout
	connection_reset
}

pub struct ConnectionResult {
pub:
	kind ConnectionResultKind
pub mut:
	values []Payload
	errors []ConnectionError
}

pub struct RpcResult {
pub mut:
	values []string
	errors []ResponseError
}

pub struct IncomingMessage {
pub mut:
	ids    []RequestId
	method string
	params []Payload
}

pub enum StreamState {
	pending
	item
	closed
}

pub struct IncomingPoll {
pub:
	state StreamState
pub mut:
	messages []IncomingMessage
}

pub struct ReadPoll {
pub:
	state StreamState
pub mut:
	bytes []u8
}

pub enum TaskPoll {
	pending
	none_value
	value
}

pub enum ChangeNotificationsKind {
	absent
	disabled
	enabled
	registration_id
}

pub struct ServerCapabilities implements IClone {
pub mut:
	json                           string = '{}'
	workspace_change_notifications ChangeNotificationsKind
}

pub struct AdapterServerCapabilities['a] {
pub:
	server_capabilities &'a ServerCapabilities
	code_action_kinds   ?&'a []string
}

pub struct ClientInfo implements IClone {
pub:
	name    string
	version string
}

pub struct InitializeResponse {
pub:
	capabilities ServerCapabilities
	server_info  []ServerInfo
}

pub struct ServerInfo {
pub:
	name    string
	version []string
}

pub struct InitializeParams implements IClone {
pub mut:
	process_id             u32
	root_path              string
	root_uri               string
	initialization_options []string
	capabilities           string
	workspace_folders      []WorkspaceFolder
	client_info            []ClientInfo
}

pub struct Configuration implements IClone, Drop {
pub mut:
	settings string = 'null'
}

pub struct StderrCapture {
pub mut:
	values []string
}

@[markused]
pub fn (mut configuration Configuration) drop() { configuration.settings = '' }

@[markused]
pub fn (mut value Payload) drop() {
	value.json = ''
	value.captures = []Resource{}
}

// Derived equality, ordering and transparent serde behavior compare the shared
// string's value; Arc allocation identity is not part of a server name.
pub fn (name &LanguageServerName) == (other &LanguageServerName) bool {
	return name.storage.get().text == other.storage.get().text
}

pub fn (name &LanguageServerName) < (other &LanguageServerName) bool {
	return name.storage.get().text < other.storage.get().text
}

pub fn (name &LanguageServerName) hash_key() string { return name.storage.get().text.clone() }

pub fn (name &LanguageServerName) to_json() string { return json2.encode(name.storage.get().text) }

pub fn language_server_name_from_json(raw &string) !LanguageServerName {
	return language_server_name_from_proto(json2.decode[string](raw.clone(), strict: true)!)
}

pub fn language_server_name_json_schema() string { return '{"type":"string"}' }
