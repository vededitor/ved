// vtest vflags: -ownership
module inlineassistant

import sync.arc

#include "@VMODROOT/modules/agent/inlineassistant/fixture.h"

fn C.ia_reset()
fn C.ia_next() u64
fn C.ia_new_lease()
fn C.ia_release()
fn C.ia_create_count() int
fn C.ia_release_count() int
fn C.ia_record(int, u64, u64, int)
fn C.ia_count(int) int
fn C.ia_last_target(int) u64
fn C.ia_last_assist(int) u64
fn C.ia_config(int, int)
fn C.ia_configuration() int
fn C.ia_authenticate()
fn C.ia_poll_auth() int
fn C.ia_poll_dialog() int
fn C.ia_choice() int
fn C.ia_start()
fn C.ia_start_count() int
fn C.ia_split(u32, u32, u32, u32)
fn C.ia_split_count() int
fn C.ia_split_value(int, int) u32
fn C.ia_error()
fn C.ia_error_seen() int

fn released(id &string) {
	assert id.len > 0
	C.ia_release()
}

fn lease_fixture(kind string) Lease {
	C.ia_new_lease()
	return Lease{ id: '${kind}:${C.ia_next()}', release: released }
}

fn observe_fixture(request &Observation) !Lease { return lease_fixture(request.kind.clone()) }

fn call_fixture(operation &Operation) ! {
	C.ia_record(int(operation.kind), operation.target, operation.assist_id, int(operation.enabled))
	if operation.kind == .toast {
		assert operation.text.starts_with('Inline assistant error:')
		C.ia_error()
	}
	if operation.kind == .telemetry {
		assert operation.model.len == 1
		assert operation.phase in ['invoked', 'accepted', 'rejected']
	}
	if operation.kind == .terminal_assist {
		assert operation.project.len == 1
		assert operation.workspace.len == 1
		assert operation.thread_store.len == 1
	}
}

fn uuid_fixture() !string { return '00000000-0000-4000-8000-${C.ia_next():012}' }

fn anchor_at(row u32, column u32, after bool) Anchor {
	return Anchor{ id: u64(row) * 1000 + u64(column) * 2 + if after { u64(2) } else { u64(1) } }
}

fn range_at(start u32, end u32) AnchorRange {
	return AnchorRange{ start: anchor_at(start, 0, false), end: anchor_at(end, 10, true) }
}

fn snapshot_fixture(selections []Selection) Snapshot {
	mut anchors := map[u64]AnchorPosition{}
	for row in u32(0) .. u32(25) {
		for column in u32(0) .. u32(16) {
			for after in [false, true] {
				a := anchor_at(row, column, after)
				anchors[a.id] = AnchorPosition{ offset: u64(row) * 100 + column, point: Point{ row: row, column: column }, display_row: f64(row), order: i64(a.id) }
			}
		}
	}
	mut lines := []string{}
	for _ in 0 .. 25 { lines << 'abcdefghij' }
	newest := if selections.len > 0 { selections[selections.len - 1] } else { Selection{} }
	return Snapshot{ id: 1, selections: selections, newest: newest, newest_offsets: OffsetRange{ start: u64(newest.start.row) * 100 + newest.start.column, end: u64(newest.end.row) * 100 + newest.end.column }, lines: lines, anchors: anchors }
}

fn split_fixture(snapshot &Snapshot, range PointRange) ![]SplitRange {
	assert snapshot.id > 0
	C.ia_split(range.start.row, range.start.column, range.end.row, range.end.column)
	return [SplitRange{ buffer: arc.new(Buffer{ id: 1, language: ['Rust'] }), start: anchor_at(range.start.row, range.start.column, false), end: anchor_at(range.end.row, range.end.column, true) }]
}

fn codegen_fixture(request &CodegenRequest) !NativeCodegen {
	snapshot := request.editor.get().state.snapshot()
	return NativeCodegen{ id: C.ia_next(), data: CodegenData{ old_snapshot: snapshot.snapshot.clone(), old_buffer: [arc.new(Buffer{ id: 1, language: ['Rust'] })], alternative: [arc.new(Alternative{ id: C.ia_next(), message_id: ['message'.repeat(2)], leases: [arc.new(lease_fixture('alternative'))] })] }, leases: [arc.new(lease_fixture('codegen'))] }
}

