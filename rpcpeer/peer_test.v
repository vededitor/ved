// vtest vflags: -ownership -gc none
module rpcpeer

import sync.arc

struct ReleaseCounter {
	count arc.Atomic[int]
}

fn (mut release ReleaseCounter) release(id u64) {
	_ = id
	release.count.add(1)
}

fn weak_alive(weak &arc.Weak[NativeHandle]) bool {
	if mut owner := weak.upgrade() {
		owner.drop()
		return true
	}
	return false
}

struct TestChannel {
	sender   arc.Weak[NativeHandle]
	receiver arc.Weak[NativeHandle]
	capacity int
mut:
	messages   []Message
	deliveries []Delivery
}

struct TestTrace {}

fn (trace &TestTrace) emit(event LogEvent) { _ = event }

struct TestRuntime {
mut:
	channels      []TestChannel
	released      arc.Atomic[int] = arc.new_atomic(0)
	written       []Message
	reads         []Message
	write_pending bool
	write_error   string
	read_error    string
	send_fails    bool
}

fn (mut runtime TestRuntime) trace_sink() TraceSink { return TestTrace{} }

fn (mut runtime TestRuntime) handle(id u64) arc.Arc[NativeHandle] {
	return native_handle(id, ReleaseCounter{ count: runtime.released.clone() })
}

fn (mut runtime TestRuntime) channel(kind ChannelKind, capacity int) ChannelPair {
	index := runtime.channels.len
	sender := runtime.handle(u64(index * 2))
	receiver := runtime.handle(u64(index * 2 + 1))
	runtime.channels << TestChannel{
		sender:   sender.downgrade()
		receiver: receiver.downgrade()
		capacity: if kind == .bounded {
			capacity
		} else {
			0
		}
	}
	return ChannelPair{ sender: sender, receiver: receiver }
}

fn (mut runtime TestRuntime) send_delivery(sender &arc.Arc[NativeHandle], delivery Delivery) bool {
	index := int(sender.get().id / 2)
	if !weak_alive(&runtime.channels[index].receiver) { return false }
	runtime.channels[index].deliveries << delivery
	return true
}

fn (mut runtime TestRuntime) poll_delivery(receiver &arc.Arc[NativeHandle]) DeliveryPoll {
	index := int(receiver.get().id / 2)
	if runtime.channels[index].deliveries.len > 0 {
		return DeliveryPoll{ state: .ready, values: [runtime.channels[index].deliveries.pop_left()] }
	}
	return DeliveryPoll{
		state: if !weak_alive(&runtime.channels[index].sender) {
			.closed
		} else {
			.pending
		}
	}
}

fn (mut runtime TestRuntime) send_message(sender &arc.Arc[NativeHandle], message Message) bool {
	if runtime.send_fails { return false }
	index := int(sender.get().id / 2)
	if !weak_alive(&runtime.channels[index].receiver) { return false }
	runtime.channels[index].messages << message
	return true
}

fn (mut runtime TestRuntime) poll_message(receiver &arc.Arc[NativeHandle]) MessagePoll {
	index := int(receiver.get().id / 2)
	if runtime.channels[index].messages.len > 0 {
		return MessagePoll{ state: .ready, values: [runtime.channels[index].messages.pop_left()] }
	}
	return MessagePoll{
		state: if !weak_alive(&runtime.channels[index].sender) {
			.closed
		} else {
			.pending
		}
	}
}

fn (mut runtime TestRuntime) poll_barrier(receiver &arc.Arc[NativeHandle]) Poll {
	return if !weak_alive(&runtime.channels[int(receiver.get().id / 2)].sender) {
		.closed
	} else {
		.pending
	}
}

fn (mut runtime TestRuntime) begin_write(transport &arc.Arc[NativeHandle], message Message) ! {
	_ = transport
	runtime.written << message
}

fn (mut runtime TestRuntime) poll_write(transport &arc.Arc[NativeHandle]) !Poll {
	_ = transport
	if runtime.write_error.len > 0 { return error(runtime.write_error.clone()) }
	return if runtime.write_pending { .pending } else { .ready }
}

fn (mut runtime TestRuntime) poll_read(transport &arc.Arc[NativeHandle]) !MessagePoll {
	_ = transport
	if runtime.read_error.len > 0 { return error(runtime.read_error.clone()) }
	if runtime.reads.len > 0 {
		return MessagePoll{ state: .ready, values: [runtime.reads.pop_left()] }
	}
	return MessagePoll{}
}

