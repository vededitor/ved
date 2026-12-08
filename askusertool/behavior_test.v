module askusertool

import json2
import sync.arc

struct TestHost {
mut:
	inputs []AskUserToolInput
	responses []ElicitationResponse
	questions []string
	schemas []Schema
	titles []string
	receive_error string
	request_error string
	stream_id string
}
fn (mut host TestHost) receive(_ ToolInput) !AskUserToolInput {
	if host.receive_error != '' { return error(host.receive_error.clone()) }
	return host.inputs.pop()
}
fn (mut host TestHost) request_elicitation(stream &EventStream, question string, schema Schema) !ElicitationResponse {
	host.stream_id = stream.id.clone()
	host.questions << question
	host.schemas << schema
	if host.request_error != '' { return error(host.request_error.clone()) }
	return host.responses.pop()
}
fn (mut host TestHost) update_title(_ &EventStream, title string) { host.titles << title }

fn task() AskTask { return run(arc.new(AskUserTool{}), ToolInput{id: 'input'}, EventStream{id: 'same-stream'}) }

fn test_schema_requirements_and_order() {
	options := ['A', 'B']
	empty := []string{}
	single := build_schema(&options, false)
	assert single.properties.len == 1 && single.properties[0].required
	assert single.properties[0].options[1].title == 'B'
	both := build_schema(&options, true)
	assert both.properties.len == 2
	assert !both.properties[0].required && !both.properties[1].required
	assert both.properties[1].title == 'Or type your own answer'
	free := build_schema(&empty, true)
	assert free.properties[0].name == 'other' && free.properties[0].required
	assert free.properties[0].title == 'Your answer'
	assert build_schema(&empty, false).properties.len == 0
}

fn test_answers_precedence_and_verbatim_space() {
	for pair in [['choice', 'B'], ['other', 'widget'], ['other', ' ']] {
		mut content := map[string]json2.Any{}
		content['choice'] = 'A'
		content[pair[0]] = pair[1].clone()
		mut host := TestHost{inputs: [AskUserToolInput{question: 'Pick or type', options: ['A','B'], allow_free_text: true}], responses: [ElicitationResponse{action: .accept, content: content}]}
		result := execute(task(), mut host)
		assert result.kind == .answered && result.selected == pair[1]
		assert host.questions == ['Pick or type'] && host.stream_id == 'same-stream'
		assert host.titles == ['Answered: ${pair[1]}']
		assert result.json() == json2.encode({'selected': pair[1]})
		assert result_content(result) == 'The user selected: ${pair[1]}'
	}
}

fn test_decline_cancel_unknown_empty_and_non_string_errors() {
	for action in [Action.decline, .cancel, .unknown, .accept] {
		mut host := TestHost{inputs: [AskUserToolInput{question: '', allow_free_text: true}], responses: [ElicitationResponse{action: action, content: {'choice': json2.Any(true), 'other': json2.Any('')}}]}
		result := execute(task(), mut host)
		assert result.kind == .failure
		assert host.titles.len == 0
		assert result.error.contains(match action { .decline {'declined'} .cancel {'cancelled'} .unknown {'dismissed'} .accept {'without providing'} })
	}
}

fn test_invalid_inputs_and_adapter_errors_do_not_emit_title() {
	mut invalid := TestHost{inputs: [AskUserToolInput{question: '', options: ['Only one']}]}
	assert execute(task(), mut invalid).error.contains('at least two')
	assert invalid.questions.len == 0
	mut receive := TestHost{receive_error: 'input closed'}
	assert execute(task(), mut receive).error == 'input closed'
	mut request := TestHost{inputs: [AskUserToolInput{question: '', allow_free_text: true}], request_error: 'cancelled task'}
	assert execute(task(), mut request).error == 'cancelled task'
	mut missing := MissingHost{}
	assert execute(task(), mut missing).error == 'missing ToolInput receiver'
}

fn test_input_defaults_and_titles() {
	input := decode_input('{"question":"Why?"}') or { panic(err) }
	assert input.options.len == 0 && !input.allow_free_text
	tool := AskUserTool{}
	assert tool.initial_title(input) == 'Why?'
	assert tool.initial_title(AskUserToolInput{question: ''}) == 'Asking a question'
	assert tool.initial_title(none) == 'Asking a question'
	if _ := decode_input('{}') { assert false }
}