fn prompt_fixture(request &PromptRequest) !NativePrompt {
	assert request.session_id.len == 36
	return NativePrompt{ id: C.ia_next(), data: PromptData{ mentions: [arc.new(MentionSet{ id: 1, leases: [arc.new(lease_fixture('mentions'))] })] }, leases: [arc.new(lease_fixture('prompt'))] }
}

fn deleted_fixture(request &DeletedRequest) !NativeDeleted {
	assert request.options.readonly && request.options.without_headers && request.options.forbid_vertical_scroll && request.options.highlight_all_deleted
	assert !request.options.scrollbars && !request.options.minimap && !request.options.soft_wrap && !request.options.wrap_guides && !request.options.gutter && !request.options.offset_content && !request.options.mouse_wheel_zoom && !request.options.edit_predictions
	assert request.options.context_lines == 0
	return NativeDeleted{ id: C.ia_next(), max_row: request.range.end.row - request.range.start.row, leases: [arc.new(lease_fixture('deleted'))] }
}

fn blocks_fixture(editor_id u64, blocks &[]Block) ![]u64 {
	assert editor_id > 0
	mut ids := []u64{}
	for _ in 0 .. blocks.len { ids << C.ia_next() }
	return ids
}

fn configuration_fixture() !Configuration {
	return match C.ia_configuration() {
		0 { Configuration{ kind: .ready } }
		1 { Configuration{ kind: .provider_not_authenticated, provider: 'provider'.repeat(2) } }
		else { Configuration{ kind: .error, message: 'configure model'.repeat(2) } }
	}
}

fn authenticate_fixture(provider &string) !Lease {
	assert provider.len > 0
	C.ia_authenticate()
	return lease_fixture('authentication')
}

fn warning_fixture(request &DialogRequest) !Lease {
	assert request.buttons == ['Configure', 'Cancel']
	return lease_fixture('dialog')
}

fn poll_auth_fixture(_ &string) !bool { return C.ia_poll_auth() > 0 }

fn poll_dialog_fixture(_ &string) !DialogPoll {
	return if C.ia_poll_dialog() > 0 {
		DialogPoll{ choice: C.ia_choice() }
	} else {
		DialogPoll{ pending: true }
	}
}

fn context_fixture(mentions arc.Arc[MentionSet]) !arc.Arc[ContextTask] {
	return arc.new(ContextTask{ id: 'context'.repeat(2), lease: arc.new(lease_fixture('context')), mentions: mentions })
}

fn start_fixture(request &StartRequest) ! {
	assert request.context.get().mentions.get().id == 1
	assert request.prompt.len > 0
	C.ia_start()
}

fn fixture_host() arc.Arc[Backend] {
	return backend(Backend{ name: 'fixture'.repeat(3), call: call_fixture, observe: observe_fixture, uuid: uuid_fixture, split_ranges: split_fixture, create_codegen: codegen_fixture, create_prompt: prompt_fixture, create_deleted: deleted_fixture, insert_blocks: blocks_fixture, configuration: configuration_fixture, authenticate: authenticate_fixture, warning: warning_fixture, poll_dialog: poll_dialog_fixture, poll_authentication: poll_auth_fixture, load_context: context_fixture, start: start_fixture })
}

fn resource(id u64) arc.Arc[Resource] {
	return arc.new(Resource{ id: id, name: 'resource'.repeat(2) })
}

fn assistant_fixture() InlineAssistant {
	return new_assistant(resource(1), resource(2), fixture_host())
}

fn workspace_fixture(owner &arc.Arc[Editor]) arc.Arc[Workspace] {
	return arc.new(Workspace{ id: 1, project: arc.new(Project{ id: 2 }), thread_store: arc.new(ThreadStore{ id: 3 }), state: share(WorkspaceData{ agent_panel_exists: true, active_editor: [owner.clone()] }) })
}

fn editor_fixture() arc.Arc[Editor] {
	return editor(9, EditorData{ snapshot: snapshot_fixture([Selection{ id: 1, start: Point{ row: 1 }, end: Point{ row: 1, column: 10 } }]), visible_lines: 10.0, vertical_scroll_margin: 2.0 })
}

