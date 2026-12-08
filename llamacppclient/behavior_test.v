// vtest vflags: -ownership
module llamacppclient
import json2

fn test_model_discovery_and_capabilities() {
	model := new_model('m'.clone(), none, none, true, false, true)
	assert model.display_name() == 'm' && model.max_tokens == 4096 && model.supports_thinking
	single := json2.decode[ListModelsResponse]('{"data":[{"id":"loaded.gguf","meta":{"n_ctx":8192,"n_ctx_train":131072}}]}', strict: true)!
	assert !single.data[0].is_router_entry() && single.data[0].meta?.n_ctx? == 8192
	router := json2.decode[ModelEntry]('{"id":"qwen","status":{"value":"loaded"},"architecture":{"input_modalities":["text","image"]}}', strict: true)!
	assert router.is_router_entry() && router.is_loaded() && !router.is_loading() && router.supports_images_hint()
	props := json2.decode[Props]('{"default_generation_settings":{"n_ctx":32768},"modalities":{"vision":true},"chat_template_caps":{"supports_tool_calls":false,"supports_tools":true,"supports_preserve_reasoning":true}}', strict: true)!
	assert props.context_length()? == 32768 && props.supports_images() && props.supports_tools() && props.supports_thinking()
	zero := Props{ default_generation_settings: GenerationSettings{ n_ctx: 0 } }
	assert zero.context_length() == none
}
fn test_load_event_transitions_and_stage_percent() {
	progress := LoadProgress{ stages: ['text_model', 'mmproj_model'], current: 'text_model', value: 0.425 }
	assert progress.progress_label() == 'Loading weights 43%'
	assert LoadProgress{ current: 'spec_model' }.stage_label() == 'Loading draft'
	assert LoadProgress{ current: 'mmproj_model' }.stage_label() == 'Loading projector'
	loading := ModelEvent{ event: 'status', data: ModelEventData{ status: 'loading', progress: progress } }
	assert !loading.changes_model_state() && loading.load_progress()?.current == 'text_model'
	bare := ModelEvent{ event: 'status', data: ModelEventData{ status: 'loading', progress: LoadProgress{} } }
	assert bare.load_progress() == none
	failed := ModelEvent{ event: 'status', data: ModelEventData{ status: 'unloaded', exit_code: -9 } }
	assert failed.changes_model_state() && failed.load_failure()? == -9
	assert ModelEvent{ event: 'models_reload' }.changes_model_state()
	assert ModelEvent{ event: 'model_remove' }.changes_model_state()
	assert ModelEvent{ event: 'status', data: ModelEventData{ status: 'loaded', exit_code: 7 } }.load_failure() == none
}
fn test_content_and_encoded_model_query() {
	mut empty := MessageContent{}
	empty.push_part(MessagePart{ text: 'first' })
	assert !empty.multipart && empty.text == 'first'
	empty.push_part(MessagePart{ kind: .image, image_url: ImageUrl{ url: 'https://example/image', detail: 'high' } })
	assert empty.multipart && empty.parts.len == 2
	assert empty.to_json().contains('"detail":"high"')
	plain := content_from_parts([MessagePart{ text: 'single' }])
	assert !plain.multipart
	base_url := 'http://localhost:8080'
	assert props_uri(&base_url, 'unsloth/Qwen:Q4 A')! == 'http://localhost:8080/props?model=unsloth%2FQwen%3AQ4+A'
	assert props_uri(&base_url, none)! == 'http://localhost:8080/props'
	invalid_url := 'not a URL'
	if _ := props_uri(&invalid_url, 'm') { assert false }
	request := ChatCompletionRequest{ model: 'm', messages: [ChatMessage{ role: .assistant, reasoning_content: 'thinking' }], stream: true, stream_options: StreamOptions{ include_usage: true } }
	encoded := request.encode_json()!
	assert encoded.contains('"reasoning_content":"thinking"') && encoded.contains('"include_usage":true')
	assert !encoded.contains('"max_tokens"')
}
