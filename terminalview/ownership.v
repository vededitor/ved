// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

import sync.arc

pub fn new_native_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	$if !ownership ? {
		$compile_error('terminalview requires V -ownership')
	}
	return NativeHandle{ id: id, kind: kind, resource: arc.new(NativeResource{ id: id, kind: kind, release: release }) }
}

pub fn clone_native(handle &NativeHandle) NativeHandle {
	return NativeHandle{ id: handle.id, kind: handle.kind, resource: handle.resource.clone() }
}

pub fn (handle &NativeHandle) clone() NativeHandle { return clone_native(handle) }

pub fn native_strong_count(handle &NativeHandle) u64 { return handle.resource.strong_count() }

pub fn downgrade_native(handle &NativeHandle) WeakNative {
	return WeakNative{ id: handle.id, kind: handle.kind, resource: handle.resource.downgrade() }
}

pub fn clone_weak_native(handle &WeakNative) WeakNative {
	return WeakNative{ id: handle.id, kind: handle.kind, resource: handle.resource.clone() }
}

pub fn (handle &WeakNative) clone() WeakNative { return clone_weak_native(handle) }

pub fn upgrade_native(handle &WeakNative) []NativeHandle {
	if resource := handle.resource.upgrade() {
		return [NativeHandle{ id: handle.id, kind: handle.kind, resource: resource }]
	}
	return []NativeHandle{}
}

@[markused]
pub fn (mut handle NativeHandle) drop() { drop_native(mut handle) }

fn drop_native(mut handle NativeHandle) { handle.resource.drop() }

@[markused]
pub fn (mut handle WeakNative) drop() { drop_weak_native(mut handle) }

fn drop_weak_native(mut handle WeakNative) { handle.resource.drop() }

@[markused]
fn (mut resource NativeResource) drop() { release_native(mut resource) }

fn release_native(mut resource NativeResource) { resource.release(resource.kind, resource.id) }

pub fn clone_view(view &ViewRef) ViewRef { return ViewRef{ id: view.id, core: view.core.clone() } }

pub fn (view &ViewRef) clone() ViewRef { return clone_view(view) }

pub fn downgrade_view(view &ViewRef) WeakView {
	return WeakView{ id: view.id, core: view.core.downgrade() }
}

pub fn clone_weak_view(view &WeakView) WeakView {
	return WeakView{ id: view.id, core: view.core.clone() }
}

pub fn (view &WeakView) clone() WeakView { return clone_weak_view(view) }

pub fn upgrade_view(view &WeakView) []ViewRef {
	if core := view.core.upgrade() { return [ViewRef{ id: view.id, core: core }] }
	return []ViewRef{}
}

pub fn view_strong_count(view &ViewRef) u64 { return view.core.strong_count() }

@[markused]
pub fn (mut view ViewRef) drop() { drop_view(mut view) }

fn drop_view(mut view ViewRef) { view.core.drop() }

@[markused]
pub fn (mut view WeakView) drop() { drop_weak_view(mut view) }

fn drop_weak_view(mut view WeakView) { view.core.drop() }

@[markused]
fn (mut core ViewCore) drop() { drop_view_core(mut core) }

fn drop_view_core(mut core ViewCore) {
	lock core.state {
		core.state.values.clear()
	}
}

pub fn clone_task(task &AsyncTask) AsyncTask { return AsyncTask{ core: task.core.clone() } }

pub fn (task &AsyncTask) clone() AsyncTask { return clone_task(task) }

@[markused]
pub fn (mut task AsyncTask) drop() { drop_task(mut task) }

fn drop_task(mut task AsyncTask) { task.core.drop() }

@[markused]
fn (mut core TaskCore) drop() { drop_task_core(mut core) }

fn drop_task_core(mut core TaskCore) {
	lock core.state {
		core.state.values.clear()
	}
}

fn new_task(work Work) AsyncTask {
	return AsyncTask{ core: arc.new(TaskCore{ state: TaskStorage{ values: [work] } }) }
}

fn ready_task() AsyncTask { return new_task(Work{ kind: .ready, status: .done }) }

pub fn new_block(properties BlockProperties) BlockRef {
	return BlockRef{ core: arc.new(properties) }
}

pub fn clone_block(block &BlockRef) BlockRef { return BlockRef{ core: block.core.clone() } }

pub fn (block &BlockRef) clone() BlockRef { return clone_block(block) }

@[markused]
pub fn (mut block BlockRef) drop() { drop_block(mut block) }

fn drop_block(mut block BlockRef) { block.core.drop() }

pub fn clone_scroll(handle &ScrollHandle) ScrollHandle {
	return ScrollHandle{ native: clone_native(&handle.native), cell: handle.cell.clone() }
}

pub fn (handle &ScrollHandle) clone() ScrollHandle { return clone_scroll(handle) }

fn missing_host_call(_ HostCall) !HostReply {
	return error('missing GPUI/project/database/native leaf adapter')
}

fn missing_terminal_snapshot(_ &NativeHandle) !TerminalSnapshot {
	return error('missing terminal snapshot adapter')
}

fn missing_terminal_call(_ &NativeHandle, _ TerminalCall) !TerminalReply {
	return error('missing terminal backend adapter')
}

fn missing_clipboard() !Clipboard { return error('missing clipboard adapter') }

fn missing_block_render(_ &BlockContext, mut _ Host) !Element {
	return error('missing supplied block renderer')
}

fn discard_reply(reply HostReply) { _ = reply.pending }

fn reply_handle(reply HostReply) !NativeHandle {
	if reply.handles.len != 1 {
		return error('native adapter must return exactly one retained handle')
	}
	return clone_native(&reply.handles[0])
}

fn host_effect(call HostCall, mut host Host) ! { discard_reply(host.call(call)!) }

