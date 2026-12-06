// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/agent_servers/src/acp/debug_log.rs at 1ee5d079.
module acpdebuglog

import json2
import math
import strconv
import strings
import sync
import sync.arc

// Keep numeric wire tokens exact; json2.Any chooses f64 and would round large
// request IDs before correlation. This typed number hook preserves all digits.
pub struct JsonNumber implements IClone {
mut:
	literal string
}

pub fn (mut number JsonNumber) from_json_number(raw string) ! {
	value := strconv.atof64(raw)!
	if math.is_inf(value, 0) || math.is_nan(value) { return error('JSON number is out of range') }
	number.literal = raw
}

pub fn (number &JsonNumber) to_json() string { return number.literal.clone() }

pub type JsonValue = []JsonValue | map[string]JsonValue | string | bool | JsonNumber | json2.Null

pub fn (value &JsonValue) json_str() string {
	match value {
		string { return json2.encode(value.clone()) }
		bool { return if value { 'true' } else { 'false' } }
		JsonNumber { return value.literal.clone() }
		json2.Null { return 'null' }
		[]JsonValue {
			mut entries := []string{cap: value.len}
			defer { unsafe { entries.free() } }
			for i in 0 .. value.len { entries << value[i].json_str() }
			return '[' + join_json_parts(&entries) + ']'
		}
		map[string]JsonValue {
			mut keys := value.keys()
			defer { unsafe { keys.free() } }
			keys.sort()
			mut fields := []string{cap: keys.len}
			defer { unsafe { fields.free() } }
			for key in keys {
				entry := unsafe { &value[key] }
				fields << json2.encode(key.clone()) + ':' + entry.json_str()
			}
			return '{' + join_json_parts(&fields) + '}'
		}
	}
}

fn join_json_parts(parts &[]string) string {
	mut output := strings.new_builder(64)
	defer { unsafe { output.free() } }
	for i in 0 .. parts.len {
		if i > 0 { output.write_u8(`,`) }
		output.write_string(parts[i])
	}
	return output.str()
}

pub const max_debug_backlog_messages = 2000

pub enum Direction {
	incoming
	outgoing
	stderr
}

pub enum MessageKind {
	request
	response
	notification
	stderr
}

pub struct AcpError implements IClone {
pub:
	code    i32
	message string
	data    ?string
}

pub struct ResponseResult implements IClone {
pub:
	value   ?string
	failure ?AcpError
}

pub struct Message implements IClone {
pub:
	direction Direction
	kind      MessageKind
	// Canonical JSON distinguishes string IDs, integer IDs, and the null ID.
	id     string
	text   arc.Arc[string]
	params ?string
	result ResponseResult
}

pub struct ParsedMessage implements IClone {
pub:
	message Message
mut:
	valid_envelope bool
}

pub fn (message &Message) text_value() string { return message.text.get().clone() }

struct JsonOwner implements Owned, Drop {
mut:
	values []JsonValue
}

fn (mut owner JsonOwner) drop() {
	unsafe { owner.values.free() }
}

pub fn parse_line(direction Direction, line &string) []ParsedMessage {
	if direction == .stderr {
		return [ParsedMessage{ message: Message{ direction: direction, kind: .stderr, text: arc.new(line.clone()) } }]
	}
	decoded := json2.decode[JsonValue](line.clone(), strict: true) or { return []ParsedMessage{} }
	mut owner := JsonOwner{ values: [decoded] }
	defer { owner.drop() }
	value := unsafe { &owner.values[0] }
	mut result := []ParsedMessage{}
	if value is []JsonValue {
		for index in 0 .. value.len {
			entry := unsafe { &value[index] }
			if parsed_value := parse_value_borrowed(direction, entry) {
				mut parsed := parsed_value
				// A batch is useful in the log but isn't a valid ACP v2 initialize reply.
				parsed.valid_envelope = false
				result << parsed
			}
		}
	} else if parsed := parse_value_borrowed(direction, value) {
		result << parsed
	}
	return result
}

fn valid_id(value &JsonValue) bool {
	if value is JsonNumber {
		// serde_json represents -0 as a floating-point number, so it does not
		// deserialize as the protocol's integer request-ID variant.
		if value.literal == '-0' { return false }
		_ := strconv.common_parse_int(value.literal, 10, 64, true, true) or { return false }
		return true
	}
	return value is string || value is json2.Null
}

