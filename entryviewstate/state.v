// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/agent_ui/src/entry_view_state.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb, top400 rank 301.
module entryviewstate

pub fn reindex_after_removal(index u64, removed IndexRange) ?u64 {
	if index < removed.start { return index }
	if index < removed.end { return none }
	return index - (removed.end - removed.start)
}

pub enum ToolCallSync {
	live
	restore
	materialize
}

@[heap]
pub struct EntryViewState implements Owned {
mut:
	identity                       Handle
	workspace                      WeakHandle
	project                        WeakHandle
	thread_store                   []Handle
	entries                        []Entry
	session_capabilities           Handle
	agent_id                       string
	expanded_thinking_blocks       []ThinkingKey
	auto_expanded_thinking_block   ?ThinkingKey
	user_toggled_thinking_blocks   []ThinkingKey
	expanded_compactions           map[u64]bool
	expanded_tool_calls            map[string]bool
	expanded_session_message_cards map[string]bool
}

pub fn new_entry_view_state(identity Handle, workspace WeakHandle, project WeakHandle,
	thread_store ?Handle, capabilities Handle, agent_id string) EntryViewState {
	mut stores := []Handle{}
	if store := thread_store { stores << store }
	return EntryViewState{
		identity:             identity
		workspace:            workspace
		project:              project
		thread_store:         stores
		session_capabilities: capabilities
		agent_id:             agent_id
	}
}

pub fn (state &EntryViewState) is_tool_call_expanded(id &string) bool {
	return *id in state.expanded_tool_calls
}

pub fn (state &EntryViewState) is_tool_call_content_visible(tool &ToolCall) bool {
	return state.is_tool_call_expanded(&tool.id) || tool.authorization_id != none
}

pub fn (mut state EntryViewState) expand_tool_call(id string) {
	state.expanded_tool_calls[id] = true
}

pub fn (mut state EntryViewState) collapse_tool_call(id &string) {
	state.expanded_tool_calls.delete(*id)
}

pub fn (mut state EntryViewState) toggle_tool_call_expansion(id &string) {
	if *id in state.expanded_tool_calls {
		state.expanded_tool_calls.delete(*id)
	} else {
		state.expanded_tool_calls[id.clone()] = true
	}
}

pub fn (state &EntryViewState) is_session_message_card_expanded(id &string) bool {
	return *id in state.expanded_session_message_cards
}

pub fn (mut state EntryViewState) toggle_session_message_card_expansion(id &string) {
	if *id in state.expanded_session_message_cards {
		state.expanded_session_message_cards.delete(*id)
	} else {
		state.expanded_session_message_cards[id.clone()] = true
	}
}

pub fn (state &EntryViewState) is_compaction_expanded(index u64) bool {
	return index in state.expanded_compactions
}

pub fn (mut state EntryViewState) collapse_compaction(index u64) {
	state.expanded_compactions.delete(index)
}

pub fn (mut state EntryViewState) toggle_compaction_expansion(index u64) {
	if index in state.expanded_compactions {
		state.expanded_compactions.delete(index)
	} else {
		state.expanded_compactions[index] = true
	}
}

pub fn (mut state EntryViewState) clear_auto_expand_tracking() {
	state.auto_expanded_thinking_block = none
}

pub fn (state &EntryViewState) is_auto_expanded_thinking_block(key ThinkingKey) bool {
	if current := state.auto_expanded_thinking_block { return current == key }
	return false
}

fn insert_key(mut set []ThinkingKey, key ThinkingKey) { if key !in set { set << key } }

fn remove_key(mut set []ThinkingKey, key ThinkingKey) {
	for i in 0 .. set.len {
		if set[i] == key {
			set.delete(i)
			return
		}
	}
}

pub fn (mut state EntryViewState) auto_expand_streaming_thought(acp_thread &ThreadSnapshot, mut runtime Runtime) bool {
	display := runtime.thinking_display()
	if display !in [.auto, .preview] { return false }
	mut key := ?ThinkingKey(none)
	if acp_thread.entries.len > 0 {
		index := acp_thread.entries.len - 1
		if acp_thread.entries[index].kind == .assistant_message {
			message := &acp_thread.entries[index].assistants[0]
			if message.chunks.len > 0 && message.chunks[message.chunks.len - 1].kind == .thought {
				key = ThinkingKey{ entry_index: u64(index), chunk_index: u64(message.chunks.len - 1) }
			}
		}
	}
	if current := key {
		if !state.is_auto_expanded_thinking_block(current) {
			state.auto_expanded_thinking_block = current
			insert_key(mut state.expanded_thinking_blocks, current)
			return true
		}
	} else if previous := state.auto_expanded_thinking_block {
		if display == .auto && previous !in state.user_toggled_thinking_blocks {
			remove_key(mut state.expanded_thinking_blocks, previous)
		}
		state.auto_expanded_thinking_block = none
		return true
	}
	return false
}

