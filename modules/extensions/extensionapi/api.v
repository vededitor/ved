// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/extension_api/src/extension_api.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module extensionapi

import json2

// WIT types are owned adapter records; resource identifiers remain borrowed in calls.
pub struct Worktree { pub: id u64 }
pub struct Project { pub: id u64 }
pub struct KeyValueStore { pub: id u64 }
pub struct Command { pub: command string args []string env map[string]string }
pub struct ContextServerConfiguration { pub: value json2.Any }
pub struct OptionalContextConfiguration { pub: value ?ContextServerConfiguration }
pub struct OptionalJson { pub: value ?json2.Any }
pub struct OptionalString { pub: value ?string }
pub struct Completion { pub: label string detail ?string }
pub struct Symbol { pub: name string kind int }
pub struct Range implements Copy { pub: start u32 end u32 }
pub struct CodeLabelSpanLiteral { pub: text string highlight_name ?string }
pub type CodeLabelSpan = CodeLabelSpanLiteral | Range
pub struct CodeLabel { pub: code string spans []CodeLabelSpan filter_range Range }
pub struct OptionalCodeLabel { pub: value ?CodeLabel }
pub struct SlashCommand { pub: name string description string tooltip_text string requires_argument bool }
pub struct SlashCommandArgumentCompletion { pub: label string new_text string run_command bool }
pub struct SlashCommandOutputSection { pub: range Range label string }
pub struct SlashCommandOutput { pub: text string sections []SlashCommandOutputSection }
pub struct DebugTaskDefinition { pub: config json2.Any }
pub struct DebugConfig { pub: config json2.Any }
pub struct DebugScenario { pub: adapter string label string config json2.Any build ?TaskTemplate }
pub struct TaskTemplate { pub: label string command string args []string }
pub struct DebugAdapterBinary { pub: command string arguments []string envs map[string]string cwd ?string }
pub struct DebugRequest { pub: kind RequestKind config json2.Any }
pub enum RequestKind { launch attach }
pub enum LanguageServerInstallationStatus { none checking_for_update downloading downloaded cached failed }
pub struct LanguageServerId implements IClone { pub: value string }
pub struct ContextServerId implements IClone { pub: value string }
pub fn new_language_server_id(value string) LanguageServerId { return LanguageServerId{value: value} }
pub fn new_context_server_id(value string) ContextServerId { return ContextServerId{value: value} }
pub fn (id &'a LanguageServerId) as_ref['a]() &'a string { return &id.value }
pub fn (id &LanguageServerId) str() string { return id.value.clone() }
pub fn (id &'a ContextServerId) as_ref['a]() &'a string { return &id.value }
pub fn (id &ContextServerId) str() string { return id.value.clone() }
pub fn code_range(range Range) CodeLabelSpan { return CodeLabelSpan(range) }
pub fn literal(text string, highlight_name ?string) CodeLabelSpan { return CodeLabelSpan(CodeLabelSpanLiteral{text: text, highlight_name: highlight_name}) }
pub fn range_from_u32(start u32, end u32) Range { return Range{start: start, end: end} }
pub fn range_from_usize(start u64, end u64) Range { return Range{start: u32(start), end: u32(end)} }

pub interface WitHost {
    installation_status(id &string, status LanguageServerInstallationStatus)
    environment(name &string) !string
    set_wasi_cwd(path string) !
}
pub fn set_language_server_installation_status(id &LanguageServerId, status LanguageServerInstallationStatus, host &WitHost) {
    host.installation_status(&id.value, status)
}

// The native WASI ABI owns the C string passed to set_wasi_cwd. No ambient process
// directory is changed by this V wrapper; the supplied host installs that storage.
pub fn init_cwd(host &WitHost) ! {
    mut errno := Errno{}
    chdir(mut errno)
    pwd := 'PWD'
    path := host.environment(&pwd)!
    if path.contains('\x00') { return error('PWD contains a NUL byte') }
    host.set_wasi_cwd(path)!
}
pub struct Errno { pub mut: value int }
pub fn chdir(mut errno Errno) int { errno.value = 58; return -1 }

pub interface Extension {
    label_for_completion(id &LanguageServerId, completion Completion) ?CodeLabel
    label_for_symbol(id &LanguageServerId, symbol Symbol) ?CodeLabel
    complete_slash_command_argument(command SlashCommand, args []string) ![]SlashCommandArgumentCompletion
    run_slash_command(command SlashCommand, args []string, worktree ?&Worktree) !SlashCommandOutput
    suggest_docs_packages(provider string) ![]string
    index_docs(provider string, package_name string, database &KeyValueStore) !
mut:
    language_server_command(id &LanguageServerId, worktree &Worktree) !Command
    language_server_initialization_options(id &LanguageServerId, worktree &Worktree) !OptionalJson
    language_server_workspace_configuration(id &LanguageServerId, worktree &Worktree) !OptionalJson
    language_server_initialization_options_schema(id &LanguageServerId, worktree &Worktree) ?json2.Any
    language_server_workspace_configuration_schema(id &LanguageServerId, worktree &Worktree) ?json2.Any
    language_server_additional_initialization_options(id &LanguageServerId, target &LanguageServerId, worktree &Worktree) !OptionalJson
    language_server_additional_workspace_configuration(id &LanguageServerId, target &LanguageServerId, worktree &Worktree) !OptionalJson
    context_server_command(id &ContextServerId, project &Project) !Command
    context_server_configuration(id &ContextServerId, project &Project) !OptionalContextConfiguration
    get_dap_binary(adapter_name string, config DebugTaskDefinition, user_path ?string, worktree &Worktree) !DebugAdapterBinary
    dap_request_kind(adapter_name string, config json2.Any) !RequestKind
    dap_config_to_scenario(config DebugConfig) !DebugScenario
    dap_locator_create_scenario(locator_name string, build_task TaskTemplate, label string, adapter string) ?DebugScenario
    run_dap_locator(locator_name string, build_task TaskTemplate) !DebugRequest
}

