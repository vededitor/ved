// SPDX-License-Identifier: GPL-3.0-or-later
module tasktemplate

import crypto.sha256

// resolve_task replaces every task variable in string fields. Its identity is
// based on the source id, serialized template hash, and serialized task variables.
// Inputs are borrowed; the result owns independent template, strings, and maps.
pub fn (template &TaskTemplate) resolve_task(id_base &string, context &TaskContext) ?ResolvedTask {
	if whitespace_only(&template.label) || whitespace_only(&template.command) {
		return none
	}
	mut substituted := map[string]bool{}
	// VariableName's display representation is already the key in TaskContext.
	variables := &context.task_variables
	truncated := truncate_variables(variables)
	mut cwd := ?string(none)
	if path := template.cwd {
		cwd = substitute_all_template_variables_in_str(&path, variables, variables, mut substituted)?
	} else if path := context.cwd {
		cwd = path.clone()
	}
	full_label := substitute_all_template_variables_in_str(&template.label, variables,
		variables, mut substituted)?
	// Arbitrarily picked threshold below which we do not truncate any variables.
	truncation_threshold := 64
	label_with_substitutions := if full_label.len > truncation_threshold {
		substitute_all_template_variables_in_str(&template.label, &truncated,
			variables, mut substituted)?
	} else {
		// Keep an independent full label instead of borrowing it in the fold.
		full_label.clone()
	}
	human_readable_label := flatten_label_lines(&label_with_substitutions)
	command := substitute_all_template_variables_in_str(&template.command,
		variables, variables, mut substituted)?
	resolved_args := substitute_all_template_variables_in_vec(&template.args,
		variables, variables, mut substituted)?
	task_json := template.to_json()
	task_hash := to_hex_hash(&task_json) or { return none }
	variables_json := string_map_json(variables)
	variables_hash := to_hex_hash(&variables_json) or { return none }
	id := '${*id_base}_${task_hash}_${variables_hash}'
	// Start with the project environment as the base.
	mut raw_env := context.project_env.clone()
	// Extend that environment with what is defined in TaskTemplate.
	for key, value in template.env { raw_env[key.clone()] = value.clone() }
	// Replace task variables used in environment keys and values.
	mut env := substitute_all_template_variables_in_map(&raw_env, variables,
		variables, mut substituted)?
	// Last step: expose every task variable as an environment variable too.
	for key, value in variables { env[key.clone()] = value.clone() }
	mut command_label := command.clone()
	for argument in resolved_args { command_label += ' ' + argument }
	return ResolvedTask{
		id:                    id.clone()
		substituted_variables: substituted
		original_task:         template.clone()
		resolved_label:        full_label.clone()
		resolved:              SpawnInTerminal{
			id:                    id
			cwd:                   cwd
			full_label:            full_label
			label:                 human_readable_label
			command_label:         command_label
			command:               command
			args:                  resolved_args
			env:                   env
			use_new_terminal:      template.use_new_terminal
			allow_concurrent_runs: template.allow_concurrent_runs
			reveal:                template.reveal
			reveal_target:         template.reveal_target
			hide:                  template.hide
			shell:                 template.shell.clone()
			show_summary:          template.show_summary
			show_command:          template.show_command
			show_rerun:            true
			save:                  template.save
		}
	}
}

fn flatten_label_lines(value &string) string {
	lines := value.split('\n')
	mut output := ''.to_owned()
	for i, raw_line in lines {
		if i == lines.len - 1 && value.ends_with('\n') { break }
		line := if i < lines.len - 1 && raw_line.ends_with('\r') {
			raw_line[..raw_line.len - 1]
		} else {
			raw_line.clone()
		}
		if output.len > 0 { output += '\\n' }
		output += line
	}
	return output
}

// to_hex_hash hashes the serialized JSON boundary with SHA-256 and lowercase hex.
// JSON serialization happens at the caller so both templates and maps retain
// their concrete V types and borrowed ownership throughout serialization.
fn to_hex_hash(object_json &string) !string {
	return sha256.sum(object_json.bytes()).hex()
}
