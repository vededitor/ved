// SPDX-License-Identifier: GPL-3.0-or-later
module entryviewstate

pub fn (mut state EntryViewState) sync_entry(index u64, acp_thread &Handle, mut runtime Runtime) {
	state.sync_entry_inner(index, acp_thread, .live, mut runtime)
}

pub fn (mut state EntryViewState) sync_entry_initial(index u64, acp_thread &Handle, mut runtime Runtime) {
	state.sync_entry_inner(index, acp_thread, .restore, mut runtime)
}

pub fn (mut state EntryViewState) materialize_entry(index u64, acp_thread &Handle, mut runtime Runtime) {
	state.sync_entry_inner(index, acp_thread, .materialize, mut runtime)
}

fn (mut state EntryViewState) sync_entry_inner(index u64, acp_thread &Handle, mode ToolCallSync, mut runtime Runtime) {
	mut source := runtime.thread_entry(acp_thread, index) or { return }
	defer { source.drop() }
	match source.kind {
		.user_message { state.sync_user(index, acp_thread, &source.users[0], mut runtime) }
		.tool_call { state.sync_tool(index, &source.tools[0], mode, mut runtime) }
		.elicitation, .session_message {
			if index >= u64(state.entries.len) || state.entries[int(index)].kind != source.kind {
				state.set_entry(index, Entry{ kind: source.kind, focus: [runtime.new_focus_handle()] })
			}
		}
		.assistant_message {
			if index >= u64(state.entries.len) || state.entries[int(index)].kind != .assistant_message {
				state.set_entry(index, Entry{ kind: .assistant_message, assistants: [AssistantMessageEntry{ focus: runtime.new_focus_handle() }] })
			}
			state.entries[int(index)].assistants[0].sync(&source.assistants[0], mut runtime)
		}
		.context_compaction {
			if index >= u64(state.entries.len) || state.entries[int(index)].kind != .context_compaction {
				state.set_entry(index, Entry{ kind: .context_compaction })
			}
		}
	}
}

fn copied_client_id(message &UserMessage) ?string {
	if id := message.client_id { return id.clone() }
	return none
}

fn (mut state EntryViewState) sync_user(index u64, acp_thread &Handle, message &UserMessage, mut runtime Runtime) {
	can_rewind := runtime.can_rewind_to(acp_thread, copied_client_id(message))
	mut representable := true
	for i in 0 .. message.source_blocks.len {
		if !runtime.can_convert_to_v1(&message.source_blocks[i]) {
			representable = false
			break
		}
	}
	editable := can_rewind && representable
	if index < u64(state.entries.len) && state.entries[int(index)].kind == .user_message {
		editor := &state.entries[int(index)].user_editors[0]
		was_read_only := runtime.message_editor_read_only(editor)
		refresh := (!was_read_only || state.entries[int(index)].synced_source_version != message.source_version)
			&& (!editable || !runtime.message_editor_is_focused(editor))
		runtime.set_message_read_only(editor, !editable)
		if refresh {
			runtime.set_source_message(editor, message.source_blocks.clone())
			state.entries[int(index)].synced_source_version = message.source_version
		}
	} else {
		mut stores := []Handle{}
		if state.thread_store.len > 0 { stores << state.thread_store[0].clone() }
		editor := runtime.new_message_editor(MessageEditorOptions{
			workspace:    state.workspace.clone()
			project:      state.project.clone()
			thread_store: stores
			capabilities: state.session_capabilities.clone()
			agent_id:     state.agent_id.clone()
			placeholder:  'Edit message － @ to include context'
			auto_height:  true
			min_lines:    1
		})
		if !editable { runtime.set_message_read_only(&editor, true) }
		runtime.set_source_message(&editor, message.source_blocks.clone())
		runtime.detach_message_subscription(&editor, MessageCallback{ target: state.identity.downgrade(), entry_index: index })
		state.set_entry(index, Entry{ kind: .user_message, user_editors: [editor], synced_source_version: message.source_version })
	}
}

