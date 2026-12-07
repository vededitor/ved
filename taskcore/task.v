module taskcore

import json2
import sync.arc
import encoding.utf8

pub const zed_variable_name_prefix = 'ZED_'
const zed_custom_variable_name_prefix = 'CUSTOM_'

pub struct TaskId implements IClone {
pub:
	value string
}

// Typed sibling placeholders for task_template, util::shell and zed_actions.
pub enum RevealStrategy {
	always
	no_focus
	never
}

pub enum RevealTarget {
	dock
	center
}

pub enum HideStrategy {
	never
	always
	on_success
}

pub enum SaveStrategy {
	all
	current
	none_
}

pub enum ShellKind {
	system
	program
	with_arguments
}

pub struct Shell implements IClone {
pub:
	kind           ShellKind
	program        string
	args           []string
	title_override ?string
}

pub struct TaskTemplate implements IClone {
pub:
	label   string
	command string
	args    []string
	env     map[string]string
	cwd     ?string
}

pub struct SpawnInTerminal implements IClone {
pub:
	id                    TaskId
	full_label            string
	label                 string
	command               ?string
	args                  []string
	command_label         string
	cwd                   ?string
	env                   map[string]string
	use_new_terminal      bool
	allow_concurrent_runs bool
	reveal                RevealStrategy
	reveal_target         RevealTarget
	hide                  HideStrategy
	shell                 Shell
	show_summary          bool
	show_command          bool
	show_rerun            bool
	save                  SaveStrategy = .none_
}

pub struct ProtoSpawnInTerminal {
pub:
	label   string
	command ?string
	args    []string
	env     map[string]string
	cwd     ?string
}

pub fn (terminal &SpawnInTerminal) to_proto() ProtoSpawnInTerminal {
	return ProtoSpawnInTerminal{ label: terminal.label.clone(), command: if value := terminal.command {
		value.clone()
	} else {
		none
	}, args: terminal.args.clone(), env: terminal.env.clone(), cwd: if value := terminal.cwd {
		value.clone()
	} else {
		none
	} }
}

pub fn spawn_from_proto(proto ProtoSpawnInTerminal) SpawnInTerminal {
	return SpawnInTerminal{ label: proto.label.clone(), command: proto.command, args: proto.args.clone(), env: proto.env.clone(), cwd: proto.cwd }
}

pub struct ResolvedTask implements IClone {
pub:
	id             TaskId
	template       TaskTemplate
	resolved_label string
	used_variables []VariableName
	resolved       SpawnInTerminal
}

pub fn (task &'a ResolvedTask) original_task['a]() &'a TaskTemplate { return &task.template }

pub fn (task &'a ResolvedTask) substituted_variables['a]() &'a []VariableName {
	return &task.used_variables
}

pub fn (task &'a ResolvedTask) display_label['a]() &'a string { return &task.resolved.label }

pub enum VariableKind {
	file
	relative_file
	relative_dir
	filename
	dirname
	stem
	worktree_root
	symbol
	row
	column
	selected_text
	language
	runnable_symbol
	pick_process_id
	main_git_worktree
	git_sha
	git_sha_short
	git_repository_name
	git_repository_path
	git_ref
	custom
}

pub struct VariableName implements IClone {
pub:
	kind        VariableKind
	custom_name string
}

pub fn (name &VariableName) template_value() string { return '$' + name.str() }

pub fn (name &VariableName) template_value_with_whitespace() string {
	return '"$' + name.str() + '"'
}

pub fn variable_from_str(text &string) !VariableName {
	if !text.starts_with(zed_variable_name_prefix) { return error('invalid task variable') }
	without_prefix := &text[zed_variable_name_prefix.len..]
	if without_prefix.starts_with(zed_custom_variable_name_prefix) {
		return VariableName{ kind: .custom, custom_name: without_prefix[zed_custom_variable_name_prefix.len..] }
	}
	kind := match *without_prefix {
		'FILE' { VariableKind.file }
		'FILENAME' { VariableKind.filename }
		'RELATIVE_FILE' { VariableKind.relative_file }
		'RELATIVE_DIR' { VariableKind.relative_dir }
		'DIRNAME' { VariableKind.dirname }
		'STEM' { VariableKind.stem }
		'WORKTREE_ROOT' { VariableKind.worktree_root }
		'SYMBOL' { VariableKind.symbol }
		'RUNNABLE_SYMBOL' { VariableKind.runnable_symbol }
		'SELECTED_TEXT' { VariableKind.selected_text }
		'LANGUAGE' { VariableKind.language }
		'ROW' { VariableKind.row }
		'COLUMN' { VariableKind.column }
		'MAIN_GIT_WORKTREE' { VariableKind.main_git_worktree }
		'GIT_SHA' { VariableKind.git_sha }
		'GIT_SHA_SHORT' { VariableKind.git_sha_short }
		'GIT_REPOSITORY_NAME' { VariableKind.git_repository_name }
		'GIT_REPOSITORY_PATH' { VariableKind.git_repository_path }
		'GIT_REF' { VariableKind.git_ref }
		else { return error('invalid task variable') }
	}
	return VariableName{ kind: kind }
}

