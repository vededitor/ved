// SPDX-License-Identifier: GPL-3.0-or-later
module messageeditor

import sync.arc

// Every variant is a call into an unported sibling dependency. Parsing and
// assembling editor messages, paste precedence and async sequencing stay in V.
pub enum NativeOp {
	new_editor
	new_mention_set
	project_language_registry
	set_language_registry
	install_completion_provider
	subscribe_editor
	subscribe_focus_in
	subscribe_focus_out
	language_for_name
	set_buffer_language
	snapshot
	insert
	set_text
	clear
	remove_invalid_mentions
	splice_inlays
	clear_inlay_hints
	notify
	emit
	defer_emit
	send_message
	parse_slash_command
	parse_uri
	make_uri
	project_entry
	workspace_project
	project_is_local
	anchor_before
	anchor_after
	anchor_to_buffer
	bias_left
	bias_right
	resolve_anchor
	confirm_mention_completion
	insert_crease
	insert_mention
	clear_mentions
	remove_creases
	mention_contents
	poll_task
	confirm_mention_uri
	confirm_mention_git_diff
	new_mention_task
	complete_mention_task
	load_external_image
	resolve_project_path
	project_path_for_absolute_path
	open_buffer
	buffer_text_range
	insert_images
	clipboard_read
	clipboard_write
	stop_propagation
	propagate
	paste_item
	paste
	show_completions
	follow_agent
	active_repository
	default_branch
	completion_for_selections
	apply_completion
	autoscroll
	confirm_completion
	prompt_for_images
	set_read_only
	set_mode
	set_placeholder
	select_ranges
	transact_delete
	focus_handle
	theme
	render
	key_context
	use_modifier_to_send
	log_error
	image_mime
}

pub struct NativeRequest {
pub:
	op                NativeOp
	handles           []NativeHandle
	weak_handles      []WeakHandle
	text              string
	secondary         string
	boolean           bool
	flag              bool
	number            int
	count             int
	anchor            Anchor
	range             Range
	ranges            []Range
	path              ProjectPath
	uri               Uri
	mention           Mention
	image             Image
	images            []Image
	clipboard         ClipboardItem
	inlays            []Inlay
	ids               []u64
	config            EditorConfig
	event             Event
	mode              EditorMode
	path_style        PathStyle
	uri_kind          UriKind
	style             RenderSpec
	completion        []MessageEditorCompletionDelegate
	selection_context string
}

pub struct NativeReply {
pub mut:
	handles         []NativeHandle
	snapshots       []Snapshot
	clipboards      []ClipboardItem
	uris            []Uri
	parsed_commands []ParsedCommand
	paths           []ProjectPath
	images          []Image
	strings         []string
	mentions        []Crease
	inlays          []Inlay
	anchors         []Anchor
	ready           bool
	boolean         bool
	text            string
	secondary       string
	path_style      PathStyle
	number          int
	style           RenderSpec
}

