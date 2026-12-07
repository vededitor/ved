module terminalsettings

import json2
import math

fn json_object(source &string) !map[string]json2.Any {
	return json2.decode[map[string]json2.Any](*source, strict: true)!
}

fn field_json(fields &map[string]json2.Any, name string) ?string {
	value := (*fields)[name] or { return none }
	if value is json2.Null { return none }
	return json2.encode(value)
}

fn decode_value[T](source &string) !T { return json2.decode[T](*source, strict: true)! }

fn quoted(source &string) string { return json2.encode(*source) }

fn two_decimal(value f32) string {
	if math.is_nan(value) || math.is_inf(value, 0) { return 'null' }
	return (f32(math.round(f64(value * 100))) / 100).str()
}

pub fn shell_from_json(source &string) !Shell {
	if source.starts_with('"') {
		kind := decode_value[string](source)!
		if kind != 'system' { return error('unknown shell variant: ${kind}') }
		return Shell{}
	}
	fields := json_object(source)!
	if fields.len != 1 { return error('expected one shell variant') }
	if raw := field_json(&fields, 'program') {
		return Shell{ kind: .program, program: decode_value[string](&raw)! }
	}
	if raw := field_json(&fields, 'with_arguments') {
		args_fields := json_object(&raw)!
		program := field_json(&args_fields, 'program') or { return error('missing program') }
		args := field_json(&args_fields, 'args') or { return error('missing args') }
		mut shell := Shell{ kind: .with_arguments, program: decode_value[string](&program)!, args: decode_value[[]string](&args)! }
		if title := field_json(&args_fields, 'title_override') {
			shell.title_override = decode_value[string](&title)!
		}
		return shell
	}
	return error('unknown shell variant')
}

pub fn (shell &Shell) to_json() string {
	return match shell.kind {
		.system { '"system"' }
		.program { '{"program":' + quoted(&shell.program) + '}' }
		.with_arguments {
			title := if text := shell.title_override { quoted(&text) } else { 'null' }
			'{"with_arguments":{"program":' + quoted(&shell.program) + ',"args":' + json2.encode(shell.args) + ',"title_override":' + title + '}}'
		}
	}
}

pub fn working_directory_from_json(source &string) !WorkingDirectory {
	if source.starts_with('"') {
		value := decode_value[string](source)!
		kind := match value {
			'current_file_directory' { WorkingDirectoryKind.current_file_directory }
			'current_project_directory' { WorkingDirectoryKind.current_project_directory }
			'first_project_directory' { WorkingDirectoryKind.first_project_directory }
			'always_home' { WorkingDirectoryKind.always_home }
			else { return error('unknown working-directory variant') }
		}
		return WorkingDirectory{ kind: kind }
	}
	fields := json_object(source)!
	if fields.len != 1 { return error('expected one working-directory variant') }
	raw := field_json(&fields, 'always') or { return error('unknown working-directory variant') }
	inner := json_object(&raw)!
	directory := field_json(&inner, 'directory') or { return error('missing directory') }
	return WorkingDirectory{ kind: .always, directory: decode_value[string](&directory)! }
}

pub fn (directory &WorkingDirectory) to_json() string {
	if directory.kind == .always {
		return '{"always":{"directory":' + quoted(&directory.directory) + '}}'
	}
	return json2.encode(directory.kind.str())
}

pub fn line_height_from_json(source &string) !TerminalLineHeight {
	if source.starts_with('"') {
		value := decode_value[string](source)!
		return match value {
			'comfortable' { TerminalLineHeight{} }
			'standard' { TerminalLineHeight{ kind: .standard } }
			else { return error('unknown terminal line height') }
		}
	}
	fields := json_object(source)!
	if fields.len != 1 { return error('expected one line-height variant') }
	raw := field_json(&fields, 'custom') or { return error('missing custom line height') }
	return TerminalLineHeight{ kind: .custom, custom: decode_value[f32](&raw)! }
}

pub fn (height &TerminalLineHeight) to_json() string {
	if height.kind == .custom { return '{"custom":' + two_decimal(height.custom) + '}' }
	return json2.encode(height.kind.str())
}

pub fn venv_from_json(source &string) !VenvSettings {
	if source.starts_with('"') {
		if decode_value[string](source)! != 'off' { return error('unknown venv variant') }
		return VenvSettings{}
	}
	fields := json_object(source)!
	if fields.len != 1 { return error('expected one venv variant') }
	raw := field_json(&fields, 'on') or { return error('missing on') }
	options := json_object(&raw)!
	mut result := VenvSettings{ enabled: true }
	if value := field_json(&options, 'activate_script') {
		result.activate_script = decode_value[ActivateScript](&value)!
	}
	if value := field_json(&options, 'venv_name') {
		result.venv_name = decode_value[string](&value)!
		result.has_venv_name = true
	}
	if value := field_json(&options, 'directories') {
		result.directories = decode_value[[]string](&value)!
		result.has_directories = true
	}
	if value := field_json(&options, 'conda_manager') {
		result.conda_manager = decode_value[CondaManager](&value)!
	}
	return result
}

pub fn (settings &VenvSettings) to_json() string {
	if !settings.enabled { return '"off"' }
	activate := if value := settings.activate_script { json2.encode(value) } else { 'null' }
	name := if settings.has_venv_name { quoted(&settings.venv_name) } else { 'null' }
	directories := if settings.has_directories {
		json2.encode(settings.directories)
	} else {
		'null'
	}
	conda := if value := settings.conda_manager { json2.encode(value) } else { 'null' }
	return '{"on":{"activate_script":' + activate + ',"venv_name":' + name + ',"directories":' + directories + ',"conda_manager":' + conda + '}}'
}

pub fn regexes_from_json(source &string) !PathHyperlinkRegexes {
	values := decode_value[[]json2.Any](source)!
	mut entries := []PathHyperlinkRegex{}
	for value in values {
		if value is string {
			entries << single_line(value.clone())
		} else if value is []json2.Any {
			mut lines := []string{}
			for line in value {
				if line is string {
					lines << line.clone()
				} else {
					return error('expected string in multiline regex')
				}
			}
			entries << multi_line(lines)
		} else {
			return error('expected regex string or string array')
		}
	}
	return PathHyperlinkRegexes{ entries: entries }
}

pub fn (regexes &PathHyperlinkRegexes) to_json() string {
	mut entries := []string{}
	for entry in regexes.entries {
		entries << if entry.kind == .single_line {
			quoted(&entry.text)
		} else {
			json2.encode(entry.lines)
		}
	}
	return '[' + entries.join(',') + ']'
}