fn (mut runtime TestRuntime) poll_incoming_send(sender &arc.Arc[NativeHandle], message &Message) !Poll {
	index := int(sender.get().id / 2)
	if !weak_alive(&runtime.channels[index].receiver) { return .closed }
	if runtime.channels[index].capacity > 0 && runtime.channels[index].messages.len >= runtime.channels[index].capacity {
		return .pending
	}
	runtime.channels[index].messages << Message{ kind: message.kind, envelope: message.envelope.clone(), received_at: message.received_at }
	return .ready
}

fn (mut runtime TestRuntime) build_typed_envelope(sender PeerId, received_at u64, envelope Envelope) ?TypedEnvelope {
	if envelope.payload.type_name == 'Unknown' { return none }
	return TypedEnvelope{
		message_id:         envelope.id
		sender_id:          sender
		received_at:        received_at
		original_sender_id: envelope.original_sender_id
		payload:            envelope.payload
	}
}

fn new_connection(peer &Peer, mut runtime TestRuntime) AddedConnection {
	transport := runtime.handle(10000)
	return peer.add_connection(transport, 0, mut runtime)
}

fn response_message(id u32, replying_to u32, kind PayloadKind, name string) Message {
	return Message{
		envelope:    Envelope{
			id:            id
			responding_to: replying_to
			payload:       Payload{ kind: kind, type_name: name, error_message: 'failed' }
		}
		received_at: 77
	}
}

fn test_identifiers_epoch_atomic_message_ids_and_shared_state() {
	mut runtime := TestRuntime{}
	peer := new(9)
	mut first := new_connection(&peer, mut runtime)
	second := new_connection(&peer, mut runtime)
	assert first.id == ConnectionId{9, 0}
	assert second.id == ConnectionId{9, 1}
	assert from_peer_id(first.id.to_peer_id()) == first.id
	assert first.id.str() == '9/0'
	clone := peer.clone()
	assert arc.ptr_eq(&peer.owner, &clone.owner)
	peer.send(first.id, Payload{ type_name: 'One' }, mut runtime)!
	clone.send(first.id, Payload{ type_name: 'Two' }, mut runtime)!
	mut a := runtime.poll_message(&first.io.outgoing)
	mut b := runtime.poll_message(&first.io.outgoing)
	assert a.values.pop().envelope.id == 0
	assert b.values.pop().envelope.id == 1
	assert peer.connection_state(first.id)!.next_message_id.load() == 2
	peer.disconnect(second.id)
	peer.connection_state(second.id) or { assert err.msg() == 'no such connection: 9/1' }
}

fn test_sends_forwarding_receipts_and_controls() {
	mut runtime := TestRuntime{}
	peer := new(1)
	added := new_connection(&peer, mut runtime)
	peer.forward_send(ConnectionId{7, 8}, added.id, Payload{ type_name: 'Forward' }, mut runtime)!
	peer.send_dynamic(added.id, Envelope{ id: 99, payload: Payload{ type_name: 'Dynamic' } }, mut runtime)!
	receipt := Receipt{ sender_id: added.id.to_peer_id(), message_id: 42 }
	peer.respond(receipt, Payload{ type_name: 'Response' }, mut runtime)!
	peer.end_stream(receipt, mut runtime)!
	peer.respond_with_error(receipt, Payload{ kind: .rpc_error, error_code: 2 }, mut runtime)!
	name := 'Unimplemented'
	peer.respond_with_unhandled_message(added.id, 43, &name, mut runtime)!
	mut event := runtime.poll_message(&added.io.outgoing)
	assert event.values[0].envelope.original_sender_id or { PeerId{} } == PeerId{7, 8}
	event = runtime.poll_message(&added.io.outgoing)
	assert event.values[0].envelope.id == 99
	event = runtime.poll_message(&added.io.outgoing)
	assert event.values[0].envelope.responding_to or { u32(0) } == 42
	event = runtime.poll_message(&added.io.outgoing)
	assert event.values[0].envelope.payload.kind == .end_stream
	event = runtime.poll_message(&added.io.outgoing)
	assert event.values[0].envelope.payload.error_code == 2
	event = runtime.poll_message(&added.io.outgoing)
	assert event.values[0].envelope.payload.error_message == 'message Unimplemented was not handled'
}

