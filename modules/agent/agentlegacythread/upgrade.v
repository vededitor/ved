// SPDX-License-Identifier: GPL-3.0-or-later
module agentlegacythread

import sync.arc

fn clone_snapshots(values &[]arc.Arc[ProjectSnapshot]) []arc.Arc[ProjectSnapshot] {
	mut result := []arc.Arc[ProjectSnapshot]{cap: values.len}
	for value in values { result << value.clone() }
	return result
}

pub fn (old SerializedThreadV0_1_0) upgrade() SerializedThread {
	$if !prod { assert version == '0.2.0' }
	mut messages := []SerializedMessage{cap: old.saved.messages.len}
	for message in old.saved.messages {
		if message.role == .user && message.tool_results.len > 0 && messages.len > 0 {
			$if !prod { assert messages[messages.len - 1].role == .assistant }
			messages[messages.len - 1].tool_results = message.tool_results.clone()
			continue
		}
		messages << message.clone()
	}
	result := copy_thread_with_messages(&old.saved, messages, version)
	drop_owned(old)
	return result
}

fn copy_thread_with_messages(source &SerializedThread, messages []SerializedMessage, target_version string) SerializedThread {
	return SerializedThread{version: target_version, summary: source.summary.clone(),
		updated_at: source.updated_at, messages: messages,
		initial_project_snapshot: clone_snapshots(&source.initial_project_snapshot),
		cumulative_token_usage: source.cumulative_token_usage, request_token_usage: source.request_token_usage.clone(),
		detailed_summary_state: source.detailed_summary_state.clone(), model: source.model.clone(),
		tool_use_limit_reached: source.tool_use_limit_reached, profile: source.profile.clone()}
}

pub fn (old LegacySerializedThread) upgrade() SerializedThread {
	mut messages := []SerializedMessage{cap: old.messages.len}
	for message in old.messages { messages << message.clone().upgrade() }
	result := SerializedThread{version: version, summary: old.summary.clone(),
		updated_at: old.updated_at, messages: messages,
		initial_project_snapshot: clone_snapshots(&old.initial_project_snapshot)}
	drop_owned(old)
	return result
}

pub fn (old LegacySerializedMessage) upgrade() SerializedMessage {
	result := SerializedMessage{id: old.id, role: old.role,
		segments: [SerializedMessageSegment{kind: .text, text: old.text.clone()}],
		tool_uses: old.tool_uses.clone(), tool_results: old.tool_results.clone()}
	drop_owned(old)
	return result
}
