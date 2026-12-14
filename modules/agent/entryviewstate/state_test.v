// vtest vflags: -ownership
module entryviewstate

import sync.arc

struct Counts implements IClone {
	created  arc.Atomic[int]
	released arc.Atomic[int]
}

fn counts() Counts { return Counts{ created: arc.new_atomic(0), released: arc.new_atomic(0) } }

fn tracked(id u64, kind NativeKind, c &Counts) Handle {
	c.created.add(1)
	released := c.released.clone()
	return handle(id, kind, fn [released] (_ u64) { released.add(1) })
}

fn state_for(c &Counts) EntryViewState {
	workspace := tracked(1, .workspace, c)
	project := tracked(2, .project, c)
	return new_entry_view_state(tracked(3, .state, c), workspace.downgrade(), project.downgrade(),
		tracked(4, .thread_store, c), tracked(5, .capabilities, c), 'agent')
}

struct BlockOwner implements Owned, Drop {
mut:
	blocks []SourceBlock
}

fn (mut owner BlockOwner) drop() { owner.blocks = []SourceBlock{} }

struct FakeRuntime {
mut:
	counts            Counts
	next_id           u64 = 1000
	display           ThinkingDisplay
	queue             []ThreadEntry
	rewind            bool = true
	invalid_blocks    map[u64]bool
	converted         []u64
	read_only         map[u64]bool
	focused           bool
	read_only_changes []bool
	source_updates    []int
	message_options   []MessageEditorOptions
	message_callbacks []MessageCallback
	diff_callbacks    []DiffCallback
	events            []EntryViewEvent
	terminal_options  []TerminalOptions
	diff_options      []DiffEditorOptions
	process_backed    map[u64]bool
	has_output        map[u64]bool
	bottom_scrolled   []u64
	font_rems         f32 = 0.75
	font_px           f32 = 16
	style_updates     []TextStyleRefinement
	style_notified    []u64
	buffer_available  bool    = true
	file_path         ?string = 'src/file.v'
	buffer_lookups    []u64
	offsets           []u64
}

fn runtime_for(c &Counts) FakeRuntime { return FakeRuntime{ counts: c.clone() } }

fn (mut r FakeRuntime) native(kind NativeKind) Handle {
	r.next_id++
	return tracked(r.next_id, kind, &r.counts)
}

fn (mut r FakeRuntime) thinking_display() ThinkingDisplay { return r.display }

fn (mut r FakeRuntime) thread_entry(_ &Handle, _ u64) ?ThreadEntry {
	if r.queue.len == 0 { return none }
	return r.queue.pop_left()
}

fn (mut r FakeRuntime) can_rewind_to(_ &Handle, _ ?string) bool { return r.rewind }

fn (mut r FakeRuntime) can_convert_to_v1(block &SourceBlock) bool {
	r.converted << block.native.id()
	return !r.invalid_blocks[block.native.id()]
}

fn (mut r FakeRuntime) message_editor_read_only(editor &Handle) bool {
	return r.read_only[editor.id()]
}

fn (mut r FakeRuntime) message_editor_is_focused(_ &Handle) bool { return r.focused }

fn (mut r FakeRuntime) set_message_read_only(editor &Handle, read_only bool) {
	r.read_only[editor.id()] = read_only
	r.read_only_changes << read_only
}

fn (mut r FakeRuntime) set_source_message(_ &Handle, blocks []SourceBlock) {
	mut owner := BlockOwner{ blocks: blocks }
	defer { owner.drop() }
	r.source_updates << owner.blocks.len
}

fn (mut r FakeRuntime) new_message_editor(options MessageEditorOptions) Handle {
	r.message_options << options
	return r.native(.message_editor)
}

fn (mut r FakeRuntime) detach_message_subscription(_ &Handle, callback MessageCallback) {
	r.message_callbacks << callback
}

fn (mut r FakeRuntime) detach_diff_subscription(_ &Handle, callback DiffCallback) {
	r.diff_callbacks << callback
}

fn (mut r FakeRuntime) new_focus_handle() Handle { return r.native(.focus) }

fn (mut r FakeRuntime) message_focus_handle(_ &Handle) Handle { return r.native(.focus) }

fn (mut r FakeRuntime) new_scroll_handle() Handle { return r.native(.scroll) }

fn (mut r FakeRuntime) scroll_to_bottom(scroll &Handle) { r.bottom_scrolled << scroll.id() }

