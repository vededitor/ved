// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

import x.json2
import strconv
import encoding.utf8

struct CancelWire {
	id string @[raw; required]
}

// Retain the JSON token so scalar hooks cannot fall back to legacy object
// decoding. String IDs are unescaped by the JSON string decoder.
fn cancel_request_id(raw &string) ?RequestId {
	decoded := json2.decode[CancelWire](raw.clone()) or {
		drop_owned(err)
		return none
	}
	if decoded.id.len == 0 { return none }
	if decoded.id[0] == `"` {
		value := json2.decode[string](decoded.id.clone()) or {
			drop_owned(err)
			return none
		}
		return string_request_id(value)
	}
	if decoded.id[0] != `-` && (decoded.id[0] < `0` || decoded.id[0] > `9`) { return none }
	value := strconv.common_parse_int(decoded.id, 10, 32, true, true) or {
		drop_owned(err)
		return none
	}
	return int_request_id(int(value))
}

pub struct IncomingJob implements Drop {
mut:
	input         []InputHandler
	unhandled     []NativeUnhandledCallback
	notifications SharedCell[NotificationHandlers]
	responses     SharedCell[ResponseHandlers]
	pending       SharedCell[PendingTasks]
	executor      Executor
	outbound      OutboundSender
	eof           bool
	done          bool
}

pub fn handle_incoming_messages(stdout Reader, unhandled NativeUnhandledCallback, notifications SharedCell[NotificationHandlers], responses SharedCell[ResponseHandlers], pending SharedCell[PendingTasks], io SharedCell[IoHandlers], executor Executor, outbound OutboundSender, platform &Platform) IncomingJob {
	input := platform.native().make_input_handler(stdout, responses.clone(), io, executor.clone())
	return IncomingJob{ input: [input], unhandled: [unhandled], notifications: notifications, responses: responses, pending: pending, executor: executor, outbound: outbound }
}

pub fn (mut work IncomingJob) poll() !bool {
	assert !work.done
	if work.eof {
		completed := work.input[0].finish() or {
			clear_responses(&work.responses)
			work.done = true
			return take_connection_error(err)
		}
		if completed {
			clear_responses(&work.responses)
			work.done = true
		}
		return completed
	}
	mut incoming_poll := work.input[0].next() or {
		clear_responses(&work.responses)
		work.done = true
		return take_connection_error(err)
	}
	if incoming_poll.state == .pending { return false }
	if incoming_poll.state == .closed {
		work.eof = true
		return work.poll()
	}
	assert incoming_poll.messages.len == 1
	mut message := incoming_poll.messages.pop()
	if message.method == '$/cancelRequest' {
		if message.params.len > 0 {
			if id := cancel_request_id(&message.params[0].json) {
				remove_pending(&work.pending, &id)
			}
		}
		return false
	}
	mut guard := write_recover(&work.notifications)
	mut handlers := unsafe { guard.get() }
	mut handled := false
	for i in 0 .. handlers.entries.len {
		if handlers.entries[i].method == message.method {
			handlers.entries[i].handlers[0].call(mut message, &work.executor)
			handled = true
			break
		}
	}
	release_guard(guard)
	if !handled {
		did_handle := work.unhandled[0].call(&message)
		if !did_handle && message.ids.len > 0 {
			id := message.ids.pop()
			response := method_not_found(&message.method)
			work.outbound.send(serialized_message(encode_response_error(&id, &response))) or { drop_owned(err) }
		}
	}
	// Don't starve the main thread when receiving lots of notifications at once.
	work.executor.yield_now()
	return false
}

@[markused]
pub fn (mut work IncomingJob) drop() {
	clear_responses(&work.responses)
	work.input = []InputHandler{}
	for work.unhandled.len > 0 {
		native := work.unhandled.pop()
		native.release()
		drop_owned(native)
	}
	work.unhandled = []NativeUnhandledCallback{}
	work.notifications.drop()
	work.responses.drop()
	work.pending.drop()
	work.executor.drop()
	work.outbound.drop()
}

pub struct StderrJob implements Drop {
mut:
	readers  []Reader
	io       SharedCell[IoHandlers]
	capture  SharedCell[StderrCapture]
	executor Executor
	done     bool
}

pub fn handle_stderr(stderr Reader, io SharedCell[IoHandlers], capture SharedCell[StderrCapture], executor Executor) StderrJob {
	return StderrJob{ readers: [stderr], io: io, capture: capture, executor: executor }
}

