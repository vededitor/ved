// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

import sync.arc

pub struct ServerData {
pub mut:
	id u64
	adapter_name string
	capabilities Capabilities
	native_id u64
	release fn (u64) = no_release
}
struct ServerPayload {
	data ServerData
	registration NativeRegistration
}
pub struct ServerHandle implements Owned, IClone, Drop {
	owner arc.Arc[ServerPayload]
}
pub fn new_server(data ServerData) !ServerHandle {
	registration := NativeRegistration{id: data.native_id, release: data.release}
	if data.id == 0 { return error('invalid language server id') }
	return ServerHandle{owner: arc.new(ServerPayload{data: data, registration: registration})}
}
@[markused]
pub fn (mut server ServerHandle) drop() { server.owner.drop() }
pub fn (server &ServerHandle) clone() ServerHandle { return ServerHandle{owner: server.owner.clone()} }
pub fn (server &ServerHandle) id() u64 { return server.owner.get().data.id }
fn (server &'a ServerHandle) capabilities['a]() &'a Capabilities { return &server.owner.get().data.capabilities }
fn (server &'a ServerHandle) adapter_name['a]() &'a string { return &server.owner.get().data.adapter_name }
// Copies can outlive the server; internal algorithms borrow these payloads.
pub fn (server &ServerHandle) capabilities_owned() Capabilities { return server.capabilities().clone() }
pub fn (server &ServerHandle) adapter_name_owned() string { return server.adapter_name().clone() }
pub struct OptionalProjectPath implements IClone { pub: value ?ProjectPathMatch }
pub struct OptionalTransaction implements IClone { pub: value ?Transaction }
pub struct OptionalSignature implements IClone { pub: value ?SignatureHelp }

