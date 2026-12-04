// SPDX-License-Identifier: GPL-3.0-or-later
module inlineassistant

import sync.arc

pub fn new_assistant(fs arc.Arc[Resource], prompt_builder arc.Arc[Resource], host arc.Arc[Backend]) InlineAssistant {
	return InlineAssistant{ fs: fs, prompt_builder: prompt_builder, backend: host }
}

pub fn init(fs arc.Arc[Resource], prompt_builder arc.Arc[Resource], host arc.Arc[Backend]) !InlineAssistant {
	mut fs_scope := fs
	defer { fs_scope.drop() }
	mut builder_scope := prompt_builder
	defer { builder_scope.drop() }
	mut host_scope := host
	defer { host_scope.drop() }
	mut settings_request := Observation{ kind: 'global_settings' }
	defer { settings_request.drop() }
	settings_lease := host_scope.get().observe(&settings_request)!
	mut settings_owner := arc.new(settings_lease)
	defer { settings_owner.drop() }
	mut workspace_request := Observation{ kind: 'new_workspace' }
	defer { workspace_request.drop() }
	workspace_lease := host_scope.get().observe(&workspace_request)!
	mut workspace_owner := arc.new(workspace_lease)
	defer { workspace_owner.drop() }
	mut assistant := new_assistant(fs_scope.clone(), builder_scope.clone(), host_scope.clone())
	assistant.subscriptions = [settings_owner.clone(), workspace_owner.clone()]
	assistant.effect(Operation{ kind: .install_global })
	return assistant
}

pub fn (mut assistant InlineAssistant) settings_changed() {
	// Hide any active inline assist UI when AI is disabled
	if assistant.environment.disable_ai { assistant.cancel_all_active_completions() }
	for index in 0 .. assistant.registrations.len {
		if acquired_workspace := assistant.registrations[index].workspace.upgrade() {
			mut workspace := acquired_workspace
			defer { workspace.drop() }
			assistant.workspace_settings_changed(&workspace, false)
		}
	}
}

pub fn (mut assistant InlineAssistant) workspace_created(workspace &arc.Arc[Workspace], has_window bool) ! {
	if has_window { assistant.register_workspace(workspace)! }
}

pub fn (mut assistant InlineAssistant) register_workspace(workspace &arc.Arc[Workspace]) ! {
	subscriptions := [
		assistant.subscription('workspace_events', workspace.get().id, 0)!,
		assistant.subscription('workspace_global_settings', workspace.get().id, 0)!,
		assistant.subscription('workspace_observe', workspace.get().id, 0)!,
	]
	assistant.registrations << WorkspaceRegistration{ workspace: workspace.downgrade(), subscriptions: subscriptions }
}

pub fn (mut assistant InlineAssistant) workspace_settings_changed(workspace &arc.Arc[Workspace], observed_workspace bool) {
	mut data := workspace.get().state.snapshot()
	defer { data.drop() }
	if !data.terminal_panel_exists { return }
	enabled := assistant.environment.enabled
	if observed_workspace && data.terminal_assistant_enabled == enabled { return }
	data.terminal_assistant_enabled = enabled
	workspace.get().state.replace(data.clone())
	assistant.effect(Operation{ kind: .terminal_enabled, workspace_id: workspace.get().id, enabled: enabled })
}

// Hides all active inline assists when AI is disabled
pub fn (mut assistant InlineAssistant) cancel_all_active_completions() {
	// Cancel all active completions in editors
	if assistant.environment.windows.len == 0 { return }
	ids := assistant.assists_by_editor.keys()
	for id in ids {
		if acquired_owner := assistant.assists_by_editor[id].editor.upgrade() {
			mut owner := acquired_owner
			defer { owner.drop() }
			if owner.get().has_prediction() {
				assistant.effect(Operation{ kind: .cancel_prediction, target: id, window_id: assistant.environment.windows[0] })
			}
		}
	}
}

