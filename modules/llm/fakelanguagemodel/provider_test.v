module fakelanguagemodel

import json2

fn request(text string) LanguageModelRequest {
	return LanguageModelRequest{payload: json2.decode[json2.Any](text) or { panic(err) }}
}
fn take_text(stream &CompletionStream) string {
	poll := stream.poll()
	assert poll.status == .event
	result := poll.result or { panic('missing result') }
	event := result.event or { panic('missing event') }
	return event.text.clone()
}

fn test_models_and_request_permission() {
	provider := default_provider()
	assert provider.id() == 'fake' && provider.name() == 'Fake'
	assert provider.is_authenticated()
	provider.authenticate() or { panic(err) }
	assert provider.observable_entity() == none && provider.settings_view() == none
	initial := provider.default_model() or { panic('missing model') }
	assert initial.id == 'fake' && initial.name == 'Fake' && initial.max_token_count == 1_000_000
	custom := provider.update_model('custom', fn (mut model LanguageModel) { model.max_token_count = 20 })
	assert custom.max_token_count == 20
	assert provider.provided_models().len == 2
	provider.forbid_requests()
	if _ := provider.stream_completion(&custom, request('{}')) { assert false } else { assert err.msg() == 'requests are forbidden' }
	if _ := provider.count_input_tokens(&custom, request('{}')) { assert false } else { assert err.msg() == 'requests are forbidden' }
	assert provider.completion_count() == 0
	assert provider.input_token_count_requests().len == 0
	provider.allow_requests()
	stream := provider.stream_completion(&custom, request('{}')) or { panic(err) }
	assert stream.poll().status == .pending
}

fn test_oldest_matching_and_latest_model_streams() {
	provider := default_provider()
	model := provider.model('a')
	other := provider.model('b')
	req := request('{"messages":["one"]}')
	stream1 := provider.stream_completion(&model, req.clone()) or { panic(err) }
	stream2 := provider.stream_completion(&model, req.clone()) or { panic(err) }
	stream3 := provider.stream_completion(&other, request('{}')) or { panic(err) }
	assert provider.pending_completions().len == 3
	assert provider.pending_completions_for(&model).len == 2
	provider.send_text(&model, &req, 'oldest'.to_owned())
	provider.send_last_text(&model, 'latest'.to_owned())
	assert take_text(&stream1) == 'oldest'
	assert take_text(&stream2) == 'latest'
	assert stream3.poll().status == .pending
	provider.send_last_error(&model, 'failure'.to_owned())
	poll := stream2.poll()
	assert poll.result?.error_message? == 'failure'
	provider.end_stream(&model, &req)
	assert stream1.poll().status == .closed
	assert !provider.is_stream_closed(&model, &req)
	provider.end_last(&model)
	assert stream2.poll().status == .closed
	assert provider.is_stream_closed(&model, &req)
}

fn test_token_fifo_and_dropped_receiver() {
	provider := default_provider()
	model := provider.model('fake')
	provider.queue_input_token_count(3)
	provider.queue_input_token_count(7)
	assert provider.count_input_tokens(&model, request('{"x":1}'))!.value? == 3
	assert provider.count_input_tokens(&model, request('{"x":2}'))!.value? == 7
	assert provider.count_input_tokens(&model, request('{"x":3}'))!.value == none
	assert provider.input_token_count_requests().len == 3
	req := request('{}')
	{
		stream := provider.stream_completion(&model, req.clone()) or { panic(err) }
		assert stream.poll().status == .pending
	}
	assert provider.is_stream_closed(&model, &req)
}