fn add_fixture(mut assistant InlineAssistant, owner &arc.Arc[Editor], workspace &arc.Arc[Workspace], ranges []AnchorRange) ![]u64 {
	assistant.batch_assist(owner, workspace.downgrade(), workspace.get().project.downgrade(), workspace.get().thread_store.clone(), ['change this'.repeat(2)], &ranges, none, none)!
	return assistant.assist_groups[assistant.next_assist_group_id.value - 1].assist_ids.clone()
}

fn test_merge_ranges_strict_overlap_and_anchor_order() {
	snapshot := snapshot_fixture([]Selection{})
	a := anchor_at(1, 0, false)
	b := anchor_at(1, 5, false)
	c := anchor_at(1, 10, false)
	d := anchor_at(2, 0, false)
	mut ranges := [AnchorRange{ start: c, end: d }, AnchorRange{ start: a, end: b },
		AnchorRange{ start: a, end: c }, AnchorRange{ start: b, end: c }]
	merge_ranges(mut ranges, &snapshot) or { panic(err) }
	assert ranges == [AnchorRange{ start: a, end: c }, AnchorRange{ start: c, end: d }]
	mut biased := [AnchorRange{ start: a, end: anchor_at(1, 5, true) },
		AnchorRange{ start: b, end: c }]
	merge_ranges(mut biased, &snapshot) or { panic(err) }
	assert biased == [AnchorRange{ start: a, end: c }]
}

fn test_selection_normalization_merge_newest_and_closing_braces() {
	C.ia_reset()
	mut assistant := assistant_fixture()
	defer { assistant.drop() }
	owner := editor_fixture()
	assistant.environment.model = [arc.new(Model{ id: 'model', provider: 'provider' })]
	selections := [
		Selection{ id: 1, start: Point{ row: 1, column: 3 }, end: Point{ row: 2 } },
		Selection{ id: 9, start: Point{ row: 1, column: 6 }, end: Point{ row: 3, column: 2 } },
		Selection{ id: 2, start: Point{ row: 5, column: 1 }, end: Point{ row: 5, column: 3 } },
	]
	snapshot := snapshot_fixture(selections)
	result := assistant.codegen_ranges(&owner, &snapshot) or { panic(err) }
	assert result.available
	assert result.ranges.len == 2
	assert result.newest.id == 2
	assert C.ia_split_value(0, 0) == 1
	assert C.ia_split_value(0, 1) == 0
	assert C.ia_split_value(0, 2) == 3
	assert C.ia_split_value(0, 3) == 10
	assert C.ia_count(int(OperationKind.telemetry)) == 2
	assert C.ia_count(int(OperationKind.anthropic)) == 2
	base := snapshot_fixture([Selection{ id: 1, start: Point{ row: 1 }, end: Point{ row: 1 } }])
	mut lines := base.lines.clone()
	lines[3] = ' }}'
	mut folded := base.clone()
	folded.lines = lines
	folded.creases = {
		u32(1): PointRange{ start: Point{ row: 1, column: 2 }, end: Point{ row: 2, column: 4 } }
	}
	folded.closing_braces = {
		'2:4': [`}`]
		'3:3': [`}`]
	}

	folded_ranges := assistant.codegen_ranges(&owner, &folded) or { panic(err) }
	assert folded_ranges.newest.start.column == 2
	assert folded_ranges.newest.end.row == 4
	assert C.ia_split_value(2, 2) == 4
}