pub struct DefaultExtension {}
pub fn new_default_extension() DefaultExtension { return DefaultExtension{} }
pub fn (mut extension DefaultExtension) language_server_command(id &LanguageServerId, worktree &Worktree) !Command { return error('`language_server_command` not implemented') }
pub fn (mut extension DefaultExtension) language_server_initialization_options(id &LanguageServerId, worktree &Worktree) !OptionalJson { return OptionalJson{} }
pub fn (mut extension DefaultExtension) language_server_workspace_configuration(id &LanguageServerId, worktree &Worktree) !OptionalJson { return OptionalJson{} }
pub fn (mut extension DefaultExtension) language_server_initialization_options_schema(id &LanguageServerId, worktree &Worktree) ?json2.Any { return none }
pub fn (mut extension DefaultExtension) language_server_workspace_configuration_schema(id &LanguageServerId, worktree &Worktree) ?json2.Any { return none }
pub fn (mut extension DefaultExtension) language_server_additional_initialization_options(id &LanguageServerId, target &LanguageServerId, worktree &Worktree) !OptionalJson { return OptionalJson{} }
pub fn (mut extension DefaultExtension) language_server_additional_workspace_configuration(id &LanguageServerId, target &LanguageServerId, worktree &Worktree) !OptionalJson { return OptionalJson{} }
pub fn (extension &DefaultExtension) label_for_completion(id &LanguageServerId, completion Completion) ?CodeLabel { return none }
pub fn (extension &DefaultExtension) label_for_symbol(id &LanguageServerId, symbol Symbol) ?CodeLabel { return none }
pub fn (extension &DefaultExtension) complete_slash_command_argument(command SlashCommand, args []string) ![]SlashCommandArgumentCompletion { return []SlashCommandArgumentCompletion{} }
pub fn (extension &DefaultExtension) run_slash_command(command SlashCommand, args []string, worktree ?&Worktree) !SlashCommandOutput { return error('`run_slash_command` not implemented') }
pub fn (mut extension DefaultExtension) context_server_command(id &ContextServerId, project &Project) !Command { return error('`context_server_command` not implemented') }
pub fn (mut extension DefaultExtension) context_server_configuration(id &ContextServerId, project &Project) !OptionalContextConfiguration { return OptionalContextConfiguration{} }
pub fn (extension &DefaultExtension) suggest_docs_packages(provider string) ![]string { return []string{} }
pub fn (extension &DefaultExtension) index_docs(provider string, package_name string, database &KeyValueStore) ! { return error('`index_docs` not implemented') }
pub fn (mut extension DefaultExtension) get_dap_binary(adapter_name string, config DebugTaskDefinition, user_path ?string, worktree &Worktree) !DebugAdapterBinary { return error('`get_dap_binary` not implemented') }
pub fn (mut extension DefaultExtension) dap_request_kind(adapter_name string, config json2.Any) !RequestKind { return error('`dap_request_kind` not implemented') }
pub fn (mut extension DefaultExtension) dap_config_to_scenario(config DebugConfig) !DebugScenario { return error('`dap_config_to_scenario` not implemented') }
pub fn (mut extension DefaultExtension) dap_locator_create_scenario(locator_name string, build_task TaskTemplate, label string, adapter string) ?DebugScenario { return none }
pub fn (mut extension DefaultExtension) run_dap_locator(locator_name string, build_task TaskTemplate) !DebugRequest { return error('`run_dap_locator` not implemented') }

// The Rust static mutable Box becomes one owned component registration. Calls
// borrow it exclusively, avoiding aliases to a global mutable extension.
pub struct Component {
pub mut:
    implementation Extension
}
pub fn register_extension(factory fn () Extension) Component { return Component{implementation: factory()} }
pub fn init_extension(factory fn () Extension, wasi bool, host &WitHost) !Component {
    if wasi { init_cwd(host)! }
    return register_extension(factory)
}
pub fn (mut component Component) extension() &Extension { return &component.implementation }