fn test_unary_response_barrier_preserves_notification_order() {
	mut runtime := TestRuntime{}
	peer := new(2)
	mut added := new_connection(&peer, mut runtime)
	mut request := peer.request_envelope(added.id, Request{ payload: Payload{ type_name: 'Request' }, response_type: 'Answer' }, mut runtime)
	assert !request.poll(mut runtime)!.ready
	runtime.send_message(&added.io.incoming, response_message(50, 0, .data, 'Answer'))
	runtime.send_message(&added.io.incoming, Message{ envelope: Envelope{ id: 51, payload: Payload{ type_name: 'Notice' } } })
	assert added.incoming.next(mut runtime)!.state == .pending
	assert added.incoming.next(mut runtime)!.state == .pending
	mut result := request.poll(mut runtime)!
	assert result.ready
	value := result.envelopes.pop()
	assert value.message_id == 50
	assert value.received_at == 77
	assert value.sender_id == added.id.to_peer_id()
	mut notice := added.incoming.next(mut runtime)!
	assert notice.state == .ready
	assert notice.envelopes.pop().message_id == 51
}

fn test_response_type_rpc_error_and_unknown_response() {
	mut runtime := TestRuntime{}
	peer := new(3)
	mut added := new_connection(&peer, mut runtime)
	mut request := peer.request(added.id, Request{ payload: Payload{ type_name: 'Request' }, response_type: 'Expected' }, mut runtime)
	runtime.send_message(&added.io.incoming, response_message(50, 0, .data, 'Wrong'))
	added.incoming.next(mut runtime)!
	request.poll(mut runtime) or { assert err.msg().contains('wrong type') }
	mut failed := peer.request_dynamic(added.id, Envelope{}, 'Request', mut runtime)
	runtime.send_message(&added.io.incoming, response_message(51, 1, .rpc_error, 'Error'))
	added.incoming.next(mut runtime)!
	failed.poll(mut runtime) or { assert err.msg() == 'RPC request Request failed: failed' }
	runtime.send_message(&added.io.incoming, response_message(52, 999, .data, 'Unmatched'))
	assert added.incoming.next(mut runtime)!.state == .pending
}

fn test_stream_data_terminal_and_cleanup() {
	mut runtime := TestRuntime{}
	peer := new(4)
	mut added := new_connection(&peer, mut runtime)
	mut future := peer.request_stream(added.id, Request{ payload: Payload{ type_name: 'Request' }, response_type: 'Part' }, mut runtime)
	mut stream := future.start()!
	state := peer.connection_state(added.id)!
	assert state.stream_responses.get().len() == 1
	runtime.send_message(&added.io.incoming, response_message(70, 0, .data, 'Part'))
	added.incoming.next(mut runtime)!
	assert stream.poll(mut runtime)!.state == .ready
	runtime.send_message(&added.io.incoming, response_message(71, 0, .end_stream, 'EndStream'))
	added.incoming.next(mut runtime)!
	assert state.stream_responses.get().len() == 0
	assert stream.poll(mut runtime)!.state == .closed
	assert stream.poll(mut runtime)!.state == .closed
}

fn test_stream_drop_and_abandoned_unstarted_consumer() {
	mut runtime := TestRuntime{}
	peer := new(5)
	mut added := new_connection(&peer, mut runtime)
	state := peer.connection_state(added.id)!
	{
		mut future := peer.request_stream_dynamic(added.id, Envelope{}, 'Stream', mut runtime)
		stream := future.start()!
		assert stream.message_id == 0
		assert state.stream_responses.get().len() == 1
	}
	assert state.stream_responses.get().len() == 0
	{
		future := peer.request_stream_dynamic(added.id, Envelope{}, 'Stream', mut runtime)
		assert future.message_id == 1
	}
	assert state.stream_responses.get().len() == 1
	runtime.send_message(&added.io.incoming, response_message(70, 1, .data, 'Part'))
	added.incoming.next(mut runtime)!
	assert state.stream_responses.get().len() == 0
}

fn test_stream_send_failure_rolls_back_and_closed_requests_fail() {
	mut runtime := TestRuntime{}
	peer := new(6)
	mut added := new_connection(&peer, mut runtime)
	runtime.send_fails = true
	mut future := peer.request_stream_dynamic(added.id, Envelope{}, 'Stream', mut runtime)
	future.start() or { assert err.msg() == 'connection was closed' }
	assert peer.connection_state(added.id)!.stream_responses.get().len() == 0
	mut unary := peer.request_dynamic(added.id, Envelope{}, 'Unary', mut runtime)
	unary.poll(mut runtime) or { assert err.msg() == 'connection was closed' }
	assert peer.connection_state(added.id)!.responses.get().len() == 1
	response_table := added.io.responses.clone()
	added.io.finish()
	assert !response_table.get().is_open()
	mut missing := peer.request_dynamic(added.id, Envelope{}, 'Unary', mut runtime)
	missing.poll(mut runtime) or { assert err.msg().contains('no such connection') }
}