pub fn new_host(id u64, call fn (u64, &NativeRequest) !NativeReply, schedule fn (u64, BackgroundTask), release fn (u64)) Host {
	$if !ownership ? {
		$compile_error('messageeditor requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, call: call, schedule: schedule, runtime: Runtime{ core: arc.new(RuntimeCore{ id: id, release: release }) } }) }
}

pub fn missing_host() Host { return new_host(0, missing_call, missing_spawn, ignore_host_release) }

fn missing_call(_ u64, request &NativeRequest) !NativeReply {
	return error('missing messageeditor native adapter: ${request.op}')
}

fn missing_spawn(_ u64, _ BackgroundTask) { panic('missing messageeditor foreground executor') }

fn ignore_host_release(_ u64) {}

pub fn (h &Host) clone() Host { return Host{ core: h.core.clone() } }

@[markused]
pub fn (mut h Host) drop() { h.core.drop() }

@[markused]
fn (mut h HostCore) drop() { h.runtime.drop() }

pub fn (h &Host) runtime() Runtime { return h.core.get().runtime.clone() }

pub fn (r &Runtime) clone() Runtime { return Runtime{ core: r.core.clone() } }

@[markused]
pub fn (mut r Runtime) drop() { r.core.drop() }

@[markused]
fn (mut r RuntimeCore) drop() { r.release(r.id) }

pub fn (h &Host) call(request NativeRequest) !NativeReply {
	// The pinned compiler omits this owning parameter's cleanup when returning
	// an indirect callback result. Native callbacks only borrow the request.
	defer { drop_owned(request) }
	c := h.core.get()
	return c.call(c.id, &request)
}

pub fn (h &Host) detach(task BackgroundTask) {
	c := h.core.get()
	c.schedule(c.id, task)
}

fn (h &Host) effect(request NativeRequest) {
	reply := h.call(request) or { panic(err) }
	drop_owned(reply)
}

fn (h &Host) log(text string) {
	h.call(NativeRequest{ op: .log_error, text: text }) or { eprintln(err) }
}

pub fn new_native_handle(id u64, kind NativeKind, release fn (NativeKind, u64), runtime Runtime) NativeHandle {
	assert id != 0
	return NativeHandle{ id: id, kind: kind, core: arc.new(NativeResource{ id: id, kind: kind, release: release, runtime: runtime }) }
}

pub fn (h &NativeHandle) clone() NativeHandle {
	return NativeHandle{ id: h.id, kind: h.kind, core: h.core.clone() }
}

pub fn (h &NativeHandle) downgrade() WeakHandle {
	return WeakHandle{ id: h.id, kind: h.kind, core: h.core.downgrade() }
}

pub fn (h &NativeHandle) strong_count() u64 { return h.core.strong_count() }

@[markused]
pub fn (mut h NativeHandle) drop() { h.core.drop() }

@[markused]
fn (mut h NativeResource) drop() {
	h.release(h.kind, h.id)
	h.runtime.drop()
}

pub fn (h &WeakHandle) clone() WeakHandle {
	return WeakHandle{ id: h.id, kind: h.kind, core: h.core.clone() }
}

pub fn (h &WeakHandle) upgrade() ?NativeHandle {
	core := h.core.upgrade() or { return none }
	return NativeHandle{ id: h.id, kind: h.kind, core: core }
}

@[markused]
pub fn (mut h WeakHandle) drop() { h.core.drop() }

fn (h &Host) snapshot(editor &NativeHandle) Snapshot {
	mut result := h.call(NativeRequest{ op: .snapshot, handles: [editor.clone()] }) or { panic(err) }
	if result.snapshots.len != 1 { panic('snapshot adapter must return one owned snapshot') }
	return result.snapshots.pop()
}

fn (h &Host) parse_command(text &string) ?ParsedCommand {
	mut result := h.call(NativeRequest{ op: .parse_slash_command, text: text.clone() }) or { panic(err) }
	if result.parsed_commands.len == 0 { return none }
	return result.parsed_commands.pop()
}

fn (h &Host) parse_uri(text &string, style PathStyle) ?Uri {
	mut result := h.call(NativeRequest{ op: .parse_uri, text: text.clone(), path_style: style }) or { return none }
	if result.uris.len == 0 { return none }
	return result.uris.pop()
}

fn (h &Host) make_uri(kind UriKind, text string, secondary string, r Range) Uri {
	mut result := h.call(NativeRequest{ op: .make_uri, uri_kind: kind, text: text, secondary: secondary, range: r }) or { panic(err) }
	if result.uris.len != 1 { panic('MentionUri adapter must return one URI') }
	return result.uris.pop()
}

fn take_handle(mut reply NativeReply) NativeHandle {
	if reply.handles.len == 0 { panic('native adapter omitted owning handle') }
	return reply.handles.pop_left()
}

fn take_handles(mut reply NativeReply) []NativeHandle {
	mut handles := []NativeHandle{}
	for reply.handles.len > 0 { handles << reply.handles.pop_left() }
	return handles
}

fn take_anchor(mut reply NativeReply) ?Anchor {
	if reply.anchors.len == 0 { return none }
	return reply.anchors.pop_left()
}

fn (h &Host) insert(editor &NativeHandle, text &string) {
	h.effect(NativeRequest{ op: .insert, handles: [editor.clone()], text: text.clone() })
}

fn (h &Host) emit(editor &NativeHandle, event Event) {
	h.effect(NativeRequest{ op: .emit, handles: [editor.clone()], event: event })
}

fn (h &Host) notify(editor &NativeHandle) {
	h.effect(NativeRequest{ op: .notify, handles: [editor.clone()] })
}

fn (h &Host) workspace_project(workspace &NativeHandle) NativeHandle {
	mut reply := h.call(NativeRequest{ op: .workspace_project, handles: [workspace.clone()] }) or { panic(err) }
	return take_handle(mut reply)
}

fn (h &Host) text_style(workspace &NativeHandle) PathStyle {
	reply := h.call(NativeRequest{ op: .workspace_project, handles: [workspace.clone()] }) or { panic(err) }
	style := reply.path_style
	drop_owned(reply)
	return style
}

fn task_ready(h &Host, task &NativeHandle) !bool {
	reply := h.call(NativeRequest{ op: .poll_task, handles: [task.clone()] })!
	return reply.ready
}

fn (h &Host) insert_space(editor &NativeHandle) {
	space := ' '
	h.insert(editor, &space)
}
