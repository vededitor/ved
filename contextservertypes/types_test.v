// vtest vflags: -ownership
module contextservertypes

import json2

fn test_protocol_versions_and_typed_method_bindings() {
	for version in [version_2024_11_05, version_2025_03_26, 'unknown', '2026-01-01'] {
		assert !requires_protocol_version_header(&version)
	}
	for version in [version_2025_06_18, latest_protocol_version] {
		assert requires_protocol_version_header(&version)
	}
	assert initialize_request().method == 'initialize'
	assert call_tool_request().method == 'tools/call'
	assert resources_unsubscribe_request().method == 'resources/unsubscribe'
	assert resources_subscribe_request().method == 'resources/subscribe'
	assert resources_read_request().method == 'resources/read'
	assert resources_list_request().method == 'resources/list'
	assert logging_set_level_request().method == 'logging/setLevel'
	assert prompts_get_request().method == 'prompts/get'
	assert prompts_list_request().method == 'prompts/list'
	assert completion_complete_request().method == 'completion/complete'
	assert ping_request().method == 'ping'
	assert list_tools_request().method == 'tools/list'
	assert list_resource_templates_request().method == 'resources/templates/list'
	assert list_roots_request().method == 'roots/list'
	assert initialized_notification().method == 'notifications/initialized'
	assert progress_notification().method == 'notifications/progress'
	assert message_notification().method == 'notifications/message'
	assert cancelled_notification().method == 'notifications/cancelled'
	assert resources_updated_notification().method == 'notifications/resources/updated'
	assert resources_list_changed_notification().method == 'notifications/resources/list_changed'
	assert tools_list_changed_notification().method == 'notifications/tools/list_changed'
	assert prompts_list_changed_notification().method == 'notifications/prompts/list_changed'
	assert roots_list_changed_notification().method == 'notifications/roots/list_changed'
}

fn test_tool_response_text_borrow_mixed_content_and_structured_payload() {
	source := '{"content":[{"type":"text","text":"first"},{"type":"image","data":"aGVsbG8=","mimeType":"image/png"},{"type":"text","text":"✓"},{"type":"audio","data":"x","mimeType":"audio/wav"},{"type":"resource","resource":{"uri":"file:///tmp/a"}},{"type":"resource_link","uri":"https://example.com/a","name":"link","title":"Title","description":"Description","mimeType":"text/plain"}],"isError":false,"structuredContent":{"ok":true},"_meta":{"trace":"id"}}'
	response := call_tool_response_from_json(&source) or { panic(err) }
	assert response.text_contents() == 'first✓'
	first := response.content[0].text() or { panic('text missing') }
	assert *first == 'first'
	assert response.content[1].text() == none
	assert response.content[5].kind == .resource_link
	assert (response.content[5].link_mime_type or { '' }) == 'text/plain'
	encoded := response.to_json()
	assert encoded.contains('"isError":false')
	assert encoded.contains('"structuredContent":{"ok":true}')
	assert encoded.contains('"_meta":{"trace":"id"}')
	reparsed := call_tool_response_from_json(&encoded) or { panic(err) }
	assert reparsed.text_contents() == response.text_contents()
	assert reparsed.content.len == 6
	empty := CallToolResponse{}
	assert empty.text_contents() == ''
}

fn test_message_content_tags_annotations_and_required_fields() {
	sources := [
		'{"type":"text","text":"hi","annotations":{"audience":["user","assistant"],"priority":0}}',
		'{"type":"image","data":"img","mimeType":"image/png"}',
		'{"type":"audio","data":"audio","mimeType":"audio/wav"}',
		'{"type":"resource","resource":{"uri":"file:///a","mimeType":"text/plain"},"annotations":{}}',
	]
	for i, source in sources {
		value := message_content_from_json(&source) or { panic(err) }
		encoded := value.to_json()
		restored := message_content_from_json(&encoded) or { panic(err) }
		assert int(restored.kind) == i
		if i == 0 {
			ann := restored.annotations or { panic('annotations missing') }
			audience := ann.audience or { panic('audience missing') }
			assert audience == [Role.user, .assistant]
			assert (ann.priority or { -1 }) == 0
		}
	}
	for source in ['{"type":"image","data":"x"}', '{"type":"unknown"}', '{"text":"x"}',
		'{"type":"text","text":42}'] {
		if _ := message_content_from_json(&source) {
			assert false
		}
	}
}

