// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

pub struct HostRequest implements IClone {
pub mut:
	id              u64
	operation_order u64
	operation       string
	subject_id      u64
	workspace_id    u64
	window_id       u64
	project_id      u64
	fs_id           u64
	languages_id    u64
	text            string
	path            string
	title           string
	language        string
	content         string
	bytes           []u8
	arguments       []string
	ids             []u64
	data            map[string]string
	flags           map[string]bool
	delay_ms        i64
}

pub struct HostUnit {}

pub struct HostBool {
pub:
	value bool
}

pub struct HostText implements IClone {
pub:
	value string
}

pub struct HostOptionalText implements IClone {
pub:
	value ?string
}

pub struct HostBytes implements IClone {
pub:
	value []u8
}

pub struct HostStrings implements IClone {
pub:
	values []string
}

pub struct HostId {
pub:
	value u64
}

pub struct HostIds implements IClone {
pub:
	values []u64
}

pub struct HostMetadata implements IClone {
pub:
	value ?FileMetadata
}

pub struct HostEditor implements IClone {
pub:
	editor EditorState
	buffer BufferState
}

pub struct HostRecord implements IClone {
pub:
	data  map[string]string
	flags map[string]bool
	ids   []u64
	ints  map[string]int
}

pub type HostValue = HostUnit
	| HostBool
	| HostText
	| HostOptionalText
	| HostBytes
	| HostStrings
	| HostId
	| HostIds
	| HostMetadata
	| HostEditor
	| HostRecord
	| HostWindowOptions
	| HostOpenPathResult
	| HostKeyBindings
	| HostKeymapResult

pub fn (value &HostValue) clone() HostValue {
	// Borrow each concrete payload so V emits its derived clone.
	match value {
		HostUnit { return HostUnit{} }
		HostBool { return HostBool{ value: value.value } }
		HostId { return HostId{ value: value.value } }
		HostText {
			payload := &(value as HostText)
			return payload.clone()
		}
		HostOptionalText {
			payload := &(value as HostOptionalText)
			return payload.clone()
		}
		HostBytes {
			payload := &(value as HostBytes)
			return payload.clone()
		}
		HostStrings {
			payload := &(value as HostStrings)
			return payload.clone()
		}
		HostIds {
			payload := &(value as HostIds)
			return payload.clone()
		}
		HostMetadata {
			payload := &(value as HostMetadata)
			return payload.clone()
		}
		HostEditor {
			payload := &(value as HostEditor)
			return payload.clone()
		}
		HostRecord {
			payload := &(value as HostRecord)
			return payload.clone()
		}
		HostWindowOptions {
			payload := &(value as HostWindowOptions)
			return payload.clone()
		}
		HostOpenPathResult {
			payload := &(value as HostOpenPathResult)
			return payload.clone()
		}
		HostKeyBindings {
			payload := &(value as HostKeyBindings)
			return payload.clone()
		}
		HostKeymapResult {
			payload := &(value as HostKeymapResult)
			return payload.clone()
		}
	}
}

pub fn (value &HostValue) id_value() !u64 {
	if value is HostId { return value.value }
	return error('Native adapter returned an incompatible identity result')
}

pub fn (value &HostValue) text_value() !string {
	if value is HostText { return value.value.clone() }
	return error('Native adapter returned an incompatible text result')
}

pub struct HostReply implements IClone {
pub:
	ok               bool = true
	error            string
	value            HostValue = HostUnit{}
	completion_order u64
}

pub struct Host {
pub mut:
	next_request_id     u64 = 1
	operation_sequence  u64
	completion_sequence u64
	requests            []HostRequest
	effects             []HostRequest
	pending             map[u64]bool
	replies             map[u64]HostReply
}

pub fn (mut host Host) request(request HostRequest) u64 {
	id := host.next_request_id
	host.next_request_id++
	mut retained := request.clone()
	retained.id = id
	host.operation_sequence++
	retained.operation_order = host.operation_sequence
	host.requests << retained
	host.pending[id] = true
	return id
}

pub fn (mut host Host) emit(effect HostRequest) {
	mut retained := effect.clone()
	host.operation_sequence++
	retained.operation_order = host.operation_sequence
	host.effects << retained
}

pub fn (mut host Host) cancel(id u64) {
	if id !in host.pending { return }
	host.pending.delete(id)
	host.replies.delete(id)
	host.emit(HostRequest{ operation: 'request.cancel', subject_id: id })
}

pub fn (mut host Host) complete(id u64, value HostValue) ! {
	if id !in host.pending || id in host.replies {
		return error('Unknown or already-completed native request ${id}')
	}
	host.completion_sequence++
	host.replies[id] = HostReply{ value: value.clone(), completion_order: host.completion_sequence }
}

pub fn (mut host Host) fail(id u64, message string) ! {
	if id !in host.pending || id in host.replies {
		return error('Unknown or already-completed native request ${id}')
	}
	host.completion_sequence++
	host.replies[id] = HostReply{ ok: false, error: message.clone(), completion_order: host.completion_sequence }
}

pub fn (host &Host) peek_reply(id u64) ?HostReply {
	value := host.replies[id] or { return none }
	return value.clone()
}

pub fn (mut host Host) take_reply(id u64) ?HostReply {
	value := (host.replies[id] or { return none }).clone()
	host.replies.delete(id)
	host.pending.delete(id)
	return value
}

pub fn (mut cx AppContext) request(request HostRequest) u64 { return cx.host.request(request) }

pub fn (mut cx AppContext) emit(effect HostRequest) { cx.host.emit(effect) }

pub fn (cx &AppContext) peek_reply(id u64) ?HostReply { return cx.host.peek_reply(id) }

pub fn (mut cx AppContext) take_reply(id u64) ?HostReply { return cx.host.take_reply(id) }

pub fn (mut cx AppContext) cancel_request(id u64) { cx.host.cancel(id) }
