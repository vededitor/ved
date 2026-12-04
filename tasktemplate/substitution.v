// SPDX-License-Identifier: GPL-3.0-or-later
module tasktemplate

import encoding.utf8

// VariableToken borrows its positions from a source string. Strings are copied
// only when a resulting variable name or substitution is retained.
struct VariableToken {
	start               int
	end                 int
	name_start          int
	name_end            int
	shell_default_start int = -1
	escaped_dollar      bool
}

fn variable_tokens(template &string) []VariableToken {
	mut result := []VariableToken{}
	mut i := 0
	for i < template.len {
		if (*template)[i] != `$` || i + 1 == template.len {
			i++
			continue
		}
		start := i
		i++
		if (*template)[i] == `$` {
			result << VariableToken{ start: start, end: i + 1, escaped_dollar: true }
			i++
		} else if (*template)[i] == `{` {
			i++
			name_start := i
			for i < template.len && (*template)[i] != `}` { i++ }
			if i == template.len {
				// An unclosed brace is literal; later dollar signs still expand.
				i = name_start
				continue
			}
			raw := (*template)[name_start..i]
			split := raw.index(':-') or { -1 }
			// shellexpand handles :- defaults before invoking the callback.
			name_end := if split > 0 { name_start + split } else { i }
			default_start := if split > 0 { name_start + split + 2 } else { -1 }
			result << VariableToken{
				start:               start
				end:                 i + 1
				name_start:          name_start
				name_end:            name_end
				shell_default_start: default_start
			}
			i++
		} else {
			name_start := i
			for i < template.len {
				character := utf8.get_rune(*template, i)
				if character != `_` && !is_rust_alphanumeric(character) {
					break
				}
				i += character.str().len
			}
			if i > name_start {
				result << VariableToken{ start: start, end: i, name_start: name_start, name_end: i }
			}
		}
	}
	return result
}

// substitute_variables_in_str resolves task variables and leaves ordinary shell
// environment references untouched for the eventual terminal shell.
pub fn substitute_variables_in_str(template_str &string, context &TaskContext) ?string {
	mut substituted := map[string]bool{}
	return substitute_all_template_variables_in_str(template_str, &context.task_variables,
		&context.task_variables, mut substituted)
}

fn substitute_all_template_variables_in_str(template_str &string,
	task_variables &map[string]string, variable_names &map[string]string,
	mut substituted_variables map[string]bool) ?string {
	mut output := ''.to_owned()
	mut cursor := 0
	for token in variable_tokens(template_str) {
		output += (*template_str)[cursor..token.start]
		if token.escaped_dollar {
			output += '$'
			cursor = token.end
			continue
		}
		variable := (*template_str)[token.name_start..token.name_end]
		// Colons denote defaults. Preserve them ourselves so the expansion
		// adapter cannot substitute a non-Zed variable's default prematurely.
		colon := variable.index(':') or { variable.len }
		name := variable[..colon]
		default_value := if colon < variable.len { variable[colon..] } else { '' }
		if name in task_variables {
			if name in variable_names { substituted_variables[name.clone()] = true }
			// A task-variable hit uses its actual value and ignores its default.
			output += (*task_variables)[name]
		} else if name.starts_with(zed_variable_name_prefix) {
			// Unknown Zed variable: use its default when one is present.
			if default_value.len > 0 {
				// Strip the colon and return the default value.
				output += default_value[1..]
			} else if token.shell_default_start >= 0 {
				output += (*template_str)[token.shell_default_start..token.end - 1]
			} else {
				return none
			}
		} else {
			// Unknown ordinary variables may be provided by the environment
			// (e.g. PATH). Preserve the whole reference, including a default.
			// With no default, this is equivalent to the callback returning None.
			if token.shell_default_start >= 0 {
				output += (*template_str)[token.shell_default_start..token.end - 1]
			} else {
				output += (*template_str)[token.start..token.end]
			}
		}
		cursor = token.end
	}
	output += (*template_str)[cursor..]
	return output
}

fn substitute_all_template_variables_in_vec(template_strs &[]string,
	task_variables &map[string]string, variable_names &map[string]string,
	mut substituted_variables map[string]bool) ?[]string {
	mut expanded := []string{cap: template_strs.len}
	for variable in template_strs {
		new_value := substitute_all_template_variables_in_str(variable,
			task_variables, variable_names, mut substituted_variables)?
		if new_value.len > 0 || variable.len == 0 { expanded << new_value }
	}
	return expanded
}

// substitute_variables_in_map substitutes both keys and values against a context.
// Explicit ownership preserves a moved Rust HashMap result even when the
// compiler does not move-track a standalone map returned through a call.
pub struct VariableMap implements Owned, IClone {
mut:
	values map[string]string
}

pub fn (values &VariableMap) len() int { return values.values.len }

pub fn (values &VariableMap) get(key &string) ?string {
	value := values.values[*key] or { return none }
	return value.clone()
}

pub fn (values &VariableMap) keys() []string { return values.values.keys() }

pub fn (mut values VariableMap) set(key string, value string) {
	values.values[key] = value
}

pub fn substitute_variables_in_map(keys_and_values &map[string]string,
	context &TaskContext) ?VariableMap {
	mut substituted := map[string]bool{}
	values := substitute_all_template_variables_in_map(keys_and_values,
		&context.task_variables, &context.task_variables, mut substituted)?
	return VariableMap{values: values}
}

fn substitute_all_template_variables_in_map(keys_and_values &map[string]string,
	task_variables &map[string]string, variable_names &map[string]string,
	mut substituted_variables map[string]bool) ?map[string]string {
	mut result := map[string]string{}
	for key, value in keys_and_values {
		new_value := substitute_all_template_variables_in_str(value,
			task_variables, variable_names, mut substituted_variables)?
		new_key := substitute_all_template_variables_in_str(&key,
			task_variables, variable_names, mut substituted_variables)?
		result[new_key] = new_value
	}
	return result
}

// unknown_variables returns all unique unknown ZED names. Custom variables are
// supplied dynamically by extensions and are never considered invalid.
pub fn (template &TaskTemplate) unknown_variables() []string {
	mut variables := map[string]bool{}
	collect_unknown_variables(&template.label, mut variables)
	collect_unknown_variables(&template.command, mut variables)
	for argument in template.args { collect_unknown_variables(&argument, mut variables) }
	for _, value in template.env { collect_unknown_variables(&value, mut variables) }
	if cwd := template.cwd { collect_unknown_variables(&cwd, mut variables) }
	return variables.keys()
}

fn collect_unknown_variables(template &string, mut unknown map[string]bool) {
	for token in variable_tokens(template) {
		if token.escaped_dollar { continue }
		variable := (*template)[token.name_start..token.name_end]
		// A default is separated by a colon (e.g. ZED_FILE:default_value).
		// Validate only the name itself, even when a default was supplied.
		colon := variable.index(':') or { variable.len }
		name := variable[..colon]
		if name.starts_with(zed_variable_name_prefix) && !known_variable(&name) {
			unknown[name.clone()] = true
		}
	}
}

fn truncate_variables(task_variables &map[string]string) map[string]string {
	mut result := map[string]string{}
	for key, value in task_variables {
		// util::truncate_and_remove_front counts Unicode characters, keeps the
		// final 15 characters, and prefixes an ellipsis only if some are removed.
		chars := value.runes()
		result[key.clone()] = if chars.len > max_display_variable_length {
			'…' + chars[chars.len - max_display_variable_length..].string()
		} else {
			value.clone()
		}
	}
	return result
}