pub fn (mut assistant InlineAssistant) handle_workspace_event(saved_editor &[]arc.Weak[Editor], user_saved bool) {
	if !user_saved || saved_editor.len == 0 { return }
	mut owner := saved_editor[0].upgrade() or { return }
	defer { owner.drop() }
	editor_id := owner.get().id
	if editor_id !in assistant.assists_by_editor { return }
	// When the user manually saves an editor, automatically accepts all finished transformations.
	mut ids := assistant.assists_by_editor[editor_id].assist_ids.clone()
	defer { unsafe { ids.free() } }
	for id in ids {
		if id in assistant.assists && assistant.assists[id].codegen.get().status() == .done {
			assistant.finish_assist(id, false)
		}
	}
}

pub fn resolve_inline_assist_target(workspace &Workspace) Target {
	mut data := workspace.state.snapshot()
	defer { data.drop() }
	if data.terminal_panel_exists && data.terminal_panel_focused && data.terminal_panel_active.len > 0 {
		return Target{ terminal: [data.terminal_panel_active[0].clone()] }
	}
	if data.agent_panel_exists && data.agent_terminal_focused && data.agent_terminal.len > 0 {
		return Target{ terminal: [data.agent_terminal[0].clone()] }
	}
	if data.active_editor.len > 0 { return Target{ editor: [data.active_editor[0].clone()] } }
	if data.active_terminal.len > 0 { return Target{ terminal: [data.active_terminal[0].clone()] } }
	return Target{}
}

pub fn (mut assistant InlineAssistant) inline_assist(workspace &arc.Arc[Workspace], initial_prompt []string) ! {
	if !assistant.environment.enabled { return }
	mut target := resolve_inline_assist_target(workspace.get())
	defer { target.drop() }
	if target.editor.len == 0 && target.terminal.len == 0 { return }
	if !workspace.get().has_agent_panel() { return }
	configuration := assistant.backend.get().configuration()!
	match configuration.kind {
		.ready { assistant.handle_target(workspace, &target, initial_prompt)! }
		.provider_not_authenticated {
			if lease := assistant.backend.get().authenticate(&configuration.provider) {
				assistant.authentication_tasks << arc.new(lease)
			} else {
				assistant.errors << err.msg()
			}
			// Authentication is detached; the source immediately checks the registry again.
			next := assistant.backend.get().configuration()!
			if next.kind == .ready { assistant.handle_target(workspace, &target, initial_prompt)! }
		}
		.error {
			mut request := DialogRequest{
				window_id:    assistant.environment.current_window_id
				workspace_id: workspace.get().id
				message:      configuration.message.clone()
				buttons:      [
					'Configure',
					'Cancel',
				]
			}
			defer { request.drop() }
			lease := assistant.backend.get().warning(&request)!
			assistant.dialogs << PendingDialog{ window_id: assistant.environment.current_window_id, lease: arc.new(lease), workspace: workspace.downgrade() }
		}
	}
}

fn (mut assistant InlineAssistant) handle_target(workspace &arc.Arc[Workspace], target &Target, prompt []string) ! {
	if target.editor.len > 0 {
		assistant.assist(&target.editor[0], workspace.downgrade(), workspace.get().project.downgrade(), workspace.get().thread_store.clone(), prompt)!
	} else if target.terminal.len > 0 {
		assistant.effect(Operation{ kind: .terminal_assist, target: target.terminal[0].get().id, workspace_id: workspace.get().id, prompt: prompt, project: [workspace.get().project.downgrade()], workspace: [workspace.downgrade()], thread_store: [workspace.get().thread_store.clone()] })
	}
}

pub fn (mut assistant InlineAssistant) poll_configuration_tasks() {
	mut auth := []arc.Arc[Lease]{}
	for index in 0 .. assistant.authentication_tasks.len {
		task := &assistant.authentication_tasks[index]
		done := assistant.backend.get().poll_authentication(&task.get().id) or {
			assistant.errors << err.msg()
			true
		}
		if !done { auth << task.clone() }
	}
	assistant.authentication_tasks = auth
	mut pending := []PendingDialog{}
	for index in 0 .. assistant.dialogs.len {
		answer := assistant.backend.get().poll_dialog(&assistant.dialogs[index].lease.get().id) or {
			assistant.errors << err.msg()
			DialogPoll{}
		}
		if answer.pending {
			pending << assistant.dialogs[index].clone()
			continue
		}
		if choice := answer.choice {
			if choice == 0 {
				assistant.effect(Operation{ kind: .open_settings, window_id: assistant.dialogs[index].window_id })
			}
		}
	}
	assistant.dialogs = pending
}