fn (mut state EntryViewState) sync_tool(index u64, tool &ToolCall, mode ToolCallSync, mut runtime Runtime) {
	materialize_content := mode in [.live, .materialize] || state.is_tool_call_content_visible(tool)
	run_terminal_lifecycle := mode in [.live, .restore]
	emit_new := mode == .live
	mut patch_buffers := []Handle{}
	for content_index in 0 .. tool.content.len {
		if tool.content[content_index].kind != .diff_patch { continue }
		for file_index in 0 .. tool.content[content_index].files.len {
			for hunk_index in 0 .. tool.content[content_index].files[file_index].hunks.len {
				patch_buffers << tool.content[content_index].files[file_index].hunks[hunk_index].buffer.clone()
			}
		}
	}
	mut patch_ids := map[u64]bool{}
	for i in 0 .. patch_buffers.len { patch_ids[patch_buffers[i].id()] = true }
	if index >= u64(state.entries.len) || state.entries[int(index)].kind != .tool_call {
		state.set_entry(index, Entry{ kind: .tool_call, tools: [ToolCallEntry{ focus: runtime.new_focus_handle() }] })
	}
	i := int(index)
	if materialize_content {
		for t in 0 .. tool.terminals.len {
			terminal_id := tool.terminals[t].id()
			if state.entries[i].tools[0].content_index(terminal_id) < 0 {
				view := create_terminal(state.workspace.clone(), state.project.clone(), tool.terminals[t].clone(), mut runtime)
				was_restored := terminal_id in state.entries[i].tools[0].restored_view_ids
				state.entries[i].tools[0].restored_view_ids.delete(terminal_id)
				if emit_new && !was_restored {
					runtime.emit(&state.identity, EntryViewEvent{ entry_index: index, kind: .new_terminal, tool_call_id: tool.id.clone() })
				}
				state.entries[i].tools[0].content << ContentView{ id: terminal_id, view: view }
			} else if run_terminal_lifecycle && tool.status == .completed
				&& runtime.terminal_is_process_backed(&tool.terminals[t]) && !runtime.terminal_has_output(&tool.terminals[t]) {
				runtime.emit(&state.identity, EntryViewEvent{ entry_index: index, kind: .terminal_moved_to_background, tool_call_id: tool.id.clone() })
			}
		}
		for d in 0 .. tool.diffs.len {
			diff_id := tool.diffs[d].id()
			if state.entries[i].tools[0].content_index(diff_id) >= 0 { continue }
			multibuffer := runtime.diff_multibuffer(&tool.diffs[d])
			editor := create_multibuffer_diff_editor(multibuffer.clone(), mut runtime)
			runtime.detach_diff_subscription(&editor, DiffCallback{
				target:      state.identity.downgrade()
				entry_index: index
				diff:        tool.diffs[d].clone()
				multibuffer: multibuffer
			})
			was_restored := diff_id in state.entries[i].tools[0].restored_view_ids
			state.entries[i].tools[0].restored_view_ids.delete(diff_id)
			if emit_new && !was_restored {
				runtime.emit(&state.identity, EntryViewEvent{ entry_index: index, kind: .new_diff, tool_call_id: tool.id.clone() })
			}
			state.entries[i].tools[0].content << ContentView{ id: diff_id, view: editor }
		}
		for p in 0 .. patch_buffers.len {
			buffer_id := patch_buffers[p].id()
			if state.entries[i].tools[0].content_index(buffer_id) >= 0 { continue }
			editor := create_multibuffer_diff_editor(patch_buffers[p].clone(), mut runtime)
			was_restored := buffer_id in state.entries[i].tools[0].restored_view_ids
			state.entries[i].tools[0].restored_view_ids.delete(buffer_id)
			if emit_new && !was_restored {
				runtime.emit(&state.identity, EntryViewEvent{ entry_index: index, kind: .new_diff, tool_call_id: tool.id.clone() })
			}
			state.entries[i].tools[0].content << ContentView{ id: buffer_id, view: editor }
		}
	} else {
		for t in 0 .. tool.terminals.len {
			state.entries[i].tools[0].restored_view_ids[tool.terminals[t].id()] = true
		}
		for d in 0 .. tool.diffs.len {
			state.entries[i].tools[0].restored_view_ids[tool.diffs[d].id()] = true
		}
		for id, _ in patch_ids { state.entries[i].tools[0].restored_view_ids[id] = true }
	}
	mut stale := []u64{}
	for id, _ in state.entries[i].tools[0].patch_hunk_ids { if id !in patch_ids { stale << id } }
	for id in stale {
		state.entries[i].tools[0].remove_content(id)
		state.entries[i].tools[0].restored_view_ids.delete(id)
	}
	state.entries[i].tools[0].patch_hunk_ids = patch_ids
	for patch_buffers.len > 0 {
		mut buffer := patch_buffers.pop()
		buffer.drop()
	}
}
