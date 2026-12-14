// SPDX-License-Identifier: GPL-3.0-or-later
module wasmwit

import modules.extensions.wasmhostv080 as api
import sync.arc

// Imported semver versions include prerelease identifiers. Build metadata does
// not participate in precedence. The required native parser validates these.
pub struct Version implements IClone {
pub:
	major      u64
	minor      u64
	patch      u64
	prerelease string
}

pub enum ReleaseChannel {
	dev
	nightly
	stable
	preview
}

pub enum ApiLevel {
	v0_0_1
	v0_0_4
	v0_0_6
	v0_1_0
	v0_2_0
	v0_3_0
	v0_4_0
	v0_5_0
	v0_6_0
	v0_8_0
}

pub struct VersionRange implements IClone {
pub:
	minimum Version
	maximum Version
}

pub enum Operation {
	init_extension
	language_server_command
	initialization_options
	workspace_configuration
	initialization_options_schema
	workspace_configuration_schema
	additional_initialization_options
	additional_workspace_configuration
	labels_for_completions
	labels_for_symbols
	complete_slash_argument
	run_slash_command
	context_server_command
	context_server_configuration
	suggest_docs_packages
	index_docs
	get_dap_binary
	dap_request_kind
	dap_config_to_scenario
	dap_locator_create_scenario
	run_dap_locator
}

pub struct InitRequest {}

pub struct LanguageRequest {
pub:
	server   string
	language string
	target   string
	// Before 0.0.6 the generated bindings take LanguageServerConfig.
	legacy_config bool
	resource      api.Resource
}

pub struct CompletionRequest {
pub:
	server      string
	completions []api.Completion
}

pub struct SymbolRequest {
pub:
	server  string
	symbols []api.Symbol
}

pub struct SlashRequest {
pub:
	command   api.SlashCommand
	arguments []string
	resources []api.Resource
}

pub struct ContextRequest {
pub:
	server  string
	project api.Resource
}

pub struct DocsRequest {
pub:
	provider     string
	package_name string
	stores       []api.Resource
}

pub struct DebugBinaryRequest {
pub:
	adapter  string
	task     api.DebugTaskDefinition
	path     ?string
	resource api.Resource
}

pub struct DebugKindRequest {
pub:
	adapter string
	config  string
}

pub struct DebugConfigRequest {
pub:
	config api.DebugConfig
}

pub struct LocatorScenarioRequest {
pub:
	locator string
	task    api.BuildTaskTemplate
	label   string
	adapter string
}

pub struct LocatorRunRequest {
pub:
	locator string
	task    api.ResolvedTask
}

pub type Request = InitRequest
	| LanguageRequest
	| CompletionRequest
	| SymbolRequest
	| SlashRequest
	| ContextRequest
	| DocsRequest
	| DebugBinaryRequest
	| DebugKindRequest
	| DebugConfigRequest
	| LocatorScenarioRequest
	| LocatorRunRequest

pub struct CommandValue {
pub:
	value api.Command
}

pub struct TextValue {
pub:
	value ?string
}

pub struct OptionalLabel {
pub:
	values []api.CodeLabel
}

pub struct LabelsValue {
pub:
	values []OptionalLabel
}

pub struct ArgumentsValue {
pub:
	values []api.SlashCommandArgumentCompletion
}

pub struct SlashValue {
pub:
	value api.SlashCommandOutput
}

pub struct ContextValue {
pub:
	values []api.ContextServerConfiguration
}

pub struct PackagesValue {
pub:
	values []string
}

pub struct DebugBinaryValue {
pub:
	value api.DebugAdapterBinary
}

pub struct DebugKindValue {
pub:
	value api.StartDebugRequest
}

pub struct GuestScenarioValue {
pub:
	value api.DebugScenario
}

pub struct GuestOptionalScenarioValue {
pub:
	values []api.DebugScenario
}

pub struct ScenarioValue {
pub:
	value api.NativeDebugScenario
}