fn test_target_priority_and_configuration_continuations() {
	C.ia_reset()
	mut assistant := assistant_fixture()
	defer { assistant.drop() }
	owner := editor_fixture()
	workspace := workspace_fixture(&owner)
	terminal1 := arc.new(Terminal{ id: 11 })
	terminal2 := arc.new(Terminal{ id: 12 })
	workspace.get().state.replace(WorkspaceData{ terminal_panel_exists: true, terminal_panel_focused: true, terminal_panel_active: [terminal1.clone()], agent_panel_exists: true, agent_terminal_focused: true, agent_terminal: [terminal2.clone()], active_editor: [owner.clone()] })
	assert resolve_inline_assist_target(workspace.get()).terminal[0].get().id == 11
	mut data := workspace.get().state.snapshot()
	data.terminal_panel_focused = false
	workspace.get().state.replace(data)
	assert resolve_inline_assist_target(workspace.get()).terminal[0].get().id == 12
	C.ia_config(1, 0)
	assistant.inline_assist(&workspace, []string{}) or { panic(err) }
	assert C.ia_count(int(OperationKind.terminal_assist)) == 0
	assert assistant.authentication_tasks.len == 1
	assistant.poll_configuration_tasks()
	assert assistant.authentication_tasks.len == 1
	assistant.poll_configuration_tasks()
	assert assistant.authentication_tasks.len == 0
	C.ia_config(1, 1)
	assistant.inline_assist(&workspace, ['prompt']) or { panic(err) }
	assert C.ia_count(int(OperationKind.terminal_assist)) == 1
	C.ia_config(2, 0)
	assistant.inline_assist(&workspace, []string{}) or { panic(err) }
	assert assistant.dialogs.len == 1
	assistant.poll_configuration_tasks()
	assert C.ia_count(int(OperationKind.open_settings)) == 0
	assistant.poll_configuration_tasks()
	assert assistant.dialogs.len == 0
	assert C.ia_count(int(OperationKind.open_settings)) == 1
}

fn test_batch_group_prompt_sharing_blocks_and_renderer() {
	C.ia_reset()
	mut assistant := assistant_fixture()
	defer { assistant.drop() }
	owner := editor_fixture()
	workspace := workspace_fixture(&owner)
	ranges := [range_at(1, 2), range_at(5, 6)]
	result := assistant.batch_assist(&owner, workspace.downgrade(), workspace.get().project.downgrade(), workspace.get().thread_store.clone(), ['hello'.repeat(3)], &ranges, Selection{ reversed: true, start: Point{ row: 5 } }, 77) or { panic(err) }
	assert result.id == ?u64(1)
	assert assistant.next_assist_id == 2
	assert assistant.next_assist_group_id.value == 1
	assert assistant.assist_groups[0].linked
	first := assistant.assists[0].decorations[0].prompt_editor.clone()
	second := assistant.assists[1].decorations[0].prompt_editor.clone()
	first.get().buffer.get().text.replace(Text{ value: 'shared update'.repeat(3) })
	assert second.get().buffer.get().text.snapshot().value == 'shared update'.repeat(3)
	assert first.get().codegen.get().initial_transaction == ?u64(77)
	snapshot := owner.get().state.snapshot()
	assert snapshot.blocks.len == 6
	block := snapshot.blocks[assistant.assists[0].decorations[0].prompt_block_id].clone()
	assert block.height == ?u32(3)
	assert block.style == .sticky
	assert block.placement == .above
	rendered := block.render(Margins{ gutter_width: 12, text_width: 90 }, 16)
	assert rendered.prompt[0].get().id == first.get().id
	assert first.get().margins.snapshot().gutter_width == 12
	empty := []AnchorRange{}
	assistant.batch_assist(&owner, workspace.downgrade(), workspace.get().project.downgrade(), workspace.get().thread_store.clone(), []string{}, &empty, none, none) or { panic(err) }
	assert assistant.assist_groups[1].assist_ids.len == 0
}

fn codegen_status(assistant &InlineAssistant, id u64, status CodegenStatus) {
	mut data := assistant.assists[id].codegen.get().state.snapshot()
	data.status = status
	data.error_message = 'provider failed'.repeat(2)
	assistant.assists[id].codegen.get().state.replace(data)
}

fn prompt_focus(assistant &InlineAssistant, id u64, focused bool) {
	mut data := assistant.assists[id].decorations[0].prompt_editor.get().state.snapshot()
	data.focused = focused
	data.contains_focus = focused
	assistant.assists[id].decorations[0].prompt_editor.get().state.replace(data)
}