fn test_completion_untagged_order_context_and_false_option() {
	source := '{"ref":{"type":"ref/resource","name":"p","uri":"file:///a"},"argument":{"name":"arg","value":"a"},"context":{"arguments":{"one":"value"}},"_meta":{"n":1}}'
	params := completion_complete_params_from_json(&source) or { panic(err) }
	// The Rust untagged enum tries Prompt first; the type value is its own enum.
	assert params.reference.kind == .prompt
	assert params.reference.prompt.ty == .resource
	assert params.to_json().contains('"ref":{"type":"ref/resource","name":"p"}')
	context := params.context or { panic('missing context') }
	args := (context.arguments or { panic('missing arguments') }).clone()
	assert args['one'] == 'value'
	resource := '{"type":"ref/resource","uri":"file:///a"}'
	reference := completion_reference_from_json(&resource) or { panic(err) }
	assert reference.kind == .resource
	reply := '{"completion":{"values":["a","b"],"total":0,"hasMore":false}}'
	result := completion_complete_response_from_json(&reply) or { panic(err) }
	assert result.to_json().contains('"hasMore":false')
	assert result.to_json().contains('"total":0')
	assert !result.to_json().contains('"_meta"')
}

fn test_initialize_capabilities_meta_and_required_fields() {
	source := '{"protocolVersion":"2025-11-25","capabilities":{"roots":{"listChanged":false},"sampling":{},"experimental":{"demo":true}},"clientInfo":{"name":"client","version":"1","title":"Client","description":"Example"},"_meta":{"secret":"opaque"}}'
	params := initialize_params_from_json(&source) or { panic(err) }
	assert params.protocol_version.value == latest_protocol_version
	assert params.client_info.description or { '' } == 'Example'
	encoded := params.to_json()
	assert encoded.contains('"listChanged":false')
	assert encoded.contains('"_meta":{"secret":"opaque"}')
	default_capabilities := ServerCapabilities{}
	assert default_capabilities.to_json() == '{}'
	for invalid_source in ['{}', '{"protocolVersion":"2025-11-25","capabilities":{}}',
		'{"protocolVersion":1,"capabilities":{},"clientInfo":{"name":"c","version":"v"}}'] {
		if _ := initialize_params_from_json(&invalid_source) {
			assert false
		}
	}
	message := '{"level":"notice","data":[true,1,"str",null]}'
	log := message_params_from_json(&message) or { panic(err) }
	assert log.level == .notice
	assert log.to_json().contains('"logger":null')
}

fn test_sampling_preferences_nested_arrays_and_optional_zero() {
	source := '{"messages":[{"role":"user","content":{"type":"text","text":"hello"}}],"modelPreferences":{"hints":[{"name":"model"},{}],"costPriority":0,"speedPriority":1,"intelligencePriority":0.5},"systemPrompt":"system","includeContext":"allServers","temperature":0,"maxTokens":256,"stopSequences":["STOP"],"metadata":{"x":1}}'
	request := create_message_request_from_json(&source) or { panic(err) }
	assert request.messages.len == 1 && request.messages[0].role == .user
	assert request.max_tokens == 256
	encoded := request.to_json()
	assert encoded.contains('"costPriority":0')
	restored := create_message_request_from_json(&encoded) or { panic(err) }
	prefs := restored.model_preferences or { panic('preferences missing') }
	hints := prefs.hints or { panic('hints missing') }
	assert hints.len == 2 && hints[1].name == none
	result_source := '{"role":"assistant","content":{"type":"text","text":"answer"},"model":"m","stopReason":"endTurn"}'
	response := create_message_result_from_json(&result_source) or { panic(err) }
	assert response.role == .assistant && response.content.text == 'answer'
}

