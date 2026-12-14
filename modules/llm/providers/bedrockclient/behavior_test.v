// vtest vflags: -ownership
module bedrockclient

fn release(_ u64) {}

fn exhausted(_ u64) Receive { return Receive{ kind: .end } }

fn simple_send(_ u64, request &PreparedRequest) !Stream {
	assert request.inference.max_tokens == none
	return stream(0, release, exhausted)
}

fn test_exact_number_tree_round_trip() {
	document := Document{
		kind:   .object
		object: {
			'values': Document{
				kind:  .array
				array: [
					Document{ kind: .positive, positive: u64(18446744073709551615) },
					Document{ kind: .negative, negative: i64(-9223372036854775807) - 1 },
					Document{ kind: .floating, floating: 0.25 },
					Document{ kind: .boolean, boolean: true },
					Document{ kind: .text, text: 'owned'.to_owned() },
					Document{},
				]
			}
		}
	}
	value := aws_document_to_value(&document)
	values := value.object['values'].array.clone()
	assert values[0].unsigned == u64(18446744073709551615)
	assert values[1].signed == i64(-9223372036854775807) - 1
	assert values[2].floating == 0.25
	assert values[3].boolean && values[4].text == 'owned'
	restored := value_to_aws_document(&value)
	assert restored == document
	positive_signed := value_to_aws_document(&Value{ kind: .signed, signed: 4 })
	assert positive_signed.kind == .positive && positive_signed.positive == 4
	assert value_to_aws_document(&Value{ kind: .invalid_number }).kind == .null_value
	assert aws_document_to_value(&Document{ kind: .negative, negative: 0 }).kind == .unsigned
}

fn test_wire_limit_boundaries_and_error_categories() {
	assert wire_max_tokens(1)! == 1
	assert wire_max_tokens(2147483647)! == 2147483647
	wire_max_tokens(0) or {
		assert err is BedrockError
		assert err.msg() == 'max_tokens 0 must be positive'
	}
	wire_max_tokens(2147483648) or {
		assert err is BedrockError
		assert err.msg().contains('2147483648 exceeds')
	}
	assert map_sdk_error(&SdkFailure{ kind: .validation }).msg() == 'validation error'
	assert map_sdk_error(&SdkFailure{ kind: .validation, message: 'bad' }).msg() == 'bad'
	assert map_sdk_error(&SdkFailure{ kind: .throttling }).kind == .rate_limited
	assert map_sdk_error(&SdkFailure{ kind: .service_unavailable }).kind == .service_unavailable
	assert map_sdk_error(&SdkFailure{ kind: .model_not_ready }).kind == .service_unavailable
	assert map_sdk_error(&SdkFailure{ kind: .access_denied }).msg() == 'access denied'
	assert map_sdk_error(&SdkFailure{ kind: .internal_server }).msg() == 'internal server error'
	assert map_sdk_error(&SdkFailure{ kind: .other_service, context: 'sdk context' }).msg() == 'sdk context'
	assert map_sdk_error(&SdkFailure{ kind: .transport, context: 'transport context' }).kind == .other
}

fn test_all_thinking_variants_and_adaptive_binding_controls() {
	assert thinking_request_fields(&Thinking{ kind: .enabled }).len == 0
	enabled := thinking_request_fields(&Thinking{ kind: .enabled, budget_tokens: 23 })
	assert enabled['thinking'].object['budget_tokens'].positive == 23
	assert enabled['thinking'].object['type'].text == 'enabled'
	adaptive := thinking_request_fields(&Thinking{ kind: .adaptive, effort: .xhigh, binding_controls_beta: 'beta' })
	assert adaptive['thinking'].object['type'].text == 'adaptive'
	assert adaptive['thinking'].object['display'].text == 'summarized'
	assert adaptive['thinking'].object['block_binding'].object['prefix_mismatch_behavior'].text == 'drop_block'
	assert adaptive['anthropic_beta'].array[0].text == 'beta'
	assert adaptive['output_config'].object['effort'].text == 'xhigh'
	plain_adaptive := thinking_request_fields(&Thinking{ kind: .adaptive })
	assert 'anthropic_beta' !in plain_adaptive
	assert 'block_binding' !in plain_adaptive['thinking'].object
	assert plain_adaptive['output_config'].object['effort'].text == 'high'
	off := thinking_request_fields(&Thinking{ kind: .reasoning })
	assert off['reasoning'].object['effort'].text == 'none'
	reason := thinking_request_fields(&Thinking{ kind: .reasoning, reasoning_effort: .low })
	assert reason['reasoning'].object['effort'].text == 'low'
	disabled := thinking_request_fields(&Thinking{ kind: .disabled })
	assert disabled.len == 1 && disabled['thinking'].object['type'].text == 'disabled'
	between := thinking_request_fields(&Thinking{ kind: .between_tools })
	assert between['thinking'].object['type'].text == 'between_tools'
}