fn test_start_unlinks_shared_group_and_bounds_deduplicated_history() {
	C.ia_reset()
	mut assistant := assistant_fixture()
	defer { assistant.drop() }
	owner := editor_fixture()
	workspace := workspace_fixture(&owner)
	ids := add_fixture(mut assistant, &owner, &workspace, [range_at(1, 2), range_at(5, 6)]) or { panic(err) }
	assistant.environment.model = [arc.new(Model{ id: 'model', provider: 'provider' })]
	assistant.start_assist(ids[0])
	assert !assistant.assist_groups[0].linked
	assert C.ia_start_count() == 2
	assert assistant.prompt_history.len == 1
	assistant.environment.model.clear()
	for index in 0 .. 22 {
		assistant.assists[0].decorations[0].prompt_editor.get().buffer.get().text.replace(Text{ value: 'prompt${index}' })
		assistant.start_assist(0)
	}
	assert assistant.prompt_history.len == 20
	assert assistant.prompt_history[0] == 'prompt2'
	assert assistant.prompt_history[19] == 'prompt21'
	assistant.assists[0].decorations[0].prompt_editor.get().buffer.get().text.replace(Text{ value: 'prompt5' })
	assistant.start_assist(0)
	assert assistant.prompt_history.len == 20
	assert assistant.prompt_history[19] == 'prompt5'
	assert C.ia_start_count() == 2
	assistant.stop_assist(0)
	assert C.ia_count(int(OperationKind.codegen_stop)) == 1
}

fn test_focus_scroll_lock_and_selection_observer_rules() {
	C.ia_reset()
	mut assistant := assistant_fixture()
	defer { assistant.drop() }
	owner := editor_fixture()
	workspace := workspace_fixture(&owner)
	add_fixture(mut assistant, &owner, &workspace, [range_at(1, 2), range_at(5, 6)]) or { panic(err) }
	prompt_block := assistant.assists[0].decorations[0].prompt_block_id
	end_block := assistant.assists[0].decorations[0].end_block_id
	mut data := owner.get().state.snapshot()
	data.scroll = ScrollPosition{ x: 7, y: 5 }
	data.block_rows[prompt_block] = 10
	data.block_rows[end_block] = 14
	owner.get().state.replace(data)
	assistant.handle_prompt_editor_focus_in(0)
	initial_lock := assistant.assists_by_editor[9].scroll_lock or { panic('expected scroll lock') }
	assert initial_lock.distance_from_top == 5
	assert assistant.assists[1].decorations[0].prompt_editor.get().state.snapshot().show_cursor_when_unfocused
	mut moved := owner.get().state.snapshot()
	moved.block_rows[prompt_block] = 12
	owner.get().state.replace(moved)
	assistant.handle_editor_change(&owner)
	assert owner.get().state.snapshot().scroll == ScrollPosition{ x: 7, y: 7 }
	mut scrolled := owner.get().state.snapshot()
	scrolled.scroll = ScrollPosition{ x: 7, y: 8 }
	owner.get().state.replace(scrolled)
	assistant.handle_editor_event(&owner, &EditorEvent{ kind: .scroll_position_changed })
	assert assistant.assists_by_editor[9].scroll_lock == none
	assistant.handle_prompt_editor_focus_in(0)
	prompt_focus(&assistant, 0, true)
	assistant.handle_editor_event(&owner, &EditorEvent{ kind: .selections_changed })
	assert assistant.assists_by_editor[9].scroll_lock != none
	prompt_focus(&assistant, 0, false)
	assistant.handle_editor_event(&owner, &EditorEvent{ kind: .selections_changed })
	assert assistant.assists_by_editor[9].scroll_lock == none
	assistant.handle_prompt_editor_focus_out(0)
	assert !assistant.assists[1].decorations[0].prompt_editor.get().state.snapshot().show_cursor_when_unfocused
	mut far := owner.get().state.snapshot()
	far.scroll = ScrollPosition{ x: 7, y: 30 }
	far.vertical_scroll_margin = 1000
	owner.get().state.replace(far)
	assistant.scroll_to_assist(0)
	assert owner.get().state.snapshot().scroll == ScrollPosition{ y: 7 }
}