pub fn (name &VariableName) str() string {
	suffix := match name.kind {
		.file { 'FILE' }
		.filename { 'FILENAME' }
		.relative_file { 'RELATIVE_FILE' }
		.relative_dir { 'RELATIVE_DIR' }
		.dirname { 'DIRNAME' }
		.stem { 'STEM' }
		.worktree_root { 'WORKTREE_ROOT' }
		.symbol { 'SYMBOL' }
		.runnable_symbol { 'RUNNABLE_SYMBOL' }
		.selected_text { 'SELECTED_TEXT' }
		.language { 'LANGUAGE' }
		.row { 'ROW' }
		.column { 'COLUMN' }
		.pick_process_id { 'PICK_PID' }
		.main_git_worktree { 'MAIN_GIT_WORKTREE' }
		.git_sha { 'GIT_SHA' }
		.git_sha_short { 'GIT_SHA_SHORT' }
		.git_repository_name { 'GIT_REPOSITORY_NAME' }
		.git_repository_path { 'GIT_REPOSITORY_PATH' }
		.git_ref { 'GIT_REF' }
		.custom { zed_custom_variable_name_prefix + name.custom_name }
	}
	return zed_variable_name_prefix + suffix
}

pub struct VariableBinding implements IClone {
pub:
	variable VariableName
	value    string
}

pub struct TaskVariables implements IClone {
mut:
	entries []VariableBinding
}

// A small owned record set preserves enum-key equality and the Rust HashMap's
// unspecified iteration order without reducing names to ambiguous strings.
fn (variables &TaskVariables) index_of(key &VariableName) ?int {
	for index, entry in variables.entries { if entry.variable == *key { return index } }
	return none
}

pub fn (mut variables TaskVariables) insert(variable VariableName, value string) ?string {
	if index := variables.index_of(&variable) {
		previous := variables.entries[index].value.clone()
		variables.entries[index] = VariableBinding{ variable: variable, value: value }
		return previous
	}
	variables.entries << VariableBinding{ variable: variable, value: value }
	variables.entries.sort(a.variable.str() < b.variable.str())
	return none
}

pub fn (mut variables TaskVariables) extend(other TaskVariables) {
	for entry in other.entries { variables.insert(entry.variable.clone(), entry.value.clone()) }
}

pub fn (variables &'a TaskVariables) get['a](key &VariableName) ?&'a string {
	index := variables.index_of(key) or { return none }
	return &variables.entries[index].value
}

pub fn (mut variables TaskVariables) remove(key &VariableName) ?string {
	index := variables.index_of(key) or { return none }
	value := variables.entries[index].value.clone()
	variables.entries.delete(index)
	return value
}

pub fn (mut variables TaskVariables) sweep() {
	mut index := variables.entries.len - 1
	for index >= 0 {
		name := &variables.entries[index].variable
		remove := name.kind == .custom && name.custom_name.starts_with('_')
		if remove { variables.entries.delete(index) }
		index--
	}
}

pub struct VariableView['a] {
pub:
	variable &'a VariableName
	value    &'a string
}