fn borrowed_field['a](object &'a map[string]JsonValue, key string) &'a JsonValue {
	assert key in *object
	return unsafe { &(*object)[key] }
}

fn encoded_field(object &map[string]JsonValue, key string) ?string {
	if key !in *object { return none }
	value := borrowed_field(object, key)
	return value.json_str()
}

fn field_is_string(object &map[string]JsonValue, key string) bool {
	if key !in *object { return false }
	value := borrowed_field(object, key)
	return value is string
}

fn field_equals(object &map[string]JsonValue, key string, expected string) bool {
	if key !in *object { return false }
	value := borrowed_field(object, key)
	return value is string && value == expected
}

fn string_field(object &map[string]JsonValue, key string) string {
	value := borrowed_field(object, key)
	if value is string { return value.clone() }
	panic('string_field requires a validated string field')
}

fn error_data(object &map[string]JsonValue) ?string {
	if 'data' !in *object { return none }
	value := borrowed_field(object, 'data')
	if value is json2.Null { return none }
	return value.json_str()
}

fn decode_error(value &JsonValue) AcpError {
	if value is map[string]JsonValue {
		if 'code' in value && 'message' in value {
			code := borrowed_field(&value, 'code')
			message := borrowed_field(&value, 'message')
			if code is JsonNumber && message is string && code.literal != '-0' {
				if numeric_code := strconv.common_parse_int(code.literal, 10, 32, true, true) {
					return AcpError{ code: i32(numeric_code), message: message.clone(), data: error_data(&value) }
				}
			}
		}
	}
	eprintln('Failed to deserialize ACP error: expected an i32 code and string message')
	return AcpError{ code: -32603, message: 'Internal error', data: json2.encode(value.json_str()) }
}

pub fn parse_value(direction Direction, value JsonValue) ?ParsedMessage {
	mut owner := JsonOwner{ values: [value] }
	defer { owner.drop() }
	return parse_value_borrowed(direction, unsafe { &owner.values[0] })
}

fn parse_value_borrowed(direction Direction, value &JsonValue) ?ParsedMessage {
	if value is map[string]JsonValue {
		object := &value
		has_method := field_is_string(object, 'method')
		// Malformed frames are useful diagnostics, but cannot authorize protocol fallback.
		valid := field_equals(object, 'jsonrpc', '2.0') && if 'method' in object {
			has_method && 'result' !in object && 'error' !in object
		} else {
			('result' in object) != ('error' in object)
		}
		mut id := ''
		has_id := 'id' in object
		if has_id {
			raw_id := borrowed_field(object, 'id')
			if !valid_id(raw_id) {
				kind := if has_method { 'message' } else { 'response' }
				eprintln('Skipping JSON-RPC ${kind} with unparsable id: expected null, string, or i64')
				return none
			}
			id = if raw_id is JsonNumber {
				(strconv.common_parse_int(raw_id.literal, 10, 64, true, true) or { return none }).str()
			} else {
				raw_id.json_str()
			}
		}
		if has_method {
			return ParsedMessage{
				valid_envelope: valid
				message:        Message{
					direction: direction
					kind:      if has_id {
						.request
					} else {
						.notification
					}
					id:        id
					text:      arc.new(string_field(object, 'method'))
					params:    encoded_field(object, 'params')
				}
			}
		}
		if !has_id { return none }
		mut result := ResponseResult{ value: encoded_field(object, 'result') }
		if 'error' in object {
			error_value := borrowed_field(object, 'error')
			result = ResponseResult{ failure: decode_error(error_value) }
		}
		return ParsedMessage{ valid_envelope: valid, message: Message{ direction: direction, kind: .response, id: id, text: arc.new(''), result: result } }
	}
	return none
}

struct MutexOwner implements Drop {
	pointer &sync.Mutex = sync.new_mutex()
}

fn (mutex &MutexOwner) lock() { mutex.pointer.lock() }

fn (mutex &MutexOwner) unlock() { mutex.pointer.unlock() }

fn (mut mutex MutexOwner) drop() {
	mutex.pointer.destroy()
	unsafe { free(mutex.pointer) }
}

struct Mailbox {
mut:
	lock     MutexOwner
	messages []Message
	closed   bool
}

pub struct Subscription implements Owned, Drop {
	mailbox arc.Arc[Mailbox]
}

