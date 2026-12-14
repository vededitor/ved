// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

fn te_max(a int, b int) int { return if a > b { a } else { b } }

fn te_min(a int, b int) int { return if a < b { a } else { b } }

fn te_bind_entry_actions(mut element UiElement, session_id string) {
	for mut action in element.actions {
		if action.kind.starts_with('thread_entry.') && 'view_session_id' !in action.payload {
			action.payload['view_session_id'] = session_id.clone()
		}
	}
	for mut child in element.children { te_bind_entry_actions(mut child, session_id.clone()) }
}

pub struct EntryIndexRange implements IClone {
pub mut:
	start int
	end   int
}

// EntryViewState, editor, terminal and search-bar objects are external modules.
// The host supplies these snapshots; absent widgets are not manufactured.
pub struct EntryViewState implements IClone {
pub mut:
	entries                      map[int]ThreadEntryView
	expanded_tool_calls          map[string]bool
	tool_content_visible         map[string]bool
	expanded_session_messages    map[string]bool
	thinking_blocks              map[string]ThinkingBlockState
	expanded_thinking_blocks     map[string]bool
	user_toggled_thinking_blocks map[string]bool
	auto_expanded_thought        ?string
	materialized_entries         map[int]bool
}

pub struct ThreadEntryView implements IClone {
pub mut:
	focus_handle           ?string
	terminal_views         map[string]TerminalViewSnapshot
	diff_editors           map[string]DiffEditorSnapshot
	patch_editors          map[string]string
	thought_scroll_handles map[int]string
}

pub struct ThinkingBlockState implements IClone {
pub mut:
	open        bool
	constrained bool
}

pub enum ThreadThinkingDisplay {
	auto
	preview
	always_expanded
	always_collapsed
}

pub struct TerminalViewSnapshot implements IClone {
pub mut:
	id         string
	scrollable bool
}

pub struct TerminalOutputSnapshot implements IClone {
pub mut:
	started_at_ms        i64
	ended_at_ms          ?i64
	content              string
	original_content_len int
	content_line_count   int
	exit_code            ?int
	signal               ?string
}

pub struct DiffEditorSnapshot implements IClone {
pub mut:
	editor_id          string
	focus_handle       string
	has_changes        bool
	has_revealed_range bool
}

pub struct PatchHunkSnapshot implements IClone {
pub mut:
	header    string
	buffer_id string
}

pub struct PatchFileSnapshot implements IClone {
pub mut:
	change_index int
	hunks        []PatchHunkSnapshot
}

pub struct PatchRenderSnapshot implements IClone {
pub mut:
	files    []PatchFileSnapshot
	fallback ?&acpthread.Markdown
}

pub struct MarkdownContextSnapshot implements IClone {
pub mut:
	link              ?string
	selected_text     ?string
	selected_markdown ?string
}

pub struct ThreadSearchBar implements IClone {
pub mut:
	id              string
	focus_handle    string
	query           string
	highlights      []EntryIndexRange
	pending_refresh bool
}

pub struct ThreadEntryState implements IClone {
pub mut:
	viewport_height            f64
	scroll_delta               f64
	visible_range              ?EntryIndexRange
	request_elicitations       []UiElement
	request_elicitations_ready bool
	subagent_scroll_handles    map[string]string
	deferred_search_entries    []int
	local_commands             []string
}

pub struct SuspiciousCharacter implements IClone {
pub mut:
	codepoint   rune
	description string
}

pub struct ConfusableScan implements IClone {
pub mut:
	available  bool
	display    string
	characters []SuspiciousCharacter
}

pub struct ConfusableFinding implements IClone {
pub mut:
	display    string
	characters []SuspiciousCharacter
	pending    bool
}

pub struct ThreadSandboxError implements IClone {
pub mut:
	message      string
	docs_section ?string
}

pub enum TerminalSandboxReasonKind {
	creation_failed
	disabled_for_thread
	unknown
}

