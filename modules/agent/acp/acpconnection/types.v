// SPDX-License-Identifier: GPL-3.0-or-later
module acpconnection

import crypto.rand

pub enum AgentDescriptionFormat {
	plain_text
	markdown
}

pub enum HideStrategy {
	never
	always
	on_success
}

pub struct ClientUserMessageId implements Owned, IClone {
pub:
	value SharedText
}

pub fn new_client_user_message_id() ClientUserMessageId {
	return ClientUserMessageId{ value: shared_text(uuid_v4()) }
}

fn uuid_v4() string {
	mut bytes := rand.bytes(16) or { panic(err) }
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	hex := bytes.hex()
	result := '${hex[..8]}-${hex[8..12]}-${hex[12..16]}-${hex[16..20]}-${hex[20..]}'
	drop_owned(hex)
	return result
}

pub fn (id &ClientUserMessageId) clone() ClientUserMessageId {
	return ClientUserMessageId{ value: id.value.clone() }
}

pub fn (id &ClientUserMessageId) message_id() SharedText {
	return shared_text(id.value.to_string())
}

pub struct AgentModelId implements Owned, IClone {
	value SharedText
}

pub fn new_agent_model_id(id AgentModelId) AgentModelId { return id }

pub fn agent_model_id_from_shared(id SharedText) AgentModelId { return AgentModelId{ value: id } }

pub fn agent_model_id_from_string(id string) AgentModelId {
	return AgentModelId{ value: shared_text(id) }
}

pub fn agent_model_id_from_str(id &string) AgentModelId {
	return agent_model_id_from_string(id.clone())
}

pub fn (id &AgentModelId) clone() AgentModelId { return AgentModelId{ value: id.value.clone() } }

pub fn (id &'a AgentModelId) as_str['a]() &'a string { return id.value.as_str() }

pub fn (id &'a AgentModelId) as_ref['a]() &'a string { return id.as_str() }

pub fn (id &AgentModelId) str() string { return id.value.to_string() }

pub fn (id &AgentModelId) equals(other &AgentModelId) bool { return id.value.equals(&other.value) }

pub struct SpawnInTerminal implements Owned {
pub:
	id                    string
	full_label            string
	label                 string
	command               []string
	args                  []string
	command_label         string
	env                   map[string]string
	use_new_terminal      bool
	allow_concurrent_runs bool
	hide                  HideStrategy
	// Defaults are supplied by the task::SpawnInTerminal integration. All fields
	// assigned by the selected source are represented explicitly above.
	defaults TerminalDefaults
}

pub struct TerminalDefaults {
pub:
	// This marker requests task::SpawnInTerminal::default at the external
	// boundary, where fields outside this source's assignments are known.
	use_imported_defaults bool = true
}

pub fn build_terminal_auth_task(id string, label string, command string, args []string, env map[string]string) SpawnInTerminal {
	return SpawnInTerminal{
		id:                    id
		full_label:            label.clone()
		label:                 label.clone()
		command:               [command]
		args:                  args
		command_label:         label
		env:                   env
		use_new_terminal:      true
		allow_concurrent_runs: true
		hide:                  .always
	}
}

// External protocol data remain lossless; this file does not interpret JSON.
pub struct JsonValue implements Owned, IClone {
pub:
	text string
}

pub fn (value &JsonValue) clone() JsonValue { return JsonValue{ text: value.text.clone() } }

pub struct PathList implements Owned {
pub:
	paths []string
}

pub struct App {
pub:
	context voidptr = unsafe { nil }
}

pub enum EntityKind {
	project
	thread
	elicitation_store
}

pub struct Entity implements Owned {
pub:
	kind     EntityKind
	resource NativeResource
}

pub struct AuthMethod implements Owned {
pub:
	id          SharedText
	name        SharedText
	description []SharedText
	metadata    []JsonValue
}

pub struct ContentBlock implements Owned {
pub:
	json JsonValue
}

pub struct PromptRequest implements Owned {
pub:
	session_id SharedText
	content    []ContentBlock
	metadata   []JsonValue
}

pub struct PromptResponse implements Owned {
pub:
	stop_reason string
	metadata    []JsonValue
}

pub struct SessionConfigSelectOption implements Owned {
pub:
	id          SharedText
	name        SharedText
	description []SharedText
	metadata    []JsonValue
}

pub struct SessionConfigOption implements Owned {
pub:
	id   SharedText
	json JsonValue
}

pub struct SessionConfigOptions implements Owned {
pub:
	values []SessionConfigOption
}

pub enum WatchKind {
	auth_status
	models
	session_modes
	config_options
	session_list
}

pub struct WatchReceiver implements Owned {
pub:
	kind     WatchKind
	resource NativeResource
}

pub struct ModelIdSet implements Owned {
pub:
	values []AgentModelId
}

pub fn (set &ModelIdSet) contains(id &AgentModelId) bool {
	for i in 0 .. set.values.len { if set.values[i].equals(id) { return true } }
	return false
}
