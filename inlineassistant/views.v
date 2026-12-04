// SPDX-License-Identifier: GPL-3.0-or-later
module inlineassistant

// Scalar projections retain and release the complete snapshot within this call.
pub fn (owner &Codegen) status() CodegenStatus {
	mut data := owner.state.snapshot()
	defer { data.drop() }
	return data.status
}

pub fn (owner &PromptEditor) has_focus() bool {
	mut data := owner.state.snapshot()
	defer { data.drop() }
	return data.focused
}

pub fn (owner &PromptEditor) contains_focus() bool {
	mut data := owner.state.snapshot()
	defer { data.drop() }
	return data.contains_focus
}

pub fn (owner &PromptEditor) max_row() u32 {
	mut data := owner.state.snapshot()
	defer { data.drop() }
	return data.max_row
}

pub fn (owner &Editor) has_prediction() bool {
	mut data := owner.state.snapshot()
	defer { data.drop() }
	return data.active_edit_prediction
}

pub fn (owner &Workspace) has_agent_panel() bool {
	mut data := owner.state.snapshot()
	defer { data.drop() }
	return data.agent_panel_exists
}

fn (assistant &InlineAssistant) assist_language(assist &InlineAssist) ![]string {
	mut owner := assist.editor.upgrade() or { return []string{} }
	defer { owner.drop() }
	mut data := owner.get().state.snapshot()
	defer { data.drop() }
	start := data.snapshot.position(assist.range.start)!
	end := data.snapshot.position(assist.range.end)!
	mut pieces := assistant.backend.get().split_ranges(&data.snapshot, PointRange{ start: start.point, end: end.point })!
	defer {
		pieces.clear()
		unsafe { pieces.free() }
	}
	if pieces.len == 0 { return []string{} }
	return pieces[0].buffer.get().language.clone()
}
