// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhost

import sync.arc
import modules.extensions.wasmhostv080 as api
import modules.extensions.wasmwit as wit

struct LanguageCall {
	server   string
	language string
	target   string
mut:
	worktrees []api.Handle
}

struct CompletionsCall {
	server string
mut:
	completions []api.NativeCompletion
}

struct SymbolsCall {
	server string
mut:
	symbols []api.NativeSymbol
}

struct SlashCall {
	arguments []string
mut:
	commands  []api.NativeSlashCommand
	worktrees []api.Handle
}

struct ContextCall {
mut:
	servers  []arc.Arc[string]
	projects []api.Handle
}

struct DocsCall {
mut:
	providers []arc.Arc[string]
	packages  []arc.Arc[string]
	stores    []api.Handle
}

struct DebugBinaryCall {
mut:
	names     []arc.Arc[string]
	configs   []api.NativeDebugTaskDefinition
	paths     []api.NativePath
	worktrees []api.Handle
}

struct DebugKindCall {
mut:
	names   []arc.Arc[string]
	configs []api.JsonValue
}

struct DebugConfigCall {
mut:
	configs []api.ZedDebugConfig
}

struct LocatorScenarioCall {
	locator string
	label   string
	adapter string
mut:
	templates []api.NativeBuildTaskTemplate
}

struct LocatorRunCall {
	locator string
mut:
	configs []api.SpawnInTerminal
}

type HostCallRequest = LanguageCall
	| CompletionsCall
	| SymbolsCall
	| SlashCall
	| ContextCall
	| DocsCall
	| DebugBinaryCall
	| DebugKindCall
	| DebugConfigCall
	| LocatorScenarioCall
	| LocatorRunCall

struct WitCallBody[T] implements Drop {
	operation wit.Operation
	convert   fn (&wit.Value, mut wit.Bindings) !T @[required]
mut:
	requests []HostCallRequest
	tasks    []wit.CallTask
	started  bool
}

fn (mut body WitCallBody[T]) poll[T](mut extension wit.Extension, mut state WasmState, mut bindings wit.Bindings) api.NativePoll[T] {
	if !body.started {
		body.started = true
		assert body.requests.len == 1
		call := begin_request(mut body.requests[0], body.operation, mut extension, mut state, mut bindings) or {
			body.requests = []HostCallRequest{}
			return api.native_failed[T](api.failure_from(err))
		}
		body.tasks << call
	}
	assert body.tasks.len == 1
	mut result := body.tasks[0].poll(mut bindings)
	if result.state == .pending { return api.native_pending[T]() }
	body.tasks = []wit.CallTask{}
	body.requests = []HostCallRequest{}
	if result.state == .trap { return api.native_failed[T](take_wit_error(mut result)) }
	if result.state == .failed {
		if body.operation in [.initialization_options_schema, .workspace_configuration_schema,
			.dap_locator_create_scenario] {
			return api.native_failed[T](api.failure(result.message.clone()))
		}
		return api.native_failed[T](state.extension_error(result.message.clone()))
	}
	value := result.take()
	converted := body.convert(&value, mut bindings) or { return api.native_failed[T](api.failure_from(err)) }
	return api.native_ready[T](converted)
}