pub struct TerminalSandboxReason implements IClone {
pub mut:
	kind  TerminalSandboxReasonKind = .unknown
	error ThreadSandboxError
}

pub struct TerminalSandboxWarning implements IClone {
pub mut:
	title    string
	detail   string
	docs_url string
}

pub struct OpenToolLocationOperation implements IClone {
pub mut:
	id         u64
	session_id string
	path       string
	line       ?u32
	anchor     ?acpthread.AgentLocation
	complete   bool
	error      ?string
}

pub struct OpenToolLocationResult implements IClone {
pub mut:
	error            ?string
	editor_id        ?string
	singleton        bool
	anchor_available bool
}

pub struct ThreadEntryContext {
pub mut:
	thinking_display                   ThreadThinkingDisplay
	max_content_width                  ?f64
	line_height                        f64 = 20
	show_turn_stats                    bool
	message_editor_min_lines           int = 3
	message_editor_max_lines           int = 10
	feedback_enabled                   bool
	organization_feedback_enabled      ?bool
	telemetry_sessions                 map[string]bool
	warn_confusable_unicode            bool = true
	confusable_scans                   map[string]ConfusableScan
	confusable_scan_requests           map[string]bool
	sandbox_reasons                    map[string]TerminalSandboxReason
	sandbox_docs_url                   string = 'https://zed.dev/docs/ai/agent-panel/sandboxing'
	terminal_outputs                   map[string]TerminalOutputSnapshot
	max_terminal_scroll_history_lines  int = 10000
	cancel_generation_on_terminal_stop bool
	patch_previews                     map[string]PatchRenderSnapshot
	markdown_contexts                  map[string]MarkdownContextSnapshot
	thread_views                       map[string]&ThreadView
	project_available                  bool
	workspace_available                bool
	project_paths                      map[string]string
	file_labels                        map[string]string
	file_icons                         map[string]string
	subagent_models                    map[string]string
	subagent_diff_stats                map[string]SubagentDiffStats
	open_location_operations           map[u64]OpenToolLocationOperation
}

pub struct SubagentDiffStats implements IClone {
pub mut:
	files         int
	lines_added   int
	lines_removed int
}

pub fn (state &EntryViewState) is_tool_call_expanded(id string) bool {
	return state.expanded_tool_calls[id]
}

pub fn (mut state EntryViewState) toggle_tool_call_expansion(id string) bool {
	value := !state.expanded_tool_calls[id]
	state.expanded_tool_calls[id.clone()] = value
	state.tool_content_visible[id] = value
	return value
}

pub fn (mut state EntryViewState) collapse_tool_call(id string) {
	state.expanded_tool_calls[id.clone()] = false
	state.tool_content_visible[id] = false
}

pub fn (state &EntryViewState) is_tool_call_content_visible(call &acpthread.ToolCall) bool {
	return state.expanded_tool_calls[call.id] || call.authorization_id() != none
}

// EntryViewState expansion logic from entry_view_state.rs:151-257. These state
// transitions are local; only the editor and terminal widget materialization
// remains supplied by the external GPUI host.
pub fn (mut state EntryViewState) auto_expand_streaming_thought(session &acpthread.AcpThread, display ThreadThinkingDisplay) bool {
	if display !in [.auto, .preview] { return false }
	mut next := ?string(none)
	if session.entries.len > 0 {
		last := session.entries.len - 1
		entry := &session.entries[last]
		if entry.kind == .assistant_message && entry.assistant.chunks.len > 0 {
			chunk := entry.assistant.chunks.len - 1
			if entry.assistant.chunks[chunk].message_kind == .thought { next = te_key(last, chunk) }
		}
	}
	if key := next {
		if state.auto_expanded_thought != ?string(key) {
			state.auto_expanded_thought = key.clone()
			state.expanded_thinking_blocks[key] = true
			return true
		}
	} else if key := state.auto_expanded_thought {
		if display == .auto && !state.user_toggled_thinking_blocks[key] {
			state.expanded_thinking_blocks.delete(key.clone())
		}
		state.auto_expanded_thought = none
		return true
	}
	return false
}

