// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/extension_host/src/wasm_host/wit.rs.
module wasmwit

import modules.extensions.wasmhostv080 as api
import sync.arc
import encoding.utf8

pub fn new_linker(executor &api.Handle, setup LinkerSetup, mut bindings Bindings) api.Handle {
	linker := bindings.new_linker(executor.clone())
	bindings.add_wasi(&linker) or { panic(err.msg()) }
	mut configure := setup
	configure.configure(&linker) or { panic(err.msg()) }
	return linker
}

/// Returns whether the given Wasm API version is supported by the Wasm host.
pub fn is_supported_wasm_api_version(channel ReleaseChannel, version Version) bool {
	range := wasm_api_version_range(channel)
	return version_compare(&version, &range.minimum) >= 0 && version_compare(&version, &range.maximum) <= 0
}

/// Returns the Wasm API version range that is supported by the Wasm host.
pub fn wasm_api_version_range(channel ReleaseChannel) VersionRange {
	// Note: The release channel can be used to stage a new version of the extension API.
	maximum := if channel in [.dev, .nightly] { Version{ minor: 8 } } else { Version{ minor: 7 } }
	return VersionRange{ minimum: Version{ patch: 1 }, maximum: maximum }
}

/// Authorizes access to use unreleased versions of the Wasm API, based on the provided [`ReleaseChannel`].
///
/// Note: If there isn't currently an unreleased Wasm API version this function may be unused. Don't delete it!
pub fn authorize_access_to_unreleased_wasm_api_version(channel ReleaseChannel) ! {
	mut allowed := channel in [.dev, .nightly]
	if channel in [.stable, .preview] {
		// We always allow the latest in tests so that the extension tests pass on release branches.
		$if test ? {
			allowed = true
		}
		$if test_support ? {
			allowed = true
		}
	}
	if !allowed {
		return error('unreleased versions of the extension API can only be used on development builds of Zed')
	}
}

fn version_compare(a &Version, b &Version) int {
	for pair in [[a.major, b.major]!, [a.minor, b.minor]!, [a.patch, b.patch]!] {
		if pair[0] < pair[1] { return -1 }
		if pair[0] > pair[1] { return 1 }
	}
	if a.prerelease == b.prerelease { return 0 }
	if a.prerelease.len == 0 { return 1 }
	if b.prerelease.len == 0 { return -1 }
	left := a.prerelease.split('.')
	right := b.prerelease.split('.')
	limit := if left.len < right.len { left.len } else { right.len }
	for i in 0 .. limit {
		if left[i] == right[i] { continue }
		ln := left[i].bytes().all(it >= `0` && it <= `9`)
		rn := right[i].bytes().all(it >= `0` && it <= `9`)
		if ln && rn && left[i].len != right[i].len {
			return if left[i].len < right[i].len { -1 } else { 1 }
		}
		if ln != rn { return if ln { -1 } else { 1 } }
		return if left[i] < right[i] { -1 } else { 1 }
	}
	return if left.len < right.len { -1 } else { 1 }
}

fn version_at_least(version &Version, minor u64, patch u64) bool {
	return version_compare(version, &Version{ minor: minor, patch: patch }) >= 0
}

pub fn select_api_level(version &Version) ApiLevel {
	if version_at_least(version, 8, 0) { return .v0_8_0 }
	if version_at_least(version, 6, 0) { return .v0_6_0 }
	if version_at_least(version, 5, 0) { return .v0_5_0 }
	if version_at_least(version, 4, 0) { return .v0_4_0 }
	if version_at_least(version, 3, 0) { return .v0_3_0 }
	if version_at_least(version, 2, 0) { return .v0_2_0 }
	if version_at_least(version, 1, 0) { return .v0_1_0 }
	if version_at_least(version, 0, 6) { return .v0_0_6 }
	if version_at_least(version, 0, 4) { return .v0_0_4 }
	return .v0_0_1
}

pub fn instantiate_async(executor &api.Handle, mut store api.WasmState, channel ReleaseChannel, version Version, component &api.Handle, mut bindings Bindings) InstantiateTask {
	// Note: The release channel can be used to stage a new version of the extension API.
	level := select_api_level(&version)
	if level == .v0_8_0 {
		authorize_access_to_unreleased_wasm_api_version(channel) or {
			return InstantiateTask{ level: level, errors: [api.failure_from(err)] }
		}
	}
	linker := bindings.linker_for(level, executor)
	job := bindings.begin_instantiate(level, store.native.clone(), component.clone(), linker)
	return InstantiateTask{ level: level, jobs: [job], owners: [store.native.clone(),
		component.clone()] }
}

