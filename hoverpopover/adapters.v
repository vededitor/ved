// SPDX-License-Identifier: GPL-3.0-or-later
module hoverpopover

// Native methods from editor/GPUI/project/Markdown are typed host contracts.
// Missing operations return errors; they never report completed native work.
pub struct Host {
pub:
	project_languages    fn (&NativeHandle) ![]NativeHandle             = missing_project_languages
	to_multibuffer_range fn (&BufferSnapshot, AnchorRange) ?AnchorRange = missing_map_range
	acquire_target       fn (&BufferSnapshot, Anchor) !HoverTarget      = missing_acquire_target
	is_invisible         fn (rune) !bool                            = missing_is_invisible
	schedule             fn (&TimerRequest) !NativeHandle           = missing_schedule
	semantics            fn (&SemanticQuery) !SemanticRequests      = missing_semantics
	document_links       fn (&SemanticQuery) ![]NativeHandle        = missing_document_links
	markdown             fn (&MarkdownRequest) !NativeHandle        = missing_markdown
	observe              fn (&NativeHandle) !NativeHandle           = missing_observe
	diagnostic           fn (&DiagnosticRequest) !NativeHandle      = missing_diagnostic
	build_debugger       fn (&DebuggerBuild) ![]NativeHandle        = missing_debugger
	debugger_facts       fn (&NativeHandle) !DebuggerFacts          = missing_debugger_facts
	markdown_focused     fn (&NativeHandle) !bool                   = missing_markdown_focused
	debugger_action      fn (&NativeHandle, DebuggerAction) !       = missing_debugger_action
	to_display_point     fn (&BufferSnapshot, Anchor) !DisplayPoint = missing_display_point
	move_display_rows    fn (DisplayPoint, int) !DisplayPoint       = missing_move_rows
	apply_effect         fn (&Effect) !                      = missing_apply_effect
	open_file            fn (&OpenFileRequest) !NativeHandle = missing_open_file
}

pub enum TimerKind {
	hover_start
	hover_display
	hover_hide
	inlay
}

pub struct TimerRequest {
pub:
	token     u64
	kind      TimerKind
	delay_ms  u64
	editor_id u64
}

pub struct HoverTarget implements Owned {
pub:
	buffer   NativeHandle
	position Anchor
}

pub struct SemanticQuery implements Owned {
pub:
	token         u64
	anchor        Anchor
	source_anchor Anchor
	editor        WeakHandle
	provider      NativeHandle
	target        HoverTarget
	project       []WeakHandle
}

pub struct SemanticRequests implements Owned {
pub mut:
	hover    []NativeHandle
	debugger []NativeHandle
}

pub struct MarkdownRequest implements Owned {
pub:
	text              string
	language_registry []NativeHandle
	language          []string
}

pub struct DiagnosticRequest implements Owned {
pub:
	group             []Diagnostic
	range             AnchorRange
	buffer_id         u64
	language_registry []NativeHandle
}

pub struct DebuggerBuild implements Owned {
pub:
	response DebuggerResponse
	project  []WeakHandle
}

pub enum EffectKind {
	notify
	refresh
	highlight
	clear_highlights
	workspace_open_url
	system_open_url
	select_file_row
	diagnostic_open_link
}

pub struct Effect implements Owned {
pub:
	kind      EffectKind
	text      string
	row       u32
	ranges    []AnchorRange
	resources []NativeHandle
}

pub struct OpenFileRequest implements Owned {
pub:
	token        u64
	path         string
	workspace    NativeHandle
	visible_none bool = true
}

pub struct PendingOpen implements Owned {
pub:
	token     u64
	task      NativeHandle
	workspace NativeHandle
	fragment  []string
}

pub struct DelayTask implements Owned {
pub:
	token  u64
	target WeakHandle
	task   NativeHandle
}

pub struct PendingInlay implements Owned {
pub:
	token   u64
	target  WeakHandle
	task    NativeHandle
	project NativeHandle
	range   InlayHighlight
	tooltip HoverBlock
}

pub struct PendingHover implements Owned {
pub:
	token                  u64
	query                  SemanticQuery
	snapshot               BufferSnapshot
	anchor                 Anchor
	ignore_timeout         bool
	delay                  u64
	all_diagnostics_active bool
	active_group           ?u64
	language_registry      []NativeHandle
pub mut:
	timers             []NativeHandle
	hover_request      []NativeHandle
	debugger_request   []NativeHandle
	link_request       []NativeHandle
	started            bool
	display_ready      bool
	diagnostic_applied bool
	debugger_completed bool
	hovers_completed   bool
	links_started      bool
	links_completed    bool
	published          bool
	debugger_view_id   ?u64
	debugger_response  []DebuggerResponse
	hovers             []HoverResult
	links              []DocumentLink
}

fn missing_schedule(_ &TimerRequest) !NativeHandle {
	return error('missing GPUI background timer adapter')
}

fn missing_semantics(_ &SemanticQuery) !SemanticRequests {
	return error('missing semantics_provider hover/debugger_hover adapter')
}

