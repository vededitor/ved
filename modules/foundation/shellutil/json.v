// SPDX-License-Identifier: GPL-3.0-or-later
module shellutil

import json2

pub fn (shell &Shell) to_json() string {
	return match shell.kind {
		.system { '"system"' }
		.program { '{"program":' + json2.encode(shell.program_name) + '}' }
		.with_arguments {
			mut encoded_args := []string{}
			for arg in &shell.arguments { encoded_args << json2.encode(*arg) }
			title := if value := shell.title_override { json2.encode(value) } else { 'null' }
			'{"with_arguments":{"program":' + json2.encode(shell.program_name) + ',"args":[' + encoded_args.join(',') + '],"title_override":' + title + '}}'
		}
	}
}

pub fn shell_from_json(source &string) !Shell {
	// Lex strings before decoding ignored values; retain original member spans
	// for duplicate-field checks.
	root := json_root_span(source)!
	_ = json2.decode[json2.Any](*source, strict: true)!
	if (*source)[root.start] == `"` {
		if json2.decode[string](*source, strict: true)! == 'system' { return Shell{} }
		return error('unknown shell unit variant')
	}
	members := json_members(source, root)!
	if members.len != 1 { return error('expected one shell variant') }
	value := &(*source)[members[0].value.start..members[0].value.end]
	match members[0].name {
		'system' {
			if *value != 'null' { return error('system payload must be null') }
			return Shell{}
		}
		'program' { return program_shell(json2.decode[string](*value, strict: true)!) }
		'with_arguments' {
			known := ['program', 'args', 'title_override']
			normalized := json_struct_text(value, &known)!
			fields := json_members(&normalized, json_root_span(&normalized)!)!
			reject_known_duplicates(&fields, &known)!
			mut program := ''
			mut args := []string{}
			mut title := ?string(none)
			mut program_seen := false
			mut args_seen := false
			for field in &fields {
				raw := &normalized[field.value.start..field.value.end]
				match field.name {
					'program' {
						program = json2.decode[string](*raw, strict: true)!
						program_seen = true
					}
					'args' {
						if *raw == 'null' { return error('shell arguments cannot be null') }
						args = json2.decode[[]string](*raw, strict: true)!
						args_seen = true
					}
					'title_override' {
						if *raw != 'null' { title = json2.decode[string](*raw, strict: true)! }
					}
					else {}
				}
			}
			if !program_seen || !args_seen { return error('missing program or args') }
			return shell_with_arguments(program, args, title)
		}
		else { return error('unknown shell variant') }
	}
}

pub fn (kind ShellKind) serde_name() string {
	return match kind {
		.posix { 'Posix' }
		.csh { 'Csh' }
		.tcsh { 'Tcsh' }
		.rc { 'Rc' }
		.fish { 'Fish' }
		.powershell { 'PowerShell' }
		.pwsh { 'Pwsh' }
		.nushell { 'Nushell' }
		.cmd { 'Cmd' }
		.xonsh { 'Xonsh' }
		.elvish { 'Elvish' }
	}
}

pub fn (kind ShellKind) to_json() string { return json2.encode(kind.serde_name()) }

pub fn shell_kind_from_json(source &string) !ShellKind {
	root := json_root_span(source)!
	mut name := ''
	if (*source)[root.start] == `"` {
		name = json2.decode[string](*source, strict: true)!
	} else {
		members := json_members(source, root)!
		if members.len != 1 { return error('expected one shell kind') }
		if (*source)[members[0].value.start..members[0].value.end] != 'null' {
			return error('shell kind payload must be null')
		}
		name = members[0].name.clone()
	}
	return match name {
		'Posix' { .posix }
		'Csh' { .csh }
		'Tcsh' { .tcsh }
		'Rc' { .rc }
		'Fish' { .fish }
		'PowerShell' { .powershell }
		'Pwsh' { .pwsh }
		'Nushell' { .nushell }
		'Cmd' { .cmd }
		'Xonsh' { .xonsh }
		'Elvish' { .elvish }
		else { return error('unknown shell kind') }
	}
}

// Exact externally tagged schema for the source's derived Shell JsonSchema.
pub fn shell_json_schema() string {
	return '{"oneOf":[{"type":"string","enum":["system"]},{"type":"object","required":["program"],"properties":{"program":{"type":"string"}},"additionalProperties":false},{"type":"object","required":["with_arguments"],"properties":{"with_arguments":{"type":"object","required":["program","args"],"properties":{"program":{"type":"string"},"args":{"type":"array","items":{"type":"string"}},"title_override":{"type":["string","null"]}}}},"additionalProperties":false}]}'
}
