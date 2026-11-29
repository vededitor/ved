// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub struct Command implements IClone {
pub mut:
	prompt_name        string
	arg_value          string
	explicit_server_id ?string
	skill_scope        ?string
}

pub fn (command &Command) is_unqualified(name string) bool {
	return command.prompt_name == name && command.explicit_server_id == none && command.skill_scope == none
}

fn rust_whitespace(value rune) bool {
	return (value >= 0x9 && value <= 0xd) || value in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028,
		0x2029, 0x202f, 0x205f, 0x3000] || (value >= 0x2000 && value <= 0x200a)
}

fn whitespace_bounds(text string) (int, int) {
	mut start := 0
	mut end := 0
	mut position := 0
	mut leading := true
	for character in text.runes() {
		length := character.str().len
		if leading && rust_whitespace(character) {
			start = position + length
		} else {
			leading = false
		}
		if !rust_whitespace(character) { end = position + length }
		position += length
	}
	return start, if end < start { start } else { end }
}

fn split_command(text string) (string, string) {
	mut offset := 0
	for character in text.runes() {
		length := character.str().len
		if rust_whitespace(character) {
			return text[..offset].clone(), text[offset + length..].clone()
		}
		offset += length
	}
	return text.clone(), ''
}

pub fn Command.parse(prompt []ContentBlock) ?Command {
	if prompt.len == 0 || prompt[0].kind != .text { return none }
	text := prompt[0].text.clone()
	start, end := whitespace_bounds(text.clone())
	if start >= end || text[start] != `/` { return none }
	command, argument := split_command(text[start + 1..end].clone())
	mut colon := -1
	for i, character in command { if character == `:` { colon = i } }
	if colon >= 0 && colon + 1 < command.len {
		return Command{ prompt_name: command[colon + 1..].clone(), arg_value: argument.clone(), skill_scope: command[..colon].clone() }
	}
	mut dot := -1
	for i, character in command {
		if character == `.` {
			dot = i
			break
		}
	}
	if dot >= 0 {
		return Command{ prompt_name: command[dot + 1..].clone(), arg_value: argument.clone(), explicit_server_id: command[..dot].clone() }
	}
	return Command{ prompt_name: command.clone(), arg_value: argument.clone() }
}

pub fn strip_slash_command_prefix(text string) string {
	start, _ := whitespace_bounds(text.clone())
	if start >= text.len || text[start] != `/` { return text.clone() }
	_, rest := split_command(text[start + 1..].clone())
	return rest
}

pub fn ambiguous_mcp_prompt_names(reserved []string, prompt_names []string) map[string]bool {
	mut counts := map[string]int{}
	for name in reserved { counts[name]++ }
	for name in prompt_names { counts[name]++ }
	mut result := map[string]bool{}
	for name, count in counts { if count > 1 { result[name] = true } }
	return result
}

fn (command &Command) cloned_scope() ?string {
	if value := command.skill_scope { return value.clone() }
	return none
}

fn (command &Command) cloned_server() ?string {
	if value := command.explicit_server_id { return value.clone() }
	return none
}

pub fn NativeRetryAction.for_prompt(content []ContentBlock, project_state &ProjectState, cx &NativeContext) NativeRetryAction {
	if parsed := Command.parse(content.clone()) {
		if parsed.is_unqualified(compact_command_name) {
			return NativeRetryAction{ kind: .compact }
		}
		if scope := parsed.cloned_scope() {
			for skill in project_state.skills {
				if skill.name == parsed.prompt_name && skill.source.matches_scope(scope.clone()) {
					return NativeRetryAction{ kind: .skill, skill: skill.clone(), content: content.clone() }
				}
			}
		}
		// Resolve the live registry, as Rust reads the registry Entity at dispatch.
		registry := current_context_server_registry(project_state.context_server_registry.clone(), cx)
		if prompt := registry.find_prompt(parsed.cloned_server(), parsed.prompt_name.clone()) {
			mut prompt_arguments := map[string]string{}
			if parsed.arg_value.len > 0 {
				if args := prompt.arguments {
					if args.len > 0 { prompt_arguments[args[0].name] = parsed.arg_value.clone() }
				}
			}
			return NativeRetryAction{ kind: .mcp, prompt_name: prompt.name.clone(), server_id: prompt.server_id.clone(), arguments: prompt_arguments.clone(), content: content.clone() }
		}
		if parsed.explicit_server_id == none && parsed.skill_scope == none && project_state.skills.len > 0 {
			mut best := -1
			for i, skill in project_state.skills {
				if skill.name == parsed.prompt_name {
					if best < 0 || skill.source.precedence() > project_state.skills[best].source.precedence() {
						best = i
					}
				}
			}
			if best >= 0 {
				return NativeRetryAction{ kind: .skill, skill: project_state.skills[best].clone(), content: content.clone() }
			}
		}
	}
	return NativeRetryAction{ kind: .prompt, content: content.clone() }
}