pub fn (variables &'a TaskVariables) iter['a]() []VariableView['a] {
	mut views := []VariableView['a]{}
	for index in 0 .. variables.entries.len {
		views << VariableView['a]{ variable: &variables.entries[index].variable, value: &variables.entries[index].value }
	}
	return views
}

pub fn variables_from_iter(entries []VariableBinding) TaskVariables {
	mut variables := TaskVariables{}
	for entry in entries { variables.insert(entry.variable.clone(), entry.value.clone()) }
	return variables
}

pub fn (variables TaskVariables) into_iter() []VariableBinding { return variables.entries }

pub struct TaskContext implements IClone {
pub:
	cwd            ?string
	task_variables TaskVariables
	project_env    map[string]string
}

pub struct SharedTaskContext implements IClone {
	inner arc.Arc[TaskContext] = arc.new(TaskContext{})
}

pub fn shared_context(context TaskContext) SharedTaskContext {
	return SharedTaskContext{ inner: arc.new(context) }
}

pub fn (context &'a SharedTaskContext) deref['a]() &'a TaskContext { return context.inner.get() }

pub fn (context &SharedTaskContext) strong_count() u64 { return context.inner.strong_count() }

pub fn (context &SharedTaskContext) clone() SharedTaskContext {
	return SharedTaskContext{ inner: context.inner.clone() }
}

pub struct RunnableTag {
pub:
	value arc.Arc[string]
}

pub struct ProtoShell {
pub:
	shell_type ?ShellKind
	program    string
	args       []string
}

pub fn shell_from_proto(proto ProtoShell) !Shell {
	kind := proto.shell_type or { return error('invalid shell type') }
	return match kind {
		.system { Shell{} }
		.program { Shell{ kind: .program, program: proto.program.clone() } }
		.with_arguments {
			Shell{ kind: .with_arguments, program: proto.program.clone(), args: proto.args.clone() }
		}
	}
}

pub fn shell_to_proto(shell Shell) ProtoShell {
	return match shell.kind {
		.system { ProtoShell{ shell_type: .system } }
		.program { ProtoShell{ shell_type: .program, program: shell.program.clone() } }
		.with_arguments {
			ProtoShell{ shell_type: .with_arguments, program: shell.program.clone(), args: shell.args.clone() }
		}
	}
}

pub struct EnvVariableReplacer {
	variables map[string]string
	commands  map[string]string
}

pub fn new_replacer(variables map[string]string) EnvVariableReplacer {
	return EnvVariableReplacer{ variables: variables }
}

pub fn (replacer EnvVariableReplacer) with_commands(commands map[string]string) EnvVariableReplacer {
	return EnvVariableReplacer{ variables: replacer.variables, commands: commands }
}

pub fn (replacer &EnvVariableReplacer) replace_value(input json2.Any) json2.Any {
	text := replacer.replace_json_text(&input)
	return json2.decode[json2.Any](text) or { panic(err) }
}

// Serialize each transformed subtree into owned storage. This keeps recursive
// dynamic JSON values independent without aliasing nested owning sum payloads.
fn (replacer &EnvVariableReplacer) replace_json_text(input &json2.Any) string {
	if *input is string {
		text := (*input).str()
		return json2.encode(replacer.replace(&text))
	}
	if *input is []json2.Any {
		mut elements := []string{}
		for value in input.as_array() { elements << replacer.replace_json_text(&value) }
		return '[' + elements.join(',') + ']'
	}
	if *input is map[string]json2.Any {
		mut entries := map[string]string{}
		object := input.as_map()
		mut keys := object.keys()
		keys.sort()
		for key in keys {
			value := object[key] or { continue }
			new_key := replacer.replace(&key)
			new_value := replacer.replace_json_text(&value)
			entries[new_key] = new_value
		}
		mut properties := []string{}
		for key, value in entries { properties << json2.encode(key) + ':' + value }
		return '{' + properties.join(',') + '}'
	}
	return json2.encode(*input)
}

fn (replacer &EnvVariableReplacer) replace_variable(variable &string) ?string {
	// Colons denote a default value in case the variable is not set. We want to preserve that default, as otherwise shellexpand will substitute it for us.
	colon := variable.index(':') or { variable.len }
	left := &variable[..colon]
	right := &variable[colon..]
	if *left == 'env' && right.len > 0 { return '\${' + right[1..] + '}' }
	if *left == 'command' && right.len > 0 {
		command := right[1..]
		if replacement := replacer.commands[command] { return '\${' + replacement + '}' }
	}
	if substitution := replacer.variables[*left] {
		// Got a VSCode->Zed hit, perform a substitution
		return '\${' + substitution + *right + '}'
	}
	// This is an unknown variable.
	// We should not error out, as they may come from user environment (e.g. $PATH). That means that the variable substitution might not be perfect.
	// If there's a default, we need to return the string verbatim as otherwise shellexpand will apply that default for us.
	if right.len > 0 { return '\${' + *variable + '}' }
	// Else we can just return None and that variable will be left as is.
	return none
}

// Replaces occurrences of VsCode-specific environment variables with Zed equivalents.
pub fn (replacer &EnvVariableReplacer) replace(input &string) string {
	mut output := ''.to_owned()
	mut cursor := 0
	mut index := 0
	for index < input.len {
		if (*input)[index] != `$` || index + 1 == input.len {
			index++
			continue
		}
		start := index
		index++
		if (*input)[index] == `$` {
			output += input[cursor..start] + '$'
			index++
			cursor = index
			continue
		}
		mut end := index
		mut token_end := index
		mut default_start := -1
		mut variable_end := -1
		if (*input)[index] == `{` {
			index++
			end = index
			for end < input.len && (*input)[end] != `}` { end++ }
			if end == input.len { continue }
			token_end = end + 1
			if split := input[index..end].index(':-') {
				if split > 0 {
					variable_end = index + split
					default_start = variable_end + 2
				}
			}
		} else {
			for end < input.len {
				character := utf8.get_rune(*input, end)
				if character != `_` && !is_rust_alphanumeric(character) { break }
				end += character.str().len
			}
			if end == index { continue }
			token_end = end
		}
		if variable_end < 0 { variable_end = end }
		variable := &input[index..variable_end]
		if replacement := replacer.replace_variable(variable) {
			output += input[cursor..start] + replacement
			cursor = token_end
		} else if default_start >= 0 {
			output += input[cursor..start] + input[default_start..end]
			cursor = token_end
		}
		index = token_end
	}
	output += input[cursor..]
	return output
}