fn test_io_keepalive_receive_refresh_and_ready_write_priority() {
	mut runtime := TestRuntime{}
	peer := new(7)
	mut added := new_connection(&peer, mut runtime)
	assert added.io.next_deadline() == 0
	assert !added.io.poll(0, mut runtime)!
	assert added.io.next_deadline() == 1000
	assert !added.io.poll(1000, mut runtime)!
	assert runtime.written[0].kind == .ping
	assert added.io.keepalive_at == 2000
	runtime.reads << Message{ kind: .pong, received_at: 1999 }
	assert !added.io.poll(1999, mut runtime)!
	assert added.io.receive_at == 11999
	peer.send(added.id, Payload{ type_name: 'Message' }, mut runtime)!
	runtime.write_pending = true
	assert !added.io.poll(2000, mut runtime)!
	assert added.io.next_deadline() == 4000
	runtime.write_pending = false
	assert !added.io.poll(4000, mut runtime)!
	assert added.io.keepalive_at == 5000
}

fn test_io_write_timeout_and_receiver_errors_close_connections() {
	mut runtime := TestRuntime{}
	peer := new(8)
	mut added := new_connection(&peer, mut runtime)
	peer.send(added.id, Payload{}, mut runtime)!
	runtime.write_pending = true
	assert !added.io.poll(0, mut runtime)!
	added.io.poll(2000, mut runtime) or { assert err.msg() == 'timed out writing message' }
	assert added.io.finished
	peer.connection_state(added.id) or { assert err.msg().contains('no such connection') }
	mut other := new_connection(&peer, mut runtime)
	runtime.read_error = 'read failed'
	other.io.poll(0, mut runtime) or { assert err.msg().contains('error reading rpc message from socket') }
	assert other.io.finished
}

fn test_io_receive_timeout_and_bounded_backpressure() {
	mut runtime := TestRuntime{}
	peer := new(9)
	mut timed := new_connection(&peer, mut runtime)
	assert !timed.io.poll(0, mut runtime)!
	timed.io.poll(10000, mut runtime) or { assert err.msg() == 'delay between messages too long' }
	mut added := new_connection(&peer, mut runtime)
	for index in 0 .. incoming_buffer_size + 1 {
		runtime.reads << Message{ envelope: Envelope{ id: u32(index), payload: Payload{ type_name: 'Notify' } } }
	}
	assert !added.io.poll(0, mut runtime)!
	assert runtime.channels[int(added.io.incoming.get().id / 2)].messages.len == incoming_buffer_size
	assert added.io.processing.len == 1
	added.io.poll(2000, mut runtime) or { assert err.msg() == 'timed out processing incoming message' }
}

fn test_stream_connection_shutdown_and_native_release() {
	mut runtime := TestRuntime{}
	peer := new(10)
	mut added := new_connection(&peer, mut runtime)
	mut future := peer.request_stream_dynamic(added.id, Envelope{}, 'Stream', mut runtime)
	mut stream := future.start()!
	added.io.finish()
	stream.poll(mut runtime) or { assert err.msg() == 'connection closed' }
	assert stream.poll(mut runtime)!.state == .closed
	assert runtime.released.load() > 0
}

struct TestSerializer {}

fn (mut serializer TestSerializer) serialize_peer(type_name &string, declared_fields int, field_name &string, connections []ConnectionSnapshot) !string {
	assert *type_name == 'Peer'
	assert declared_fields == 2
	assert *field_name == 'connections'
	return connections.len.str()
}

fn test_serialize_and_teardown() {
	mut runtime := TestRuntime{}
	peer := new(11)
	first := new_connection(&peer, mut runtime)
	second := new_connection(&peer, mut runtime)
	assert first.id != second.id
	mut serializer := TestSerializer{}
	assert peer.serialize(mut serializer)! == '2'
	peer.teardown()
	assert peer.serialize(mut serializer)! == '0'
}

fn test_cancelled_io_and_request_release_every_native_endpoint() {
	mut runtime := TestRuntime{}
	{
		peer := new(12)
		{
			added := new_connection(&peer, mut runtime)
			future := peer.request_dynamic(added.id, Envelope{}, 'Request', mut runtime)
			assert !future.finished
		}
	}
	assert runtime.released.load() == runtime.channels.len * 2 + 1
}

