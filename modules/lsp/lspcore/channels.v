// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

import x.json2

// Both asynchronous channels own every queued value. A sender clone is a real
// shared owner; weak senders cannot revive a channel after its last sender dies.
pub interface Serialization {
mut:
	serialize() string
}

pub struct OutboundMessage implements Drop {
pub mut:
	serialized []string
	pending    []Serialization
}

pub fn serialized_message(message string) OutboundMessage {
	return OutboundMessage{ serialized: [message] }
}

pub fn pending_message(serializer Serialization) OutboundMessage {
	return OutboundMessage{ pending: [serializer] }
}

pub fn (mut message OutboundMessage) serialize() string {
	if message.serialized.len > 0 { return message.serialized.pop() }
	assert message.pending.len == 1
	mut serializer := message.pending.pop()
	result := serializer.serialize()
	drop_owned(serializer)
	return result
}

@[markused]
pub fn (mut message OutboundMessage) drop() {
	message.serialized = []string{}
	for message.pending.len > 0 {
		serializer := message.pending.pop()
		drop_owned(serializer)
	}
	message.pending = []Serialization{}
}

struct NotificationSerialization implements Drop {
mut:
	method string
	params []Payload
}

fn (mut value NotificationSerialization) serialize() string {
	assert value.params.len == 1
	params := value.params.pop()
	result := encode_notification(&value.method, &params)
	drop_owned(params)
	return result
}

fn encode_notification(method &string, params &Payload) string {
	extra := if is_unit(params) { '' } else { ',"params":${params.json}' }
	return '{"jsonrpc":"2.0","method":${json2.encode(*method)}${extra}}'
}

fn encode_request(id &RequestId, method &string, params &Payload) string {
	extra := if is_unit(params) { '' } else { ',"params":${params.json}' }
	return '{"jsonrpc":"2.0","id":${id.encode()},"method":${json2.encode(*method)}${extra}}'
}

fn encode_response(id &RequestId, value &Payload) string {
	return '{"jsonrpc":"2.0","id":${id.encode()},"result":${value.json}}'
}

fn encode_response_error(id &RequestId, error &ResponseError) string {
	return '{"jsonrpc":"2.0","id":${id.encode()},"error":${error.encode()}}'
}

struct QueueState implements Drop {
mut:
	senders        u64  = 1
	receiver_alive bool = true
	closed         bool
	items          []OutboundMessage
}

@[markused]
fn (mut state QueueState) drop() { state.items = []OutboundMessage{} }

pub struct OutboundSender implements IClone, Drop {
mut:
	state SharedCell[QueueState]
}

pub struct OutboundReceiver implements Drop {
mut:
	state SharedCell[QueueState]
}

pub struct WeakOutboundSender implements IClone, Drop {
mut:
	state WeakCell[QueueState]
}

pub struct OutboundChannel {
pub mut:
	senders   []OutboundSender
	receivers []OutboundReceiver
}

pub struct MessagePoll {
pub:
	state StreamState
pub mut:
	messages []OutboundMessage
}

pub fn outbound_channel() OutboundChannel {
	state := shared_cell(QueueState{})
	return OutboundChannel{ senders: [OutboundSender{ state: state.clone() }], receivers: [OutboundReceiver{ state: state }] }
}

pub fn (sender &OutboundSender) clone() OutboundSender {
	mut guard := write_recover(&sender.state)
	mut state := unsafe { guard.get() }
	state.senders++
	release_guard(guard)
	return OutboundSender{ state: sender.state.clone() }
}

pub fn (sender &OutboundSender) downgrade() WeakOutboundSender {
	return WeakOutboundSender{ state: sender.state.downgrade() }
}

pub fn (weak &WeakOutboundSender) clone() WeakOutboundSender {
	return WeakOutboundSender{ state: weak.state.clone() }
}

pub fn (weak &WeakOutboundSender) upgrade() ?OutboundSender {
	state := weak.state.upgrade() or { return none }
	mut guard := write_recover(&state)
	mut value := unsafe { guard.get() }
	if value.senders == 0 {
		release_guard(guard)
		release_shared(state)
		return none
	}
	value.senders++
	release_guard(guard)
	return OutboundSender{ state: state }
}

@[markused]
pub fn (mut weak WeakOutboundSender) drop() { weak.state.core.drop() }

pub fn (sender &OutboundSender) send(message OutboundMessage) ! {
	mut guard := write_recover(&sender.state)
	mut state := unsafe { guard.get() }
	if state.closed || !state.receiver_alive {
		release_guard(guard)
		drop_owned(message)
		return connection_error('channel closed')
	}
	state.items << message
	release_guard(guard)
}

