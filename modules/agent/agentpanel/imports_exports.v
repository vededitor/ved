// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation
import encoding.base64
import rand
import strings
import x.json2

// agent_panel.rs:3858
pub fn (mut panel AgentPanel) open_active_thread_as_markdown(mut window conversation.Window, mut cx PanelContext) {
	if !cx.ui_workspace_live(panel.workspace) { return }
	view := panel.active_conversation_view() or { return }
	thread_view := view.active_thread() or { return }
	thread_view.open_thread_as_markdown(panel.workspace.clone(), mut window, mut cx.conv)
}

// agent_panel.rs:3876
pub fn (mut panel AgentPanel) open_thread_as_markdown(thread_id string, workspace string, mut window conversation.Window, mut cx PanelContext) bool {
	view := panel.conversation_view_for_id(thread_id, &cx) or { return false }
	thread_view := view.root_thread_view() or { return false }
	thread_view.open_thread_as_markdown(workspace, mut window, mut cx.conv)
	return true
}

// agent_panel.rs:3897
pub fn (mut panel AgentPanel) copy_thread_to_clipboard(mut window conversation.Window, mut cx PanelContext) {
	thread_view := panel.active_native_agent_thread(&cx) or {
		show_deferred_toast(panel.workspace.clone(), 'No active native thread to copy', mut cx)
		return
	}
	id := cx.allocate_task_id()
	cx.ui.clipboard_exports[id] = UiClipboardExport{ workspace: panel.workspace.clone(), session_id: thread_view.session_id.clone(), window: window.id.clone() }
	cx.ui_effect(PanelUiEffect{
		kind:       .serialize_shared_thread
		task_id:    id
		session_id: thread_view.session_id.clone()
		window:     window.id.clone()
		payload:    {
			'sequence': 'to_db,SharedThread.from_db_thread,to_bytes'
		}
	})
}

pub fn (mut cx PanelContext) complete_clipboard_thread_export(task_id u64, shared_thread_bytes []u8, failure ?string) ! {
	request := cx.ui.clipboard_exports[task_id] or { return error('Unknown clipboard thread export') }
	cx.ui.clipboard_exports.delete(task_id)
	if message := failure {
		cx.log_error(message)
		return
	}
	encoded := base64.encode(shared_thread_bytes)
	cx.ui.clipboard = UiClipboardItem{ text: encoded.clone() }
	cx.ui_effect(PanelUiEffect{ kind: .write_clipboard, window: request.window.clone(), value: encoded })
	if cx.ui_workspace_live(request.workspace) {
		ui_show_toast(UiToast{ workspace: request.workspace.clone(), id: 'thread_copied_toast', message: 'Thread copied to clipboard (base64 encoded)' }, mut cx)
	}
}

// agent_panel.rs:3934
pub fn show_deferred_toast(workspace string, message string, mut cx PanelContext) {
	id := cx.allocate_task_id()
	cx.ui.pending_toasts[id] = UiToast{ workspace: workspace.clone(), message: message.clone() }
	cx.ui_effect(PanelUiEffect{ kind: .defer_toast, task_id: id, workspace: workspace, value: message })
}

pub fn (mut cx PanelContext) complete_deferred_toast(task_id u64) ! {
	toast := cx.ui.pending_toasts[task_id] or { return error('Unknown deferred clipboard toast') }
	cx.ui.pending_toasts.delete(task_id)
	if cx.ui_workspace_live(toast.workspace) { ui_show_toast(toast.clone(), mut cx) }
}

fn ui_show_toast(toast UiToast, mut cx PanelContext) {
	cx.ui.toasts << toast.clone()
	cx.ui_effect(PanelUiEffect{
		kind:      .show_toast
		workspace: toast.workspace.clone()
		value:     toast.message.clone()
		payload:   {
			'id':       toast.id.clone()
			'autohide': toast.autohide.str()
		}
	})
}

fn ui_decode_standard_base64(encoded string) ![]u8 {
	if encoded.len % 4 != 0 { return error('Invalid standard base64 padding') }
	mut padding := 0
	for character in encoded.bytes() {
		if character == `=` {
			padding++
			continue
		}
		if padding > 0 || !((character >= `A` && character <= `Z`) || (character >= `a` && character <= `z`) || (character >= `0` && character <= `9`) || character == `+` || character == `/`) {
			return error('Invalid standard base64 character')
		}
	}
	if padding > 2 { return error('Invalid standard base64 padding') }
	decoded := base64.decode(encoded)
	if base64.encode(decoded) != encoded { return error('Noncanonical standard base64') }
	return decoded
}