fn begin_request(mut request HostCallRequest, operation wit.Operation, mut extension wit.Extension, mut state WasmState, mut bindings wit.Bindings) !wit.CallTask {
	match mut request {
		LanguageCall {
			assert request.worktrees.len == 1
			resource := state.host.owner.get().runtime.table_push(&state.table, request.worktrees.pop())!
			return match operation {
				.language_server_command {
					extension.call_language_server_command(mut state.native, &request.server, &request.language, resource, mut bindings)
				}
				.initialization_options {
					extension.call_language_server_initialization_options(mut state.native, &request.server, &request.language, resource, mut bindings)
				}
				.workspace_configuration {
					extension.call_language_server_workspace_configuration(mut state.native, &request.server, resource, mut bindings)
				}
				.initialization_options_schema {
					extension.call_language_server_initialization_options_schema(mut state.native, &request.server, resource, mut bindings)
				}
				.workspace_configuration_schema {
					extension.call_language_server_workspace_configuration_schema(mut state.native, &request.server, resource, mut bindings)
				}
				.additional_initialization_options {
					extension.call_language_server_additional_initialization_options(mut state.native, &request.server, &request.target, resource, mut bindings)
				}
				.additional_workspace_configuration {
					extension.call_language_server_additional_workspace_configuration(mut state.native, &request.server, &request.target, resource, mut bindings)
				}
				else { return error('invalid language-server operation') }
			}
		}
		CompletionsCall {
			mut completions := []api.Completion{}
			for request.completions.len > 0 {
				completions << api.completion_from_native(request.completions.pop_left())
			}
			return extension.call_labels_for_completions(mut state.native, &request.server, completions, mut bindings)
		}
		SymbolsCall {
			mut symbols := []api.Symbol{}
			for request.symbols.len > 0 {
				symbols << api.symbol_from_native(request.symbols.pop_left())
			}
			return extension.call_labels_for_symbols(mut state.native, &request.server, symbols, mut bindings)
		}
		SlashCall {
			assert request.commands.len == 1 && request.worktrees.len <= 1
			command := api.slash_command_from_native(request.commands.pop())
			if operation == .complete_slash_argument {
				return extension.call_complete_slash_command_argument(mut state.native, &command, &request.arguments, mut bindings)
			}
			mut resources := []api.Resource{}
			if request.worktrees.len > 0 {
				resources << state.host.owner.get().runtime.table_push(&state.table, request.worktrees.pop())!
			}
			return extension.call_run_slash_command(mut state.native, &command, &request.arguments, resources, mut bindings)
		}
		ContextCall {
			assert request.servers.len == 1 && request.projects.len == 1
			resource := state.host.owner.get().runtime.table_push(&state.table, request.projects.pop())!
			if operation == .context_server_command {
				return extension.call_context_server_command(mut state.native, request.servers.pop(), resource, mut bindings)
			}
			return extension.call_context_server_configuration(mut state.native, request.servers.pop(), resource, mut bindings)
		}
		DocsCall {
			assert request.providers.len == 1
			if operation == .suggest_docs_packages {
				return extension.call_suggest_docs_packages(mut state.native, request.providers[0].get(), mut bindings)
			}
			assert request.stores.len == 1 && request.packages.len == 1
			resource := state.host.owner.get().runtime.table_push(&state.table, request.stores.pop())!
			return extension.call_index_docs(mut state.native, request.providers[0].get(), request.packages[0].get(), resource, mut bindings)
		}
		DebugBinaryCall {
			assert request.names.len == 1 && request.configs.len == 1 && request.worktrees.len == 1 && request.paths.len <= 1
			resource := state.host.owner.get().runtime.table_push(&state.table, request.worktrees.pop())!
			path := if request.paths.len > 0 {
				?api.NativePath(request.paths.pop())
			} else {
				?api.NativePath(none)
			}
			return extension.call_get_dap_binary(mut state.native, request.names.pop(), request.configs.pop(), path, resource, mut bindings)
		}
		DebugKindCall {
			assert request.names.len == 1 && request.configs.len == 1
			return extension.call_dap_request_kind(mut state.native, request.names.pop(), request.configs.pop(), mut bindings)
		}
		DebugConfigCall {
			assert request.configs.len == 1
			return extension.call_dap_config_to_scenario(mut state.native, request.configs.pop(), mut bindings)
		}
		LocatorScenarioCall {
			assert request.templates.len == 1
			return extension.call_dap_locator_create_scenario(mut state.native, request.locator.clone(), request.templates.pop(), request.label.clone(), request.adapter.clone(), mut bindings)
		}
		LocatorRunCall {
			assert request.configs.len == 1
			return extension.call_run_dap_locator(mut state.native, request.locator.clone(), request.configs.pop(), mut bindings)
		}
	}
}

pub fn (extension &WasmExtension) language_server_command(server string, language string, worktree api.Handle, source u64) ExtensionCallTask[api.NativeCommand] {
	return extension.call_with_language_server_status_source[api.NativeCommand](source, WitCallBody[api.NativeCommand]{ operation: .language_server_command, convert: command_result, requests: [HostCallRequest(LanguageCall{ server: server, language: language, worktrees: [worktree] })] })
}