fn missing_document_links(_ &SemanticQuery) ![]NativeHandle {
	return error('missing Editor.document_links_at adapter')
}

fn missing_markdown(_ &MarkdownRequest) !NativeHandle {
	return error('missing Markdown.new adapter')
}

fn missing_observe(_ &NativeHandle) !NativeHandle { return error('missing GPUI observe adapter') }

fn missing_diagnostic(_ &DiagnosticRequest) !NativeHandle {
	return error('missing GlobalDiagnosticRenderer.render_hover adapter')
}

fn missing_debugger(_ &DebuggerBuild) ![]NativeHandle {
	return error('missing build_debugger_hover_view adapter')
}

fn missing_debugger_facts(_ &NativeHandle) !DebuggerFacts {
	return error('missing DebuggerHoverView snapshot adapter')
}

fn missing_markdown_focused(_ &NativeHandle) !bool {
	return error('missing Markdown.focus_handle adapter')
}

fn missing_debugger_action(_ &NativeHandle, _ DebuggerAction) ! {
	return error('missing DebuggerHoverView navigation adapter')
}

fn missing_display_point(_ &BufferSnapshot, _ Anchor) !DisplayPoint {
	return error('missing Anchor.to_display_point adapter')
}

fn missing_move_rows(_ DisplayPoint, _ int) !DisplayPoint {
	return error('missing movement up/down_by_rows adapter')
}

fn missing_apply_effect(_ &Effect) ! {
	return error('missing editor/workspace/GPUI effect adapter')
}

fn missing_open_file(_ &OpenFileRequest) !NativeHandle {
	return error('missing Workspace.open_abs_path adapter')
}

fn emit(mut editor Editor, effect Effect) {
	editor.host.apply_effect(&effect) or { editor.errors << err.msg() }
}

fn notify_editor(mut editor Editor) {
	editor.notifications++
	emit(mut editor, Effect{ kind: .notify })
}

fn refresh_editor(mut editor Editor) {
	editor.refreshes++
	emit(mut editor, Effect{ kind: .refresh })
}

fn next_token(mut editor Editor) u64 {
	editor.sequence++
	return editor.sequence
}

fn clone_handles(handles &[]NativeHandle) []NativeHandle {
	mut result := []NativeHandle{cap: handles.len}
	for i in 0 .. handles.len { result << clone_handle(&(*handles)[i]) }
	return result
}

fn observe_content(mut editor Editor, content &[]NativeHandle) []NativeHandle {
	mut subscriptions := []NativeHandle{}
	for i in 0 .. content.len {
		subscription := editor.host.observe(&(*content)[i]) or {
			editor.errors << err.msg()
			continue
		}
		subscriptions << subscription
	}
	return subscriptions
}

pub fn parse_blocks(host &Host, blocks &[]HoverBlock, language_registry &[]NativeHandle, language []string) []NativeHandle {
	combined := combine_hover_blocks(blocks)
	if unicode_trim(&combined).len == 0 { return []NativeHandle{} }
	request := MarkdownRequest{ text: combined, language_registry: clone_handles(language_registry), language: language }
	markdown := host.markdown(&request) or { return []NativeHandle{} }
	return [markdown]
}

pub fn open_markdown_url(mut editor Editor, link string) {
	if file := parse_file_link(&link) {
		if editor.workspace.len > 0 {
			token := next_token(mut editor)
			request := OpenFileRequest{ token: token, path: file.path.clone(), workspace: clone_handle(&editor.workspace[0]) }
			task := editor.host.open_file(&request) or {
				editor.errors << err.msg()
				return
			}
			editor.open_tasks << PendingOpen{ token: token, task: task, workspace: clone_handle(&editor.workspace[0]), fragment: file.fragment }
			return
		}
	}
	if editor.workspace.len > 0 {
		emit(mut editor, Effect{ kind: .workspace_open_url, text: link, resources: clone_handles(&editor.workspace) })
	} else {
		emit(mut editor, Effect{ kind: .system_open_url, text: link })
	}
}

pub fn complete_open_file(mut editor Editor, token u64, opened_editor &[]NativeHandle) {
	mut remaining := []PendingOpen{}
	for editor.open_tasks.len > 0 {
		task := editor.open_tasks.pop()
		if task.token != token {
			remaining << task
			continue
		}
		if opened_editor.len == 0 { continue }
		if task.fragment.len > 0 {
			if row := fragment_row(&task.fragment[0]) {
				emit(mut editor, Effect{ kind: .select_file_row, row: row, resources: clone_handles(opened_editor) })
			}
		}
	}
	editor.open_tasks = remaining
}

fn missing_is_invisible(_ rune) !bool { return error('missing display_map.is_invisible adapter') }

fn missing_acquire_target(_ &BufferSnapshot, _ Anchor) !HoverTarget {
	return error('missing MultiBuffer.anchor_to_buffer_anchor/buffer adapter')
}

fn missing_map_range(_ &BufferSnapshot, _ AnchorRange) ?AnchorRange { return none }

fn missing_project_languages(_ &NativeHandle) ![]NativeHandle {
	return error('missing Project.languages adapter')
}
