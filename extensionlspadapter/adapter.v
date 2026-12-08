// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/language_extension/src/extension_lsp_adapter.rs.
module extensionlspadapter

import json2
import sync.arc
import os

pub struct LanguageServerConfig implements IClone {
pub:
	code_action_kinds ?[]string
	language_ids map[string]string
	opt_in_languages []string
}
pub struct Manifest implements IClone { pub: language_servers map[string]LanguageServerConfig }
pub struct Command {
pub:
	command string
	args []string
	env map[string]string
}
pub struct LanguageServerBinary {
pub:
	path string
	arguments []string
	env ?map[string]string
}
pub interface LspAdapterDelegate {
	worktree_id() u64
	worktree_root_path() string
	read_text_file(path &string) !string
	which(binary_name &string) ?string
	shell_env() map[string]string
	status_source_id() ?u64
}
pub struct DelegateState { pub: api LspAdapterDelegate }
pub struct WorktreeDelegateAdapter {
	owner arc.Arc[DelegateState]
}
pub fn new_worktree_delegate(api LspAdapterDelegate) WorktreeDelegateAdapter { return WorktreeDelegateAdapter{ owner: arc.new(DelegateState{ api: api }) } }
pub fn (delegate &WorktreeDelegateAdapter) clone() WorktreeDelegateAdapter { return WorktreeDelegateAdapter{ owner: delegate.owner.clone() } }
pub fn (delegate &WorktreeDelegateAdapter) id() u64 { return delegate.owner.get().api.worktree_id() }
pub fn (delegate &WorktreeDelegateAdapter) root_path() string { return delegate.owner.get().api.worktree_root_path() }
pub fn (delegate &WorktreeDelegateAdapter) read_text_file(path &string) !string { return delegate.owner.get().api.read_text_file(path)! }
pub fn (delegate &WorktreeDelegateAdapter) which(binary_name string) ?string { return delegate.owner.get().api.which(&binary_name) }
pub struct EnvironmentEntry { pub: name string value string }
pub fn (delegate &WorktreeDelegateAdapter) shell_env() []EnvironmentEntry {
	values := delegate.owner.get().api.shell_env()
	mut result := []EnvironmentEntry{}
	for key, value in values { result << EnvironmentEntry{ name: key.clone(), value: value.clone() } }
	return result
}
// Calls below are the imported Extension API. Implementations await their
// native futures before returning. Arc owners retain services across awaits.
pub interface ExtensionApi {
	language_server_command(server &string, language &string, delegate &WorktreeDelegateAdapter, source ?u64) !Command
	initialization_options(server &string, language &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString
	workspace_configuration(server &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString
	initialization_options_schema(server &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString
	workspace_configuration_schema(server &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString
	additional_initialization_options(server &string, target &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString
	additional_workspace_configuration(server &string, target &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString
	labels_for_completions(server &string, values []Completion) ![]OptionalLabel
	labels_for_symbols(server &string, values []Symbol) ![]OptionalLabel
}
pub struct ExtensionState {
pub:
	api ExtensionApi
	manifest Manifest
	root string
}
pub struct ExtensionLspAdapter {
	extension arc.Arc[ExtensionState]
	language_server_id string
	language_name string
}
pub fn new_adapter(extension arc.Arc[ExtensionState], language_server_id string, language_name string) ExtensionLspAdapter {
	return ExtensionLspAdapter{ extension: extension, language_server_id: language_server_id, language_name: language_name }
}
pub fn (adapter &ExtensionLspAdapter) clone() ExtensionLspAdapter { return new_adapter(adapter.extension.clone(), adapter.language_server_id.clone(), adapter.language_name.clone()) }
pub fn normalize_wasi_windows_path(path &string, windows bool) string {
	if windows && path.len >= 4 && (*path)[0] == `/` && (((*path)[1] >= `a` && (*path)[1] <= `z`) || ((*path)[1] >= `A` && (*path)[1] <= `Z`)) && (*path)[2] == `:` && ((*path)[3] == `\\` || (*path)[3] == `/`) { return (*path)[1..].clone() }
	return path.clone()
}
pub fn (adapter &ExtensionLspAdapter) get_language_server_command(delegate &WorktreeDelegateAdapter, windows bool) !LanguageServerBinary {
	command := adapter.extension.get().api.language_server_command(&adapter.language_server_id, &adapter.language_name, delegate, delegate.owner.get().api.status_source_id())!
	path := normalize_wasi_windows_path(&command.command, windows)
	absolute := os.is_abs_path(path) || (windows && path.len > 2 && path[1] == `:`)
	mut command_arguments := []string{}
	for argument in command.args { command_arguments << normalize_wasi_windows_path(&argument, windows) }
	return LanguageServerBinary{ path: if absolute { path.clone() } else { os.join_path(adapter.extension.get().root, path) }, arguments: command_arguments, env: command.env.clone() }
}
pub fn (adapter &ExtensionLspAdapter) try_fetch_server_binary() !LanguageServerBinary { return error('get_language_server_command is overridden') }
pub fn (adapter &ExtensionLspAdapter) name() string { return adapter.language_server_id.clone() }
pub fn (adapter &ExtensionLspAdapter) code_action_kinds() []string {
	if config := adapter.extension.get().manifest.language_servers[adapter.language_server_id] { if kinds := config.code_action_kinds { return kinds.clone() } }
	return ['', 'quickfix', 'refactor', 'refactor.extract', 'source']
}
pub fn (adapter &ExtensionLspAdapter) language_ids() map[string]string {
	if config := adapter.extension.get().manifest.language_servers[adapter.language_server_id] { return config.language_ids.clone() }
	return map[string]string{}
}
pub fn (adapter &ExtensionLspAdapter) is_opt_in_for(language &string) bool {
	if config := adapter.extension.get().manifest.language_servers[adapter.language_server_id] { return *language in config.opt_in_languages }
	return false
}
// Store validated canonical JSON as owned text. This preserves arbitrary JSON
// values while keeping serialized settings independent from extension buffers.
pub struct JsonValue { pub: raw string }
pub struct OptionalString { pub: value ?string }
pub struct OptionalJson { pub: value ?JsonValue }
fn decode_options(value ?string, label string) !OptionalJson {
	if raw := value {
		parsed := json2.decode[json2.Any](raw.clone(), strict: true) or { return error('failed to parse ${label} from extension: ${raw}: ${err.msg()}') }
		if parsed is json2.Null { return OptionalJson{} }
		return OptionalJson{ value: JsonValue{ raw: json2.encode(parsed) } }
	}
	return OptionalJson{}
}
fn decode_schema(value ?string) ?JsonValue {
	if raw := value { parsed := json2.decode[json2.Any](raw.clone(), strict: true) or { return none }; return JsonValue{ raw: json2.encode(parsed) } }
	return none
}
pub fn (adapter &ExtensionLspAdapter) initialization_options(delegate &WorktreeDelegateAdapter) !OptionalJson {
	value := adapter.extension.get().api.initialization_options(&adapter.language_server_id, &adapter.language_name, delegate, delegate.owner.get().api.status_source_id())!
	return decode_options(value.value, 'initialization_options')!
}
pub fn (adapter &ExtensionLspAdapter) workspace_configuration(delegate &WorktreeDelegateAdapter) !JsonValue {
	value := adapter.extension.get().api.workspace_configuration(&adapter.language_server_id, delegate, delegate.owner.get().api.status_source_id())!
	if raw := value.value { parsed := json2.decode[json2.Any](raw.clone(), strict: true) or { return error('failed to parse workspace_configuration from extension: ${raw}: ${err.msg()}') }; return JsonValue{ raw: json2.encode(parsed) } }
	return JsonValue{ raw: '{}' }
}
pub fn (adapter &ExtensionLspAdapter) initialization_options_schema(delegate &WorktreeDelegateAdapter) ?JsonValue {
	value := adapter.extension.get().api.initialization_options_schema(&adapter.language_server_id, delegate, delegate.owner.get().api.status_source_id()) or { return none }
	return decode_schema(value.value)
}
pub fn (adapter &ExtensionLspAdapter) settings_schema(delegate &WorktreeDelegateAdapter) ?JsonValue {
	value := adapter.extension.get().api.workspace_configuration_schema(&adapter.language_server_id, delegate, delegate.owner.get().api.status_source_id()) or { return none }
	return decode_schema(value.value)
}
pub fn (adapter &ExtensionLspAdapter) additional_initialization_options(target string, delegate &WorktreeDelegateAdapter) !OptionalJson {
	value := adapter.extension.get().api.additional_initialization_options(&adapter.language_server_id, &target, delegate, delegate.owner.get().api.status_source_id())!
	return decode_options(value.value, 'additional_initialization_options')!
}
pub fn (adapter &ExtensionLspAdapter) additional_workspace_configuration(target string, delegate &WorktreeDelegateAdapter) !OptionalJson {
	value := adapter.extension.get().api.additional_workspace_configuration(&adapter.language_server_id, &target, delegate, delegate.owner.get().api.status_source_id())!
	return decode_options(value.value, 'additional_workspace_configuration')!
}
pub fn (adapter &ExtensionLspAdapter) labels_for_completions(values &[]LspCompletion, language &Language) ![]OptionalCodeLabel {
	mut completions := []Completion{}
	for value in values { completions << lsp_completion_to_extension(value.clone()) }
	labels := adapter.extension.get().api.labels_for_completions(&adapter.language_server_id, completions)!
	return labels_from_extension(labels, language)
}
pub fn (adapter &ExtensionLspAdapter) labels_for_symbols(values &[]Symbol, language &Language) ![]OptionalCodeLabel {
	mut symbols := []Symbol{}
	for value in values { symbols << Symbol{ name: value.name.clone(), kind: symbol_kind_to_extension(value.kind), container_name: if name := value.container_name { ?string(name.clone()) } else { ?string(none) } } }
	labels := adapter.extension.get().api.labels_for_symbols(&adapter.language_server_id, symbols)!
	return labels_from_extension(labels, language)
}
pub fn (adapter &ExtensionLspAdapter) is_extension() bool { return true }

pub enum LspAccess { via_lsp_store via_workspaces noop }
pub interface StopTask { mut: wait() ! }
pub interface RegistryServices {
	register_lsp_adapter(language &string, adapter ExtensionLspAdapter)
	remove_lsp_adapter(language &string, server &string)
	available_stores(access LspAccess) ![]u64
	start_stop(store u64, server &string) !StopTask
	update_binary_status(source ?u64, server &string, status &string)
}
pub struct LanguageServerRegistryProxy {
pub:
	services RegistryServices
	access LspAccess
}
pub fn (proxy &LanguageServerRegistryProxy) register_language_server(extension arc.Arc[ExtensionState], server string, language string) {
	proxy.services.register_lsp_adapter(&language, new_adapter(extension, server, language.clone()))
}
pub fn (proxy &LanguageServerRegistryProxy) remove_language_server(language &string, server &string) ! {
	proxy.services.remove_lsp_adapter(language, server)
	mut tasks := []StopTask{}
	if proxy.access != .noop {
		stores := proxy.services.available_stores(proxy.access) or { []u64{} }
		for store in stores {
			if task := proxy.services.start_stop(store, server) { tasks << task }
		}
	}
	mut errors := []string{}
	for mut task in tasks { task.wait() or { errors << err.msg() } }
	if errors.len > 0 { return error(errors[0].clone()) }
}
pub fn (proxy &LanguageServerRegistryProxy) update_language_server_status(source ?u64, server string, status string) { proxy.services.update_binary_status(source, &server, &status) }