pub struct CodegenRanges implements IClone {
pub:
	available bool
	ranges    []AnchorRange
	newest    Selection
}

pub fn (mut assistant InlineAssistant) codegen_ranges(owner &arc.Arc[Editor], snapshot &Snapshot) !CodegenRanges {
	// Check if there is already an inline assistant that contains the
	// newest selection, if there is, focus it
	if owner.get().id in assistant.assists_by_editor {
		mut ids := assistant.assists_by_editor[owner.get().id].assist_ids.clone()
		defer { unsafe { ids.free() } }
		for id in ids {
			range := assistant.assists[id].range
			start := snapshot.position(range.start)!
			end := snapshot.position(range.end)!
			if start.point.row <= snapshot.newest.start.row && snapshot.newest.end.row <= end.point.row {
				assistant.focus_assist(id)
				return CodegenRanges{}
			}
		}
	}
	mut selections := []Selection{}
	mut newest := ?Selection(none)
	for initial in snapshot.selections {
		mut selection := initial
		if selection.start == selection.end && selection.end.row in snapshot.creases {
			fold := snapshot.creases[selection.end.row]
			selection.start = fold.start
			selection.end = fold.end
			if int(selection.end.row) + 1 < snapshot.lines.len {
				next_line := snapshot.lines[selection.end.row + 1].clone()
				for c in next_line.runes() {
					if c == `\n` { break }
					if rust_whitespace(c) { continue }
					language_point := '${selection.end.row}:${selection.end.column}'
					if language_point in snapshot.closing_braces && c in snapshot.closing_braces[language_point] {
						selection.end.row++
						selection.end.column = snapshot.line_len(selection.end.row)!
					}
				}
			}
		} else {
			selection.start.column = 0
			// If the selection ends at the start of the line, we don't want to include it.
			if selection.end.column == 0 && selection.start.row != selection.end.row {
				selection.end.row--
			}
			selection.end.column = snapshot.line_len(selection.end.row)!
		}
		if selections.len > 0 && point_le(selection.start, selections[selections.len - 1].end) {
			selections[selections.len - 1].end = selection.end
			continue
		}
		if latest := newest {
			if selection.id > latest.id { newest = selection }
		} else {
			newest = selection
		}
		selections << selection
	}
	latest := newest or { return error('inlineassistant: editor selection invariant violated') }
	mut ranges := []AnchorRange{}
	for selection in selections {
		split := assistant.backend.get().split_ranges(snapshot, PointRange{ start: selection.start, end: selection.end })!
		for index in 0 .. split.len {
			piece := &split[index]
			start := piece.start or { continue }
			end := piece.end or { continue }
			ranges << AnchorRange{ start: start, end: end }
			assistant.report('Assistant Invoked', 'invoked', '', piece.buffer.get().language.clone(), []string{})
		}
	}
	return CodegenRanges{ available: true, ranges: ranges, newest: latest }
}

pub fn (mut assistant InlineAssistant) assist(owner &arc.Arc[Editor], workspace arc.Weak[Workspace], project arc.Weak[Project], thread_store arc.Arc[ThreadStore], initial_prompt []string) ! {
	mut workspace_scope := workspace
	defer { workspace_scope.drop() }
	mut project_scope := project
	defer { project_scope.drop() }
	mut thread_store_scope := thread_store
	defer { thread_store_scope.drop() }
	defer { unsafe { initial_prompt.free() } }
	mut snapshot := owner.get().state.snapshot()
	defer { snapshot.drop() }
	ranges := assistant.codegen_ranges(owner, &snapshot.snapshot)!
	if !ranges.available { return }
	focus := assistant.batch_assist(owner, workspace_scope.clone(), project_scope.clone(), thread_store_scope.clone(), initial_prompt.clone(), &ranges.ranges, ranges.newest, none)!
	if id := focus.id { assistant.focus_assist(id) }
}