// Every callback corresponds to an operation in a different Rust module. It
// must return the completed result (or an error); it must not retain borrowed
// arguments. Host executors can retain an Execution owner across scheduling.
pub struct HostAdapters implements Drop {
pub:
	id u64
	local bool = true
	release fn (u64) = no_release
	open_buffer fn (u64, &string, u64) !BufferHandle = missing_open_buffer
	remote_buffer fn (u64, u64) !BufferHandle = missing_remote_buffer
	wait_version fn (u64, &BufferHandle, &Version) !BufferHandle = missing_wait_version
	wait_anchors fn (u64, &BufferHandle, []Anchor) !BufferHandle = missing_wait_anchors
	share_buffer fn (u64, &BufferHandle, u64) ! = missing_share_buffer
	server_for_buffer fn (u64, &BufferHandle, u64) !ServerHandle = missing_server_for_buffer
	server_for_id fn (u64, u64) !ServerHandle = missing_server_for_id
	server_capable fn (u64, &BufferHandle, u64, &Command) !bool = missing_server_capable
	resolve_worktree fn (u64, &string) !OptionalProjectPath = missing_resolve_worktree
	formatting_settings fn (u64, &BufferHandle) !FormattingSettings = missing_formatting_settings
	workspace_edit fn (u64, &JsonData, &ServerHandle, bool) !Transaction = missing_workspace_edit
	text_edits fn (u64, &BufferHandle, []TextEdit, &ServerHandle, bool) !OptionalTransaction = missing_text_edits
	serialize_buffer_transaction fn (u64, &Transaction) !ProtoTransaction = missing_serialize_buffer_transaction
	deserialize_buffer_transaction fn (u64, &ProtoTransaction) !Transaction = missing_deserialize_buffer_transaction
	serialize_transaction fn (u64, &Transaction, u64) !ProtoTransaction = missing_serialize_transaction
	deserialize_transaction fn (u64, &ProtoTransaction, bool) !Transaction = missing_deserialize_transaction
	process_completions fn (u64, u64, []CompletionItem) ![]CompletionItem = missing_process_completions
	serialize_completion fn (u64, &Completion) !ProtoCompletion = missing_serialize_completion
	deserialize_completion fn (u64, &ProtoCompletion) !Completion = missing_deserialize_completion
	serialize_code_action fn (u64, &CodeAction) !ProtoCodeAction = missing_serialize_code_action
	deserialize_code_action fn (u64, &ProtoCodeAction) !CodeAction = missing_deserialize_code_action
	make_signature fn (u64, &JsonData, ?u64) !OptionalSignature = missing_make_signature
	serialize_signature fn (u64, &SignatureHelp) !ProtoSignatureHelp = missing_serialize_signature
	deserialize_signature fn (u64, &ProtoSignatureHelp) !JsonData = missing_deserialize_signature
	can_resolve_inlay fn (u64, &BufferHandle, u64) !bool = missing_can_resolve_inlay
	symbol_from_lsp fn (int) int = missing_symbol_conversion
	symbol_to_lsp fn (int) int = missing_symbol_conversion
	symbol_from_proto fn (int) int = missing_symbol_conversion
	symbol_to_proto fn (int) int = missing_symbol_conversion
	log fn (u64, &string) = no_log
}
pub struct Host implements Owned, IClone, Drop {
	owner arc.Arc[HostAdapters]
}
@[markused]
fn (mut adapters HostAdapters) drop() { if adapters.id != 0 { adapters.release(adapters.id) } }
pub fn new_host(adapters HostAdapters) Host { return Host{owner: arc.new(adapters)} }
@[markused]
pub fn (mut host Host) drop() { host.owner.drop() }
pub fn (host &Host) clone() Host { return Host{owner: host.owner.clone()} }
fn (host &'a Host) adapters['a]() &'a HostAdapters { return host.owner.get() }
pub fn (host &Host) is_local() bool { return host.adapters().local }
pub fn (host &Host) log(message string) { adapter := host.adapters(); adapter.log(adapter.id, &message) }
pub fn (host &Host) wait_version(buffer &BufferHandle, version &Version) !BufferHandle {
	if buffer.snapshot().version.observes(version) { return buffer.clone() }
	adapter := host.adapters()
	return adapter.wait_version(adapter.id, buffer, version)!
}
pub fn (host &Host) wait_anchors(buffer &BufferHandle, anchors []Anchor) !BufferHandle {
	mut ready := true
	for anchor in anchors { if !buffer.snapshot().can_resolve(anchor) { ready = false; break } }
	if ready { return buffer.clone() }
	adapter := host.adapters()
	return adapter.wait_anchors(adapter.id, buffer, anchors)!
}
// Some Rust waits return unit. Our native bridge returns an owned completed
// snapshot, so wait-only callers must consume that returned lease explicitly.
fn (host &Host) wait_version_only(buffer &BufferHandle, version &Version) ! {
	completed := host.wait_version(buffer, version)!
	drop_owned(completed)
}
fn (host &Host) wait_anchors_only(buffer &BufferHandle, anchors []Anchor) ! {
	completed := host.wait_anchors(buffer, anchors)!
	drop_owned(completed)
}
pub fn (host &Host) open_buffer(uri &string, server_id u64) !BufferHandle { adapter := host.adapters(); return adapter.open_buffer(adapter.id, uri, server_id)! }
pub fn (host &Host) remote_buffer(id u64) !BufferHandle { if id == 0 { return error('invalid buffer id') }; adapter := host.adapters(); return adapter.remote_buffer(adapter.id, id)! }
pub fn (host &Host) share_buffer(buffer &BufferHandle, peer_id u64) { adapter := host.adapters(); adapter.share_buffer(adapter.id, buffer, peer_id) or { host.log(err.msg()) } }
pub fn language_server_for_buffer(host &Host, buffer &BufferHandle, server_id u64) !ServerHandle { adapter := host.adapters(); return adapter.server_for_buffer(adapter.id, buffer, server_id) or { return error('no language server found for buffer: ${err}') } }
pub fn (host &Host) server_for_id(server_id u64) !ServerHandle { adapter := host.adapters(); return adapter.server_for_id(adapter.id, server_id)! }
pub fn (host &Host) server_capable(buffer &BufferHandle, server_id u64, command &Command) !bool { adapter := host.adapters(); return adapter.server_capable(adapter.id, buffer, server_id, command)! }
pub fn (host &Host) formatting_settings(buffer &BufferHandle) !FormattingSettings { adapter := host.adapters(); return adapter.formatting_settings(adapter.id, buffer)! }

