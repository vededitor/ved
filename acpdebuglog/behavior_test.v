// vtest vflags: -ownership
module acpdebuglog

import sync.arc

fn test_validated_initialization_and_backlog_eviction() {
	log := new()
	request := '{"jsonrpc":"2.0","id":"initialize","method":"initialize","params":{}}'
	response := '{"jsonrpc":"2.0","id":"initialize","result":{"protocolVersion":2}}'
	log.record_line(.outgoing, &request)
	log.record_line(.incoming, &response)
	noise := '{"jsonrpc":"2.0","method":"noise"}'
	for _ in 0 .. max_debug_backlog_messages { log.record_line(.incoming, &noise) }
	result := log.initialization_response() or { panic('initialization') }
	assert (result.value or { panic('result') }).contains('protocolVersion')
	assert ((log.initialization_response() or { panic('repeat') }).value or { panic('result') }).contains('protocolVersion')
	replacement := '{"jsonrpc":"2.0","id":"initialize","result":"must not replace"}'
	log.record_line(.incoming, &replacement)
	assert ((log.initialization_response() or { panic('retained') }).value or { panic('result') }).contains('protocolVersion')
	subscription := log.subscribe()
	assert subscription.backlog.len == max_debug_backlog_messages
	assert subscription.backlog[0].kind == .notification
}

fn test_malformed_first_response_is_never_replaced() {
	request := '{"jsonrpc":"2.0","id":1,"method":"initialize"}'
	valid := '{"jsonrpc":"2.0","id":1,"result":{}}'
	for bad in ['{"id":1,"result":{}}', '[{"jsonrpc":"2.0","id":1,"result":{}}]',
		'{"jsonrpc":"2.0","id":1,"result":{},"error":{}}'] {
		log := new()
		log.record_line(.outgoing, &request)
		log.record_line(.incoming, &bad)
		log.record_line(.incoming, &valid)
		assert log.initialization_response() == none
	}
}

fn test_subscription_live_messages_and_shared_log() {
	log := new()
	copy := log.clone()
	subscription := log.subscribe()
	line := '{"jsonrpc":"2.0","method":"session/update","params":{"retain":[null,7]}}'
	copy.record_line(.incoming, &line)
	message := subscription.receiver.try_recv() or { panic('live') }
	assert message.kind == .notification
	assert message.text_value() == 'session/update'
	assert (message.params or { panic('params') }).contains('retain')
	assert subscription.receiver.try_recv() == none
}

fn test_trailing_stderr_ignores_client_writes() {
	log := new()
	first := 'startup error'
	second := 'detail'
	outgoing := '{"method":"cancel"}'
	incoming := '{"method":"initialized"}'
	log.record_line(.stderr, &first)
	log.record_line(.outgoing, &outgoing)
	log.record_line(.stderr, &second)
	assert log.trailing_stderr() or { panic('stderr') } == 'startup error\ndetail'
	log.record_line(.incoming, &incoming)
	assert log.trailing_stderr() == none
}

fn test_batch_filtering_and_runtime_error_payloads() {
	line := '[null,[{}],{"jsonrpc":"2.0","id":{},"method":"bad"},{"jsonrpc":"2.0","id":null,"error":{"code":-32999,"message":"Runtime","data":{"retain":[null,false]}}}]'
	messages := parse_line(.incoming, &line)
	assert messages.len == 1 && !messages[0].valid_envelope
	assert messages[0].message.id == 'null'
	failure := messages[0].message.result.failure or { panic('failure') }
	assert failure.code == -32999 && failure.message == 'Runtime'
	assert (failure.data or { panic('data') }).contains('retain')
}

fn test_exact_integer_ids_and_error_decode_limits() {
	log := new()
	request := '{"jsonrpc":"2.0","id":9007199254740993,"method":"initialize"}'
	other := '{"jsonrpc":"2.0","id":9007199254740992,"result":false}'
	response := '{"jsonrpc":"2.0","id":9007199254740993,"result":null}'
	log.record_line(.outgoing, &request)
	log.record_line(.incoming, &other)
	assert log.initialization_response() == none
	log.record_line(.incoming, &response)
	result := log.initialization_response() or { panic('response') }
	assert result.value or { panic('explicit null') } == 'null'
	log.record_line(.incoming, &other)
	assert (log.initialization_response() or { panic('retained response') }).value or { panic('null') } == 'null'
	for invalid in ['1.0', '1e0', '-0', '9223372036854775808', '-9223372036854775809', 'true',
		'[]'] {
		line := '{"id":${invalid},"result":null}'
		assert parse_line(.incoming, &line).len == 0
	}
	for invalid_code in ['2147483648', '-2147483649', '-0', '1.5', 'true'] {
		line := '{"id":1,"error":{"code":${invalid_code},"message":"bad"}}'
		messages := parse_line(.incoming, &line)
		failure := messages[0].message.result.failure or { panic('failure') }
		assert failure.code == -32603 && failure.message == 'Internal error'
		assert (failure.data or { panic('fallback data') }).starts_with('"')
	}
	null_data := '{"id":0,"error":{"code":-32099,"message":"custom","data":null}}'
	messages := parse_line(.incoming, &null_data)
	assert (messages[0].message.result.failure or { panic('error') }).data == none
}

fn consumed_messages_probe() arc.Weak[string] {
	log := new()
	text := arc.new('release this message'.to_owned())
	probe := text.downgrade()
	parsed := [ParsedMessage{ message: Message{ direction: .incoming, kind: .notification, text: text.clone() } }]
	log.record_messages(parsed)
	return probe
}

fn record_line_probe() arc.Weak[string] {
	log := new()
	subscription := log.subscribe()
	line := '{"method":"release this mailbox"}'
	log.record_line(.incoming, &line)
	message := subscription.receiver.try_recv() or { panic('message') }
	return message.text.downgrade()
}

fn queued_subscription_probe() arc.Weak[string] {
	log := new()
	close_subscription_scope(&log)
	subscription := log.subscribe()
	text := arc.new('queued without being received'.to_owned())
	probe := text.downgrade()
	log.record_messages([ParsedMessage{ message: Message{ direction: .incoming, kind: .notification, text: text.clone() } }])
	assert subscription.backlog.len == 0
	return probe
}

fn close_subscription_scope(log &DebugLog) {
	subscription := log.subscribe()
	assert subscription.backlog.len == 0
}

fn initialization_response_probe() arc.Weak[string] {
	log := new()
	request := '{"jsonrpc":"2.0","id":1,"method":"initialize"}'
	log.record_line(.outgoing, &request)
	text := arc.new('response storage'.to_owned())
	probe := text.downgrade()
	log.record_messages([ParsedMessage{ valid_envelope: true, message: Message{ direction: .incoming, kind: .response, id: '1', text: text.clone(), result: ResponseResult{ value: 'null' } } }])
	for _ in 0 .. 3 {
		assert (log.initialization_response() or { panic('response') }).value or { panic('value') } == 'null'
	}
	return probe
}

fn test_consumed_arrays_and_subscriptions_release_last_text_owner() {
	consumed := consumed_messages_probe()
	assert consumed.upgrade() == none
	recorded := record_line_probe()
	assert recorded.upgrade() == none
	queued := queued_subscription_probe()
	assert queued.upgrade() == none
	initialization := initialization_response_probe()
	assert initialization.upgrade() == none
}
