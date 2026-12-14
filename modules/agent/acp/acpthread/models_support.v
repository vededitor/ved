// SPDX-License-Identifier: GPL-3.0-or-later
// Typed boundaries for external ACP, settings, UUID and oneshot modules used by
// the production translation of crates/acp_thread/src/acp_thread.rs:1-1182.
module acpthread

import json2
import rand

pub type JsonValue = json2.Any

pub struct Metadata implements IClone {
pub mut:
	values map[string]JsonValue
}

pub enum ProtocolVersion {
	v1
	v2
}

pub enum PatchState {
	undefined
	null
	value
}

// ACP MaybeUndefined distinguishes omitted fields from explicit null.
pub struct Patch[T] implements IClone {
pub mut:
	state PatchState
	value T
}

pub fn json_value_clone(value &JsonValue) JsonValue {
	return JsonValue(json2.decode[json2.Any](value.json_str()) or { json2.Any(json2.null) })
}

// serde_json object equality ignores insertion order, including nested objects.
// Canonicalizing keys keeps that behavior when comparing metadata snapshots.
fn canonical_json(value &JsonValue) string {
	if value is map[string]json2.Any {
		mut keys := value.keys()
		keys.sort()
		mut pairs := []string{}
		for key in keys {
			item := JsonValue(value[key] or { json2.Any(json2.null) })
			pairs << json2.encode(key) + ':' + canonical_json(&item)
		}
		return '{' + pairs.join(',') + '}'
	}
	if value is []json2.Any {
		mut items := []string{}
		for item in value {
			wrapped := JsonValue(item)
			items << canonical_json(&wrapped)
		}
		return '[' + items.join(',') + ']'
	}
	return value.json_str()
}

pub fn metadata_clone(meta ?Metadata) ?Metadata {
	if value := meta {
		mut values := map[string]JsonValue{}
		for key, item in value.values {
			values[key.clone()] = json_value_clone(&item)
		}
		return Metadata{ values: values }
	}
	return none
}

fn metadata_equal(a ?Metadata, b ?Metadata, empty_is_absent bool) bool {
	mut left := map[string]string{}
	mut right := map[string]string{}
	if value := a {
		for key, item in value.values { left[key.clone()] = canonical_json(&item) }
	} else if !empty_is_absent && b != none {
		return false
	}
	if value := b {
		for key, item in value.values { right[key.clone()] = canonical_json(&item) }
	} else if !empty_is_absent && a != none {
		return false
	}
	return left == right
}

pub fn meta_string(meta ?Metadata, key string) ?string {
	if value := meta {
		if item := value.values[key] {
			if item is string { return item.clone() }
		}
	}
	return none
}

fn meta_value(meta ?Metadata, key string) ?JsonValue {
	if value := meta {
		if item := value.values[key] { return json_value_clone(&item) }
	}
	return none
}

fn singleton_metadata(key string, value JsonValue) Metadata {
	return Metadata{ values: {
		key: value
	} }
}

// External agent-client-protocol apply_meta_update boundary. V2 metadata patches
// replace individual keys, remove keys set to null and clear all metadata on null.
fn acp_apply_meta_update(mut stored ?Metadata, update &Patch[Metadata]) {
	match update.state {
		.undefined {}
		.null { stored = none }
		.value {
			mut values := map[string]JsonValue{}
			if old := snapshot_metadata(stored) {
				for key, value in old.values { values[key.clone()] = json_value_clone(&value) }
			}
			for key, value in update.value.values {
				if value is json2.Null {
					values.delete(key)
				} else {
					values[key.clone()] = json_value_clone(&value)
				}
			}
			stored = Metadata{ values: values }
		}
	}
}

// settings::GrantedWritePath external data shape. A plain JSON string denotes
// a legacy grant; a resolved grant is encoded as {requested,resolved}.
pub struct GrantedWritePath implements IClone {
pub mut:
	requested string @[required]
	resolved  ?string
}

// terminal::SandboxNotAppliedReason is external to the selected Rust file.
// Its serialized representation is retained intact, including future variants.
pub struct SandboxNotAppliedReason implements IClone {
pub mut:
	value JsonValue = JsonValue(json2.null)
}

pub enum AcpElicitationAction {
	accept
	decline
	cancel
}

pub struct AcpCreateElicitationResponse implements IClone {
pub mut:
	action  AcpElicitationAction = .cancel
	content ?Metadata
	meta    ?Metadata
}