pub fn (subscription &Subscription) try_recv() ?Message {
	mut mailbox := unsafe { subscription.mailbox.get() }
	mailbox.lock.lock()
	defer { mailbox.lock.unlock() }
	if mailbox.messages.len == 0 { return none }
	return mailbox.messages.pop_left()
}

pub fn (mut subscription Subscription) drop() {
	mut mailbox := unsafe { subscription.mailbox.get() }
	mailbox.lock.lock()
	mailbox.closed = true
	mailbox.lock.unlock()
	subscription.mailbox.drop()
}

pub struct SubscriptionResult {
pub:
	backlog  []Message
	receiver Subscription
}

struct Initialization implements IClone {
	id string
mut:
	response ?ParsedMessage
}

struct LogState {
mut:
	lock           MutexOwner
	messages       []Message
	subscribers    []arc.Arc[Mailbox]
	initialization ?Initialization
}

pub struct DebugLog implements IClone {
	state arc.Arc[LogState]
}

pub fn new() DebugLog { return DebugLog{ state: arc.new(LogState{}) } }

pub fn (log &DebugLog) initialization_response() ?ResponseResult {
	state := log.state.get()
	state.lock.lock()
	defer { state.lock.unlock() }
	initialization := state.initialization or { return none }
	defer { drop_owned(initialization) }
	response := initialization.response or { return none }
	if !response.valid_envelope || response.message.kind != .response { return none }
	return response.message.result.clone()
}

pub fn (log &DebugLog) subscribe() SubscriptionResult {
	mut state := unsafe { log.state.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	mailbox := arc.new(Mailbox{})
	state.subscribers << mailbox.clone()
	return SubscriptionResult{ backlog: state.messages.clone(), receiver: Subscription{ mailbox: mailbox } }
}

pub fn (log &DebugLog) record_line(direction Direction, line &string) {
	mut messages := parse_line(direction, line)
	defer { unsafe { messages.free() } }
	if messages.len > 0 { log.record_messages(messages.clone()) }
}

struct ParsedBatch implements Owned, Drop {
mut:
	values []ParsedMessage
}

fn (mut batch ParsedBatch) drop() {
	unsafe { batch.values.free() }
}

pub fn (log &DebugLog) record_messages(messages []ParsedMessage) {
	mut batch := ParsedBatch{ values: messages }
	defer { batch.drop() }
	log.record_messages_borrowed(&batch.values)
}

fn (log &DebugLog) record_messages_borrowed(messages &[]ParsedMessage) {
	mut state := unsafe { log.state.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	mut i := 0
	for i < state.subscribers.len {
		mailbox := state.subscribers[i].get()
		mailbox.lock.lock()
		closed := mailbox.closed
		mailbox.lock.unlock()
		if closed { state.subscribers.delete(i) } else { i++ }
	}
	for index in 0 .. messages.len {
		parsed := unsafe { &messages[index] }
		message := &parsed.message
		if message.direction == .outgoing && message.kind == .request && parsed.valid_envelope && *message.text.get() == 'initialize' && state.initialization == none {
			state.initialization = Initialization{ id: message.id.clone() }
		} else if message.direction == .incoming && message.kind == .response {
			if saved := state.initialization {
				mut current := saved
				if current.id == message.id && current.response == none {
					current.response = parsed.clone()
				}
				// The mutable Option binding transfers ownership; restore it on
				// both matching and unrelated responses before unlocking.
				state.initialization = current
			}
		}
		if state.messages.len == max_debug_backlog_messages { state.messages.delete(0) }
		state.messages << message.clone()
		for j in 0 .. state.subscribers.len {
			mut mailbox := unsafe { state.subscribers[j].get() }
			mailbox.lock.lock()
			if !mailbox.closed {
				mailbox.messages << message.clone()
			} else {
				eprintln('ACP debug log subscriber channel is closed')
			}
			mailbox.lock.unlock()
		}
	}
}

pub fn (log &DebugLog) trailing_stderr() ?string {
	state := log.state.get()
	state.lock.lock()
	defer { state.lock.unlock() }
	mut lines := []string{}
	mut index := state.messages.len - 1
	for index >= 0 {
		message := &state.messages[index]
		index--
		// Client writes can race the agent's final stderr; only later
		// traffic from the agent makes those diagnostics stale.
		if message.direction == .outgoing { continue }
		if message.kind != .stderr { break }
		if message.text.get().len > 0 { lines << message.text.get().clone() }
	}
	if lines.len == 0 { return none }
	lines.reverse_in_place()
	return lines.join('\n')
}