fn test_newline_half_open_boundary_pending_dismiss_and_cancel_fallback() {
	C.ia_reset()
	mut assistant := assistant_fixture()
	defer { assistant.drop() }
	owner := editor_fixture()
	workspace := workspace_fixture(&owner)
	add_fixture(mut assistant, &owner, &workspace, [range_at(1, 2)]) or { panic(err) }
	codegen_status(&assistant, 0, .pending)
	mut data := owner.get().state.snapshot()
	data.snapshot.newest_offsets = OffsetRange{ start: 102, end: 103 }
	owner.get().state.replace(data)
	assistant.handle_editor_newline(&owner)
	assert 0 in assistant.assists
	assert assistant.assists[0].decorations.len == 0
	assert C.ia_count(int(OperationKind.propagate)) == 0
	assistant.finish_assist(0, false)
	add_fixture(mut assistant, &owner, &workspace, [range_at(1, 2), range_at(5, 6)]) or { panic(err) }
	mut boundary := owner.get().state.snapshot()
	boundary.snapshot.newest_offsets = OffsetRange{ start: 210, end: 210 }
	owner.get().state.replace(boundary)
	assistant.handle_editor_newline(&owner)
	assert C.ia_count(int(OperationKind.propagate)) == 1
	mut middle := owner.get().state.snapshot()
	middle.snapshot.newest_offsets = OffsetRange{ start: 355, end: 355 }
	owner.get().state.replace(middle)
	assistant.handle_editor_cancel(&owner)
	assert C.ia_last_assist(int(OperationKind.focus_prompt)) == 1
	assert C.ia_count(int(OperationKind.propagate)) == 2
}

fn test_finish_group_save_edited_ranges_and_confirmed_owners() {
	C.ia_reset()
	mut assistant := assistant_fixture()
	defer { assistant.drop() }
	owner := editor_fixture()
	workspace := workspace_fixture(&owner)
	assistant.environment.model = [arc.new(Model{ id: 'model', provider: 'provider' })]
	add_fixture(mut assistant, &owner, &workspace, [range_at(1, 2), range_at(5, 6)]) or { panic(err) }
	assistant.finish_assist(0, false)
	assert assistant.assists.len == 0
	assert assistant.assist_groups.len == 0
	assert assistant.assists_by_editor.len == 0
	assert assistant.confirmed_assists.len == 2
	assert C.ia_count(int(OperationKind.telemetry)) == 2
	assert C.ia_count(int(OperationKind.anthropic)) == 2
	add_fixture(mut assistant, &owner, &workspace, [range_at(1, 2), range_at(5, 6)]) or { panic(err) }
	assistant.unlink_assist_group(1)
	codegen_status(&assistant, 2, .done)
	codegen_status(&assistant, 3, .pending)
	assistant.handle_workspace_event(&[owner.downgrade()], false)
	assert 2 in assistant.assists
	assistant.handle_workspace_event(&[owner.downgrade()], true)
	assert 2 !in assistant.assists
	assert 3 in assistant.assists
	codegen_status(&assistant, 3, .error)
	assistant.handle_editor_event(&owner, &EditorEvent{ kind: .edited, transaction_id: 10, edited_ranges: [OffsetRange{ start: 610, end: 620 }] })
	assert 3 in assistant.assists
	assistant.handle_editor_event(&owner, &EditorEvent{ kind: .edited, transaction_id: 11, edited_ranges: [OffsetRange{ start: 609, end: 620 }] })
	assert 3 !in assistant.assists
	add_fixture(mut assistant, &owner, &workspace, [range_at(1, 2), range_at(5, 6)]) or { panic(err) }
	assistant.finish_assist(4, true)
	assert C.ia_count(int(OperationKind.codegen_undo)) == 2
	assert 4 !in assistant.confirmed_assists
	assert 5 !in assistant.confirmed_assists
}

fn test_completion_after_dismiss_toast_and_undone_event() {
	C.ia_reset()
	mut assistant := assistant_fixture()
	defer { assistant.drop() }
	owner := editor_fixture()
	workspace := workspace_fixture(&owner)
	add_fixture(mut assistant, &owner, &workspace, [range_at(1, 2)]) or { panic(err) }
	codegen_status(&assistant, 0, .error)
	assistant.handle_codegen_event(0, .finished)
	assert 0 in assistant.assists
	assert C.ia_error_seen() == 0
	assert assistant.dismiss_assist(0)
	assistant.handle_codegen_event(0, .finished)
	assert C.ia_error_seen() == 1
	assert 0 in assistant.confirmed_assists
	assert 0 !in assistant.assists
	add_fixture(mut assistant, &owner, &workspace, [range_at(1, 2)]) or { panic(err) }
	assistant.handle_codegen_event(1, .undone)
	assert 1 in assistant.confirmed_assists
	add_fixture(mut assistant, &owner, &workspace, [range_at(1, 2)]) or { panic(err) }
	assistant.handle_editor_release(owner.get().id)
	assert 2 !in assistant.assists
	assert C.ia_count(int(OperationKind.codegen_undo)) == 1
}