pub enum AcpElicitationPropertyKind {
	text
	number
	integer
	boolean
	array
	unknown
}

pub enum AcpMultiSelectItemsKind {
	text
	titled
	unknown
}

pub struct AcpElicitationPropertySchema implements IClone {
pub mut:
	kind        AcpElicitationPropertyKind
	items       AcpMultiSelectItemsKind
	enum_values ?[]string
	one_of      ?[]string
}

pub struct AcpElicitationSchema implements IClone {
pub mut:
	required   []string
	properties map[string]AcpElicitationPropertySchema
}

pub enum AcpElicitationMode {
	form
	url
	unknown
}

pub enum AcpElicitationScope {
	session
	request
}

pub struct AcpCreateElicitationRequest implements IClone {
pub mut:
	tool_call_id     ?string
	mode             AcpElicitationMode
	requested_schema AcpElicitationSchema
	url              string
	elicitation_id   string
	scope            AcpElicitationScope
	request_id       string
	message          string
}

// elicitation::ElicitationRequest adapter preserves V1 string-pattern metadata.
pub struct ElicitationRequest implements IClone {
pub mut:
	request            AcpCreateElicitationRequest
	v1_string_patterns map[string]string
}

// The external oneshot channel is represented as a single shared response slot.
// A task is explicitly polled by the embedding executor, so constructing one
// never blocks the UI thread. Closing a waiter does not undo a status change.
@[heap]
pub struct ElicitationResponseSlot {
pub mut:
	response      ?AcpCreateElicitationResponse
	closed        bool
	sender_closed bool
}

pub struct ElicitationResponseTask {
pub mut:
	slot &ElicitationResponseSlot = &ElicitationResponseSlot{}
}

pub fn (task &ElicitationResponseTask) ready() bool {
	return task.slot.response != none || task.slot.sender_closed
}

pub fn (mut task ElicitationResponseTask) poll() ?AcpCreateElicitationResponse {
	if response := task.slot.response { return response.clone() }
	if task.slot.sender_closed { return AcpCreateElicitationResponse{ action: .cancel } }
	return none
}

pub fn (mut task ElicitationResponseTask) close() { task.slot.closed = true }

fn new_elicitation_entry_id() string { return rand.uuid_v4() }

pub struct AcpCompactionStatus implements IClone {
pub mut:
	kind  AcpCompactionStatusKind
	other string
}

pub enum AcpCompactionStatusKind {
	in_progress
	completed
	failed
	cancelled
	other
	unknown
}

pub struct AcpCompactionUpdate implements IClone {
pub mut:
	compaction_id string
	meta          Patch[Metadata]
	status        Patch[AcpCompactionStatus]
	summary       Patch[[]AcpContentBlock]
	error         Patch[string]
}

pub struct AcpV1ToolCallLocation implements IClone {
pub mut:
	path string
	line ?u32
	meta ?Metadata
}

pub struct AcpV2ToolCallLocation implements IClone {
pub mut:
	path string
	line ?u32
	meta ?Metadata
}

// ACP v2 message envelopes are data-only boundaries. A chunk's metadata remains
// delivery-scoped and never patches the retained record's metadata.
pub struct AcpUserMessage implements IClone {
pub mut:
	message_id string
	content    Patch[[]AcpContentBlock]
	meta       Patch[Metadata]
}

pub type AcpAgentMessage = AcpUserMessage
pub type AcpAgentThought = AcpUserMessage

pub struct AcpSessionMessage implements IClone {
pub mut:
	message_id           string
	sender_session_id    Patch[string]
	recipient_session_id Patch[string]
	sender_message_id    Patch[string]
	recipient_message_id Patch[string]
	content              Patch[[]AcpContentBlock]
	meta                 Patch[Metadata]
}

pub struct AcpSessionMessageChunk implements IClone {
pub mut:
	message_id string
	content    AcpContentBlock
	meta       ?Metadata
}

pub type AcpContentChunk = AcpSessionMessageChunk

pub struct AcpCompactionSummaryChunk implements IClone {
pub mut:
	compaction_id string
	content       AcpContentBlock
	meta          ?Metadata
}

fn apply_optional_string_patch(patch Patch[string], stored ?string) ?string {
	return match patch.state {
		.undefined { stored }
		.null { none }
		.value { patch.value }
	}
}

fn copy_json_map_value(values &map[string]json2.Any, key string) ?json2.Any {
	value := values[key] or { return none }
	return json2.decode[json2.Any](value.json_str()) or { return none }
}