fn (mut r FakeRuntime) terminal_is_process_backed(terminal &Handle) bool {
	return r.process_backed[terminal.id()]
}

fn (mut r FakeRuntime) terminal_has_output(terminal &Handle) bool {
	return r.has_output[terminal.id()]
}

fn (mut r FakeRuntime) terminal_inner(_ &Handle) Handle { return r.native(.terminal_inner) }

struct TerminalArguments implements Owned, Drop {
mut:
	inner     Handle
	workspace WeakHandle
	project   WeakHandle
}

fn (mut owner TerminalArguments) drop() {
	owner.inner.drop()
	owner.workspace.drop()
	owner.project.drop()
}

fn (mut r FakeRuntime) new_terminal_view(inner Handle, workspace WeakHandle, project WeakHandle, options TerminalOptions) Handle {
	mut owned := TerminalArguments{ inner: inner, workspace: workspace, project: project }
	defer { owned.drop() }
	assert owned.inner.kind() == .terminal_inner
	r.terminal_options << options
	return r.native(.terminal_view)
}

fn (mut r FakeRuntime) diff_multibuffer(_ &Handle) Handle { return r.native(.multibuffer) }

fn (mut r FakeRuntime) new_diff_editor(multibuffer Handle, options DiffEditorOptions) Handle {
	mut owner := multibuffer
	defer { owner.drop() }
	assert owner.kind() == .multibuffer
	r.diff_options << options
	return r.native(.editor)
}

fn (mut r FakeRuntime) multibuffer_buffer(_ &Handle, buffer_id u64) ?Handle {
	r.buffer_lookups << buffer_id
	if !r.buffer_available { return none }
	return r.native(.buffer)
}

fn (mut r FakeRuntime) offset_to_point(_ &Handle, offset u64) Point {
	r.offsets << offset
	return Point{ row: u32(offset / 100), column: u32(offset % 100) }
}

fn (mut r FakeRuntime) diff_file_path(_ &Handle) ?string {
	if path := r.file_path { return path.clone() }
	return none
}

fn (mut r FakeRuntime) small_text_rems() f32 { return r.font_rems }

fn (mut r FakeRuntime) agent_ui_font_size_px() f32 { return r.font_px }

fn (mut r FakeRuntime) set_text_style_refinement(_ &Handle, style TextStyleRefinement) {
	r.style_updates << style
}

fn (mut r FakeRuntime) notify_editor(editor &Handle) { r.style_notified << editor.id() }

fn (mut r FakeRuntime) emit(_ &Handle, event EntryViewEvent) { r.events << event }

fn event_count(r &FakeRuntime, kind ViewEventKind) int {
	mut n := 0
	for i in 0 .. r.events.len { if r.events[i].kind == kind { n++ } }
	return n
}

fn tool_entry(id string, status ToolStatus, terminals []Handle, diffs []Handle, patches []Handle) ThreadEntry {
	mut patch_owner := PatchBufferOwner{ buffers: patches }
	mut hunks := []PatchHunk{}
	for patch_owner.buffers.len > 0 { hunks << PatchHunk{ buffer: patch_owner.buffers.pop_left() } }
	return ThreadEntry{
		kind:  .tool_call
		tools: [ToolCall{
			id:        id
			status:    status
			terminals: terminals
			diffs:     diffs
			content:   [ToolContent{ kind: .other },
				ToolContent{ kind: .diff_patch, files: [PatchFile{ hunks: hunks }] }]
		}]
	}
}

struct PatchBufferOwner implements Owned {
mut:
	buffers []Handle
}

fn user_entry(version u64, c &Counts) ThreadEntry {
	return ThreadEntry{ kind: .user_message, users: [UserMessage{ client_id: 'client', source_version: version, source_blocks: [SourceBlock{ native: tracked(70, .source_block, c) }] }] }
}

fn thought_snapshot(version u64) ThreadSnapshot {
	return ThreadSnapshot{ entries: [ThreadEntry{ kind: .assistant_message, assistants: [AssistantMessage{ chunks: [AssistantChunk{ kind: .thought, source_version: version }] }] }] }
}