pub fn (sender &OutboundSender) close() {
	mut guard := write_recover(&sender.state)
	mut state := unsafe { guard.get() }
	state.closed = true
	release_guard(guard)
}

@[markused]
pub fn (mut sender OutboundSender) drop() {
	mut guard := write_recover(&sender.state)
	mut state := unsafe { guard.get() }
	assert state.senders > 0
	state.senders--
	if state.senders == 0 { state.closed = true }
	release_guard(guard)
	sender.state.drop()
}

pub fn (receiver &OutboundReceiver) poll() MessagePoll {
	mut guard := write_recover(&receiver.state)
	mut state := unsafe { guard.get() }
	if state.items.len > 0 {
		result := state.items.pop_left()
		release_guard(guard)
		return MessagePoll{ state: .item, messages: [result] }
	}
	closed := state.closed
	release_guard(guard)
	return MessagePoll{ state: if closed { .closed } else { .pending } }
}

@[markused]
pub fn (mut receiver OutboundReceiver) drop() {
	mut guard := write_recover(&receiver.state)
	mut state := unsafe { guard.get() }
	state.receiver_alive = false
	state.closed = true
	state.items = []OutboundMessage{}
	release_guard(guard)
	receiver.state.drop()
}

struct BarrierState {
mut:
	open bool = true
}

pub struct BarrierSender implements Drop {
mut:
	state SharedCell[BarrierState]
}

pub struct BarrierReceiver implements Drop {
mut:
	state SharedCell[BarrierState]
}

pub struct BarrierChannel {
pub mut:
	senders   []BarrierSender
	receivers []BarrierReceiver
}

fn barrier_channel() BarrierChannel {
	state := shared_cell(BarrierState{})
	return BarrierChannel{ senders: [BarrierSender{ state: state.clone() }], receivers: [BarrierReceiver{ state: state }] }
}

@[markused]
pub fn (mut sender BarrierSender) drop() {
	mut guard := write_recover(&sender.state)
	mut state := unsafe { guard.get() }
	state.open = false
	release_guard(guard)
	sender.state.drop()
}

pub fn (receiver &BarrierReceiver) poll() bool {
	mut guard := read_recover(&receiver.state)
	defer { guard.drop() }
	return !guard.get().open
}

@[markused]
pub fn (mut receiver BarrierReceiver) drop() { receiver.state.drop() }

struct ReplyState {
mut:
	receiver_alive bool = true
	disconnected   bool
	results        []ConnectionResult
}

pub struct ReplySender implements Drop {
mut:
	state SharedCell[ReplyState]
	sent  bool
}

pub struct ReplyReceiver implements Drop {
mut:
	state SharedCell[ReplyState]
}

struct ReplyChannel {
mut:
	senders   []ReplySender
	receivers []ReplyReceiver
}

fn reply_channel() ReplyChannel {
	state := shared_cell(ReplyState{})
	return ReplyChannel{ senders: [ReplySender{ state: state.clone() }], receivers: [ReplyReceiver{ state: state }] }
}

fn (mut sender ReplySender) send(result ConnectionResult) {
	assert !sender.sent
	sender.sent = true
	mut guard := write_recover(&sender.state)
	mut state := unsafe { guard.get() }
	if state.receiver_alive { state.results << result } else { drop_owned(result) }
	release_guard(guard)
}

@[markused]
pub fn (mut sender ReplySender) drop() {
	if !sender.sent {
		mut guard := write_recover(&sender.state)
		mut state := unsafe { guard.get() }
		state.disconnected = true
		release_guard(guard)
	}
	sender.state.drop()
}

fn (receiver &ReplyReceiver) poll() ?ConnectionResult {
	mut guard := write_recover(&receiver.state)
	mut state := unsafe { guard.get() }
	if state.results.len > 0 {
		result := state.results.pop()
		release_guard(guard)
		return result
	}
	disconnected := state.disconnected
	release_guard(guard)
	if disconnected { return ConnectionResult{ kind: .connection_reset } }
	return none
}

@[markused]
pub fn (mut receiver ReplyReceiver) drop() {
	mut guard := write_recover(&receiver.state)
	mut state := unsafe { guard.get() }
	state.receiver_alive = false
	state.results = []ConnectionResult{}
	release_guard(guard)
	receiver.state.drop()
}

fn take_outbound_message(packet MessagePoll) OutboundMessage {
	mut owned := packet
	assert owned.messages.len == 1
	return owned.messages.pop()
}

@[markused]
fn (mut serializer NotificationSerialization) drop() {
	serializer.method = ''
	serializer.params = []Payload{}
}