pub fn (extension &WasmExtension) language_server_initialization_options(server string, language string, worktree api.Handle, source u64) ExtensionCallTask[OptionalText] {
	return extension.call_with_language_server_status_source[OptionalText](source, WitCallBody[OptionalText]{ operation: .initialization_options, convert: text_result, requests: [HostCallRequest(LanguageCall{ server: server, language: language, worktrees: [worktree] })] })
}

pub fn (extension &WasmExtension) language_server_workspace_configuration(server string, worktree api.Handle, source u64) ExtensionCallTask[OptionalText] {
	return extension.call_with_language_server_status_source[OptionalText](source, WitCallBody[OptionalText]{ operation: .workspace_configuration, convert: text_result, requests: [HostCallRequest(LanguageCall{ server: server, worktrees: [worktree] })] })
}

pub fn (extension &WasmExtension) language_server_initialization_options_schema(server string, worktree api.Handle, source u64) ExtensionCallTask[OptionalText] {
	return extension.call_with_language_server_status_source[OptionalText](source, WitCallBody[OptionalText]{ operation: .initialization_options_schema, convert: text_result, requests: [HostCallRequest(LanguageCall{ server: server, worktrees: [worktree] })] })
}

pub fn (extension &WasmExtension) language_server_workspace_configuration_schema(server string, worktree api.Handle, source u64) ExtensionCallTask[OptionalText] {
	return extension.call_with_language_server_status_source[OptionalText](source, WitCallBody[OptionalText]{ operation: .workspace_configuration_schema, convert: text_result, requests: [HostCallRequest(LanguageCall{ server: server, worktrees: [worktree] })] })
}

pub fn (extension &WasmExtension) language_server_additional_initialization_options(server string, target string, worktree api.Handle, source u64) ExtensionCallTask[OptionalText] {
	return extension.call_with_language_server_status_source[OptionalText](source, WitCallBody[OptionalText]{ operation: .additional_initialization_options, convert: text_result, requests: [HostCallRequest(LanguageCall{ server: server, target: target, worktrees: [worktree] })] })
}

pub fn (extension &WasmExtension) language_server_additional_workspace_configuration(server string, target string, worktree api.Handle, source u64) ExtensionCallTask[OptionalText] {
	return extension.call_with_language_server_status_source[OptionalText](source, WitCallBody[OptionalText]{ operation: .additional_workspace_configuration, convert: text_result, requests: [HostCallRequest(LanguageCall{ server: server, target: target, worktrees: [worktree] })] })
}

pub fn (extension &WasmExtension) labels_for_completions(server string, completions []api.NativeCompletion) ExtensionCallTask[[]OptionalCodeLabel] {
	return extension.call[[]OptionalCodeLabel](WitCallBody[[]OptionalCodeLabel]{ operation: .labels_for_completions, convert: labels_result, requests: [HostCallRequest(CompletionsCall{ server: server, completions: completions })] })
}

pub fn (extension &WasmExtension) labels_for_symbols(server string, symbols []api.NativeSymbol) ExtensionCallTask[[]OptionalCodeLabel] {
	return extension.call[[]OptionalCodeLabel](WitCallBody[[]OptionalCodeLabel]{ operation: .labels_for_symbols, convert: labels_result, requests: [HostCallRequest(SymbolsCall{ server: server, symbols: symbols })] })
}

pub fn (extension &WasmExtension) complete_slash_command_argument(command api.NativeSlashCommand, arguments []string) ExtensionCallTask[[]api.NativeSlashCommandArgumentCompletion] {
	return extension.call[[]api.NativeSlashCommandArgumentCompletion](WitCallBody[[]api.NativeSlashCommandArgumentCompletion]{ operation: .complete_slash_argument, convert: arguments_result, requests: [HostCallRequest(SlashCall{ commands: [command], arguments: arguments })] })
}

pub fn (extension &WasmExtension) run_slash_command(command api.NativeSlashCommand, arguments []string, delegates []api.Handle) ExtensionCallTask[api.NativeSlashCommandOutput] {
	assert delegates.len <= 1
	return extension.call[api.NativeSlashCommandOutput](WitCallBody[api.NativeSlashCommandOutput]{ operation: .run_slash_command, convert: slash_result, requests: [HostCallRequest(SlashCall{ commands: [command], arguments: arguments, worktrees: delegates })] })
}

