// SPDX-License-Identifier: GPL-3.0-or-later
module entryviewstate

pub struct ScrollEntry implements Owned {
pub:
	index  u64
	handle Handle
}

pub struct AssistantMessageEntry implements Owned {
mut:
	scroll_handles_by_chunk_index []ScrollEntry
	last_thought_source_version   ?u64
	focus                         Handle
}

pub fn (entry &AssistantMessageEntry) scroll_handle_for_chunk(index u64) ?Handle {
	for i in 0 .. entry.scroll_handles_by_chunk_index.len {
		if entry.scroll_handles_by_chunk_index[i].index == index {
			return entry.scroll_handles_by_chunk_index[i].handle.clone()
		}
	}
	return none
}

pub fn (mut entry AssistantMessageEntry) sync(message &AssistantMessage, mut runtime Runtime) {
	if message.chunks.len == 0 { return }
	chunk := message.chunks[message.chunks.len - 1]
	if chunk.kind != .thought { return }
	if last := entry.last_thought_source_version {
		if last == chunk.source_version { return }
	}
	index := u64(message.chunks.len - 1)
	mut found := -1
	for i in 0 .. entry.scroll_handles_by_chunk_index.len {
		if entry.scroll_handles_by_chunk_index[i].index == index {
			found = i
			break
		}
	}
	if found < 0 {
		entry.scroll_handles_by_chunk_index << ScrollEntry{ index: index, handle: runtime.new_scroll_handle() }
		found = entry.scroll_handles_by_chunk_index.len - 1
	}
	runtime.scroll_to_bottom(&entry.scroll_handles_by_chunk_index[found].handle)
	entry.last_thought_source_version = chunk.source_version
}

pub struct ContentView implements Owned, Drop {
pub:
	id u64
pub mut:
	view Handle
}

pub fn (mut content ContentView) drop() { content.view.drop() }

pub struct ToolCallEntry implements Owned {
mut:
	content           []ContentView
	patch_hunk_ids    map[u64]bool
	restored_view_ids map[u64]bool
	focus             Handle
}

pub fn (entry &ToolCallEntry) focus_handle() Handle { return entry.focus.clone() }

fn (entry &ToolCallEntry) content_index(id u64) int {
	for i in 0 .. entry.content.len { if entry.content[i].id == id { return i } }
	return -1
}

fn (mut entry ToolCallEntry) remove_content(id u64) {
	mut kept := []ContentView{}
	for entry.content.len > 0 {
		mut content := entry.content.pop_left()
		if content.id == id { content.drop() } else { kept << content }
	}
	entry.content = kept
}

@[heap]
pub struct Entry implements Owned, Drop {
pub:
	kind EntryKind
mut:
	user_editors          []Handle
	synced_source_version u64
	assistants            []AssistantMessageEntry
	tools                 []ToolCallEntry
	focus                 []Handle
}

pub fn (mut entry Entry) drop() {
	entry.user_editors = []Handle{}
	entry.assistants = []AssistantMessageEntry{}
	entry.tools = []ToolCallEntry{}
	entry.focus = []Handle{}
}

pub fn (entry &Entry) focus_handle(mut runtime Runtime) ?Handle {
	return match entry.kind {
		.user_message { runtime.message_focus_handle(&entry.user_editors[0]) }
		.assistant_message { entry.assistants[0].focus.clone() }
		.session_message, .elicitation { entry.focus[0].clone() }
		.tool_call { entry.tools[0].focus.clone() }
		.context_compaction { none }
	}
}

pub fn (entry &Entry) focusable_handle(mut runtime Runtime) Handle {
	return entry.focus_handle(mut runtime) or { runtime.new_focus_handle() }
}

pub struct MessageEditorRef['a] implements Owned, Drop {
	entry &'a Entry
mut:
	selected []&'a Handle
}

pub fn (reference &MessageEditorRef['a]) value['a]() &'a Handle { return reference.selected[0] }

pub fn (mut reference MessageEditorRef['a]) drop['a]() { reference.selected = []&'a Handle{} }

pub fn (entry &'a Entry) message_editor['a]() ?MessageEditorRef['a] {
	if entry.kind != .user_message { return none }
	return MessageEditorRef['a]{ entry: entry, selected: [&entry.user_editors[0]] }
}

pub struct ContentMapRef['a] implements Owned, Drop {
	entry &'a Entry
mut:
	selected []&'a []ContentView
}

pub fn (reference &ContentMapRef['a]) value['a]() &'a []ContentView { return reference.selected[0] }

pub fn (mut reference ContentMapRef['a]) drop['a]() { reference.selected = []&'a []ContentView{} }

fn (entry &'a Entry) content_map['a]() ?ContentMapRef['a] {
	if entry.kind != .tool_call { return none }
	return ContentMapRef['a]{ entry: entry, selected: [&entry.tools[0].content] }
}

fn (entry &Entry) find_content(id u64, kind NativeKind) ?Handle {
	mut view := entry.content_map() or { return none }
	defer { view.drop() }
	content := view.value()
	for index in 0 .. content.len {
		if (*content)[index].id == id && (*content)[index].view.kind() == kind {
			return (*content)[index].view.clone()
		}
	}
	return none
}

pub fn (entry &Entry) editor_for_diff(diff &Handle) ?Handle {
	return entry.find_content(diff.id(), .editor)
}

pub fn (entry &Entry) editor_for_patch_hunk(buffer &Handle) ?Handle {
	return entry.find_content(buffer.id(), .editor)
}

pub fn (entry &Entry) terminal(terminal &Handle) ?Handle {
	return entry.find_content(terminal.id(), .terminal_view)
}

pub fn (entry &Entry) scroll_handle_for_assistant_message_chunk(index u64) ?Handle {
	if entry.kind != .assistant_message { return none }
	return entry.assistants[0].scroll_handle_for_chunk(index)
}