fn test_thinking_auto_tracking_and_preview_manual_expansion() {
	c := counts()
	mut r := runtime_for(&c)
	mut state := state_for(&c)
	key := ThinkingKey{ entry_index: 0, chunk_index: 0 }
	snapshot := thought_snapshot(1)
	assert state.auto_expand_streaming_thought(&snapshot, mut r)
	assert !state.auto_expand_streaming_thought(&snapshot, mut r)
	assert state.is_auto_expanded_thinking_block(key)
	open, constrained := state.thinking_block_state(key, mut r)
	assert open && !constrained
	assert state.auto_expand_streaming_thought(&ThreadSnapshot{}, mut r)
	after, _ := state.thinking_block_state(key, mut r)
	assert !after
	r.display = .preview
	assert state.auto_expand_streaming_thought(&snapshot, mut r)
	preview, limited := state.thinking_block_state(key, mut r)
	assert preview && limited
	state.toggle_thinking_block_expansion(key, mut r)
	manual, full := state.thinking_block_state(key, mut r)
	assert manual && !full
	assert state.auto_expand_streaming_thought(&ThreadSnapshot{}, mut r)
	still, _ := state.thinking_block_state(key, mut r)
	assert still
	state.toggle_thinking_block_expansion(key, mut r)
	closed, _ := state.thinking_block_state(key, mut r)
	assert !closed
	state.clear_auto_expand_tracking()
	assert !state.is_auto_expanded_thinking_block(key)
}

fn test_all_thinking_display_modes_and_manual_auto_retention() {
	c := counts()
	mut r := runtime_for(&c)
	mut state := state_for(&c)
	key := ThinkingKey{}
	r.display = .always_expanded
	open, _ := state.thinking_block_state(key, mut r)
	assert open
	first_snapshot := thought_snapshot(1)
	assert !state.auto_expand_streaming_thought(&first_snapshot, mut r)
	state.toggle_thinking_block_expansion(key, mut r)
	closed, _ := state.thinking_block_state(key, mut r)
	assert !closed
	state.toggle_thinking_block_expansion(key, mut r)
	r.display = .always_collapsed
	a, _ := state.thinking_block_state(key, mut r)
	assert !a
	state.toggle_thinking_block_expansion(key, mut r)
	b, _ := state.thinking_block_state(key, mut r)
	assert b
	state.toggle_thinking_block_expansion(key, mut r)
	r.display = .auto
	state.toggle_thinking_block_expansion(key, mut r)
	second_snapshot := thought_snapshot(2)
	assert state.auto_expand_streaming_thought(&second_snapshot, mut r)
	assert state.auto_expand_streaming_thought(&ThreadSnapshot{}, mut r)
	kept, _ := state.thinking_block_state(key, mut r)
	assert kept
}

fn test_reindex_removal_and_expansion_sets_release_removed_entries() {
	c := counts()
	mut state := state_for(&c)
	for _ in 0 .. 5 {
		state.entries << Entry{ kind: .elicitation, focus: [tracked(30, .focus, &c)] }
	}
	state.expanded_thinking_blocks = [ThinkingKey{ entry_index: 0, chunk_index: 1 },
		ThinkingKey{ entry_index: 2, chunk_index: 2 }, ThinkingKey{ entry_index: 4, chunk_index: 3 }]
	state.user_toggled_thinking_blocks = state.expanded_thinking_blocks.clone()
	state.auto_expanded_thinking_block = ThinkingKey{ entry_index: 4, chunk_index: 3 }
	state.expanded_compactions = {
		u64(0): true
		u64(2): true
		u64(4): true
	}
	state.expand_tool_call('retained-tool')
	message := 'message'
	state.toggle_session_message_card_expansion(&message)
	before := c.released.load()
	state.remove(IndexRange{ start: 1, end: 3 })
	assert state.entries.len == 3 && c.released.load() == before + 2
	assert state.expanded_thinking_blocks == [
		ThinkingKey{ entry_index: 0, chunk_index: 1 },
		ThinkingKey{ entry_index: 2, chunk_index: 3 },
	]
	assert state.user_toggled_thinking_blocks == state.expanded_thinking_blocks
	assert state.is_auto_expanded_thinking_block(ThinkingKey{ entry_index: 2, chunk_index: 3 })
	assert state.is_compaction_expanded(2) && !state.is_compaction_expanded(4)
	id := 'retained-tool'
	assert state.is_tool_call_expanded(&id) && state.is_session_message_card_expanded(&message)
	assert reindex_after_removal(1, IndexRange{ start: 1, end: 3 }) == none
	assert reindex_after_removal(5, IndexRange{ start: 1, end: 3 }) or { panic('missing') } == 3
}