pub struct FocusResult implements Copy {
pub:
	id ?u64
}

pub fn (mut assistant InlineAssistant) batch_assist(owner &arc.Arc[Editor], workspace arc.Weak[Workspace], project arc.Weak[Project], thread_store arc.Arc[ThreadStore], initial_prompt []string, ranges &[]AnchorRange, newest ?Selection, initial_transaction ?u64) !FocusResult {
	mut workspace_scope := workspace
	defer { workspace_scope.drop() }
	mut project_scope := project
	defer { project_scope.drop() }
	mut thread_store_scope := thread_store
	defer { thread_store_scope.drop() }
	defer { unsafe { initial_prompt.free() } }
	mut snapshot := owner.get().state.snapshot()
	defer { snapshot.drop() }
	group_id := assistant.next_assist_group_id.post_inc()
	session := assistant.backend.get().uuid()!
	mut prompt_buffer := arc.new(PromptBuffer{
		text: share(Text{
			value: if initial_prompt.len > 0 {
				initial_prompt[0].clone()
			} else {
				''
			}
		})
	})
	defer { prompt_buffer.drop() }
	mut group := new_group()
	defer { group.drop() }
	mut focus := ?u64(none)
	mut created := []InlineAssist{}
	defer {
		created.clear()
		unsafe { created.free() }
	}
	for range in ranges {
		id := assistant.next_assist_id
		assistant.next_assist_id++
		mut native := assistant.create_codegen_owned(CodegenRequest{ buffer: owner.get().buffer.clone(), editor: owner.clone(), range: range, initial_transaction: initial_transaction, session_id: session.clone(), prompt_builder: assistant.prompt_builder.clone() })!
		defer { native.drop() }
		mut codegen := arc.new(Codegen{ buffer: owner.get().buffer.clone(), id: native.id, session_id: session.clone(), range: range, initial_transaction: initial_transaction, editor: owner.downgrade(), prompt_builder: assistant.prompt_builder.clone(), state: share(native.data.clone()), leases: native.leases.clone() })
		defer { codegen.drop() }
		mut native_prompt := assistant.create_prompt_owned(PromptRequest{ window_id: assistant.environment.current_window_id, assist_id: id, session_id: session.clone(), history: assistant.prompt_history.clone(), buffer: prompt_buffer.clone(), codegen: codegen.clone(), fs: assistant.fs.clone(), thread_store: thread_store_scope.clone(), project: project_scope.clone(), workspace: workspace_scope.clone() })!
		defer { native_prompt.drop() }
		mut prompt := arc.new(PromptEditor{ id: native_prompt.id, assist_id: id, session_id: session.clone(), history: assistant.prompt_history.clone(), buffer: prompt_buffer.clone(), codegen: codegen.clone(), fs: assistant.fs.clone(), thread_store: thread_store_scope.clone(), project: project_scope.clone(), workspace: workspace_scope.clone(), margins: share(Margins{}), state: share(native_prompt.data.clone()), leases: native_prompt.leases.clone() })
		defer { prompt.drop() }
		if selection := newest {
			if focus == none {
				position := snapshot.snapshot.position(if selection.reversed {
					range.start
				} else {
					range.end
				})!
				if position.point == if selection.reversed {
					selection.start
				} else {
					selection.end
				} {
					focus = id
				}
			}
		}
		blocks := assistant.insert_assist_blocks(owner, range, &prompt)!
		created << assistant.new_inline_assist(id, group_id, owner, &prompt, blocks, range, codegen.clone(), workspace_scope.clone())!
	}
	if owner.get().id !in assistant.assists_by_editor {
		assistant.assists_by_editor[owner.get().id] = assistant.new_editor_assists(owner)!
	}
	if focus == none && created.len > 0 { focus = created[0].id }
	mut editor_assists := assistant.assists_by_editor[owner.get().id].clone()
	defer { editor_assists.drop() }
	for index in 0 .. created.len {
		mut assist := created[index].clone()
		defer { assist.drop() }
		assistant.assists[assist.id] = assist.clone()
		group.assist_ids << assist.id
		editor_assists.assist_ids << assist.id
	}
	assistant.assists_by_editor[owner.get().id] = editor_assists.clone()
	assistant.assist_groups[group_id] = group.clone()
	return FocusResult{ id: focus }
}