pub fn (extension &Extension) call_init_extension(mut store api.WasmState, mut bindings Bindings) CallTask {
	return extension.begin(.init_extension, &store, InitRequest{}, mut bindings)
}

pub fn (extension &Extension) call_language_server_command(mut store api.WasmState, server &string, language &string, resource api.Resource, mut bindings Bindings) CallTask {
	return extension.begin(.language_server_command, &store, LanguageRequest{ server: server.clone(), language: language.clone(), legacy_config: int(extension.level) < int(ApiLevel.v0_0_6), resource: resource }, mut bindings)
}

pub fn (extension &Extension) call_language_server_initialization_options(mut store api.WasmState, server &string, language &string, resource api.Resource, mut bindings Bindings) CallTask {
	return extension.begin(.initialization_options, &store, LanguageRequest{ server: server.clone(), language: language.clone(), legacy_config: int(extension.level) < int(ApiLevel.v0_0_6), resource: resource }, mut bindings)
}

pub fn (extension &Extension) call_language_server_workspace_configuration(mut store api.WasmState, server &string, resource api.Resource, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_0_6) {
		return immediate(.workspace_configuration, TextValue{})
	}
	return extension.begin(.workspace_configuration, &store, LanguageRequest{ server: server.clone(), resource: resource }, mut bindings)
}

pub fn (extension &Extension) call_language_server_initialization_options_schema(mut store api.WasmState, server &string, resource api.Resource, mut bindings Bindings) CallTask {
	if extension.level != .v0_8_0 { return immediate(.initialization_options_schema, TextValue{}) }
	return extension.begin(.initialization_options_schema, &store, LanguageRequest{ server: server.clone(), resource: resource }, mut bindings)
}

pub fn (extension &Extension) call_language_server_workspace_configuration_schema(mut store api.WasmState, server &string, resource api.Resource, mut bindings Bindings) CallTask {
	if extension.level != .v0_8_0 { return immediate(.workspace_configuration_schema, TextValue{}) }
	return extension.begin(.workspace_configuration_schema, &store, LanguageRequest{ server: server.clone(), resource: resource }, mut bindings)
}

pub fn (extension &Extension) call_language_server_additional_initialization_options(mut store api.WasmState, server &string, target &string, resource api.Resource, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_4_0) {
		return immediate(.additional_initialization_options, TextValue{})
	}
	return extension.begin(.additional_initialization_options, &store, LanguageRequest{ server: server.clone(), target: target.clone(), resource: resource }, mut bindings)
}

pub fn (extension &Extension) call_language_server_additional_workspace_configuration(mut store api.WasmState, server &string, target &string, resource api.Resource, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_4_0) {
		return immediate(.additional_workspace_configuration, TextValue{})
	}
	return extension.begin(.additional_workspace_configuration, &store, LanguageRequest{ server: server.clone(), target: target.clone(), resource: resource }, mut bindings)
}

pub fn (extension &Extension) call_labels_for_completions(mut store api.WasmState, server &string, completions []api.Completion, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_0_6) {
		return immediate(.labels_for_completions, LabelsValue{})
	}
	return extension.begin(.labels_for_completions, &store, CompletionRequest{ server: server.clone(), completions: completions }, mut bindings)
}

pub fn (extension &Extension) call_labels_for_symbols(mut store api.WasmState, server &string, symbols []api.Symbol, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_0_6) {
		return immediate(.labels_for_symbols, LabelsValue{})
	}
	return extension.begin(.labels_for_symbols, &store, SymbolRequest{ server: server.clone(), symbols: symbols }, mut bindings)
}

fn copy_slash(command &api.SlashCommand) api.SlashCommand {
	return api.SlashCommand{ name: command.name.clone(), description: command.description.clone(), tooltip_text: command.tooltip_text.clone(), requires_argument: command.requires_argument }
}

pub fn (extension &Extension) call_complete_slash_command_argument(mut store api.WasmState, command &api.SlashCommand, arguments &[]string, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_1_0) {
		return immediate(.complete_slash_argument, ArgumentsValue{})
	}
	return extension.begin(.complete_slash_argument, &store, SlashRequest{ command: copy_slash(command), arguments: arguments.clone() }, mut bindings)
}

pub fn (extension &Extension) call_run_slash_command(mut store api.WasmState, command &api.SlashCommand, arguments &[]string, resources []api.Resource, mut bindings Bindings) CallTask {
	assert resources.len <= 1
	if int(extension.level) < int(ApiLevel.v0_1_0) {
		return trapped(.run_slash_command, '`run_slash_command` not available prior to v0.1.0')
	}
	return extension.begin(.run_slash_command, &store, SlashRequest{ command: copy_slash(command), arguments: arguments.clone(), resources: resources }, mut bindings)
}

