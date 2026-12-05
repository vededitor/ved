// SPDX-License-Identifier: GPL-3.0-or-later
module entryviewstate

import sync.arc

pub enum NativeKind {
	other
	state
	workspace
	project
	thread_store
	capabilities
	acp_thread
	source_block
	message_editor
	editor
	terminal
	terminal_inner
	terminal_view
	diff
	multibuffer
	buffer
	focus
	scroll
	message_event
}

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	kind    NativeKind
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut lease NativeLease) drop() {
	if !lease.released {
		lease.released = true
		lease.release(lease.id)
	}
}

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[NativeLease]
}

pub struct WeakHandle implements Owned, IClone, Drop {
	owner arc.Weak[NativeLease]
}

pub fn handle(id u64, kind NativeKind, release fn (u64)) Handle {
	return Handle{ owner: arc.new(NativeLease{ id: id, kind: kind, release: release }) }
}

pub fn (h &Handle) clone() Handle { return Handle{ owner: h.owner.clone() } }

pub fn (h &Handle) id() u64 { return h.owner.get().id }

pub fn (h &Handle) kind() NativeKind { return h.owner.get().kind }

pub fn (h &Handle) strong_count() u64 { return h.owner.strong_count() }

pub fn (h &Handle) downgrade() WeakHandle { return WeakHandle{ owner: h.owner.downgrade() } }

pub fn (h &WeakHandle) clone() WeakHandle { return WeakHandle{ owner: h.owner.clone() } }

pub fn (h &WeakHandle) upgrade() ?Handle {
	owner := h.owner.upgrade() or { return none }
	return Handle{ owner: owner }
}

pub fn (mut h Handle) drop() { h.owner.drop() }

pub fn (mut h WeakHandle) drop() { h.owner.drop() }