pub fn (assistant &InlineAssistant) insert_assist_blocks(owner &arc.Arc[Editor], range AnchorRange, prompt &arc.Arc[PromptEditor]) ![]u64 {
	height := prompt.get().max_row() + 3
	blocks := [
		Block{ kind: .prompt, anchor: range.start, placement: .above, style: .sticky, height: height, prompt: [prompt.clone()] },
		// Placeholder for tool description - will be updated dynamically
		Block{ kind: .tool_description, anchor: range.end, placement: .below, style: .flex, height: u32(0) },
		Block{ kind: .end_border, anchor: range.end, placement: .below, style: .sticky },
	]
	return assistant.add_blocks(owner, blocks)
}

pub fn (assistant &InlineAssistant) new_editor_assists(owner &arc.Arc[Editor]) !EditorInlineAssists {
	return EditorInlineAssists{
		editor:        owner.downgrade()
		watcher:       [assistant.subscription('highlight_watch_task', owner.get().id, 0)!]
		subscriptions: [
			assistant.subscription('editor_release', owner.get().id, 0)!,
			assistant.subscription('editor_observe', owner.get().id, 0)!,
			assistant.subscription('editor_events', owner.get().id, 0)!,
			assistant.subscription('editor_newline', owner.get().id, 0)!,
			assistant.subscription('editor_cancel', owner.get().id, 0)!,
		]
	}
}

pub fn (assistant &InlineAssistant) new_inline_assist(id u64, group_id u64, owner &arc.Arc[Editor], prompt &arc.Arc[PromptEditor], block_ids []u64, range AnchorRange, codegen arc.Arc[Codegen], workspace arc.Weak[Workspace]) !InlineAssist {
	mut codegen_owner := codegen
	defer { codegen_owner.drop() }
	mut workspace_owner := workspace
	defer { workspace_owner.drop() }
	if block_ids.len != 3 { return error('inlineassistant: expected three assist blocks') }
	return InlineAssist{
		id:            id
		group_id:      group_id
		editor_id:     owner.get().id
		editor:        owner.downgrade()
		range:         range
		codegen:       codegen_owner.clone()
		workspace:     workspace_owner.clone()
		decorations:   [Decorations{ prompt_block_id: block_ids[0], prompt_editor: prompt.clone(), model_explanation_block_id: block_ids[1], end_block_id: block_ids[2] }]
		subscriptions: [
			assistant.subscription('prompt_focus_in', prompt.get().id, id)!,
			assistant.subscription('prompt_focus_out', prompt.get().id, id)!,
			assistant.subscription('prompt_events', prompt.get().id, id)!,
			assistant.subscription('codegen_observe', codegen_owner.get().id, id)!,
			assistant.subscription('codegen_events', codegen_owner.get().id, id)!,
		]
	}
}

pub fn (assist &InlineAssist) user_prompt() ?string {
	if assist.decorations.len == 0 { return none }
	mut value := assist.decorations[0].prompt_editor.get().buffer.get().text.snapshot()
	defer { value.drop() }
	return value.value.clone()
}

pub fn (assist &InlineAssist) mention_set() ?arc.Arc[MentionSet] {
	if assist.decorations.len == 0 { return none }
	mut data := assist.decorations[0].prompt_editor.get().state.snapshot()
	defer { data.drop() }
	if data.mentions.len == 0 { return none }
	return data.mentions[0].clone()
}