pub fn (extension &Extension) call_context_server_command(mut store api.WasmState, server arc.Arc[string], project api.Resource, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_2_0) {
		return trapped(.context_server_command, '`context_server_command` not available prior to v0.2.0')
	}
	return retain_shared_text(extension.begin(.context_server_command, &store, ContextRequest{ server: server.get().clone(), project: project }, mut bindings), server)
}

pub fn (extension &Extension) call_context_server_configuration(mut store api.WasmState, server arc.Arc[string], project api.Resource, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_5_0) {
		return trapped(.context_server_configuration, '`context_server_configuration` not available prior to v0.5.0')
	}
	return retain_shared_text(extension.begin(.context_server_configuration, &store, ContextRequest{ server: server.get().clone(), project: project }, mut bindings), server)
}

pub fn (extension &Extension) call_suggest_docs_packages(mut store api.WasmState, provider &string, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_1_0) {
		return trapped(.suggest_docs_packages, '`suggest_docs_packages` not available prior to v0.1.0')
	}
	return extension.begin(.suggest_docs_packages, &store, DocsRequest{ provider: provider.clone() }, mut bindings)
}

pub fn (extension &Extension) call_index_docs(mut store api.WasmState, provider &string, package_name &string, kv_store api.Resource, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_1_0) {
		return trapped(.index_docs, '`index_docs` not available prior to v0.1.0')
	}
	return extension.begin(.index_docs, &store, DocsRequest{ provider: provider.clone(), package_name: package_name.clone(), stores: [kv_store] }, mut bindings)
}

pub fn (extension &Extension) call_get_dap_binary(mut store api.WasmState, adapter arc.Arc[string], task api.NativeDebugTaskDefinition, path ?api.NativePath, resource api.Resource, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_6_0) {
		return trapped(.get_dap_binary, '`get_dap_binary` not available prior to v0.6.0')
	}
	converted := api.debug_task_definition_from_native(task, mut bindings) or { return failed(.get_dap_binary, api.failure_from(err)) }
	mut path_text := ?string(none)
	if supplied := path {
		text := supplied.bytes.bytestr()
		if utf8.validate_str(text) { path_text = text }
	}
	return retain_shared_text(extension.begin(.get_dap_binary, &store, DebugBinaryRequest{ adapter: adapter.get().clone(), task: converted, path: path_text, resource: resource }, mut bindings), adapter)
}

pub fn (extension &Extension) call_dap_request_kind(mut store api.WasmState, adapter arc.Arc[string], config api.JsonValue, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_6_0) {
		return trapped(.dap_request_kind, '`dap_request_kind` not available prior to v0.6.0')
	}
	encoded := bindings.stringify_value(&config) or {
		return failed(.dap_request_kind, bindings.with_error_context(api.failure_from(err), 'Adapter config is not a valid JSON'))
	}
	return retain_shared_text(extension.begin(.dap_request_kind, &store, DebugKindRequest{ adapter: adapter.get().clone(), config: encoded }, mut bindings), adapter)
}

pub fn (extension &Extension) call_dap_config_to_scenario(mut store api.WasmState, config api.ZedDebugConfig, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_6_0) {
		return trapped(.dap_config_to_scenario, '`dap_config_to_scenario` not available prior to v0.6.0')
	}
	return extension.begin(.dap_config_to_scenario, &store, DebugConfigRequest{ config: api.debug_config_from_native(config) }, mut bindings)
}

pub fn (extension &Extension) call_dap_locator_create_scenario(mut store api.WasmState, locator string, build_config api.NativeBuildTaskTemplate, resolved_label string, adapter string, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_6_0) {
		return trapped(.dap_locator_create_scenario, '`dap_locator_create_scenario` not available prior to v0.6.0')
	}
	return extension.begin(.dap_locator_create_scenario, &store, LocatorScenarioRequest{ locator: locator, task: api.build_template_from_native(build_config), label: resolved_label, adapter: adapter }, mut bindings)
}

pub fn (extension &Extension) call_run_dap_locator(mut store api.WasmState, locator string, resolved_task api.SpawnInTerminal, mut bindings Bindings) CallTask {
	if int(extension.level) < int(ApiLevel.v0_6_0) {
		return trapped(.run_dap_locator, '`run_dap_locator` not available prior to v0.6.0')
	}
	converted := api.resolved_task_from_native(resolved_task) or { return failed(.run_dap_locator, api.failure_from(err)) }
	return extension.begin(.run_dap_locator, &store, LocatorRunRequest{ locator: locator, task: converted }, mut bindings)
}
