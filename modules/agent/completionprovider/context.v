// SPDX-License-Identifier: GPL-3.0-or-later
module completionprovider

pub fn terminal_panel_dock_is_open(workspace &WorkspaceSnapshot) bool {
	return workspace.terminal_panel_present && workspace.terminal_panel_dock_open
}

pub fn context_from_focused(workspace &WorkspaceSnapshot) ?AgentContextSource {
	if workspace.agent_panel_focused { return none }
	if editor := workspace.active_editor {
		if workspace.editor_focused {
			return AgentContextSource{ kind: .editor, handle: editor.downgrade() }
		}
	} else if terminal := workspace.active_terminal {
		if workspace.terminal_focused {
			return AgentContextSource{ kind: .terminal_view, handle: terminal.downgrade() }
		}
	}
	if workspace.terminal_panel_present && workspace.terminal_panel_focused {
		return AgentContextSource{ kind: .terminal_panel }
	}
	return none
}

pub fn context_from_active(workspace &WorkspaceSnapshot) ?AgentContextSource {
	if editor := workspace.active_editor {
		return AgentContextSource{ kind: .editor, handle: editor.downgrade() }
	} else if terminal := workspace.active_terminal {
		return AgentContextSource{ kind: .terminal_view, handle: terminal.downgrade() }
	}
	if terminal_panel_dock_is_open(workspace) { return AgentContextSource{ kind: .terminal_panel } }
	return none
}

pub fn (source &AgentContextSource) exists(workspace &WorkspaceSnapshot) bool {
	if source.kind == .terminal_panel { return terminal_panel_dock_is_open(workspace) }
	if _ := source.handle.upgrade() { return true }
	return false
}

pub fn (source &AgentContextSource) read_selection(host &Host, workspace &WorkspaceSnapshot, include_current_line bool) !SelectionResult {
	match source.kind {
		.editor {
			editor := source.handle.upgrade() or { return SelectionResult{} }
			ranges := editor_selection_ranges(host, &editor, include_current_line)!
			if ranges.len == 0 { return SelectionResult{} }
			return SelectionResult{ found: true, value: AgentContextSelection{ kind: .editor, editor: ranges } }
		}
		.terminal_view {
			terminal := source.handle.upgrade() or { return SelectionResult{} }
			selected := terminal_view_selection(host, &terminal)!
			if !selected.present { return SelectionResult{} }
			return SelectionResult{ found: true, value: AgentContextSelection{ kind: .terminal_view, terminal: [selected.value.clone()] } }
		}
		.terminal_panel {
			if !workspace.terminal_panel_present || workspace.terminal_selections.len == 0 {
				return SelectionResult{}
			}
			return SelectionResult{ found: true, value: AgentContextSelection{ kind: .terminal_panel, terminal: workspace.terminal_selections.clone() } }
		}
	}
}

pub fn terminal_view_selection(host &Host, terminal &Handle) !OptionalText {
	c := host.core.get()
	text := c.api.terminal_selection(c.id, terminal)!
	if !text.present || text.value.len == 0 { return OptionalText{} }
	return text
}

pub fn editor_selection_ranges(host &Host, editor &Handle, include_current_line bool) ![]EditorSelection {
	c := host.core.get()
	selections := c.api.adjusted_selections(c.id, editor)!
	mut non_empty_rows := map[int]bool{}
	for selection in selections {
		if selection.start != selection.end {
			for row in selection.start.row .. selection.end.row + 1 { non_empty_rows[row] = true }
		}
	}
	mut seen := map[int]bool{}
	mut result := []EditorSelection{}
	for selection in selections {
		if selection.start == selection.end {
			if !include_current_line || selection.start.row in non_empty_rows || selection.start.row in seen {
				continue
			}
			seen[selection.start.row] = true
			location_option := c.api.buffer_location(c.id, editor, selection.start, .after)!
			if !location_option.found { continue }
			location := location_option.value.clone()
			range := c.api.buffer_line_range(c.id, &location.buffer, location.point.row)!
			start := c.api.anchor_offset(c.id, &location.buffer, range.start)!
			end := c.api.anchor_offset(c.id, &location.buffer, range.end)!
			if start == end { continue }
			result << EditorSelection{ buffer: location.buffer.clone(), range: range }
		} else {
			start_option := c.api.buffer_location(c.id, editor, selection.start, .after)!
			if !start_option.found { continue }
			start := start_option.value.clone()
			end_option := c.api.buffer_location(c.id, editor, selection.end, .before)!
			if !end_option.found { continue }
			end := end_option.value.clone()
			if !same_handle(&start.buffer, &end.buffer) { continue }
			start_offset := c.api.anchor_offset(c.id, &start.buffer, start.anchor)!
			end_offset := c.api.anchor_offset(c.id, &start.buffer, end.anchor)!
			if start_offset == end_offset { continue }
			result << EditorSelection{ buffer: start.buffer.clone(), range: AnchorRange{ start: start.anchor, end: end.anchor } }
		}
	}
	return result
}