fn test_user_message_preserves_draft_and_read_only_selection_refresh_rules() {
	c := counts()
	mut r := runtime_for(&c)
	mut state := state_for(&c)
	thread_handle := tracked(10, .acp_thread, &c)
	r.queue << user_entry(1, &c)
	state.sync_entry(0, &thread_handle, mut r)
	assert r.message_options.len == 1 && r.source_updates == [1]
	assert r.message_options[0].placeholder == 'Edit message － @ to include context'
	assert r.message_options[0].auto_height && r.message_options[0].min_lines == 1 && r.message_options[0].max_lines == none
	r.focused = true
	r.queue << user_entry(2, &c)
	state.sync_entry(0, &thread_handle, mut r)
	assert r.source_updates.len == 1 && state.entries[0].synced_source_version == 1
	r.rewind = false
	r.queue << user_entry(2, &c)
	state.sync_entry(0, &thread_handle, mut r)
	assert r.source_updates.len == 2 && state.entries[0].synced_source_version == 2 && r.read_only_changes.last()
	r.focused = false
	r.queue << user_entry(2, &c)
	state.sync_entry(0, &thread_handle, mut r)
	assert r.source_updates.len == 2
	r.focused = true
	r.queue << user_entry(3, &c)
	state.sync_entry(0, &thread_handle, mut r)
	assert r.source_updates.len == 3 && state.entries[0].synced_source_version == 3
	r.rewind = true
	r.invalid_blocks[70] = true
	r.queue << user_entry(4, &c)
	state.sync_entry(0, &thread_handle, mut r)
	assert r.read_only_changes.last() && r.source_updates.len == 4
}

fn test_restore_defers_content_and_live_materialization_suppresses_restored_events() {
	c := counts()
	mut r := runtime_for(&c)
	mut state := state_for(&c)
	thread_handle := tracked(10, .acp_thread, &c)
	terminal := tracked(20, .terminal, &c)
	diff := tracked(21, .diff, &c)
	patch := tracked(22, .multibuffer, &c)
	r.queue << tool_entry('call', .completed, [terminal.clone()], [diff.clone()], [patch.clone()])
	state.sync_entry_initial(0, &thread_handle, mut r)
	assert state.entries[0].tools[0].content.len == 0 && r.events.len == 0
	assert state.entries[0].tools[0].restored_view_ids.len == 3
	r.queue << tool_entry('call', .completed, [terminal.clone()], [diff.clone()], [patch.clone()])
	state.sync_entry(0, &thread_handle, mut r)
	assert state.entries[0].tools[0].content.len == 3 && r.events.len == 0
	assert state.entries[0].tools[0].restored_view_ids.len == 0
	assert r.diff_callbacks.len == 1 && r.diff_options.len == 2
	mut e := state.entry(0) or { panic('missing') }
	defer { e.drop() }
	mut terminal_view := e.value().terminal(&terminal) or { panic('missing') }
	defer { terminal_view.drop() }
	mut diff_view := e.value().editor_for_diff(&diff) or { panic('missing') }
	defer { diff_view.drop() }
	mut patch_view := e.value().editor_for_patch_hunk(&patch) or { panic('missing') }
	defer { patch_view.drop() }
	assert terminal_view.kind() == .terminal_view && diff_view.kind() == .editor && patch_view.kind() == .editor
}

fn test_terminal_lifecycle_respects_completed_output_visibility_and_materialize_mode() {
	c := counts()
	mut r := runtime_for(&c)
	mut state := state_for(&c)
	thread_handle := tracked(10, .acp_thread, &c)
	terminal := tracked(20, .terminal, &c)
	r.process_backed[20] = true
	r.queue << tool_entry('call', .pending, [terminal.clone()], [], [])
	state.sync_entry(0, &thread_handle, mut r)
	assert event_count(&r, .new_terminal) == 1
	r.queue << tool_entry('call', .completed, [terminal.clone()], [], [])
	state.materialize_entry(0, &thread_handle, mut r)
	assert event_count(&r, .terminal_moved_to_background) == 0
	r.queue << tool_entry('call', .completed, [terminal.clone()], [], [])
	state.sync_entry(0, &thread_handle, mut r)
	assert event_count(&r, .terminal_moved_to_background) == 1
	r.has_output[20] = true
	r.queue << tool_entry('call', .completed, [terminal.clone()], [], [])
	state.sync_entry(0, &thread_handle, mut r)
	assert event_count(&r, .terminal_moved_to_background) == 1
	r.has_output[20] = false
	r.queue << tool_entry('call', .completed, [terminal.clone()], [], [])
	state.sync_entry_initial(0, &thread_handle, mut r)
	assert event_count(&r, .terminal_moved_to_background) == 1
	state.expand_tool_call('call')
	r.queue << tool_entry('call', .completed, [terminal.clone()], [], [])
	state.sync_entry_initial(0, &thread_handle, mut r)
	assert event_count(&r, .terminal_moved_to_background) == 2
}