pub fn (mut component Component) language_server_command(language_server_id string, worktree &Worktree) !Command {
    id := new_language_server_id(language_server_id)
    return component.implementation.language_server_command(&id, worktree)
}
fn encode_optional(value OptionalJson) OptionalString {
    if item := value.value { return OptionalString{value: item.json_str()} }
    return OptionalString{}
}
pub fn (mut component Component) language_server_initialization_options(language_server_id string, worktree &Worktree) !OptionalString {
    id := new_language_server_id(language_server_id)
    value := component.implementation.language_server_initialization_options(&id, worktree)!
    return encode_optional(value)
}
pub fn (mut component Component) language_server_workspace_configuration(language_server_id string, worktree &Worktree) !OptionalString {
    id := new_language_server_id(language_server_id)
    value := component.implementation.language_server_workspace_configuration(&id, worktree)!
    return encode_optional(value)
}
pub fn (mut component Component) language_server_initialization_options_schema(language_server_id string, worktree &Worktree) ?string {
    id := new_language_server_id(language_server_id)
    value := component.implementation.language_server_initialization_options_schema(&id, worktree) or { return none }
    return value.json_str()
}
pub fn (mut component Component) language_server_workspace_configuration_schema(language_server_id string, worktree &Worktree) ?string {
    id := new_language_server_id(language_server_id)
    value := component.implementation.language_server_workspace_configuration_schema(&id, worktree) or { return none }
    return value.json_str()
}
pub fn (mut component Component) language_server_additional_initialization_options(language_server_id string, target_id string, worktree &Worktree) !OptionalString {
    id := new_language_server_id(language_server_id)
    target := new_language_server_id(target_id)
    value := component.implementation.language_server_additional_initialization_options(&id, &target, worktree)!
    return encode_optional(value)
}
pub fn (mut component Component) language_server_additional_workspace_configuration(language_server_id string, target_id string, worktree &Worktree) !OptionalString {
    id := new_language_server_id(language_server_id)
    target := new_language_server_id(target_id)
    value := component.implementation.language_server_additional_workspace_configuration(&id, &target, worktree)!
    return encode_optional(value)
}
pub fn (mut component Component) labels_for_completions(language_server_id string, input []Completion) ![]OptionalCodeLabel {
    id := new_language_server_id(language_server_id)
    mut values := input
    mut labels := []OptionalCodeLabel{}
    mut index := 0
    for values.len > 0 {
        value := values.pop_left()
        if label := component.implementation.label_for_completion(&id, value) {
            for labels.len < index { labels << OptionalCodeLabel{} }
            labels << OptionalCodeLabel{value: label}
        }
        index++
    }
    return labels
}
pub fn (mut component Component) labels_for_symbols(language_server_id string, input []Symbol) ![]OptionalCodeLabel {
    id := new_language_server_id(language_server_id)
    mut values := input
    mut labels := []OptionalCodeLabel{}
    mut index := 0
    for values.len > 0 {
        value := values.pop_left()
        if label := component.implementation.label_for_symbol(&id, value) {
            for labels.len < index { labels << OptionalCodeLabel{} }
            labels << OptionalCodeLabel{value: label}
        }
        index++
    }
    return labels
}
pub fn (mut component Component) complete_slash_command_argument(command SlashCommand, args []string) ![]SlashCommandArgumentCompletion { return component.implementation.complete_slash_command_argument(command, args) }
pub fn (mut component Component) run_slash_command(command SlashCommand, args []string, worktree ?&Worktree) !SlashCommandOutput { return component.implementation.run_slash_command(command, args, worktree) }
pub fn (mut component Component) context_server_command(context_server_id string, project &Project) !Command {
    id := new_context_server_id(context_server_id)
    return component.implementation.context_server_command(&id, project)
}
pub fn (mut component Component) context_server_configuration(context_server_id string, project &Project) !OptionalContextConfiguration {
    id := new_context_server_id(context_server_id)
    return component.implementation.context_server_configuration(&id, project)
}
pub fn (mut component Component) suggest_docs_packages(provider string) ![]string { return component.implementation.suggest_docs_packages(provider) }
pub fn (mut component Component) index_docs(provider string, package_name string, database &KeyValueStore) ! { return component.implementation.index_docs(provider, package_name, database) }
pub fn (mut component Component) get_dap_binary(adapter_name string, config DebugTaskDefinition, user_path ?string, worktree &Worktree) !DebugAdapterBinary { return component.implementation.get_dap_binary(adapter_name, config, user_path, worktree) }
pub fn (mut component Component) dap_request_kind(adapter_name string, config string) !RequestKind {
    value := json2.decode[json2.Any](config) or { return error('Failed to parse config: ${err.msg()}') }
    return component.implementation.dap_request_kind(adapter_name, value)
}
pub fn (mut component Component) dap_config_to_scenario(config DebugConfig) !DebugScenario { return component.implementation.dap_config_to_scenario(config) }
pub fn (mut component Component) dap_locator_create_scenario(locator_name string, build_task TaskTemplate, label string, adapter string) ?DebugScenario { return component.implementation.dap_locator_create_scenario(locator_name, build_task, label, adapter) }
pub fn (mut component Component) run_dap_locator(locator_name string, build_task TaskTemplate) !DebugRequest { return component.implementation.run_dap_locator(locator_name, build_task) }
