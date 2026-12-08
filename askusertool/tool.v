module askusertool

import json2
import sync.arc

pub const choice_field = 'choice'
pub const other_field = 'other'
pub const name = 'ask_user'

pub struct AskUserToolInput implements IClone {
pub:
	question string @[required]
	options []string
	allow_free_text bool
}

pub enum OutputKind { answered failure }
pub struct AskUserToolOutput {
pub:
	kind OutputKind
	selected string
	error string
}

pub fn decode_input(text string) !AskUserToolInput {
	return json2.decode[AskUserToolInput](text, strict: true)!
}

pub fn (output &AskUserToolOutput) json() string {
	if output.kind == .answered { return json2.encode({'selected': output.selected}) }
	return json2.encode({'error': output.error})
}

pub fn result_content(output AskUserToolOutput) string {
	return if output.kind == .answered { 'The user selected: ${output.selected}' } else { output.error.clone() }
}

pub struct AskUserTool {}
pub fn kind() string { return 'other' }
pub fn (_ &AskUserTool) initial_title(input ?AskUserToolInput) string {
	if value := input { if value.question != '' { return value.question.clone() } }
	return 'Asking a question'
}

pub struct EnumOption implements IClone { pub: value string title string }
pub struct Property implements IClone { pub: name string title string required bool options []EnumOption }
pub struct Schema implements IClone { pub: properties []Property }

pub fn build_schema(options &[]string, allow_free_text bool) Schema {
	mut properties := []Property{}
	if options.len > 0 {
		mut choices := []EnumOption{}
		for label in options { choices << EnumOption{value: label.clone(), title: label.clone()} }
		properties << Property{name: choice_field, title: 'Choose an option', required: !allow_free_text, options: choices}
	}
	if allow_free_text {
		properties << Property{name: other_field, title: if options.len == 0 { 'Your answer' } else { 'Or type your own answer' }, required: options.len == 0}
	}
	return Schema{properties: properties}
}

pub fn string_field(content &map[string]json2.Any, key string) ?string {
	if value := content[key] {
		if value is string { if value.len > 0 { return value.clone() } }
	}
	return none
}

pub enum Action { accept decline cancel unknown }
pub struct ElicitationResponse { pub: action Action content map[string]json2.Any }

// Opaque native channel handles move into the task. The host owns their native
// resources and resolves waiting operations on its GPUI executor.
pub struct ToolInput { pub: id string }
pub struct EventStream { pub: id string }
pub struct AskTask {
	tool arc.Arc[AskUserTool]
	input ToolInput
	event_stream EventStream
}

pub interface Host {
mut:
	receive(input ToolInput) !AskUserToolInput
	request_elicitation(stream &EventStream, question string, schema Schema) !ElicitationResponse
	update_title(stream &EventStream, title string)
}

pub struct MissingHost {}
pub fn (mut _ MissingHost) receive(_ ToolInput) !AskUserToolInput { return error('missing ToolInput receiver') }
pub fn (mut _ MissingHost) request_elicitation(_ &EventStream, _ string, _ Schema) !ElicitationResponse { return error('missing GPUI elicitation adapter') }
pub fn (mut _ MissingHost) update_title(_ &EventStream, _ string) { panic('missing ToolCallEventStream adapter') }

pub fn run(tool arc.Arc[AskUserTool], input ToolInput, event_stream EventStream) AskTask {
	return AskTask{tool: tool, input: input, event_stream: event_stream}
}

pub fn execute(task AskTask, mut host Host) AskUserToolOutput {
	input := host.receive(task.input) or { return failure(err.msg()) }
	if !input.allow_free_text && input.options.len < 2 {
		return failure('The `ask_user` tool needs at least two `options`, or `allow_free_text` set to true. Ask an open-ended question in prose instead.')
	}
	schema := build_schema(&input.options, input.allow_free_text)
	response := host.request_elicitation(&task.event_stream, input.question.clone(), schema) or { return failure(err.msg()) }
	selected := match response.action {
		.accept {
			// A typed answer takes precedence over a picked option.
			string_field(&response.content, other_field) or {
				string_field(&response.content, choice_field) or { return failure('The user submitted the form without providing an answer.') }
			}
		}
		.decline { return failure('The user declined to answer the question.') }
		.cancel { return failure('The user cancelled the question without answering.') }
		.unknown { return failure('The question was dismissed without an answer.') }
	}
	host.update_title(&task.event_stream, 'Answered: ${selected}')
	return AskUserToolOutput{kind: .answered, selected: selected}
}

fn failure(message string) AskUserToolOutput { return AskUserToolOutput{kind: .failure, error: message} }
