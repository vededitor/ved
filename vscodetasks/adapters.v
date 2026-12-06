module vscodetasks

import json2

pub struct EnvVariableReplacer {
pub:
	variables map[string]string
}

pub fn default_replacer() EnvVariableReplacer {
	return EnvVariableReplacer{variables: {'workspaceFolder': 'ZED_WORKTREE_ROOT', 'file': 'ZED_FILE', 'lineNumber': 'ZED_ROW', 'selectedText': 'ZED_SELECTED_TEXT'}}
}

fn variable_character(value u8) bool { return value.is_alnum() || value == `_` }

// Typed local implementation of the imported task::EnvVariableReplacer. Shell
// variable names, braced defaults, unknown variables and env: are preserved.
pub fn (replacer &EnvVariableReplacer) replace(input &string) string {
	mut output := []u8{cap: input.len}
	mut index := 0
	for index < input.len {
		if (*input)[index] != `$` { output << (*input)[index]; index++; continue }
		start := index
		index++
		braced := index < input.len && (*input)[index] == `{`
		if braced { index++ }
		name_start := index
		if braced {
			for index < input.len && (*input)[index] != `}` { index++ }
			if index == input.len { output << (*input)[start..].bytes(); break }
		} else {
			for index < input.len && variable_character((*input)[index]) { index++ }
		}
		name := (*input)[name_start..index]
		if braced { index++ }
		colon := name.index(':') or { name.len }
		key := name[..colon]
		default_value := name[colon..]
		if key == 'env' && default_value.len > 0 {
			variable := default_value[1..]
			output << ('\${' + variable + '}').bytes()
		} else if replacement := replacer.variables[key] {
			output << ('\${' + replacement + default_value + '}').bytes()
		} else {
			output << (*input)[start..index].bytes()
		}
	}
	return output.bytestr()
}

struct OptionalString {
	value ?string
}

struct OptionalOptions {
	value ?TaskOptions
}

fn optional_string(fields &map[string]json2.Any, name string) !OptionalString {
	if raw := fields[name] {
		if raw is string { return OptionalString{value: raw.clone()} }
		if raw is json2.Null { return OptionalString{} }
		return error('field `${name}` must be a string or null')
	}
	return OptionalString{}
}

fn required_string(fields &map[string]json2.Any, name string) !string {
	if raw := fields[name] {
		if raw is string { return raw.clone() }
		return error('field `${name}` must be a string')
	}
	return error('missing field `${name}`')
}

fn strings_field(fields &map[string]json2.Any, name string) ![]string {
	mut result := []string{}
	if raw := fields[name] {
		if raw is []json2.Any {
			for entry in raw {
				if entry is string { result << entry.clone() } else { return error('`${name}` entries must be strings') }
			}
		} else { return error('field `${name}` must be an array') }
	}
	return result
}

fn parse_command(fields &map[string]json2.Any) !Command {
	kind := required_string(fields, 'type')!
	return match kind {
		'npm' { Command{kind: .npm, text: required_string(fields, 'script')!, path: optional_string(fields, 'path')!.value} }
		'shell' { Command{kind: .shell, text: required_string(fields, 'command')!, args: strings_field(fields, 'args')!} }
		'gulp' { Command{kind: .gulp, text: required_string(fields, 'task')!} }
		else { return error('unknown task type `${kind}`') }
	}
}

fn parse_options(fields &map[string]json2.Any) !OptionalOptions {
	if raw := fields['options'] {
		if raw is json2.Null { return OptionalOptions{} }
		if raw is map[string]json2.Any {
			mut env := map[string]string{}
			if values := raw['env'] {
				if values is map[string]json2.Any {
					for name, value in values {
						if value is string { env[name] = value.clone() } else { return error('environment values must be strings') }
					}
				} else { return error('env must be an object') }
			}
			return OptionalOptions{value: TaskOptions{cwd: optional_string(&raw, 'cwd')!.value, env: env}}
		}
		return error('options must be an object or null')
	}
	return OptionalOptions{}
}

// The serde flatten Option<Command> adapter intentionally retains malformed or
// unknown command fields as other attributes; later conversion reports missing type.
pub fn deserialize(value &json2.Any) !VsCodeTaskDefinition {
	if value !is map[string]json2.Any { return error('task must be an object') }
	mut command := ?Command(none)
	mut command_found := false
	mut command_kind := CommandKind.npm
	if parsed := parse_command(value) { command_found = true; command_kind = parsed.kind; command = parsed }
	provided_label := optional_string(value, 'label')!.value
	label := if supplied := provided_label { supplied.clone() } else { generate_label(&command) }
	mut attributes := map[string]JsonValue{}
	for name, raw in value {
		if name in ['label', 'options'] { continue }
		mut consumed := false
		if command_found {
			consumed = name == 'type' || match command_kind {
				.npm { name in ['script', 'path'] }
				.shell { name in ['command', 'args'] }
				.gulp { name == 'task' }
			}
		}
		if !consumed { attributes[name] = JsonValue{serialized: json2.encode(raw)} }
	}
	return VsCodeTaskDefinition{label: label, command: command, other_attributes: attributes, options: parse_options(value)!.value}
}

pub fn decode(input &string) !VsCodeTaskFile {
	value := json2.parse(*input, json5: true)!
	if value !is map[string]json2.Any { return error('task file must be an object') }
	raw_tasks := value['tasks'] or { return error('missing field `tasks`') }
	if raw_tasks !is []json2.Any { return error('tasks must be an array') }
	mut tasks := []VsCodeTaskDefinition{}
	for raw in raw_tasks { tasks << deserialize(&raw)! }
	return VsCodeTaskFile{tasks: tasks}
}

pub fn decode_templates(input &string) !TaskConversion {
	return try_from(decode(input)!)
}
