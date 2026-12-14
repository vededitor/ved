// SPDX-License-Identifier: GPL-3.0-or-later
module vtslsadapter

import sync.arc
import os
import json2
import encoding.utf8

pub const action_always = 'Always'
pub const action_never = 'Never'
pub const update_imports_message_pattern = 'Update imports for'
pub const server_name = 'vtsls'
pub const package_name = '@vtsls/language-server'
pub const server_path = 'node_modules/@vtsls/language-server/bin/vtsls.js'
pub const typescript_tsdk_path = 'node_modules/typescript/lib'
pub const typescript_yarn_tsdk_path = '.yarn/sdks/typescript/lib'

pub struct Version {
pub:
	value string
}

pub struct LanguageServerBinary {
pub:
	path      string
	arguments []string
	env       ?map[string]string
}

pub struct NodeRuntime {
pub:
	latest_version fn (&string) !Version                         = missing_latest
	install_latest fn (&string, &[]string) !                     = missing_install
	binary_path    fn () !string                                 = missing_binary
	should_install fn (&string, &string, &string, &Version) bool = missing_should_install
}

fn missing_latest(_ &string) !Version {
	return error('NodeRuntime.npm_package_latest_version adapter unavailable')
}

fn missing_install(_ &string, _ &[]string) ! {
	return error('NodeRuntime.npm_install_latest_packages adapter unavailable')
}

fn missing_binary() !string { return error('NodeRuntime.binary_path adapter unavailable') }

fn missing_should_install(_ &string, _ &string, _ &string, _ &Version) bool {
	panic('NodeRuntime.should_install_npm_package adapter unavailable')
}

pub struct FileSystem {
pub:
	is_dir          fn (&string) bool = native_is_dir
	is_file         fn (&string) bool = native_is_file
	exists          fn (&string) bool = native_exists
	update_settings fn (json2.Any) !  = missing_update_settings
}

fn native_is_dir(path &string) bool { return os.is_dir(*path) }

fn native_is_file(path &string) bool { return os.is_file(*path) }

fn native_exists(path &string) bool { return os.exists(*path) }

fn missing_update_settings(_ json2.Any) ! {
	return error('update_settings_file adapter unavailable')
}

pub struct Delegate {
pub:
	root             string
	environment      map[string]string
	installed_binary ?string
	override_options ?json2.Any
}

pub struct VtslsLspAdapter {
pub:
	node arc.Arc[NodeRuntime]
	fs   arc.Arc[FileSystem]
}

pub fn new_adapter(node arc.Arc[NodeRuntime], fs arc.Arc[FileSystem]) VtslsLspAdapter {
	return VtslsLspAdapter{ node: node, fs: fs }
}

pub fn typescript_server_binary_arguments(path &string) []string {
	return [path.clone(), '--stdio']
}

pub fn (adapter &VtslsLspAdapter) tsdk_path(delegate &Delegate) ?string {
	yarn := os.join_path(delegate.root, typescript_yarn_tsdk_path)
	path := if adapter.fs.get().is_dir(&yarn) {
		typescript_yarn_tsdk_path
	} else {
		typescript_tsdk_path
	}
	// vtsls doesn't support TypeScript 7+, which no longer ships `tsserver.js`.
	candidate := os.join_path(delegate.root, path, 'tsserver.js')
	if adapter.fs.get().is_file(&candidate) { return path.to_owned() }
	return none
}

pub fn enhance_diagnostic_message(message &string) ?string {
	first := replace_quoted_segments(message, false)
	return replace_quoted_segments(&first, true)
}

// Equivalent to the two source regex replacements, including Unicode spaces,
// empty single-word captures and failed-match scanning at the closing quote.
fn replace_quoted_segments(message &string, multi bool) string {
	text := *message
	mut pieces := []string{}
	mut emitted := 0
	mut index := 0
	for index < text.len {
		if text[index] != `'` {
			index++
			continue
		}
		mut end := index + 1
		for end < text.len && text[end] != `'` { end++ }
		if end == text.len { break }
		middle := text[index + 1..end]
		runes := middle.runes()
		mut has_space := false
		mut space_after_first := false
		for i, r in runes {
			if utf8.is_space(r) {
				has_space = true
				if i > 0 { space_after_first = true }
			}
		}
		matches := if multi { space_after_first } else { !has_space }
		if matches {
			pieces << text[emitted..index].clone()
			pieces << if multi { '\n```typescript\n${middle}\n```\n' } else { '`${middle}`' }
			emitted = end + 1
			index = end + 1
		} else {
			index++
		}
	}
	pieces << text[emitted..].clone()
	return pieces.join('')
}