fn test_disconnect_closes_outgoing_and_ping_timeout() {
	mut runtime := TestRuntime{}
	peer := new(13)
	mut added := new_connection(&peer, mut runtime)
	peer.disconnect(added.id)
	assert added.io.poll(0, mut runtime)!
	mut ping := new_connection(&peer, mut runtime)
	assert !ping.io.poll(0, mut runtime)!
	runtime.write_pending = true
	assert !ping.io.poll(1000, mut runtime)!
	ping.io.poll(3000, mut runtime) or {
		assert err.msg() == 'timed out sending keepalive'
		return
	}
	assert false
}

fn test_stream_error_removes_channel_and_wrong_type_keeps_stream() {
	mut runtime := TestRuntime{}
	peer := new(14)
	mut added := new_connection(&peer, mut runtime)
	mut future := peer.request_stream(added.id, Request{ payload: Payload{ type_name: 'Streaming' }, response_type: 'Expected' }, mut runtime)
	mut stream := future.start()!
	state := peer.connection_state(added.id)!
	runtime.send_message(&added.io.incoming, response_message(30, 0, .data, 'Wrong'))
	added.incoming.next(mut runtime)!
	stream.poll(mut runtime) or { assert err.msg().contains('wrong type') }
	assert state.stream_responses.get().len() == 1
	runtime.send_message(&added.io.incoming, response_message(31, 0, .rpc_error, 'Error'))
	added.incoming.next(mut runtime)!
	assert state.stream_responses.get().len() == 0
	stream.poll(mut runtime) or { assert err.msg() == 'RPC request Streaming failed: failed' }
	assert stream.poll(mut runtime)!.state == .closed
}

fn test_structured_rpc_error_keeps_code_and_tags() {
	mut runtime := TestRuntime{}
	peer := new(15)
	mut added := new_connection(&peer, mut runtime)
	mut future := peer.request_dynamic(added.id, Envelope{}, 'Load', mut runtime)
	runtime.send_message(&added.io.incoming, Message{
		envelope: Envelope{
			id:            9
			responding_to: 0
			payload:       Payload{ kind: .rpc_error, error_code: 5, error_message: 'forbidden', error_tags: ['scope=project'] }
		}
	})
	added.incoming.next(mut runtime)!
	future.poll(mut runtime) or {
		assert err.code() == 5
		assert err.msg() == 'RPC request Load failed: forbidden scope=project'
		assert err is RpcError
		if err is RpcError {
			structured := err.structured()
			scope := 'scope'
			assert structured.error_code() == .forbidden
			assert structured.error_tag(&scope) or { panic('missing scope') } == 'project'
			assert structured.to_proto().message == 'forbidden'
		}
		return
	}
	assert false
}

fn test_delayed_first_io_poll_arms_relative_timers() {
	mut runtime := TestRuntime{}
	peer := new(16)
	mut added := new_connection(&peer, mut runtime)
	assert added.io.next_deadline() == 0
	assert !added.io.poll(30000, mut runtime)!
	assert runtime.written.len == 0
	assert added.io.keepalive_at == 31000
	assert added.io.receive_at == 40000
	assert !added.io.poll(31000, mut runtime)!
	assert runtime.written.len == 1
	assert runtime.written[0].kind == .ping
}

fn test_incoming_stream_drains_queued_messages_then_reports_closed() {
	mut runtime := TestRuntime{}
	peer := new(17)
	mut added := new_connection(&peer, mut runtime)
	assert added.incoming.next(mut runtime)!.state == .pending
	assert runtime.send_message(&added.io.incoming, Message{ envelope: Envelope{ payload: Payload{ type_name: 'Notification' } } })
	added.io.finish()
	mut event := added.incoming.next(mut runtime)!
	assert event.state == .ready
	assert event.envelopes[0].payload.type_name == 'Notification'
	assert added.incoming.next(mut runtime)!.state == .closed
	assert added.incoming.next(mut runtime)!.state == .closed
}

fn test_stream_table_retention_and_temporary_upgrade_cleanup() {
	mut runtime := TestRuntime{}
	weak := exercise_stream_table_retention(mut runtime)!
	assert weak.upgrade() == none
}

fn exercise_stream_table_retention(mut runtime TestRuntime) !arc.Weak[ResponseTable] {
	peer := new(18)
	mut added := new_connection(&peer, mut runtime)
	weak := added.io.streams.downgrade()
	baseline := added.io.streams.strong_count()
	mut future := peer.request_stream_dynamic(added.id, Envelope{}, 'Stream', mut runtime)
	assert added.io.streams.strong_count() == baseline + 1
	mut stream := future.start()!
	assert added.io.streams.strong_count() == baseline
	stream.remove_channel()
	assert added.io.streams.strong_count() == baseline
	assert stream.poll(mut runtime)!.state == .closed
	assert added.io.streams.strong_count() == baseline
	return weak
}
