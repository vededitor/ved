module vscodetasks

pub enum CommandKind { npm shell gulp }

pub struct Command implements IClone {
pub:
	kind CommandKind
	text string
	path ?string
	args []string
}

pub struct TaskOptions implements IClone {
pub:
	cwd ?string
	env map[string]string
}

// Opaque JSON attribute values keep unsupported fields available without
// coupling this port to a particular serde implementation.
pub struct JsonValue implements IClone {
pub:
	serialized string
}

pub struct VsCodeTaskDefinition implements IClone {
pub:
	label string
	command ?Command
	other_attributes map[string]JsonValue
	options ?TaskOptions
}

pub fn generate_label(command ?&Command) string {
	if value := command {
		return match value.kind {
			.npm { 'npm: ${value.text}' }
			.gulp { 'gulp: ${value.text}' }
			.shell { if unicode_whitespace_only(&value.text) { 'shell'.to_owned() } else { value.text.clone() } }
		}
	}
	return 'Untitled Task'.to_owned()
}

// TaskTemplate is the imported task module's value boundary. Defaults match
// TaskTemplate::default(); launching a task belongs to the task runtime.
pub struct TaskTemplate {
pub mut:
	label string
	command string
	args []string
	cwd ?string
	env map[string]string
	use_new_terminal bool
	allow_concurrent_runs bool
	reveal string = 'always'
	reveal_target string = 'dock'
	hide string = 'never'
	tags []string
	shell string = 'system'
	show_summary bool
	show_command bool
	save string = 'none'
	hooks []string
}

pub struct TaskConversion {
pub:
	templates []TaskTemplate
	warnings []string
	errors []string
}

pub struct ConversionResult {
pub:
	templates []TaskTemplate
	warnings []string
}

pub fn (definition VsCodeTaskDefinition) into_zed_format(replacer &EnvVariableReplacer) !ConversionResult {
	if 'dependsOn' in definition.other_attributes {
		return ConversionResult{warnings: ['Skipping deserializing of a task `${definition.label}` with the unsupported `dependsOn` key']}
	}
	// `type` might not be set in e.g. tasks that use `dependsOn`; we still want to deserialize the whole object though (hence command is an Option),
	// as that way we can provide more specific description of why deserialization failed.
	// E.g. if the command is missing due to `dependsOn` presence, we can check other_attributes first before doing this (and provide nice error message)
	// catch-all if on value.command presence.
	value := definition.command or { return error('Missing `type` field in task') }
	mut command := ''.to_owned()
	mut args := []string{}
	mut cwd := ?string(none)
	match value.kind {
		.npm {
			command = 'npm'.to_owned()
			args = ['run'.to_owned(), value.text.clone()]
			if path := value.path { cwd = '\$ZED_WORKTREE_ROOT/${path}' }
		}
		.shell { command = value.text.clone(); args = value.args.clone() }
		.gulp { command = 'gulp'.to_owned(); args = [value.text.clone()] }
	}
	// Per VSC docs, only `command`, `args` and `options` support variable substitution.
	mut replaced_args := []string{cap: args.len}
	for arg in &args { replaced_args << replacer.replace(arg) }
	mut template := TaskTemplate{label: definition.label.clone(), command: replacer.replace(&command), args: replaced_args}
	if directory := cwd { template.cwd = replacer.replace(&directory) }
	if options := definition.options {
		if directory := options.cwd { template.cwd = replacer.replace(&directory) }
		template.env = options.env.clone()
	}
	return ConversionResult{templates: [template]}
}

// [`VsCodeTaskFile`] is a superset of Code's task definition format.
pub struct VsCodeTaskFile {
pub:
	tasks []VsCodeTaskDefinition
}

pub fn try_from(file VsCodeTaskFile) TaskConversion {
	replacer := default_replacer()
	mut templates := []TaskTemplate{}
	mut warnings := []string{}
	mut errors := []string{}
	// Each task is consumed independently; conversion errors are logged and
	// filtered, just as ResultExt::log_err().flatten() does in the source.
	for task in &file.tasks {
		result := task.clone().into_zed_format(&replacer) or {
			errors << err.msg()
			continue
		}
		for warning in &result.warnings { warnings << warning.clone() }
		for template in &result.templates { templates << clone_template(template) }
	}
	return TaskConversion{templates: templates, warnings: warnings, errors: errors}
}

fn clone_template(template &TaskTemplate) TaskTemplate {
	mut result := TaskTemplate{label: template.label.clone(), command: template.command.clone(), args: template.args.clone(), env: template.env.clone(), use_new_terminal: template.use_new_terminal, allow_concurrent_runs: template.allow_concurrent_runs, reveal: template.reveal.clone(), reveal_target: template.reveal_target.clone(), hide: template.hide.clone(), tags: template.tags.clone(), shell: template.shell.clone(), show_summary: template.show_summary, show_command: template.show_command, save: template.save.clone(), hooks: template.hooks.clone()}
	if cwd := template.cwd { result.cwd = cwd.clone() }
	return result
}


fn unicode_whitespace_only(value &string) bool {
	for character in value.runes() {
		if !(character in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000]
			|| (character >= 0x09 && character <= 0x0d)
			|| (character >= 0x2000 && character <= 0x200a)) { return false }
	}
	return true
}
