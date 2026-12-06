// SPDX-License-Identifier: GPL-3.0-or-later
module dapcommand

// Rust associated request/response types are explicit V type parameters. The
// conversion dependency is the imported dap::proto_conversions API; command
// dispatch, field selection, collection order and error policy live here.
pub interface LocalDapCommand[A, D, R] {
	is_supported(capabilities &Capabilities) bool
	cacheable() bool
	to_dap() A
	response_from_dap(message D) !R
}

pub interface DapCommand[C, A, D, R, P, Q] {
	is_supported(capabilities &Capabilities) bool
	cacheable() bool
	to_dap() A
	response_from_dap(message D) !R
	client_id_from_proto(request &P) SessionId
	from_proto(request &P, conversions &ProtoConversions) C
	to_proto(client SessionId, project u64, conversions &ProtoConversions) P
	response_to_proto(client SessionId, message R, conversions &ProtoConversions) Q
	response_from_proto(message Q, conversions &ProtoConversions) !R
}

/// Is this request idempotent? Is it safe to cache the response for as long as the execution environment is unchanged?
pub fn local_command_cacheable() bool { return false }

pub fn local_command_is_supported(_capabilities &Capabilities) bool { return true }

pub fn local_command_to_dap[A, D, R](command &LocalDapCommand[A, D, R]) A {
	return command.to_dap()
}

pub fn local_command_response_from_dap[A, D, R](command &LocalDapCommand[A, D, R], message D) !R {
	return command.response_from_dap(message)
}

pub fn command_client_id_from_proto[C, A, D, R, P, Q](command &DapCommand[C, A, D, R, P, Q], request &P) SessionId {
	return command.client_id_from_proto(request)
}

pub fn command_from_proto[C, A, D, R, P, Q](command &DapCommand[C, A, D, R, P, Q], request &P, conversions &ProtoConversions) C {
	return command.from_proto(request, conversions)
}

pub fn command_to_proto[C, A, D, R, P, Q](command &DapCommand[C, A, D, R, P, Q], client SessionId, project u64, conversions &ProtoConversions) P {
	return command.to_proto(client, project, conversions)
}

pub fn command_response_to_proto[C, A, D, R, P, Q](command &DapCommand[C, A, D, R, P, Q], client SessionId, response R, conversions &ProtoConversions) Q {
	return command.response_to_proto(client, response, conversions)
}

pub fn command_response_from_proto[C, A, D, R, P, Q](command &DapCommand[C, A, D, R, P, Q], response Q, conversions &ProtoConversions) !R {
	return command.response_from_proto(response, conversions)
}

// These records stand for imported DAP/protobuf values. Their opaque owned
// payloads let a native integration preserve fields unknown to this module.
// The conversions themselves are required typed adapters, not identity stubs.
pub interface ProtoConversions {
	variable_to_proto(value Variable) ProtoVariable
	variable_from_proto(value ProtoVariable) Variable
	module_to_proto(value DebugModule) ProtoModule
	module_from_proto(value ProtoModule) !DebugModule
	source_to_proto(value Source) ProtoSource
	source_from_proto(value ProtoSource) Source
	frame_to_proto(value StackFrame) ProtoStackFrame
	frame_from_proto(value ProtoStackFrame) StackFrame
	scope_to_proto(value Scope) ProtoScope
	scope_from_proto(value ProtoScope) Scope
	completion_to_proto(value CompletionItem) ProtoCompletionItem
	completion_from_proto(value ProtoCompletionItem) CompletionItem
	thread_to_proto(value DebugThread) ProtoThread
	thread_from_proto(value ProtoThread) DebugThread
	evaluate_context_to_proto(value EvaluateContext) i32
	evaluate_context_from_request(request &ProtoEvaluateRequest) EvaluateContext
}

// The caller must bind the actual sibling conversion service before invoking
// an operation that needs it. Scalar-only commands do not call this adapter.
pub struct MissingProtoConversions {}

pub fn (_ &MissingProtoConversions) variable_to_proto(_value Variable) ProtoVariable {
	panic('DAP variable conversion is not bound')
}

pub fn (_ &MissingProtoConversions) variable_from_proto(_value ProtoVariable) Variable {
	panic('DAP variable conversion is not bound')
}

pub fn (_ &MissingProtoConversions) module_to_proto(_value DebugModule) ProtoModule {
	panic('DAP module conversion is not bound')
}

pub fn (_ &MissingProtoConversions) module_from_proto(_value ProtoModule) !DebugModule {
	return error('DAP module conversion is not bound')
}

pub fn (_ &MissingProtoConversions) source_to_proto(_value Source) ProtoSource {
	panic('DAP source conversion is not bound')
}

pub fn (_ &MissingProtoConversions) source_from_proto(_value ProtoSource) Source {
	panic('DAP source conversion is not bound')
}

pub fn (_ &MissingProtoConversions) frame_to_proto(_value StackFrame) ProtoStackFrame {
	panic('DAP stack-frame conversion is not bound')
}

pub fn (_ &MissingProtoConversions) frame_from_proto(_value ProtoStackFrame) StackFrame {
	panic('DAP stack-frame conversion is not bound')
}

pub fn (_ &MissingProtoConversions) scope_to_proto(_value Scope) ProtoScope {
	panic('DAP scope conversion is not bound')
}

pub fn (_ &MissingProtoConversions) scope_from_proto(_value ProtoScope) Scope {
	panic('DAP scope conversion is not bound')
}

pub fn (_ &MissingProtoConversions) completion_to_proto(_value CompletionItem) ProtoCompletionItem {
	panic('DAP completion conversion is not bound')
}

pub fn (_ &MissingProtoConversions) completion_from_proto(_value ProtoCompletionItem) CompletionItem {
	panic('DAP completion conversion is not bound')
}

pub fn (_ &MissingProtoConversions) thread_to_proto(_value DebugThread) ProtoThread {
	panic('DAP thread conversion is not bound')
}

pub fn (_ &MissingProtoConversions) thread_from_proto(_value ProtoThread) DebugThread {
	panic('DAP thread conversion is not bound')
}

pub fn (_ &MissingProtoConversions) evaluate_context_to_proto(_value EvaluateContext) i32 {
	panic('DAP evaluation-context conversion is not bound')
}

pub fn (_ &MissingProtoConversions) evaluate_context_from_request(_request &ProtoEvaluateRequest) EvaluateContext {
	panic('DAP evaluation-context conversion is not bound')
}

// Acquiring and replacing an owned container dispatches concrete native Drop,
// including payloads stored behind IError or generic response types.
fn drop_owned[T](value T) {
	mut owner := [value]
	owner = []T{}
	_ = owner.len
}