pub fn (adapter &VtslsLspAdapter) fetch_latest_server_version() !Version {
	return adapter.node.get().latest_version(&package_name)!
}

pub fn (adapter &VtslsLspAdapter) check_if_user_installed(delegate &Delegate) ?LanguageServerBinary {
	path := delegate.installed_binary or { return none }
	return LanguageServerBinary{ path: path.clone(), arguments: typescript_server_binary_arguments(&path), env: delegate.environment.clone() }
}

pub struct InstallTask {
	node          arc.Arc[NodeRuntime]
	container_dir string
}

pub fn (adapter &VtslsLspAdapter) fetch_server_binary(_ Version, container_dir string) InstallTask {
	return InstallTask{ node: adapter.node.clone(), container_dir: container_dir }
}

pub fn (task InstallTask) run() !LanguageServerBinary {
	path := os.join_path(task.container_dir, server_path)
	packages := [package_name]
	task.node.get().install_latest(&task.container_dir, &packages)!
	return LanguageServerBinary{ path: task.node.get().binary_path()!, arguments: typescript_server_binary_arguments(&path) }
}

pub struct VersionCheckTask {
	node          arc.Arc[NodeRuntime]
	version       Version
	container_dir string
}

pub fn (adapter &VtslsLspAdapter) check_if_version_installed(version &Version, container_dir &string) VersionCheckTask {
	return VersionCheckTask{ node: adapter.node.clone(), version: Version{ value: version.value.clone() }, container_dir: container_dir.clone() }
}

pub fn (task VersionCheckTask) run() ?LanguageServerBinary {
	path := os.join_path(task.container_dir, server_path)
	if task.node.get().should_install(&package_name, &path, &task.container_dir, &task.version) {
		return none
	}
	binary := task.node.get().binary_path() or { return none }
	return LanguageServerBinary{ path: binary, arguments: typescript_server_binary_arguments(&path) }
}

pub fn (adapter &VtslsLspAdapter) cached_server_binary(container_dir string) ?LanguageServerBinary {
	return get_cached_ts_server_binary(container_dir, &adapter.node, &adapter.fs)
}

pub fn get_cached_ts_server_binary(container_dir string, node &arc.Arc[NodeRuntime], fs &arc.Arc[FileSystem]) ?LanguageServerBinary {
	path := os.join_path(container_dir, server_path)
	if !fs.get().exists(&path) { return none }
	binary := node.get().binary_path() or { return none }
	return LanguageServerBinary{ path: binary, arguments: typescript_server_binary_arguments(&path) }
}

pub fn (_ &VtslsLspAdapter) name() string { return server_name }

pub fn (_ &VtslsLspAdapter) code_action_kinds() ?[]string {
	return ['quickfix', 'refactor', 'refactor.extract', 'source']
}

pub enum CompletionKind {
	other
	class
	interface_
	enum_
	constructor
	constant
	function
	method
	property
	field
	variable
}

pub struct CompletionItem {
pub:
	label       string
	kind        ?CompletionKind
	description ?string
	detail      ?string
	filter_text ?string
}

pub struct Grammar {
pub:
	highlights map[string]u32
}

// Rust's (Range<usize>, HighlightId) is non-Copy even though its fields are scalar.
pub struct Highlight implements Owned, IClone {
pub:
	start int
	end   int
	id    u32
}

pub struct CodeLabel {
pub:
	text         string
	label_length int
	filter_text  ?string
	highlights   []Highlight
}

pub fn (_ &VtslsLspAdapter) label_for_completion(item &CompletionItem, grammar ?Grammar) ?CodeLabel {
	g := grammar or { return none }
	kind := item.kind or { return none }
	category := match kind {
		.class, .interface_, .enum_, .constructor { 'type' }
		.constant { 'constant' }
		.function, .method { 'function' }
		.property, .field { 'property' }
		.variable { 'variable' }
		.other { return none }
	}
	highlight := g.highlights[category] or { return none }
	text := if description := item.description {
		'${item.label} ${description}'
	} else if detail := item.detail {
		'${item.label} ${detail}'
	} else {
		item.label.clone()
	}
	return CodeLabel{ text: text, label_length: item.label.len, filter_text: item.filter_text, highlights: [Highlight{ start: 0, end: item.label.len, id: highlight }] }
}

