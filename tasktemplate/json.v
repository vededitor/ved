// SPDX-License-Identifier: GPL-3.0-or-later
module tasktemplate

import json2

fn quote(value &string) string { return json2.encode(*value) }

fn string_map_json(values &map[string]string) string {
	mut fields := []string{cap: values.len}
	for key, value in values { fields << quote(&key) + ':' + quote(value) }
	return '{' + fields.join(',') + '}'
}

fn strings_json(values &[]string) string {
	mut parts := []string{cap: values.len}
	for value in values { parts << quote(value) }
	return '[' + parts.join(',') + ']'
}

fn optional_string_json(value ?string) string {
	if text := value { return quote(&text) }
	return 'null'
}

// to_json implements serde's externally tagged Shell representation.
pub fn (shell &Shell) to_json() string {
	return match shell.kind {
		.system { '"system"' }
		.program { '{"program":' + quote(&shell.program) + '}' }
		.with_arguments {
			'{"with_arguments":{"program":' + quote(&shell.program) +
				',"args":' + strings_json(&shell.args) + ',"title_override":' +
				optional_string_json(shell.title_override) + '}}'
		}
	}
}

// to_json retains serde's field order and its null/default fields for hashing.
pub fn (template &TaskTemplate) to_json() string {
	mut hook_strings := []string{}
	for hook in template.hooks {
		if hook == .create_worktree && 'create_worktree' !in hook_strings {
			hook_strings << 'create_worktree'
		}
	}
	save := if template.save == .none_ { 'none' } else { template.save.str() }
	return '{"label":' + quote(&template.label) + ',"command":' + quote(&template.command) +
		',"args":' + strings_json(&template.args) + ',"env":' + string_map_json(&template.env) +
		',"cwd":' + optional_string_json(template.cwd) +
		',"use_new_terminal":' + template.use_new_terminal.str() +
		',"allow_concurrent_runs":' + template.allow_concurrent_runs.str() +
		',"reveal":' + quote(template.reveal.str()) +
		',"reveal_target":' + quote(template.reveal_target.str()) +
		',"hide":' + quote(template.hide.str()) +
		',"tags":' + strings_json(&template.tags) + ',"shell":' + template.shell.to_json() +
		',"show_summary":' + template.show_summary.str() +
		',"show_command":' + template.show_command.str() +
		',"save":' + quote(&save) + ',"hooks":' + strings_json(&hook_strings) + '}'
}

// TaskTemplateInput mirrors serde defaults independently of Rust's Default.
struct TaskTemplateInput {
	label                 string @[required]
	command               string @[required]
	args                  []string
	env                   map[string]string
	cwd                   ?string
	use_new_terminal      bool
	allow_concurrent_runs bool
	reveal                json2.Any = 'always'
	reveal_target         json2.Any = 'dock'
	hide                  json2.Any = 'never'
	tags                  []string
	shell                 json2.Any = 'system'
	show_summary          bool      = true
	show_command          bool      = true
	save                  json2.Any = 'none'
	hooks                 []json2.Any
}

struct ShellArgumentsInput {
	program        string   @[required]
	args           []string @[required]
	title_override ?string
}

fn decode_shell(value &json2.Any) !Shell {
	if value is string {
		if value == 'system' { return Shell{} }
		return error('unknown shell variant')
	}
	if value is map[string]json2.Any {
		if value.len != 1 { return error('expected exactly one shell variant') }
		if raw := value['system'] {
			if raw is json2.Null { return Shell{} }
			return error('system shell unit payload must be null')
		}
		if raw := value['program'] {
			if raw is string { return Shell{ kind: .program, program: raw.clone() } }
			return error('shell program must be a string')
		}
		if raw := value['with_arguments'] {
			serialized := json2.encode(raw)
			fields := ['program', 'args', 'title_override']
			normalized := json_struct_text(&serialized, &fields)!
			decoded := json2.decode[ShellArgumentsInput](normalized, strict: true)!
			return Shell{
				kind:           .with_arguments
				program:        decoded.program.clone()
				args:           decoded.args.clone()
				title_override: clone_optional_string(decoded.title_override)
			}
		}
	}
	return error('invalid shell configuration')
}