// This owner can be held in a native executor's task/continuation queue. It
// retains the Buffer, LanguageServer and LspStore resources captured by Rust's
// async move. Finishing consumes the execution and its command.
pub struct Execution implements Owned {
	command Command
	buffer BufferHandle
	server ServerHandle
	host Host
}
pub fn new_execution(command Command, buffer BufferHandle, server ServerHandle, host Host) Execution { return Execution{command: command, buffer: buffer, server: server, host: host} }
pub fn (execution &'a Execution) buffer_view['a]() BufferView['a] { return execution.buffer.view() }
pub fn (execution Execution) finish(message LspResponse) !Response {
    captured := execution
    defer { drop_owned(captured) }
    return captured.command.clone().response_from_lsp(message, &captured.host, &captured.buffer, captured.server.id())!
}

// Remote response continuations do not need a local LanguageServer owner.
pub struct ProtoExecution implements Owned {
	command Command
	buffer BufferHandle
	host Host
}
pub fn new_proto_execution(command Command, buffer BufferHandle, host Host) ProtoExecution { return ProtoExecution{command: command, buffer: buffer, host: host} }
pub fn (execution &'a ProtoExecution) buffer_view['a]() BufferView['a] { return execution.buffer.view() }
pub fn (execution ProtoExecution) finish(message ProtoResponse) !Response {
    captured := execution
    defer { drop_owned(captured) }
    return captured.command.clone().response_from_proto(message, &captured.host, &captured.buffer)!
}

// Incoming requests retain the wire message while awaiting version readiness.
pub struct RequestExecution implements Owned {
	message ProtoRequest
	buffer BufferHandle
	host Host
}
pub fn new_request_execution(message ProtoRequest, buffer BufferHandle, host Host) RequestExecution { return RequestExecution{message: message, buffer: buffer, host: host} }
pub fn (execution &'a RequestExecution) buffer_view['a]() BufferView['a] { return execution.buffer.view() }
pub fn (execution RequestExecution) finish() !Command {
    captured := execution
    defer { drop_owned(captured) }
    return command_from_proto(captured.message.clone(), &captured.buffer, &captured.host)!
}

fn missing_open_buffer(_ u64, _ &string, _ u64) !BufferHandle { return error('missing adapter: open_local_buffer_via_lsp') }
fn missing_remote_buffer(_ u64, _ u64) !BufferHandle { return error('missing adapter: wait_for_remote_buffer') }
fn missing_wait_version(_ u64, _ &BufferHandle, _ &Version) !BufferHandle { return error('missing adapter: wait_for_version') }
fn missing_wait_anchors(_ u64, _ &BufferHandle, _ []Anchor) !BufferHandle { return error('missing adapter: wait_for_anchors') }
fn missing_share_buffer(_ u64, _ &BufferHandle, _ u64) ! { return error('missing adapter: create_buffer_for_peer') }
fn missing_server_for_buffer(_ u64, _ &BufferHandle, _ u64) !ServerHandle { return error('missing adapter: language_server_for_local_buffer') }
fn missing_server_for_id(_ u64, _ u64) !ServerHandle { return error('missing adapter: language_server_for_id') }
fn missing_server_capable(_ u64, _ &BufferHandle, _ u64, _ &Command) !bool { return error('missing adapter: language_server_capable_of_lsp_request') }
fn missing_resolve_worktree(_ u64, _ &string) !OptionalProjectPath { return error('missing adapter: worktree lookup') }
fn missing_formatting_settings(_ u64, _ &BufferHandle) !FormattingSettings { return error('missing adapter: LanguageSettings.for_buffer') }
fn missing_workspace_edit(_ u64, _ &JsonData, _ &ServerHandle, _ bool) !Transaction { return error('missing adapter: deserialize_workspace_edit') }
fn missing_text_edits(_ u64, _ &BufferHandle, _ []TextEdit, _ &ServerHandle, _ bool) !OptionalTransaction { return error('missing adapter: deserialize_text_edits') }
fn missing_serialize_transaction(_ u64, _ &Transaction, _ u64) !ProtoTransaction { return error('missing adapter: serialize_project_transaction_for_peer') }
fn missing_deserialize_transaction(_ u64, _ &ProtoTransaction, _ bool) !Transaction { return error('missing adapter: deserialize_project_transaction') }
fn missing_process_completions(_ u64, _ u64, _ []CompletionItem) ![]CompletionItem { return error('missing adapter: process_completions') }
fn missing_serialize_completion(_ u64, _ &Completion) !ProtoCompletion { return error('missing adapter: serialize_completion') }
fn missing_deserialize_completion(_ u64, _ &ProtoCompletion) !Completion { return error('missing adapter: deserialize_completion') }
fn missing_serialize_code_action(_ u64, _ &CodeAction) !ProtoCodeAction { return error('missing adapter: serialize_code_action') }
fn missing_deserialize_code_action(_ u64, _ &ProtoCodeAction) !CodeAction { return error('missing adapter: deserialize_code_action') }
fn missing_make_signature(_ u64, _ &JsonData, _ ?u64) !OptionalSignature { return error('missing adapter: SignatureHelp.new') }
fn missing_serialize_signature(_ u64, _ &SignatureHelp) !ProtoSignatureHelp { return error('missing adapter: lsp_to_proto_signature') }
fn missing_deserialize_signature(_ u64, _ &ProtoSignatureHelp) !JsonData { return error('missing adapter: proto_to_lsp_signature') }
fn missing_can_resolve_inlay(_ u64, _ &BufferHandle, _ u64) !bool { return error('missing adapter: inlay capability matching') }
fn missing_symbol_conversion(_ int) int { panic('missing adapter: language SymbolKind conversion') }
fn no_log(_ u64, _ &string) {}

fn missing_serialize_buffer_transaction(_ u64, _ &Transaction) !ProtoTransaction { return error('missing adapter: language.serialize_transaction') }
fn missing_deserialize_buffer_transaction(_ u64, _ &ProtoTransaction) !Transaction { return error('missing adapter: language.deserialize_transaction') }