pub struct OptionalScenarioValue {
pub:
	values []api.NativeDebugScenario
}

pub struct GuestDebugRequestValue {
pub:
	value api.DebugRequest
}

pub struct DebugRequestValue {
pub:
	value api.NativeDebugRequest
}

pub type Value = api.Unit
	| CommandValue
	| TextValue
	| LabelsValue
	| ArgumentsValue
	| SlashValue
	| ContextValue
	| PackagesValue
	| DebugBinaryValue
	| DebugKindValue
	| GuestScenarioValue
	| GuestOptionalScenarioValue
	| ScenarioValue
	| OptionalScenarioValue
	| GuestDebugRequestValue
	| DebugRequestValue

// An outer native Job failure is a Wasmtime trap. This envelope preserves the
// independent inner Result<T, String>; a successful Option may be absent.
pub struct GuestReply {
pub:
	error_text ?string
pub mut:
	values []Value
}

pub fn reply(value Value) GuestReply { return GuestReply{ values: [value] } }

pub fn guest_error(message string) GuestReply { return GuestReply{ error_text: message } }

// Required Wasmtime/generated-WIT primitives. begin_call moves request and
// all resource tokens into an owned future. It retains native owners, takes an
// exclusive Store lease, registers executor wakes and cancels on Job destruction.
// Version-specific From/Into implementations live in the sibling bindings;
// the adapter applies them exactly according to level, preserving optional
// labels and every payload field before/after the generated guest call.
pub interface Bindings {
mut:
	new_linker(executor api.Handle) api.Handle
	add_wasi(linker &api.Handle) !
	configure_linker(linker &api.Handle, level ApiLevel) !
	linker_for(level ApiLevel, executor &api.Handle) api.Handle
	begin_instantiate(level ApiLevel, store api.Handle, component api.Handle, linker api.Handle) api.Job[api.Handle]
	begin_call(level ApiLevel, operation Operation, instance api.Handle, store api.Handle, request Request) api.Job[GuestReply]
	stringify_value(value &api.JsonValue) !string
	debug_string(value &string) string
	parse_json(text &string) !api.JsonValue
	stringify_json(value &api.JsonValue) string
	with_error_context(error api.Failure, context string) api.Failure
}

pub interface LinkerSetup {
mut:
	configure(linker &api.Handle) !
}

pub struct Extension implements Owned {
pub:
	level  ApiLevel
	native api.Handle @[required]
}

pub fn (extension &'a Extension) native_lease['a]() &'a api.NativeLease {
	return extension.native.lease()
}

pub struct InstantiateTask implements Owned {
mut:
	level  ApiLevel
	jobs   []api.Job[api.Handle]
	errors []api.Failure
	owners []api.Handle
	done   bool
}

pub struct CallTask implements Owned {
mut:
	operation Operation
	jobs      []api.Job[GuestReply]
	immediate []GuestReply
	errors    []api.Failure
	owners    []api.Handle
	text_owners []arc.Arc[string]
	done      bool
}

pub fn (mut task InstantiateTask) poll(mut bindings Bindings) api.NativePoll[Extension] {
	assert !task.done, 'polled completed instantiation'
	if task.errors.len > 0 {
		task.done = true
		return api.native_failed[Extension](task.errors.pop())
	}
	mut result := task.jobs[0].poll()
	if result.state == .pending { return api.native_pending[Extension]() }
	task.done = true
	task.jobs = []api.Job[api.Handle]{}
	task.owners = []api.Handle{}
	if result.state == .failed {
		return api.native_failed[Extension](bindings.with_error_context(result.take_error(), 'failed to instantiate wasm extension'))
	}
	return api.native_ready[Extension](Extension{ level: task.level, native: result.take() })
}

