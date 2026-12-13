// SPDX-License-Identifier: GPL-3.0-or-later
module vlang

pub const vls_name = 'vls'
pub const v_name = 'v'

pub struct SettingsValue implements IClone {
pub:
	json string = 'null'
}

pub struct LanguageServerBinary {
pub:
	path      string
	env       map[string]string
	arguments []string
}

// Host is the editor-side boundary the VLS adapter needs. A real editor
// supplies PATH lookup, the pushed language-server settings and a logger;
// tests supply deterministic fakes.
pub interface Host {
mut:
	which(program &string) ?string
	language_server_settings(name &string) ?SettingsValue
	log_error(message &string)
}

pub struct VlsAdapter {}

pub fn new_vls_adapter() VlsAdapter {
	return VlsAdapter{}
}

pub fn (adapter &VlsAdapter) name() string {
	return vls_name
}

// language_server_command resolves `vls` from PATH and hands it the V compiler
// the editor found, so go-to-definition and rename work even when `v` is not on
// the server's PATH. Mirrors zed-vlang's `VLS_V_COMMAND` environment.
pub fn (adapter &VlsAdapter) language_server_command(mut host Host) !LanguageServerBinary {
	path := host.which(&vls_name) or {
		message := 'no `vls` on PATH. Install VLS with the V toolchain (`v ls --install`).'
		host.log_error(&message)
		return error(message)
	}
	mut env := map[string]string{}
	if v_executable := host.which(&v_name) {
		env['VLS_V_COMMAND'] = v_executable
	}
	return LanguageServerBinary{ path: path, env: env }
}

// workspace_configuration forwards `language_servers.vls.settings` verbatim;
// VLS reads configuration by push, not by pull.
pub fn (adapter &VlsAdapter) workspace_configuration(mut host Host) !SettingsValue {
	name := adapter.name()
	return host.language_server_settings(&name) or { SettingsValue{} }
}

pub struct ContextServerCommand {
pub:
	command string
	args    []string
}

// context_server_command offers VLS's LSP-grade MCP server and the compiler's
// own `v mcp serve`, the two context servers zed-vlang and vscode-vlang expose.
pub fn context_server_command(id &string) !ContextServerCommand {
	if *id == 'v' {
		return ContextServerCommand{ command: v_name, args: ['mcp', 'serve', '--read-only'] }
	}
	if *id == vls_name {
		return ContextServerCommand{ command: vls_name, args: ['--mcp'] }
	}
	return error('unknown V context server `${*id}`')
}

// CompletionKind carries the LSP kinds VLS reports.
pub enum CompletionKind {
	text
	method
	function
	constructor
	field
	variable
	class
	interface
	module
	property
	unit
	value
	enum_value
	enum_type
	keyword
	snippet
	color
	file
	reference
	folder
	enum_member
	constant
	struct
	event
	operator
	type_parameter
}

pub struct Completion {
pub:
	label  string
	detail ?string
	kind   ?CompletionKind
}

pub struct CodeLabelSpan {
pub:
	text      string
	highlight ?string
}

pub struct CodeLabel {
pub:
	code         string
	spans        []CodeLabelSpan
	filter_start int
	filter_end   int
}

// completion_highlight tints entries by kind using only capture names Zed
// themes define, so nothing silently falls back to unstyled.
pub fn completion_highlight(kind CompletionKind) string {
	return match kind {
		.function, .method { 'function' }
		.struct, .interface, .enum_type, .type_parameter, .class { 'type' }
		.constructor { 'constructor' }
		.field, .property { 'property' }
		.enum_member, .constant { 'constant' }
		.variable { 'variable' }
		.keyword { 'keyword' }
		.snippet { 'text.literal' }
		else { 'identifier' }
	}
}

// completion_detail drops a detail that only restates the label, so VLS rows
// like `count int` do not show the type twice.
pub fn completion_detail(label &string, detail ?string) ?string {
	text := detail or { return none }
	trimmed := text.trim_space()
	if trimmed.len == 0 || label.contains(trimmed) {
		return none
	}
	return trimmed
}

// completion_label builds the displayed label and keeps the filter range on
// the identifier alone, so typing never matches an appended signature.
pub fn completion_label(completion Completion) CodeLabel {
	label := completion.label.clone()
	length := label.len
	mut spans := [
		CodeLabelSpan{
			text:      label.clone()
			highlight: completion_highlight(completion.kind or { CompletionKind.text })
		},
	]
	if detail := completion_detail(&label, completion.detail) {
		spans << CodeLabelSpan{
			text:      ' ${detail}'
			highlight: 'type'
		}
	}
	return CodeLabel{ code: label, spans: spans, filter_start: 0, filter_end: length }
}