fn inspect_send(_ u64, request &PreparedRequest) !Stream {
	assert request.model == 'model'
	assert request.messages.len == 1 && request.messages[0].payload.text == 'message'
	assert (request.tools or { panic('tools missing') }).tools.len == 1
	assert request.inference.max_tokens or { panic('limit missing') } == 99
	assert request.inference.temperature or { panic('temperature missing') } == f32(0.5)
	assert request.inference.top_p or { panic('top p missing') } == f32(0.9)
	assert request.system.len == 2 && request.system[0].payload.text == 'prefix' && request.system[1].payload.text == 'cache'
	guardrail := request.guardrail or { panic('guardrail missing') }
	assert guardrail.identifier == 'guard' && guardrail.version == 'DRAFT'
	assert request.headers['x-extra'] == 'last'
	assert request.headers['invalid'] == ''
	additional := request.additional_fields or { panic('thinking missing') }
	assert additional.object['thinking'].object['type'].text == 'disabled'
	return stream(0, release, exhausted)
}

fn test_request_assembly_preserves_order_and_optional_settings() {
	request := Request{
		model:                'model'
		max_tokens:           99
		messages:             [Message{text_document('message')}]
		tools:                ToolConfiguration{ tools: [Tool{text_document('tool')}] }
		thinking:             Thinking{ kind: .disabled }
		system:               [
			SystemBlock{text_document('prefix')},
			SystemBlock{text_document('cache')},
		]
		temperature:          f32(0.5)
		top_p:                f32(0.9)
		guardrail_identifier: 'guard'
	}
	mut result := stream_completion(client(0, release, inspect_send), request, [
		CustomHeader{'x-extra', 'first'},
		CustomHeader{'invalid', none},
		CustomHeader{'x-extra', 'last'},
	])!
	assert result.next() == none
}

fn inspect_empty(_ u64, request &PreparedRequest) !Stream {
	assert request.tools == none && request.additional_fields == none && request.guardrail == none
	return stream(0, release, exhausted)
}

fn test_empty_tools_omitted_and_absent_guardrail_ignores_version() {
	mut output := stream_completion(client(0, release, inspect_empty), Request{ model: 'model', tools: ToolConfiguration{}, thinking: Thinking{ kind: .enabled }, guardrail_version: 'v1' }, [])!
	assert output.next() == none
	assert output.next() == none
}

struct Counter {
mut:
	count int
}

fn receive(id u64) Receive {
	mut counter := unsafe { &Counter(voidptr(id)) }
	counter.count++
	return match counter.count {
		1 { Receive{ kind: .event, response: Response{text_document('first')} } }
		2 { Receive{ kind: .failure, error_context: 'stream error context' } }
		3 { Receive{ kind: .event, response: Response{text_document('after-error')} } }
		else { Receive{ kind: .end } }
	}
}

fn test_stream_error_is_an_item_and_does_not_end_receiver() {
	mut counter := Counter{}
	mut output := stream(u64(voidptr(&counter)), release, receive)
	assert output.next()?.response?.payload.text == 'first'
	assert output.next()?.error_message? == 'stream error context'
	assert output.next()?.response?.payload.text == 'after-error'
	assert output.next() == none
	assert output.next() == none && counter.count == 4
}

fn denied_send(_ u64, _ &PreparedRequest) !Stream {
	return SdkFailure{ kind: .access_denied, message: 'denied' }
}

fn test_consumed_client_release_on_validation_send_failure_and_success() {
	failed := client(0, release, simple_send)
	weak_validation := failed.native.downgrade()
	stream_completion(failed, Request{ model: 'model', max_tokens: 0 }, []) or { assert err.msg().contains('positive') }
	assert weak_validation.upgrade() == none
	denied := client(0, release, denied_send)
	weak_denied := denied.native.downgrade()
	stream_completion(denied, Request{ model: 'model' }, []) or {
		assert err is BedrockError
		assert err.msg() == 'denied'
	}
	assert weak_denied.upgrade() == none
	successful := client(0, release, simple_send)
	weak_success := successful.native.downgrade()
	mut output := stream_completion(successful, Request{ model: 'model' }, [])!
	assert weak_success.upgrade() == none
	weak_stream := output.native.downgrade()
	output.drop()
	assert weak_stream.upgrade() == none
}