pub struct IndexRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct ThinkingKey implements Copy {
pub:
	entry_index u64
	chunk_index u64
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub enum ThinkingDisplay {
	auto
	preview
	always_expanded
	always_collapsed
}

pub enum ChunkKind {
	thought
	other
}

pub struct AssistantChunk implements Copy {
pub:
	kind           ChunkKind
	source_version u64
}

pub struct AssistantMessage implements IClone {
pub:
	chunks []AssistantChunk
}

pub struct SourceBlock implements Owned, IClone {
pub:
	native Handle
}

pub fn (block &SourceBlock) clone() SourceBlock {
	return SourceBlock{ native: block.native.clone() }
}

pub struct UserMessage implements Owned {
pub:
	client_id      ?string
	source_blocks  []SourceBlock
	source_version u64
}

pub enum ToolStatus {
	pending
	in_progress
	completed
	failed
}

pub enum ToolContentKind {
	other
	diff_patch
}

pub struct PatchHunk implements Owned {
pub:
	buffer Handle
}

pub struct PatchFile implements Owned {
pub:
	hunks []PatchHunk
}

pub struct ToolContent implements Owned {
pub:
	kind  ToolContentKind
	files []PatchFile
}

pub struct ToolCall implements Owned {
pub:
	id               string
	authorization_id ?string
	status           ToolStatus
	terminals        []Handle
	diffs            []Handle
	content          []ToolContent
}

pub enum EntryKind {
	user_message
	tool_call
	elicitation
	session_message
	assistant_message
	context_compaction
}

pub struct ThreadEntry implements Owned, Drop {
pub:
	kind EntryKind
pub mut:
	users      []UserMessage
	tools      []ToolCall
	assistants []AssistantMessage
}

pub fn (mut entry ThreadEntry) drop() {
	entry.users = []UserMessage{}
	entry.tools = []ToolCall{}
	entry.assistants = []AssistantMessage{}
}

pub struct ThreadSnapshot implements Owned {
pub:
	entries []ThreadEntry
}

pub struct TextStyleRefinement implements Copy {
pub:
	has_font_size bool
	font_size_px  f32
}

pub struct TerminalOptions implements Copy {
pub:
	read_only                bool
	background_corners       bool
	top_left_rems            f32
	top_right_rems           f32
	bottom_left_rems         f32
	bottom_right_rems        f32
	content_top_padding_rems f32
	embedded_max_lines       ?u64
}

pub struct DiffEditorOptions implements Copy {
pub:
	full_mode                               bool
	scale_ui_elements_with_buffer_font_size bool
	show_active_line_background             bool
	size_by_content                         bool
	show_gutter                             bool
	diagnostics_enabled                     bool
	diagnostics_severity_off                bool
	expand_excerpt_buttons                  bool
	vertical_scrollbar                      bool
	minimap_disabled                        bool
	soft_wrap_none                          bool
	forbid_vertical_scroll                  bool
	indent_guides                           bool
	read_only                               bool
	delegate_open_excerpts                  bool
	bookmarks                               bool
	breakpoints                             bool
	code_actions                            bool
	git_diff_gutter                         bool
	expand_all_diff_hunks                   bool
	hidden_unstaged_diff_hunk_renderer      bool
	text_style                              TextStyleRefinement
}

pub struct MessageEditorOptions implements Owned {
pub:
	workspace    WeakHandle
	project      WeakHandle
	thread_store []Handle
	capabilities Handle
	agent_id     string
	placeholder  string
	auto_height  bool
	min_lines    u64
	max_lines    ?u64
}

pub struct MessageEvent implements Owned, IClone {
pub:
	native Handle
}

pub fn (event &MessageEvent) clone() MessageEvent {
	return MessageEvent{ native: event.native.clone() }
}

pub enum EditorEventKind {
	other
	open_excerpts_requested
}

pub struct SelectionRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct SelectionsByBuffer implements Owned {
pub:
	buffer_id u64
	ranges    []SelectionRange
}

pub struct EditorEvent implements Owned {
pub:
	kind                 EditorEventKind
	selections_by_buffer []SelectionsByBuffer
	split                bool
}

pub enum ViewEventKind {
	new_diff
	new_terminal
	terminal_moved_to_background
	message_editor_event
	open_diff_location
}

pub struct EntryViewEvent implements Owned {
pub:
	entry_index     u64
	kind            ViewEventKind
	tool_call_id    string
	message_editors []Handle
	message_events  []MessageEvent
	path            string
	position        Point
	split           bool
}

// Required native boundaries for the imported acp_thread, editor and GPUI modules.
// Detached subscriptions retain their owned callbacks until their target state
// is destroyed; native event delivery invokes the local callback methods.
pub interface Runtime {
mut:
	thinking_display() ThinkingDisplay
	thread_entry(acp_thread &Handle, index u64) ?ThreadEntry
	can_rewind_to(acp_thread &Handle, client_id ?string) bool
	can_convert_to_v1(block &SourceBlock) bool
	message_editor_read_only(editor &Handle) bool
	message_editor_is_focused(editor &Handle) bool
	set_message_read_only(editor &Handle, read_only bool)
	set_source_message(editor &Handle, blocks []SourceBlock)
	new_message_editor(options MessageEditorOptions) Handle
	detach_message_subscription(editor &Handle, callback MessageCallback)
	detach_diff_subscription(editor &Handle, callback DiffCallback)
	new_focus_handle() Handle
	message_focus_handle(editor &Handle) Handle
	new_scroll_handle() Handle
	scroll_to_bottom(scroll &Handle)
	terminal_is_process_backed(terminal &Handle) bool
	terminal_has_output(terminal &Handle) bool
	terminal_inner(terminal &Handle) Handle
	new_terminal_view(inner Handle, workspace WeakHandle, project WeakHandle, options TerminalOptions) Handle
	diff_multibuffer(diff &Handle) Handle
	new_diff_editor(multibuffer Handle, options DiffEditorOptions) Handle
	multibuffer_buffer(multibuffer &Handle, buffer_id u64) ?Handle
	offset_to_point(buffer &Handle, offset u64) Point
	diff_file_path(diff &Handle) ?string
	small_text_rems() f32
	agent_ui_font_size_px() f32
	set_text_style_refinement(editor &Handle, style TextStyleRefinement)
	notify_editor(editor &Handle)
	emit(target &Handle, event EntryViewEvent)
}