pub fn (mut work StderrJob) poll() !bool {
	assert !work.done
	stderr_poll := work.readers[0].poll_line()!
	if stderr_poll.state == .pending { return false }
	if stderr_poll.state == .closed || stderr_poll.bytes.len == 0 {
		work.done = true
		return true
	}
	if utf8.validate_str(stderr_poll.bytes.bytestr()) {
		message := stderr_poll.bytes.bytestr()
		work.executor.log(.trace, 'incoming stderr message:${message}')
		notify_io(&work.io, .stderr, &message)
		mut guard := write_recover(&work.capture)
		mut capture := unsafe { guard.get() }
		if capture.values.len > 0 { capture.values[0] += message }
		release_guard(guard)
	}
	// Don't starve the main thread when receiving lots of messages at once.
	work.executor.yield_now()
	return false
}

@[markused]
pub fn (mut work StderrJob) drop() {
	work.readers = []Reader{}
	work.io.drop()
	work.capture.drop()
	work.executor.drop()
}

struct SerializeJob implements Drop {
mut:
	input  []OutboundReceiver
	output []OutboundSender
	done   bool
}

fn (mut work SerializeJob) poll() !bool {
	assert !work.done
	mut serialized_poll := work.input[0].poll()
	if serialized_poll.state == .pending { return false }
	if serialized_poll.state == .closed {
		work.output[0].close()
		work.done = true
		return true
	}
	mut message := take_outbound_message(serialized_poll)
	serialized := message.serialize()
	work.output[0].send(serialized_message(serialized)) or {
		drop_owned(err)
		work.done = true
		return true
	}
	return false
}

@[markused]
fn (mut work SerializeJob) drop() {
	work.input = []OutboundReceiver{}
	work.output = []OutboundSender{}
}

pub struct OutgoingJob implements Drop {
mut:
	writers      []Writer
	input        []OutboundReceiver
	done_senders []BarrierSender
	responses    SharedCell[ResponseHandlers]
	io           SharedCell[IoHandlers]
	executor     Executor
	messages     []string
	writes       []WriteFuture
	phase        int
	done         bool
}

pub fn handle_outgoing_messages(stdin Writer, outbound OutboundReceiver, output_done BarrierSender, responses SharedCell[ResponseHandlers], io SharedCell[IoHandlers], executor Executor) OutgoingJob {
	return OutgoingJob{ writers: [stdin], input: [outbound], done_senders: [output_done], responses: responses, io: io, executor: executor }
}

pub fn (mut work OutgoingJob) poll() !bool {
	assert !work.done
	if work.messages.len == 0 {
		mut outgoing_poll := work.input[0].poll()
		if outgoing_poll.state == .pending { return false }
		if outgoing_poll.state == .closed {
			work.done_senders = []BarrierSender{}
			clear_responses(&work.responses)
			work.done = true
			return true
		}
		mut message := take_outbound_message(outgoing_poll)
		serialized := message.serialize()
		work.executor.log(.trace, 'outgoing message:${serialized}')
		notify_io(&work.io, .stdin, &serialized)
		work.messages << serialized
		work.phase = 0
	}
	if work.writes.len == 0 {
		match work.phase {
			0 { work.writes << work.writers[0].write_all(content_len_header.bytes()) }
			1 { work.writes << work.writers[0].write_all(work.messages[0].len.str().bytes()) }
			2 { work.writes << work.writers[0].write_all('\r\n\r\n'.bytes()) }
			3 { work.writes << work.writers[0].write_all(work.messages[0].bytes()) }
			4 { work.writes << work.writers[0].flush() }
			else {
				assert false
			}
		}
	}
	ready := work.writes[0].poll() or {
		clear_responses(&work.responses)
		work.done = true
		return take_connection_error(err)
	}
	if !ready { return false }
	finished_write := work.writes.pop()
	drop_owned(finished_write)
	work.phase++
	if work.phase == 5 { work.messages = []string{} }
	return false
}

@[markused]
pub fn (mut work OutgoingJob) drop() {
	clear_responses(&work.responses)
	work.writes = []WriteFuture{}
	work.writers = []Writer{}
	work.input = []OutboundReceiver{}
	work.done_senders = []BarrierSender{}
	work.responses.drop()
	work.io.drop()
	work.executor.drop()
	work.messages = []string{}
}

struct EmptyInputJob {}

fn (mut work EmptyInputJob) poll() !bool { return true }

struct JoinInputJob implements Drop {
mut:
	tasks     []Task
	completed [2]bool
	values    [2]bool
}

fn (mut work JoinInputJob) poll() !bool {
	for i in 0 .. 2 {
		if work.completed[i] { continue }
		value := work.tasks[i].poll()!
		if value != .pending {
			work.completed[i] = true
			work.values[i] = value == .value
		}
	}
	return work.completed[0] && work.completed[1]
}

@[markused]
fn (mut work JoinInputJob) drop() { work.tasks = []Task{} }