pub fn (mut state EntryViewState) toggle_thinking_block_expansion(key ThinkingKey, mut runtime Runtime) {
	match runtime.thinking_display() {
		.auto {
			if key in state.expanded_thinking_blocks || key in state.user_toggled_thinking_blocks {
				remove_key(mut state.expanded_thinking_blocks, key)
				remove_key(mut state.user_toggled_thinking_blocks, key)
			} else {
				insert_key(mut state.expanded_thinking_blocks, key)
				insert_key(mut state.user_toggled_thinking_blocks, key)
			}
		}
		.preview {
			if key in state.user_toggled_thinking_blocks {
				remove_key(mut state.user_toggled_thinking_blocks, key)
				remove_key(mut state.expanded_thinking_blocks, key)
			} else if key in state.expanded_thinking_blocks {
				insert_key(mut state.user_toggled_thinking_blocks, key)
			} else {
				insert_key(mut state.expanded_thinking_blocks, key)
				insert_key(mut state.user_toggled_thinking_blocks, key)
			}
		}
		.always_expanded {
			if key in state.user_toggled_thinking_blocks {
				remove_key(mut state.user_toggled_thinking_blocks, key)
			} else {
				insert_key(mut state.user_toggled_thinking_blocks, key)
			}
		}
		.always_collapsed {
			if key in state.user_toggled_thinking_blocks {
				remove_key(mut state.user_toggled_thinking_blocks, key)
				remove_key(mut state.expanded_thinking_blocks, key)
			} else {
				insert_key(mut state.expanded_thinking_blocks, key)
				insert_key(mut state.user_toggled_thinking_blocks, key)
			}
		}
	}
}

pub fn (state &EntryViewState) thinking_block_state(key ThinkingKey, mut runtime Runtime) (bool, bool) {
	user := key in state.user_toggled_thinking_blocks
	expanded := key in state.expanded_thinking_blocks
	return match runtime.thinking_display() {
		.auto { user || expanded, false }
		.preview { user || expanded, expanded && !user }
		.always_expanded { !user, false }
		.always_collapsed { user, false }
	}
}

pub struct EntryRef['a] implements Owned, Drop {
	state &'a EntryViewState
mut:
	selected []&'a Entry
}

pub fn (reference &EntryRef['a]) value['a]() &'a Entry { return reference.selected[0] }

pub fn (mut reference EntryRef['a]) drop['a]() { reference.selected = []&'a Entry{} }

pub fn (state &'a EntryViewState) entry['a](index u64) ?EntryRef['a] {
	if index >= u64(state.entries.len) { return none }
	return EntryRef['a]{ state: state, selected: [&state.entries[int(index)]] }
}

fn (mut state EntryViewState) set_entry(index u64, entry Entry) {
	if index == u64(state.entries.len) {
		state.entries << entry
	} else {
		state.entries[int(index)] = entry
	}
}

pub fn (mut state EntryViewState) remove(range IndexRange) {
	assert range.start <= range.end && range.end <= u64(state.entries.len)
	mut kept := []Entry{}
	mut index := u64(0)
	for state.entries.len > 0 {
		mut entry := state.entries.pop_left()
		if index >= range.start && index < range.end { entry.drop() } else { kept << entry }
		index++
	}
	state.entries = kept
	mut compactions := map[u64]bool{}
	for previous, _ in state.expanded_compactions {
		if next := reindex_after_removal(previous, range) { compactions[next] = true }
	}
	state.expanded_compactions = compactions
	mut expanded := []ThinkingKey{}
	for previous in state.expanded_thinking_blocks {
		if next := reindex_after_removal(previous.entry_index, range) {
			expanded << ThinkingKey{ entry_index: next, chunk_index: previous.chunk_index }
		}
	}
	state.expanded_thinking_blocks = expanded
	mut toggled := []ThinkingKey{}
	for previous in state.user_toggled_thinking_blocks {
		if next := reindex_after_removal(previous.entry_index, range) {
			toggled << ThinkingKey{ entry_index: next, chunk_index: previous.chunk_index }
		}
	}
	state.user_toggled_thinking_blocks = toggled
	if previous := state.auto_expanded_thinking_block {
		if next := reindex_after_removal(previous.entry_index, range) {
			state.auto_expanded_thinking_block = ThinkingKey{ entry_index: next, chunk_index: previous.chunk_index }
		} else {
			state.auto_expanded_thinking_block = none
		}
	}
}

pub fn (mut state EntryViewState) agent_ui_font_size_changed(mut runtime Runtime) {
	for i in 0 .. state.entries.len {
		if state.entries[i].kind != .tool_call { continue }
		for j in 0 .. state.entries[i].tools[0].content.len {
			view := &state.entries[i].tools[0].content[j].view
			if view.kind() == .editor {
				runtime.set_text_style_refinement(view, diff_editor_text_style_refinement(mut runtime))
				runtime.notify_editor(view)
			}
		}
	}
}