fn test_tools_clone_independent_fields_and_optional_false_annotations() {
	source := '{"tools":[{"name":"tool","title":"Title","description":"D","inputSchema":{"type":"object"},"outputSchema":{"type":"array"},"annotations":{"readOnlyHint":false,"destructiveHint":true,"idempotentHint":false,"openWorldHint":true}}],"nextCursor":"next","_meta":{}}'
	response := list_tools_response_from_json(&source) or { panic(err) }
	original := &response.tools[0]
	mut copy := original.clone()
	copy.name = 'changed'.to_owned()
	assert original.name == 'tool'
	assert copy.name == 'changed'
	assert copy.to_json().contains('"readOnlyHint":false')
	assert copy.to_json().contains('"outputSchema":{"type":"array"}')
	assert response.to_json().contains('"nextCursor":"next"')
	minimal := '{"name":"minimal","inputSchema":{}}'
	tool := tool_from_json(&minimal) or { panic(err) }
	assert tool.to_json() == minimal
}

fn test_resources_untagged_text_priority_lists_and_roots() {
	source := '{"contents":[{"uri":"file:///a","text":"hello","blob":"ignored"},{"uri":"file:///b","blob":"YQ==","mimeType":"application/octet-stream"}]}'
	response := resources_read_response_from_json(&source) or { panic(err) }
	assert response.contents[0].kind == .text
	assert response.contents[1].kind == .blob
	assert response.to_json().contains('"text":"hello"')
	assert !response.to_json().contains('ignored')
	templates := '{"resourceTemplates":[{"uriTemplate":"file:///{path}","name":"f","title":"File","mimeType":"text/plain"}]}'
	list := list_resource_templates_response_from_json(&templates) or { panic(err) }
	assert list.resource_templates[0].uri_template == 'file:///{path}'
	assert list.to_json().contains('"resourceTemplates"')
	roots_source := '{"roots":[{"uri":"file:///workspace","name":"project"}]}'
	roots := list_roots_response_from_json(&roots_source) or { panic(err) }
	assert roots.roots[0].uri.value == 'file:///workspace'
	relative_uri := '{"uri":"relative","name":"bad"}'
	if _ := root_from_json(&relative_uri) {
		assert false
	}
}

fn test_progress_request_ids_and_untagged_notifications() {
	token_source := '  "job" \n'
	token := progress_token_from_json(&token_source) or { panic(err) }
	assert token.kind == .string && token.string_value == 'job'
	number_source := ' 1.25 '
	number := progress_token_from_json(&number_source) or { panic(err) }
	assert number.kind == .number && number.number_value == 1.25
	progress_source := '{"progressToken":"job","progress":0,"message":"Starting","total":10,"_meta":{"trace":1}}'
	progress := progress_params_from_json(&progress_source) or { panic(err) }
	notification := ClientNotification{ kind: .progress, progress: progress }
	assert notification.to_json().contains('"progressToken":"job"')
	assert ClientNotification{ kind: .initialized }.to_json() == 'null'
	assert ClientNotification{ kind: .roots_list_changed }.to_json() == 'null'
	for source in ['{"requestId":42,"reason":"cancel"}', '{"requestId":"job"}'] {
		cancelled := cancelled_params_from_json(&source) or { panic(err) }
		encoded := cancelled.to_json()
		assert encoded == source
	}
	bad_id := '2147483648'
	if _ := request_id_from_json(&bad_id) {
		assert false
	}
}

fn test_prompt_titles_arguments_and_map_payloads() {
	source := '{"prompts":[{"name":"p","title":"Prompt","arguments":[{"name":"arg","title":"Argument","required":false}]}],"nextCursor":"n"}'
	list := prompts_list_response_from_json(&source) or { panic(err) }
	assert list.prompts.len == 1
	assert list.to_json().contains('"required":false')
	get_source := '{"name":"p","arguments":{"arg":"value"},"_meta":{"x":false}}'
	params := prompts_get_params_from_json(&get_source) or { panic(err) }
	assert params.to_json() == get_source
	tool_source := '{"name":"tool","arguments":null}'
	tool := call_tool_params_from_json(&tool_source) or { panic(err) }
	assert tool.to_json() == '{"name":"tool"}'
	opaque := '{"name":"tool","arguments":{"nested":[1,true,null]}}'
	call := call_tool_params_from_json(&opaque) or { panic(err) }
	assert call.to_json() == opaque
	// JSON values are owned; this read leaves the original DTO available.
	if argument := call.arguments {
		assert json2.encode(argument).contains('nested')
	}
	assert call.name == 'tool'
}