// agent_panel.rs:3957
pub fn (mut panel AgentPanel) load_thread_from_clipboard(mut window conversation.Window, mut cx PanelContext) {
	if !panel.has_open_project(&cx) {
		show_deferred_toast(panel.workspace.clone(), 'Open a project to load a thread', mut cx)
		return
	}
	clipboard := cx.ui.clipboard or {
		show_deferred_toast(panel.workspace.clone(), 'No clipboard content available', mut cx)
		return
	}
	encoded := clipboard.text or {
		show_deferred_toast(panel.workspace.clone(), 'Clipboard does not contain text', mut cx)
		return
	}
	bytes := ui_decode_standard_base64(encoded) or {
		show_deferred_toast(panel.workspace.clone(), 'Failed to decode clipboard content (expected base64)', mut cx)
		return
	}
	id := cx.allocate_task_id()
	panel.ui_state.pending_imports[id] = UiClipboardImport{ phase: .parsing, workspace: panel.workspace.clone(), window: window.id.clone() }
	cx.ui_effect(PanelUiEffect{
		kind:    .parse_shared_thread
		task_id: id
		window:  window.id.clone()
		bytes:   bytes
		payload: {
			'sequence': 'SharedThread.from_bytes,to_db_thread'
		}
	})
}

// The external SharedThread module supplies its database representation without
// inventing a replacement wire format. Parsing errors use the source toast.
pub fn (mut panel AgentPanel) complete_clipboard_thread_parse(task_id u64, db_thread []u8, title string, failure ?string, mut cx PanelContext) ! {
	mut request := panel.ui_state.pending_imports[task_id] or { return error('Unknown clipboard thread import') }
	if request.phase != .parsing { return error('Clipboard import is no longer parsing') }
	if _ := failure {
		panel.ui_state.pending_imports.delete(task_id)
		show_deferred_toast(request.workspace.clone(), 'Failed to parse thread data from clipboard', mut cx)
		return
	}
	request.phase = .saving
	request.session_id = rand.uuid_v4()
	request.title = title.clone()
	request.db_thread = db_thread.clone()
	panel.ui_state.pending_imports[task_id] = request.clone()
	cx.ui_effect(PanelUiEffect{
		kind:       .save_imported_thread
		task_id:    task_id
		session_id: request.session_id.clone()
		bytes:      db_thread
		payload:    {
			'title':    title
			'metadata': 'default'
		}
	})
}

pub fn (mut panel AgentPanel) complete_clipboard_thread_save(task_id u64, failure ?string, mut window conversation.Window, mut cx PanelContext) ! {
	request := panel.ui_state.pending_imports[task_id] or { return error('Unknown clipboard thread save') }
	if request.phase != .saving { return error('Clipboard import has not reached persistence') }
	if request.window != window.id {
		return error('Clipboard thread import belongs to another window')
	}
	panel.ui_state.pending_imports.delete(task_id)
	if message := failure {
		cx.log_error(message)
		return
	}
	if cx.root.closed_panels[panel.id] or { false } {
		cx.log_error('Agent panel was released while importing a thread')
		return
	}
	panel.open_thread(request.session_id.clone(), none, request.title.clone(), mut window, mut cx)
	if cx.ui_workspace_live(request.workspace) {
		ui_show_toast(UiToast{ workspace: request.workspace.clone(), id: 'thread_loaded_toast', message: 'Thread loaded from clipboard' }, mut cx)
	}
}

// agent_panel.rs:4036
pub fn (mut panel AgentPanel) show_thread_metadata(mut window conversation.Window, mut cx PanelContext) {
	thread_id := panel.active_thread_id(&cx) or {
		show_deferred_toast(panel.workspace.clone(), 'No active thread', mut cx)
		return
	}
	if !cx.threads.metadata_store_available {
		show_deferred_toast(panel.workspace.clone(), 'Thread metadata store not available', mut cx)
		return
	}
	metadata := cx.threads.metadata[thread_id] or {
		show_deferred_toast(panel.workspace.clone(), 'No metadata found for active thread', mut cx)
		return
	}
	value := thread_metadata_to_debug_json(&metadata, cx.ui.now)
	text := ui_pretty_json(value.json_str())
	panel.open_json_buffer('Thread Metadata: ${metadata.display_title()}', text, mut window, mut cx)
}

