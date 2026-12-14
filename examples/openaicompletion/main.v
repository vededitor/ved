module main

import modules.llm.providers.openaicompletion

fn main() {
	println(openaicompletion.example_summary())
	request := openaicompletion.LanguageModelRequest{
		messages: [openaicompletion.LanguageModelRequestMessage{
			role:    .user
			content: [openaicompletion.Content{ kind: .text, text: 'Hello' }]
		}]
	}
	model_id := 'model'
	provider := 'openai'
	converted := openaicompletion.into_open_ai_response(request, &model_id, true, true, none, none, false, &provider) or { panic(err) }
	assert converted.input.items.len == 1
	mut mapper := openaicompletion.new_open_ai_response_event_mapper('openai')
	assert openaicompletion.map_event(mut mapper, openaicompletion.ResponseStreamEvent{ kind: .output_text_delta, delta: 'Hello' }).len == 1
	assert openaicompletion.map_event(mut mapper, openaicompletion.ResponseStreamEvent{ kind: .completed }).len == 1
}
