// SPDX-License-Identifier: GPL-3.0-or-later
module debugattachmodal

import sync.arc

pub fn new_attach_modal(intent ModalIntent, workspace WeakWorkspace, project &Project, modal bool, mut backend ProcessBackend, mut platform Platform) !AttachModal {
	processes := get_processes_for_project(project, mut backend)!
	result := with_processes(workspace, arc.new([]Candidate{}), modal, intent, mut platform)!
	platform.schedule_load(LoadProcessesTask{target: result.picker, processes: processes})!
	return result
}

pub fn with_processes(workspace WeakWorkspace, processes arc.Arc[[]Candidate], modal bool, intent ModalIntent, mut platform Platform) !AttachModal {
	binding := platform.create_uniform_picker(!modal)!
	picker := binding.picker
	focus := binding.focus
	return AttachModal{binding: binding,
		delegate: new_delegate(workspace, intent, processes), picker: picker,
		focus: focus, embedded: !modal}
}

pub fn (modal &AttachModal) is_live(target WeakPicker) bool {
	return modal.alive && modal.picker.id == target.id && modal.picker.generation == target.generation
}

pub fn (mut modal AttachModal) invalidate() { modal.alive = false }
pub fn (modal &AttachModal) focus_handle() FocusHandle { return modal.focus }
pub fn (mut modal AttachModal) picker_dismissed() { modal.dismiss_count++ }

pub struct ModalView {
pub:
	kind string = 'v_flex'
	key_context string = 'AttachModal'
	focus FocusHandle
	picker WeakPicker
	picker_lease NativeHandle
}

pub fn (mut modal AttachModal) render() ModalView {
	return ModalView{focus: modal.focus_handle(), picker: modal.picker, picker_lease: modal.binding.picker_lease.clone()}
}

pub interface Renderer {
	render_modal(ModalView) !
	render_match(MatchView) !
}
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render_modal(_ ModalView) ! { return error('GPUI AttachModal renderer is not connected') }
pub fn (_ MissingRenderer) render_match(_ MatchView) ! { return error('GPUI process ListItem renderer is not connected') }

fn (delegate &Delegate) selected_pid() ?u32 {
	if delegate.selection < 0 || delegate.selection >= delegate.matches.len { return none }
	index := delegate.matches[delegate.selection].candidate_id
	candidates := delegate.candidates.get()
	if index < 0 || index >= candidates.len { return none }
	return (*candidates)[index].pid
}

pub fn (mut delegate Delegate) confirm(_ bool, target WeakPicker, mut platform Platform) ! {
	pid := delegate.selected_pid()
	if delegate.intent.kind == .resolve_process_id {
		platform.emit_dismiss(target)!
		if delegate.intent.senders.len > 0 {
			mut result := ?i32(none)
			if value := pid { result = i32(value) }
			platform.send_process_id(delegate.intent.senders.pop(), result) or {}
		}
		return
	}
	selected := pid or { platform.emit_dismiss(target)!; return }
	if delegate.intent.definition.request == .launch {
		message := 'Debugger attach modal used on launch debug config'
		platform.debug_panic(&message)
		return
	}
	delegate.intent.definition.process_id = selected
	panel_option := platform.debug_panel(delegate.workspace) or { return }
	if panel_option.handles.len == 0 { return }
	adapter_option := platform.adapter(&delegate.intent.definition.adapter) or { return }
	if adapter_option.handles.len == 0 { return }
	platform.schedule_attach(AttachTask{target: target, panel: panel_option.handles[0].clone(), adapter: adapter_option.handles[0].clone(),
		definition: delegate.intent.definition.clone()})!
}

pub fn (mut delegate Delegate) dismissed(target WeakPicker, mut platform Platform) ! {
	delegate.selection = 0
	if delegate.intent.kind == .resolve_process_id && delegate.intent.senders.len > 0 {
		platform.send_process_id(delegate.intent.senders.pop(), none) or {}
	}
	platform.emit_dismiss(target)!
}

pub struct MatchView {
pub:
	id string
	inset bool = true
	spacing string = 'sparse'
	selected bool
	column_kind string = 'v_flex'
	column_alignment string = 'items_start'
	label string
	command_id string
	tooltip string
	command_label string
	command_size string = 'small'
	command_color string = 'muted'
}

pub fn (delegate &Delegate) render_match(index int, selected bool) ?MatchView {
	if index < 0 || index >= delegate.matches.len { return none }
	hit := &delegate.matches[index]
	candidates := delegate.candidates.get()
	if hit.candidate_id < 0 || hit.candidate_id >= candidates.len { return none }
	candidate := &(*candidates)[hit.candidate_id]
	mut trailing := []string{}
	for i, argument in candidate.command { if i > 0 { trailing << argument.clone() } }
	return MatchView{id: 'process-entry-${index}', selected: selected,
		label: '${*candidate.name.get()} ${candidate.pid}', command_id: 'process-entry-${index}-command',
		tooltip: candidate.command.clone().join(' '), command_label: '${*candidate.name.get()} ${trailing.join(' ')}'}
}