pub fn (extension &WasmExtension) context_server_command(server arc.Arc[string], project api.Handle) ExtensionCallTask[api.NativeCommand] {
	return extension.call[api.NativeCommand](WitCallBody[api.NativeCommand]{ operation: .context_server_command, convert: command_result, requests: [HostCallRequest(ContextCall{ servers: [server], projects: [project] })] })
}

pub fn (extension &WasmExtension) context_server_configuration(server arc.Arc[string], project api.Handle) ExtensionCallTask[OptionalConfiguration] {
	return extension.call[OptionalConfiguration](WitCallBody[OptionalConfiguration]{ operation: .context_server_configuration, convert: configuration_result, requests: [HostCallRequest(ContextCall{ servers: [server], projects: [project] })] })
}

pub fn (extension &WasmExtension) suggest_docs_packages(provider arc.Arc[string]) ExtensionCallTask[[]string] {
	return extension.call[[]string](WitCallBody[[]string]{ operation: .suggest_docs_packages, convert: packages_result, requests: [HostCallRequest(DocsCall{ providers: [provider] })] })
}

pub fn (extension &WasmExtension) index_docs(provider arc.Arc[string], package_name arc.Arc[string], store api.Handle) ExtensionCallTask[api.Unit] {
	return extension.call[api.Unit](WitCallBody[api.Unit]{ operation: .index_docs, convert: unit_result, requests: [HostCallRequest(DocsCall{ providers: [provider], packages: [package_name], stores: [store] })] })
}

pub fn (extension &WasmExtension) get_dap_binary(name arc.Arc[string], config api.NativeDebugTaskDefinition, paths []api.NativePath, worktree api.Handle) ExtensionCallTask[api.NativeDebugAdapterBinary] {
	assert paths.len <= 1
	return extension.call[api.NativeDebugAdapterBinary](WitCallBody[api.NativeDebugAdapterBinary]{ operation: .get_dap_binary, convert: debug_binary_result, requests: [HostCallRequest(DebugBinaryCall{ names: [name], configs: [config], paths: paths, worktrees: [worktree] })] })
}

pub fn (extension &WasmExtension) dap_request_kind(name arc.Arc[string], config api.JsonValue) ExtensionCallTask[api.NativeStartDebugRequest] {
	return extension.call[api.NativeStartDebugRequest](WitCallBody[api.NativeStartDebugRequest]{ operation: .dap_request_kind, convert: debug_kind_result, requests: [HostCallRequest(DebugKindCall{ names: [name], configs: [config] })] })
}

pub fn (extension &WasmExtension) dap_config_to_scenario(config api.ZedDebugConfig) ExtensionCallTask[api.NativeDebugScenario] {
	return extension.call[api.NativeDebugScenario](WitCallBody[api.NativeDebugScenario]{ operation: .dap_config_to_scenario, convert: scenario_result, requests: [HostCallRequest(DebugConfigCall{ configs: [config] })] })
}

pub fn (extension &WasmExtension) dap_locator_create_scenario(locator string, template api.NativeBuildTaskTemplate, label string, adapter string) ExtensionCallTask[OptionalScenario] {
	return extension.call[OptionalScenario](WitCallBody[OptionalScenario]{ operation: .dap_locator_create_scenario, convert: optional_scenario_result, requests: [HostCallRequest(LocatorScenarioCall{ locator: locator, templates: [template], label: label, adapter: adapter })] })
}

pub fn (extension &WasmExtension) run_dap_locator(locator string, config api.SpawnInTerminal) ExtensionCallTask[api.NativeDebugRequest] {
	return extension.call[api.NativeDebugRequest](WitCallBody[api.NativeDebugRequest]{ operation: .run_dap_locator, convert: debug_request_result, requests: [HostCallRequest(LocatorRunCall{ locator: locator, configs: [config] })] })
}

@[markused]
fn (mut body WitCallBody[T]) drop[T]() {
	for body.requests.len > 0 { drop_owned(body.requests.pop()) }
	body.requests = []HostCallRequest{}
	body.tasks = []wit.CallTask{}
}

fn (mut body WitCallBody[T]) cancel[T]() { body.drop() }