pub fn (mut state EntryViewState) toggle_thinking_block_expansion(key string, display ThreadThinkingDisplay) {
	expanded := state.expanded_thinking_blocks[key]
	user_toggled := state.user_toggled_thinking_blocks[key]
	match display {
		.auto {
			value := !(expanded || user_toggled)
			state.expanded_thinking_blocks[key.clone()] = value
			state.user_toggled_thinking_blocks[key] = value
		}
		.preview {
			if user_toggled {
				state.user_toggled_thinking_blocks[key.clone()] = false
				state.expanded_thinking_blocks[key] = false
			} else if expanded {
				state.user_toggled_thinking_blocks[key] = true
			} else {
				state.expanded_thinking_blocks[key.clone()] = true
				state.user_toggled_thinking_blocks[key] = true
			}
		}
		.always_expanded { state.user_toggled_thinking_blocks[key] = !user_toggled }
		.always_collapsed {
			state.user_toggled_thinking_blocks[key.clone()] = !user_toggled
			state.expanded_thinking_blocks[key] = !user_toggled
		}
	}
}

pub fn (state &EntryViewState) thinking_block_state(key string, display ThreadThinkingDisplay) ThinkingBlockState {
	user_toggled := state.user_toggled_thinking_blocks[key]
	expanded := state.expanded_thinking_blocks[key]
	return match display {
		.auto { ThinkingBlockState{ open: user_toggled || expanded } }
		.preview {
			ThinkingBlockState{ open: user_toggled || expanded, constrained: expanded && !user_toggled }
		}
		.always_expanded { ThinkingBlockState{ open: !user_toggled } }
		.always_collapsed { ThinkingBlockState{ open: user_toggled } }
	}
}

fn te_node(kind string, id string, text string, children []UiElement) UiElement {
	return UiElement{ kind: kind, id: id, text: text, children: children }
}

fn te_label(text string) UiElement {
	return UiElement{
		kind:  'label'
		text:  text
		style: {
			'size':  'small'
			'color': 'muted'
		}
	}
}

fn te_button(id string, text string, kind string, payload map[string]string, disabled bool) UiElement {
	return UiElement{
		kind:    'button'
		id:      id.clone()
		text:    text
		style:   {
			'size':     'small'
			'disabled': disabled.str()
		}
		actions: [UiAction{ kind: 'thread_entry.' + kind, id: id, payload: payload, boolean: disabled }]
	}
}

fn te_icon(name string, color string) UiElement {
	return UiElement{
		kind:  'icon'
		text:  name
		style: {
			'size':  'small'
			'color': color
		}
	}
}

fn te_wrapped(kind string, id string, style map[string]string, children []UiElement) UiElement {
	return UiElement{ kind: kind, id: id, style: style, children: children }
}

fn te_key(entry int, chunk int) string { return '${entry}:${chunk}' }

fn te_duration(ms i64) string {
	if ms < 60000 { return '${ms / 1000}s' }
	if ms < 3600000 { return '${ms / 60000}m ${(ms / 1000) % 60}s' }
	return '${ms / 3600000}h ${(ms / 60000) % 60}m'
}

fn te_tokens(tokens u64) string {
	if tokens >= 1000000 { return '${f64(tokens) / 1000000.0:.1f}m' }
	if tokens >= 1000 { return '${f64(tokens) / 1000.0:.1f}k' }
	return tokens.str()
}

fn te_bytes(bytes int) string {
	if bytes >= 1000000 { return '${f64(bytes) / 1000000.0:.1f} MB' }
	if bytes >= 1000 { return '${f64(bytes) / 1000.0:.1f} kB' }
	return '${bytes} B'
}