pub struct ConfigurationTask {
	adapter  arc.Arc[VtslsLspAdapter]
	delegate Delegate
}

pub fn workspace_configuration(adapter arc.Arc[VtslsLspAdapter], delegate Delegate) ConfigurationTask {
	return ConfigurationTask{ adapter: adapter, delegate: delegate }
}

pub fn (task ConfigurationTask) run() !json2.Any {
	tsdk := task.adapter.get().tsdk_path(&task.delegate)
	path_json := if value := tsdk { json2.encode(value) } else { 'null' }
	common := '{"tsdk":${path_json},"suggest":{"completeFunctionCalls":true},"inlayHints":{"parameterNames":{"enabled":"all","suppressWhenArgumentMatchesName":false},"parameterTypes":{"enabled":true},"variableTypes":{"enabled":true,"suppressWhenTypeMatchesName":false},"propertyDeclarationTypes":{"enabled":true},"functionLikeReturnTypes":{"enabled":true},"enumMemberValues":{"enabled":true}},"implementationsCodeLens":{"enabled":true,"showOnAllClassMethods":true,"showOnInterfaceMethods":true},"referencesCodeLens":{"enabled":true,"showOnAllFunctions":true},"tsserver":{"maxTsServerMemory":8192}}'
	defaults := json2.decode[json2.Any]('{"typescript":${common},"javascript":${common},"vtsls":{"experimental":{"completion":{"enableServerSideFuzzyMatch":true,"entriesLimit":5000}},"autoUseWorkspaceTsdk":true}}')!
	if options := task.delegate.override_options { return merge_json(&defaults, &options) }
	return defaults
}

pub fn (adapter &VtslsLspAdapter) diagnostic_message_to_markdown(message &string) ?string {
	return enhance_diagnostic_message(message)
}

pub fn (_ &VtslsLspAdapter) language_ids() map[string]string {
	return {
		'TypeScript': 'typescript'
		'JavaScript': 'javascript'
		'TSX':        'typescriptreact'
	}
}

pub struct PromptResponseContext {
pub:
	selected_title string
	message        string
}

pub struct SettingsUpdate {
	fs       arc.Arc[FileSystem]
	settings json2.Any
}

pub fn (adapter &VtslsLspAdapter) process_prompt_response(context &PromptResponseContext) ?SettingsUpdate {
	title := &context.selected_title
	if *title != action_always && *title != action_never { return none }
	if !context.message.contains(update_imports_message_pattern) { return none }
	value := if *title == action_always { 'always' } else { 'never' }
	settings := json2.decode[json2.Any]('{"typescript":{"updateImportsOnFileMove":{"enabled":"${value}"}},"javascript":{"updateImportsOnFileMove":{"enabled":"${value}"}}}') or { panic(err) }
	return SettingsUpdate{ fs: adapter.fs.clone(), settings: settings }
}

pub fn (update &SettingsUpdate) merge_settings(existing &json2.Any) json2.Any {
	return merge_json(existing, &update.settings)
}

pub fn (update SettingsUpdate) run(existing json2.Any) ! {
	merged := merge_json(&existing, &update.settings)
	// The host updates project.lsp["vtsls"].settings atomically in the settings file.
	update.fs.get().update_settings(merged)!
}

pub fn clone_json(value &json2.Any) json2.Any {
	match value {
		map[string]json2.Any {
			mut out := map[string]json2.Any{}
			for key, v in value { out[key.clone()] = clone_json(&v) }
			return out
		}
		[]json2.Any {
			mut out := []json2.Any{}
			for v in value { out << clone_json(&v) }
			return out
		}
		string { return value.clone() }
		else { return *value }
	}
}

pub fn merge_json(base &json2.Any, override &json2.Any) json2.Any {
	if base is map[string]json2.Any && override is map[string]json2.Any {
		mut result := map[string]json2.Any{}
		for key, value in base { result[key.clone()] = clone_json(&value) }
		for key, value in override {
			old := result[key] or { json2.Any(json2.Null{}) }
			result[key.clone()] = merge_json(&old, &value)
		}
		return result
	}
	return clone_json(override)
}
