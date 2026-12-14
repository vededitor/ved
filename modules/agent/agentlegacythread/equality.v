// SPDX-License-Identifier: GPL-3.0-or-later
module agentlegacythread

import modules.llm.languagemodelcore as model

fn shared_equal(left &[]model.SharedString, right &[]model.SharedString) bool {
	if left.len != right.len { return false }
	for index in 0 .. left.len { if *(*left)[index].borrow() != *(*right)[index].borrow() { return false } }
	return true
}

pub fn (left &SerializedThread) equals(right &SerializedThread) bool {
	if left.version != right.version || *left.summary.borrow() != *right.summary.borrow()
		|| left.updated_at != right.updated_at || left.messages.len != right.messages.len
		|| left.initial_project_snapshot.len != right.initial_project_snapshot.len
		|| left.cumulative_token_usage != right.cumulative_token_usage
		|| left.request_token_usage != right.request_token_usage || left.model != right.model
		|| left.tool_use_limit_reached != right.tool_use_limit_reached
		|| left.detailed_summary_state.kind != right.detailed_summary_state.kind
		|| !shared_equal(&left.detailed_summary_state.text, &right.detailed_summary_state.text)
		|| !shared_equal(&left.profile, &right.profile) { return false }
	for index in 0 .. left.messages.len { if !left.messages[index].equals(&right.messages[index]) { return false } }
	for index in 0 .. left.initial_project_snapshot.len {
		if left.initial_project_snapshot[index].get().data != right.initial_project_snapshot[index].get().data { return false }
	}
	return true
}

pub fn (left &SerializedMessage) equals(right &SerializedMessage) bool {
	if left.id != right.id || left.role != right.role || left.segments != right.segments || left.context != right.context
		|| left.is_hidden != right.is_hidden || left.tool_uses.len != right.tool_uses.len
		|| left.tool_results.len != right.tool_results.len || left.creases.len != right.creases.len { return false }
	for index in 0 .. left.tool_uses.len {
		a, b := &left.tool_uses[index], &right.tool_uses[index]
		if a.id.str() != b.id.str() || *a.name.borrow() != *b.name.borrow() || a.input != b.input { return false }
	}
	for index in 0 .. left.tool_results.len {
		a, b := &left.tool_results[index], &right.tool_results[index]
		if a.tool_use_id.str() != b.tool_use_id.str() || a.is_error != b.is_error || a.content.data != b.content.data || a.output != b.output { return false }
	}
	for index in 0 .. left.creases.len {
		a, b := &left.creases[index], &right.creases[index]
		if a.start != b.start || a.end != b.end || *a.icon_path.borrow() != *b.icon_path.borrow() || *a.label.borrow() != *b.label.borrow() { return false }
	}
	return true
}