fn test_highlights_watch_coalescing_and_hidden_inserted_rows() {
	C.ia_reset()
	mut assistant := assistant_fixture()
	defer { assistant.drop() }
	owner := editor_fixture()
	workspace := workspace_fixture(&owner)
	add_fixture(mut assistant, &owner, &workspace, [range_at(1, 3), range_at(4, 6)]) or { panic(err) }
	mut first := assistant.assists[0].codegen.get().state.snapshot()
	first.edit_position = anchor_at(2, 0, false)
	first.last_equal_ranges = [range_at(1, 2)]
	first.inserted_row_ranges = [range_at(1, 2)]
	assistant.assists[0].codegen.get().state.replace(first)
	mut second := assistant.assists[1].codegen.get().state.snapshot()
	second.last_equal_ranges = [range_at(2, 3)]
	second.inserted_row_ranges = [range_at(4, 5)]
	assistant.assists[1].codegen.get().state.replace(second)
	assistant.queue_highlights(9)
	assistant.queue_highlights(9)
	assistant.flush_highlight_updates()
	assert C.ia_count(int(OperationKind.highlights)) == 1
	data := owner.get().state.snapshot()
	assert data.highlights.foreground == [range_at(1, 3)]
	assert data.highlights.pending.len == 2
	assert data.highlights.transformed.len == 1
	assert data.highlights.inserted.len == 2
	assert data.highlights.foreground_fade == 0.6
	assistant.dismiss_assist(1)
	assistant.flush_highlight_updates()
	assert owner.get().state.snapshot().highlights.inserted == [range_at(1, 2)]
	assistant.finish_assist(0, false)
	assert owner.get().state.snapshot().highlights.foreground.len == 0
}

fn deleted_block_scope(mut assistant InlineAssistant, owner &arc.Arc[Editor]) {
	mut codegen := assistant.assists[0].codegen.get().state.snapshot()
	codegen.old_snapshot.buffer_points = {
		'0:0':  Point{ row: 2 }
		'1:10': Point{ row: 3, column: 10 }
	}
	codegen.deleted_row_ranges = [DeletedRows{ new_row: anchor_at(1, 0, false), old_start: 0, old_end_inclusive: 1 }]
	assistant.assists[0].codegen.get().state.replace(codegen)
	assistant.update_editor_blocks(owner, 0) or { panic(err) }
	data := owner.get().state.snapshot()
	ids := assistant.assists[0].decorations[0].removed_line_block_ids.clone()
	assert ids.len == 1
	block := data.blocks[ids[0]].clone()
	assert block.height == ?u32(2)
	assert block.kind == .deleted_lines
	render := block.render(Margins{ gutter_width: 23 }, 18)
	assert render.height_pixels == 36
	assert render.left_padding == 23
	assert render.block_mouse_except_scroll
	assert render.deleted[0].get().range.start.row == 2
}

fn test_deleted_line_blocks_replace_and_release_native_editor() {
	C.ia_reset()
	mut assistant := assistant_fixture()
	defer { assistant.drop() }
	owner := editor_fixture()
	workspace := workspace_fixture(&owner)
	add_fixture(mut assistant, &owner, &workspace, [range_at(1, 2)]) or { panic(err) }
	deleted_block_scope(mut assistant, &owner)
	released_before := C.ia_release_count()
	mut codegen := assistant.assists[0].codegen.get().state.snapshot()
	codegen.deleted_row_ranges.clear()
	assistant.assists[0].codegen.get().state.replace(codegen)
	assistant.update_editor_blocks(&owner, 0) or { panic(err) }
	assert assistant.assists[0].decorations[0].removed_line_block_ids.len == 0
	assert C.ia_release_count() == released_before + 1
}