fn test_authorization_materializes_restore_and_stale_patch_views_release() {
	c := counts()
	mut r := runtime_for(&c)
	mut state := state_for(&c)
	thread_handle := tracked(10, .acp_thread, &c)
	patch := tracked(22, .multibuffer, &c)
	r.queue << ThreadEntry{ kind: .tool_call, tools: [ToolCall{ id: 'authorized', authorization_id: '', content: [ToolContent{ kind: .diff_patch, files: [PatchFile{ hunks: [PatchHunk{ buffer: patch.clone() }] }] }] }] }
	state.sync_entry_initial(0, &thread_handle, mut r)
	assert state.entries[0].tools[0].content.len == 1 && r.events.len == 0
	weak := state.entries[0].tools[0].content[0].view.downgrade()
	r.queue << tool_entry('authorized', .pending, [], [], [])
	state.sync_entry_initial(0, &thread_handle, mut r)
	assert weak.upgrade() == none && state.entries[0].tools[0].content.len == 0
	assert state.entries[0].tools[0].patch_hunk_ids.len == 0 && state.entries[0].tools[0].restored_view_ids.len == 0
}

fn test_diff_callback_uses_first_buffer_first_range_and_captured_owners() {
	c := counts()
	mut r := runtime_for(&c)
	mut state := state_for(&c)
	thread_handle := tracked(10, .acp_thread, &c)
	diff := tracked(21, .diff, &c)
	r.queue << tool_entry('call', .pending, [], [diff.clone()], [])
	state.sync_entry(0, &thread_handle, mut r)
	callback := r.diff_callbacks.pop()
	assert diff.strong_count() == 2
	callback.invoke(&EditorEvent{ kind: .other }, mut r)
	assert r.buffer_lookups.len == 0
	event := EditorEvent{ kind: .open_excerpts_requested, split: true, selections_by_buffer: [
		SelectionsByBuffer{ buffer_id: 7, ranges: [SelectionRange{ start: 305, end: 310 },
			SelectionRange{ start: 600, end: 700 }] },
		SelectionsByBuffer{ buffer_id: 8, ranges: [SelectionRange{ start: 900, end: 999 }] },
	] }
	callback.invoke(&event, mut r)
	assert r.buffer_lookups == [u64(7)]
	assert r.offsets == [u64(305)]
	assert r.events[r.events.len - 1].kind == .open_diff_location && r.events[r.events.len - 1].position == Point{ row: 3, column: 5 }
	assert r.events[r.events.len - 1].split && r.events[r.events.len - 1].path == 'src/file.v'
	r.file_path = none
	callback.invoke(&event, mut r)
	assert event_count(&r, .open_diff_location) == 1
	r.buffer_available = false
	callback.invoke(&event, mut r)
	assert r.offsets.len == 2
}

fn test_assistant_scroll_tracks_only_changed_last_thought_version_and_focus_kinds() {
	c := counts()
	mut r := runtime_for(&c)
	mut state := state_for(&c)
	thread_handle := tracked(10, .acp_thread, &c)
	for version in [u64(1), 1, 2] {
		r.queue << ThreadEntry{ kind: .assistant_message, assistants: [AssistantMessage{ chunks: [AssistantChunk{ kind: .thought, source_version: version }] }] }
		state.sync_entry(0, &thread_handle, mut r)
	}
	assert r.bottom_scrolled.len == 2 && r.bottom_scrolled[0] == r.bottom_scrolled[1]
	r.queue << ThreadEntry{ kind: .assistant_message, assistants: [AssistantMessage{ chunks: [
		AssistantChunk{ kind: .other },
		AssistantChunk{ kind: .thought, source_version: 2 },
	] }] }
	state.sync_entry(0, &thread_handle, mut r)
	assert r.bottom_scrolled.len == 2
	assert state.entries[0].scroll_handle_for_assistant_message_chunk(1) == none
	for kind in [EntryKind.elicitation, .session_message, .context_compaction] {
		r.queue << ThreadEntry{ kind: kind }
		state.sync_entry(0, &thread_handle, mut r)
		assert state.entries[0].kind == kind
	}
	assert state.entries[0].focus_handle(mut r) == none
	mut fallback := state.entries[0].focusable_handle(mut r)
	defer { fallback.drop() }
	assert fallback.kind() == .focus
}