fn notify(view &TerminalView, mut host Host) ! {
	host_effect(HostCall{ kind: .notify, view: view.self_handle.clone() }, mut host)!
}

fn emit_item(view &TerminalView, event ItemEvent, mut host Host) ! {
	host_effect(HostCall{ kind: .emit_item, view: view.self_handle.clone(), item_event: event }, mut host)!
}

fn emit_search(view &TerminalView, event SearchEvent, mut host Host) ! {
	host_effect(HostCall{ kind: .emit_search, view: view.self_handle.clone(), search_event: event }, mut host)!
}

fn emit_terminal(view &TerminalView, event TerminalEventKind, mut host Host) ! {
	host_effect(HostCall{ kind: .emit_terminal, view: view.self_handle.clone(), terminal_event: event }, mut host)!
}

fn focus(handle &NativeHandle, mut host Host) ! {
	host_effect(HostCall{ kind: .focus, handles: [clone_native(handle)] }, mut host)!
	host.focused = handle.id
}

fn terminal_effect(view &TerminalView, call TerminalCall, mut host Host) ! {
	_ = host.terminal_call(&view.terminal, call)!
}

fn blink_effect(view &TerminalView, kind HostOpKind, mut host Host) ! {
	host_effect(HostCall{ kind: kind, handles: [clone_native(&view.blink_manager)] }, mut host)!
}

fn log_error(message string, mut host Host) {
	host_effect(HostCall{ kind: .log_error, texts: [message] }, mut host) or {}
}

fn append_child(mut parent Element, child Element) { parent.children << child }

pub fn clone_path(value &NativePath) NativePath { return NativePath{ bytes: value.bytes.clone() } }

pub fn (value &NativePath) clone() NativePath { return clone_path(value) }

pub fn clone_keystroke(value &Keystroke) Keystroke {
	return Keystroke{ key: value.key.clone(), key_char: value.key_char.clone(), ctrl: value.ctrl, alt: value.alt, cmd: value.cmd, shift: value.shift }
}

pub fn (value &Keystroke) clone() Keystroke { return clone_keystroke(value) }

pub fn clone_spawned_task(value &SpawnedTask) SpawnedTask {
	return SpawnedTask{ id: value.id.clone(), show_rerun: value.show_rerun }
}

pub fn (value &SpawnedTask) clone() SpawnedTask { return clone_spawned_task(value) }

pub fn clone_terminal_task_state(value &TerminalTaskState) TerminalTaskState {
	return TerminalTaskState{ spawned_task: clone_spawned_task(&value.spawned_task), status: value.status, success: value.success }
}

pub fn (value &TerminalTaskState) clone() TerminalTaskState {
	return clone_terminal_task_state(value)
}

pub fn clone_hovered_word(value &HoveredWord) HoveredWord {
	return HoveredWord{ text: value.text.clone(), range: value.range, id: value.id }
}

pub fn (value &HoveredWord) clone() HoveredWord { return clone_hovered_word(value) }

pub fn clone_navigation_target(value &NavigationTarget) NavigationTarget {
	return NavigationTarget{ kind: value.kind, text: value.text.clone(), working_directory: value.working_directory.clone() }
}

pub fn (value &NavigationTarget) clone() NavigationTarget { return clone_navigation_target(value) }

pub fn clone_hover_target(value &HoverTarget) HoverTarget {
	return HoverTarget{ tooltip: value.tooltip.clone(), word: clone_hovered_word(&value.word) }
}

pub fn (value &HoverTarget) clone() HoverTarget { return clone_hover_target(value) }

pub fn clone_ui_binding(value &UiBinding) UiBinding {
	return UiBinding{ event: value.event, action: value.action, views: value.views.clone(), task_id: value.task_id.clone() }
}

pub fn (value &UiBinding) clone() UiBinding { return clone_ui_binding(value) }

pub fn clone_element(value &Element) Element {
	return Element{ kind: value.kind, id: value.id.clone(), text: value.text.clone(), icon: value.icon.clone(), style: clone_style(&value.style), children: value.children.clone(), bindings: value.bindings.clone(), focus: value.focus.clone(), terminal: value.terminal.clone(), views: value.views.clone(), weak_workspace: value.weak_workspace.clone(), editors: value.editors.clone(), menus: value.menus.clone(), blocks: value.blocks.clone(), scroll_handle: value.scroll_handle.clone(), content_mode: value.content_mode, terminal_mode: value.terminal_mode, focused: value.focused, show_cursor: value.show_cursor, key_context: clone_key_context(&value.key_context), tooltip_title: value.tooltip_title.clone(), tooltip_action: value.tooltip_action }
}

pub fn (value &Element) clone() Element { return clone_element(value) }

fn clone_key_context(value &KeyContext) KeyContext {
	return KeyContext{ defaults: value.defaults, tags: value.tags.clone(), values: value.values.clone() }
}

fn clone_style(value &Style) Style {
	return Style{ full_size: value.full_size, relative: value.relative, absolute: value.absolute, top_zero: value.top_zero, left_zero: value.left_zero, full_width: value.full_width, grow: value.grow, background: value.background.clone(), corner_radii: value.corner_radii, top_padding: value.top_padding, gap: value.gap, color: value.color, alpha: value.alpha, single_line: value.single_line, small_label: value.small_label, icon_small: value.icon_small, button_compact: value.button_compact, button_square: value.button_square, group: value.group.clone(), visible_on_hover: value.visible_on_hover.clone(), hide_and_zero_width_on_hover: value.hide_and_zero_width_on_hover, scrollable: value.scrollable, vertical_scrollbar: value.vertical_scrollbar, stable_track: value.stable_track, scrollbar_visibility: value.scrollbar_visibility, position: value.position, anchor_top_left: value.anchor_top_left, priority: value.priority }
}