pub fn (mut task CallTask) poll(mut bindings Bindings) api.CallPoll[Value] {
	assert !task.done, 'polled completed extension call'
	defer { if task.done { task.text_owners = []arc.Arc[string]{} } }
	if task.errors.len > 0 {
		task.done = true
		return api.call_error[Value](task.errors.pop(), true, false)
	}
	mut response := GuestReply{}
	if task.immediate.len > 0 {
		response = task.immediate.pop()
	} else {
		mut native := task.jobs[0].poll()
		if native.state == .pending { return api.call_pending[Value]() }
		task.done = true
		task.jobs = []api.Job[GuestReply]{}
		task.owners = []api.Handle{}
		if native.state == .failed {
			return api.call_error[Value](native.take_error(), true, false)
		}
		response = native.take()
	}
	task.done = true
	if message := response.error_text {
		if task.operation in [.get_dap_binary, .dap_request_kind, .dap_config_to_scenario,
			.run_dap_locator] {
			return api.call_error[Value](api.failure(bindings.debug_string(&message)), true, false)
		}
		return api.call_error[Value](api.failure(message.clone()), false, true)
	}
	assert response.values.len == 1, 'generated guest binding returned an invalid result'
	value := response.values.pop()
	if task.operation == .dap_config_to_scenario {
		if value is GuestScenarioValue {
			converted := api.debug_scenario_to_native(value.value, mut bindings) or {
				return api.call_error[Value](api.failure_from(err), true, false)
			}
			return api.call_ready[Value](ScenarioValue{ value: converted })
		}
		panic('unexpected debug scenario reply')
	}
	if task.operation == .dap_locator_create_scenario {
		if value is GuestOptionalScenarioValue {
			mut values := []api.NativeDebugScenario{}
			for item in value.values {
				converted := api.debug_scenario_to_native(item, mut bindings) or {
					return api.call_error[Value](api.failure_from(err), true, false)
				}
				values << converted
			}
			return api.call_ready[Value](OptionalScenarioValue{ values: values })
		}
		panic('unexpected optional debug scenario reply')
	}
	if task.operation == .run_dap_locator {
		if value is GuestDebugRequestValue {
			return api.call_ready[Value](DebugRequestValue{ value: api.debug_request_to_native(value.value) })
		}
		panic('unexpected debug request reply')
	}
	return api.call_ready[Value](value)
}

fn retain_shared_text(task CallTask, text arc.Arc[string]) CallTask {
	mut retained := task
	retained.text_owners << text
	return retained
}

fn immediate(operation Operation, value Value) CallTask {
	return CallTask{ operation: operation, immediate: [reply(value)] }
}

fn trapped(operation Operation, message string) CallTask {
	return CallTask{ operation: operation, errors: [api.failure(message)] }
}

fn failed(operation Operation, failure api.Failure) CallTask {
	return CallTask{ operation: operation, errors: [failure] }
}

fn (extension &Extension) begin(operation Operation, store &api.WasmState, request Request, mut bindings Bindings) CallTask {
	job := bindings.begin_call(extension.level, operation, extension.native.clone(), store.native.clone(), request)
	return CallTask{ operation: operation, jobs: [job], owners: [
		extension.native.clone(),
		store.native.clone(),
	] }
}

// The Rust trait declarations and blanket implementations are represented by
// these consuming, typed error/result conversions.
pub struct ResultValue[T] {
pub mut:
	values []T
	errors []api.Failure
}

pub fn into_wasmtime_result[T](result ResultValue[T]) !T {
	mut value := result
	if value.errors.len > 0 { return into_wasmtime_error(value.errors.pop()) }
	assert value.values.len == 1
	return value.values.pop()
}

pub fn into_wasmtime_error(error api.Failure) api.Failure { return error }

pub fn to_wasmtime_result(result ResultValue[Value]) GuestReply {
	mut value := result
	if value.errors.len > 0 { return to_wasmtime_error(value.errors.pop()) }
	assert value.values.len == 1
	return reply(value.values.pop())
}

pub fn to_wasmtime_error(error api.Failure) GuestReply { return guest_error(error.debug.clone()) }