// agent_panel.rs:4064
pub fn (mut panel AgentPanel) show_all_sidebar_thread_metadata(mut window conversation.Window, mut cx PanelContext) {
	if !cx.threads.metadata_store_available {
		show_deferred_toast(panel.workspace.clone(), 'Thread metadata store not available', mut cx)
		return
	}
	mut entries := []json2.Any{}
	for _, metadata in cx.threads.metadata {
		if !metadata.archived { entries << thread_metadata_to_debug_json(&metadata, cx.ui.now) }
	}
	value := json2.Any(entries)
	panel.open_json_buffer('All Sidebar Thread Metadata', ui_pretty_json(value.json_str()), mut window, mut cx)
}

// agent_panel.rs:4088
pub fn (panel &AgentPanel) open_json_buffer(title string, text string, mut window conversation.Window, mut cx PanelContext) {
	id := cx.allocate_task_id()
	cx.ui.json_buffer_requests[id] = UiJsonBufferRequest{ phase: .language, workspace: panel.workspace.clone(), project_id: panel.project.id.clone(), window: window.id.clone(), title: title, text: text }
	cx.ui_effect(PanelUiEffect{
		kind:    .load_json_language
		task_id: id
		value:   'JSON'
		payload: {
			'registry': panel.language_registry.clone()
		}
	})
}

pub fn (mut cx PanelContext) complete_json_buffer_language(task_id u64, language ?string, failure ?string) ! {
	mut request := cx.ui.json_buffer_requests[task_id] or { return error('Unknown JSON buffer language request') }
	if request.phase != .language { return error('JSON buffer language was already resolved') }
	request.phase = .buffer
	request.language = if failure != none { none } else { language }
	cx.ui.json_buffer_requests[task_id] = request.clone()
	cx.ui_effect(PanelUiEffect{
		kind:    .create_buffer
		task_id: task_id
		value:   request.project_id.clone()
		payload: {
			'language':           request.language or { '' }
			'project_searchable': 'false'
		}
	})
}

pub fn (mut cx PanelContext) complete_json_buffer_creation(task_id u64, buffer_id string, failure ?string) ! {
	request := cx.ui.json_buffer_requests[task_id] or { return error('Unknown JSON buffer creation') }
	if request.phase != .buffer { return error('JSON language request is not complete') }
	cx.ui.json_buffer_requests.delete(task_id)
	if message := failure {
		cx.log_error(message)
		return
	}
	cx.ui_effect(PanelUiEffect{
		kind:    .initialize_json_buffer
		value:   buffer_id.clone()
		payload: {
			'text':       request.text.clone()
			'capability': 'read_write'
		}
	})
	if !cx.ui_workspace_live(request.workspace) {
		cx.log_error('Workspace was released while opening the JSON buffer')
		return
	}
	cx.ui_effect(PanelUiEffect{
		kind:      .open_json_editor
		workspace: request.workspace.clone()
		window:    request.window.clone()
		value:     buffer_id
		payload:   {
			'project':           request.project_id.clone()
			'multibuffer':       'singleton'
			'title':             request.title.clone()
			'breadcrumb_header': request.title.clone()
			'mouse_wheel_zoom':  'disabled'
			'pane':              'active'
			'focus':             'true'
		}
	})
}

// Pretty printing the encoded JSON directly preserves integer precision and
// protocol-object keys while matching serde_json's two-space indentation.
fn ui_pretty_json(encoded string) string {
	mut output := strings.new_builder(encoded.len + 128)
	mut quoted := false
	mut escaped := false
	mut depth := 0
	mut previous := u8(0)
	for index, byte in encoded {
		if quoted {
			output.write_u8(byte)
			if escaped {
				escaped = false
			} else if byte == `\\` {
				escaped = true
			} else if byte == `"` {
				quoted = false
			}
			continue
		}
		match byte {
			`"` {
				quoted = true
				output.write_u8(byte)
			}
			`{`, `[` {
				output.write_u8(byte)
				depth++
				if index + 1 < encoded.len && encoded[index + 1] !in [`}`, `]`] {
					output.write_string('\n' + '  '.repeat(depth))
				}
			}
			`}`, `]` {
				depth--
				if previous !in [`{`, `[`] { output.write_string('\n' + '  '.repeat(depth)) }
				output.write_u8(byte)
			}
			`,` { output.write_string(',\n' + '  '.repeat(depth)) }
			`:` { output.write_string(': ') }
			` `, `\n`, `\r`, `\t` {}
			else { output.write_u8(byte) }
		}
		if byte !in [` `, `\n`, `\r`, `\t`] { previous = byte }
	}
	return output.str()
}