fn render_prompt_scope(owner &arc.Arc[Editor], block_id u64) {
	mut data := owner.get().state.snapshot()
	defer { data.drop() }
	mut block := data.blocks[block_id].clone()
	defer { block.drop() }
	mut view := block.render(Margins{ gutter_width: 12 }, 16)
	defer { view.drop() }
	assert view.prompt.len == 1
}

fn assistant_native_scope(host &arc.Arc[Backend], fs &arc.Arc[Resource], builder &arc.Arc[Resource], owner &arc.Arc[Editor], workspace &arc.Arc[Workspace]) {
	mut assistant := init(fs.clone(), builder.clone(), host.clone()) or { panic(err) }
	defer { assistant.drop() }
	assistant.register_workspace(workspace) or { panic(err) }
	add_fixture(mut assistant, owner, workspace, [range_at(1, 2), range_at(5, 6)]) or { panic(err) }
	assert owner.strong_count() == 2
	assistant.environment.model = [arc.new(Model{ id: 'model', provider: 'provider', leases: [arc.new(lease_fixture('model'))] })]
	render_prompt_scope(owner, assistant.assists[0].decorations[0].prompt_block_id)
	assistant.focus_assist(0)
	assistant.start_assist(0)
	assert C.ia_start_count() == 2
	assistant.environment.windows = [u64(42)]
	mut data := owner.get().state.snapshot()
	data.active_edit_prediction = true
	owner.get().state.replace(data)
	assistant.cancel_all_active_completions()
	assert owner.strong_count() == 2
	assert C.ia_count(int(OperationKind.cancel_prediction)) == 1
	assert assistant.assists.len == 2
	assistant.finish_assist(0, false)
	assistant.finish_assist(1, false)
	assert assistant.assists.len == 0
}

fn test_native_entity_subscription_task_and_global_cleanup() {
	C.ia_reset()
	host := fixture_host()
	fs := resource(1)
	builder := resource(2)
	owner := editor_fixture()
	workspace := workspace_fixture(&owner)
	assistant_native_scope(&host, &fs, &builder, &owner, &workspace)
	assert host.strong_count() == 1
	assert fs.strong_count() == 1
	assert builder.strong_count() == 1
	assert owner.strong_count() == 2
	assert owner.get().buffer.strong_count() == 1
	assert workspace.strong_count() == 1
	assert workspace.get().thread_store.strong_count() == 1
	assert workspace.get().project.strong_count() == 1
	assert C.ia_create_count() > 20
	assert C.ia_release_count() == C.ia_create_count()
	missing := backend(Backend{})
	missing.get().uuid() or { assert err.msg().contains('unavailable') }
}

fn fail_second_observer(request &Observation) !Lease {
	if request.kind == 'new_workspace' { return error('observer unavailable') }
	return lease_fixture(request.kind.clone())
}

fn test_partial_initialization_and_constructor_failure_release_captures() {
	C.ia_reset()
	fs := resource(1)
	builder := resource(2)
	host := backend(Backend{ observe: fail_second_observer })
	init(fs.clone(), builder.clone(), host.clone()) or { assert err.msg() == 'observer unavailable' }
	assert fs.strong_count() == 1
	assert builder.strong_count() == 1
	assert host.strong_count() == 1
	assert C.ia_create_count() == 1
	assert C.ia_release_count() == 1
	missing := backend(Backend{ uuid: uuid_fixture })
	mut assistant := new_assistant(fs.clone(), builder.clone(), missing.clone())
	defer { assistant.drop() }
	owner := editor_fixture()
	workspace := workspace_fixture(&owner)
	ranges := [range_at(1, 2)]
	assistant.batch_assist(&owner, workspace.downgrade(), workspace.get().project.downgrade(), workspace.get().thread_store.clone(), ['prompt'], &ranges, none, none) or { assert err.msg().contains('BufferCodegen unavailable') }
	assert owner.strong_count() == 2
	assert owner.get().buffer.strong_count() == 1
	assert workspace.get().project.strong_count() == 1
	assert workspace.get().thread_store.strong_count() == 1
	assert builder.strong_count() == 2
}