fn test_terminal_editor_configuration_and_font_updates_exclude_terminals() {
	c := counts()
	mut r := runtime_for(&c)
	mut state := state_for(&c)
	thread_handle := tracked(10, .acp_thread, &c)
	terminal := tracked(20, .terminal, &c)
	diff := tracked(21, .diff, &c)
	r.queue << tool_entry('call', .pending, [terminal.clone()], [diff.clone()], [])
	state.sync_entry(0, &thread_handle, mut r)
	t := r.terminal_options[0]
	assert t.read_only && t.background_corners && t.bottom_left_rems == 0.375 && t.bottom_right_rems == 0.375
	assert t.top_left_rems == 0 && t.content_top_padding_rems == 0.5 && t.embedded_max_lines or { panic('missing') } == 1000
	e := r.diff_options[0]
	assert e.full_mode && e.size_by_content && !e.scale_ui_elements_with_buffer_font_size && !e.show_active_line_background
	assert !e.show_gutter && !e.diagnostics_enabled && e.diagnostics_severity_off && !e.expand_excerpt_buttons && !e.vertical_scrollbar
	assert e.minimap_disabled && e.soft_wrap_none && e.forbid_vertical_scroll && !e.indent_guides && e.read_only && e.delegate_open_excerpts
	assert !e.bookmarks && !e.breakpoints && !e.code_actions && !e.git_diff_gutter && e.expand_all_diff_hunks && e.hidden_unstaged_diff_hunk_renderer
	assert e.text_style.font_size_px == 12
	r.font_px = 20
	state.agent_ui_font_size_changed(mut r)
	assert r.style_updates.len == 1 && r.style_updates[0].font_size_px == 15 && r.style_notified.len == 1
}

fn dead_callback(c &Counts) MessageCallback {
	state := state_for(c)
	return MessageCallback{ target: state.identity.downgrade(), entry_index: 9 }
}

fn test_message_callbacks_capture_index_forward_owned_event_and_ignore_dead_state() {
	c := counts()
	mut r := runtime_for(&c)
	mut state := state_for(&c)
	thread_handle := tracked(10, .acp_thread, &c)
	r.queue << user_entry(1, &c)
	state.sync_entry(0, &thread_handle, mut r)
	callback := r.message_callbacks.pop()
	event := MessageEvent{ native: tracked(90, .message_event, &c) }
	callback.invoke(state.entries[0].user_editors[0].clone(), &event, mut r)
	assert r.events[r.events.len - 1].kind == .message_editor_event && r.events[r.events.len - 1].entry_index == 0
	assert r.events[r.events.len - 1].message_events[0].native.id() == 90
	dead := dead_callback(&c)
	before := c.released.load()
	dead.invoke(tracked(91, .message_editor, &c), &event, mut r)
	assert r.events.len == 1 && c.released.load() == before + 1
}

fn entire_scope(c &Counts) {
	mut r := runtime_for(c)
	mut state := state_for(c)
	thread_handle := tracked(10, .acp_thread, c)
	terminal := tracked(20, .terminal, c)
	diff := tracked(21, .diff, c)
	patch := tracked(22, .multibuffer, c)
	r.queue << tool_entry('call', .pending, [terminal.clone()], [diff.clone()], [patch.clone()])
	state.sync_entry(0, &thread_handle, mut r)
	r.queue << user_entry(1, c)
	state.sync_entry(1, &thread_handle, mut r)
	r.queue << ThreadEntry{ kind: .assistant_message, assistants: [AssistantMessage{ chunks: [AssistantChunk{ kind: .thought, source_version: 1 }] }] }
	state.sync_entry(2, &thread_handle, mut r)
	assert state.entries.len == 3
	state.remove(IndexRange{ start: 0, end: 3 })
	assert state.entries.len == 0
}

fn test_full_lifecycle_releases_every_native_owner() {
	c := counts()
	entire_scope(&c)
	assert c.created.load() > 15
	assert c.released.load() == c.created.load()
}