fn decode_unit_variant(value &json2.Any) !string {
	if value is string { return value.clone() }
	if value is map[string]json2.Any {
		if value.len != 1 { return error('expected exactly one unit enum variant') }
		for name, payload in value {
			if payload is json2.Null { return name.clone() }
		}
	}
	return error('invalid unit enum variant')
}

fn clone_optional_string(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

// parse_task_template implements the source's derived Deserialize behavior,
// including required strings, nonempty tags, hook aliases and true flags.
pub fn parse_task_template(input &string) !TaskTemplate {
	fields := task_template_fields()
	normalized := json_struct_text(input, &fields)!
	guard_task_template_json(&normalized)!
	wire := json2.decode[TaskTemplateInput](normalized, strict: true)!
	reveal := match decode_unit_variant(&wire.reveal)! {
		'always' { RevealStrategy.always }
		'no_focus' { RevealStrategy.no_focus }
		'never' { RevealStrategy.never }
		else { return error('unknown reveal strategy') }
	}
	target := match decode_unit_variant(&wire.reveal_target)! {
		'dock' { RevealTarget.dock }
		'center' { RevealTarget.center }
		else { return error('unknown reveal target') }
	}
	hide := match decode_unit_variant(&wire.hide)! {
		'never' { HideStrategy.never }
		'always' { HideStrategy.always }
		'on_success' { HideStrategy.on_success }
		else { return error('unknown hide strategy') }
	}
	save := match decode_unit_variant(&wire.save)! {
		'none' { SaveStrategy.none_ }
		'all' { SaveStrategy.all }
		'current' { SaveStrategy.current }
		else { return error('unknown save strategy') }
	}
	shell := decode_shell(&wire.shell)!
	mut tags := []string{}
	for tag in wire.tags {
		if tag.len == 0 { return error('expected a non-empty string tag') }
		tags << tag.clone()
	}
	mut hooks := []TaskHook{}
	for raw_hook in wire.hooks {
		hook := decode_unit_variant(&raw_hook)!
		if hook !in ['create_worktree', 'create_git_worktree'] { return error('unknown task hook') }
		if TaskHook.create_worktree !in hooks { hooks << TaskHook.create_worktree }
	}
	return TaskTemplate{
		label:                 wire.label.clone()
		command:               wire.command.clone()
		args:                  wire.args.clone()
		env:                   wire.env.clone()
		cwd:                   clone_optional_string(wire.cwd)
		use_new_terminal:      wire.use_new_terminal
		allow_concurrent_runs: wire.allow_concurrent_runs
		reveal:                reveal
		reveal_target:         target
		hide:                  hide
		save:                  save
		tags:                  tags
		shell:                 shell
		show_summary:          wire.show_summary
		show_command:          wire.show_command
		hooks:                 hooks
	}
}

// parse_task_templates decodes a tasks.json array.
pub fn parse_task_templates(input &string) !TaskTemplates {
	values := json_array_spans(input, json_root_span(input)!)!
	mut templates := []TaskTemplate{cap: values.len}
	for value in values {
		text := (*input)[value.start..value.end].clone()
		templates << parse_task_template(&text)!
	}
	return TaskTemplates{ templates: templates }
}

// to_json serializes the transparent TaskTemplates array wrapper.
pub fn (templates &TaskTemplates) to_json() string {
	mut values := []string{cap: templates.templates.len}
	for template in templates.templates { values << template.to_json() }
	return '[' + values.join(',') + ']'
}

struct AttachRequestInput {
	process_id u32 @[required]
}

// parse_debug_args_request preserves serde's externally tagged request names.
pub fn parse_debug_args_request(input &string) !DebugArgsRequest {
	guard_debug_request_json(input)!
	value := json2.decode[json2.Any](*input, strict: true)!
	if value is string {
		if value == 'Launch' { return LaunchRequest{} }
		return error('unknown debug request')
	}
	if value is map[string]json2.Any {
		if value.len != 1 { return error('expected one debug request variant') }
		if raw := value['Launch'] {
			if raw is json2.Null { return LaunchRequest{} }
			return error('Launch unit payload must be null')
		}
		if raw := value['Attach'] {
			text := json2.encode(raw)
			fields := ['process_id']
			normalized := json_struct_text(&text, &fields)!
			attach := json2.decode[AttachRequestInput](normalized, strict: true)!
			return AttachRequest{ process_id: attach.process_id }
		}
	}
	return error('invalid debug request')
}
