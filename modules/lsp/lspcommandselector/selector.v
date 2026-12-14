// SPDX-License-Identifier: GPL-3.0-or-later
// Full production translation of Zed lsp_command_selector.rs.
module lspcommandselector

import sync.arc
import json2

pub fn init(mut host Host) { host.observe_workspaces(WorkspaceObserver{}) }

pub fn (observer WorkspaceObserver) workspace_created(workspace &arc.Arc[NativeHandle], mut host Host) {
	register(workspace, mut host)
}

pub fn register(workspace &arc.Arc[NativeHandle], mut host Host) {
	host.register_command_renderer(workspace.get().id, CommandActionRenderer{})
}

pub fn (renderer CommandActionRenderer) render(workspace &arc.Arc[NativeHandle], mut host Host) bool {
	buffer := active_buffer(workspace, mut host) or { return false }
	project := host.workspace_project(workspace.get().id)
	mut available := available_commands(&buffer, &project, mut host)
	available.next(mut host) or { return false }
	host.install_toggle_action(workspace.get().id, WorkspaceToggle{})
	return true
}

pub fn (action WorkspaceToggle) invoke(workspace &arc.Arc[NativeHandle], mut host Host) {
	toggle(workspace, mut host)
}

pub struct ModalRequest implements Drop {
pub:
	store    arc.Arc[NativeHandle]
	commands []AvailableCommand
}

@[markused]
fn (mut request ModalRequest) drop() {
	request.store.drop()
	unsafe { request.commands.free() }
}

pub fn toggle(workspace &arc.Arc[NativeHandle], mut host Host) {
	buffer := active_buffer(workspace, mut host) or { return }
	project := host.workspace_project(workspace.get().id)
	mut available := available_commands(&buffer, &project, mut host)
	mut commands := []AvailableCommand{}
	for {
		command := available.next(mut host) or { break }
		commands << command
	}
	ordered := ordered_command_set(&commands)
	store := host.project_lsp_store(project.get().id)
	host.toggle_modal(workspace.get().id, ModalRequest{ store: store, commands: ordered })
}

pub struct Selector implements Drop {
pub:
	picker arc.Arc[NativeHandle]
}

@[markused]
fn (mut selector Selector) drop() { selector.picker.drop() }

// The native modal constructor supplies its actual selector entity as cx.entity().
// new_picker consumes the delegate and must retain it for the picker's lifetime.
pub fn new(selector &arc.Arc[NativeHandle], store arc.Arc[NativeHandle], commands []AvailableCommand, mut host Host) Selector {
	placeholder := 'JSON arguments (42, {"key": "value"}, …) or plain text for one string'
	editor := host.new_arguments_editor(&placeholder)
	delegate := new_delegate(selector.downgrade(), store, editor, commands)
	return Selector{ picker: host.new_picker(delegate) }
}

pub fn (selector &Selector) toggle_arguments_focus(mut host Host) {
	arguments := host.picker_arguments_editor(selector.picker.get().id)
	arguments_focus := host.focus_handle(arguments.get().id)
	if host.contains_focused(arguments_focus.get().id) {
		picker_focus := host.focus_handle(selector.picker.get().id)
		host.focus(picker_focus.get().id)
	} else {
		host.focus(arguments_focus.get().id)
	}
}

pub fn (selector &Selector) render() SelectorRender {
	return SelectorRender{ picker: selector.picker.clone() }
}

pub fn (selector &Selector) focus_handle(mut host Host) arc.Arc[NativeHandle] {
	return host.focus_handle(selector.picker.get().id)
}

pub struct Delegate implements Drop {
pub:
	selector         arc.Weak[NativeHandle]
	store            arc.Arc[NativeHandle]
	arguments_editor arc.Arc[NativeHandle]
	commands         arc.Arc[CommandList]
	candidates       arc.Arc[CandidateList]
pub mut:
	matches  []StringMatch
	selected int
mut:
	execution       ExecutionKind
	execution_error string
	running         []arc.Arc[NativeHandle]
	dropped         bool
}

pub fn new_delegate(selector arc.Weak[NativeHandle], store arc.Arc[NativeHandle], arguments_editor arc.Arc[NativeHandle], commands []AvailableCommand) Delegate {
	ordered := ordered_command_set(&commands)
	mut candidates := []Candidate{cap: ordered.len}
	for index in 0 .. ordered.len {
		candidates << Candidate{ id: index, text: ordered[index].command.clone() }
	}
	return Delegate{
		selector:         selector
		store:            store
		arguments_editor: arguments_editor
		commands:         arc.new(CommandList{ values: ordered })
		candidates:       arc.new(CandidateList{ values: candidates })
	}
}

@[markused]
fn (mut delegate Delegate) drop() {
	if delegate.dropped { return }
	delegate.dropped = true
	release_handles(mut delegate.running)
	delegate.selector.drop()
	delegate.store.drop()
	delegate.arguments_editor.drop()
	delegate.commands.drop()
	delegate.candidates.drop()
	unsafe {
		delegate.matches.free()
		delegate.running.free()
		delegate.execution_error.free()
	}
}

pub fn (delegate &Delegate) is_executing() bool { return delegate.execution == .running }

pub fn (delegate &Delegate) parse_arguments(mut host Host) []json2.Any {
	text := host.editor_text(delegate.arguments_editor.get().id)
	trimmed := trim_rust_space(&text)
	if trimmed.len == 0 { return []json2.Any{} }
	return host.deserialize_json_stream(&trimmed) or { [json2.Any(trimmed.clone())] }
}

pub fn name() string { return 'lsp command selector' }

pub fn (delegate &Delegate) placeholder_text() string {
	return 'Select a language server command…'.to_owned()
}

pub fn (delegate &Delegate) match_count() int { return delegate.matches.len }

pub fn (delegate &Delegate) can_select(index int) bool {
	return !delegate.is_executing() && index >= 0 && index < delegate.matches.len
}

pub fn (delegate &Delegate) has_another_open_menu(mut host Host) bool {
	focus := host.focus_handle(delegate.arguments_editor.get().id)
	return host.contains_focused(focus.get().id)
}

pub fn (mut delegate Delegate) confirm(picker &arc.Arc[NativeHandle], mut host Host) {
	if delegate.is_executing() { return }
	if delegate.selected < 0 || delegate.selected >= delegate.matches.len { return }
	index := delegate.matches[delegate.selected].candidate_id
	if index < 0 || index >= delegate.commands.get().values.len { return }
	command := delegate.commands.get().values[index].clone()
	arguments := delegate.parse_arguments(mut host)
	mut pending := host.execute_command(delegate.store.clone(), command.server_id, command.command.clone(), arguments)
	defer { pending.drop() }
	host.set_editor_read_only(delegate.arguments_editor.get().id, true)
	work := ExecutionTask{ picker: picker.downgrade(), command: command.command.clone(), sources: [pending.take_source()] }
	cancellation := pending.take_cancellation()
	host.spawn_execution(work)
	release_handles(mut delegate.running)
	delegate.running << cancellation
	delegate.execution = .running
	delegate.execution_error = ''.to_owned()
	host.notify_picker(picker.get().id)
}

pub fn (delegate &Delegate) dismissed(mut host Host) {
	if mut selector := delegate.selector.upgrade() {
		host.emit_dismiss(selector.get().id)
		selector.drop()
	}
}

pub fn (delegate &Delegate) selected_index() int { return delegate.selected }

pub fn (mut delegate Delegate) set_selected_index(index int) { delegate.selected = index }

pub fn (delegate &Delegate) render_match(index int, selected bool) ?MatchRow {
	if index < 0 || index >= delegate.matches.len { return none }
	matched := &delegate.matches[index]
	if matched.candidate_id < 0 || matched.candidate_id >= delegate.commands.get().values.len {
		return none
	}
	command := &delegate.commands.get().values[matched.candidate_id]
	return MatchRow{ id: index, selected: selected, disabled: delegate.is_executing(), text: matched.text.clone(), positions: matched.positions.clone(), server_label: command.server_name.clone() }
}

pub fn (delegate &Delegate) render_footer(mut host Host) Footer {
	focus := host.focus_handle(delegate.arguments_editor.get().id)
	status := match delegate.execution {
		.idle { ?string(none) }
		.running { ?string('Executing command…'.to_owned()) }
		.failed { ?string(delegate.execution_error.clone()) }
	}
	return Footer{ keybinding: host.arguments_keybinding(focus.get().id), arguments_editor: delegate.arguments_editor.clone(), status: status, status_error: delegate.execution == .failed, status_muted: delegate.execution == .running }
}

pub fn active_buffer(workspace &arc.Arc[NativeHandle], mut host Host) ?arc.Arc[NativeHandle] {
	editor := host.active_editor(workspace.get().id) or { return none }
	if buffer := host.editor_singleton(editor.get().id) { return buffer }
	return host.editor_active_buffer(editor.get().id)
}

pub struct CommandIterator implements Drop {
	store      arc.Arc[NativeHandle]
	adapters   []string
	worktree   ?u64
	opened     []u64
	has_opened bool
	statuses   []ServerStatus
mut:
	status_index  int
	commands      []string
	command_index int
	server_id     u64
	server_name   string
	dropped       bool
}

pub fn available_commands(buffer &arc.Arc[NativeHandle], project &arc.Arc[NativeHandle], mut host Host) CommandIterator {
	store := host.project_lsp_store(project.get().id)
	adapters := if language := host.buffer_language(buffer.get().id) {
		host.language_adapters(project.get().id, &language)
	} else {
		[]string{}
	}
	worktree := if tree := host.buffer_worktree(buffer.get().id) {
		if tree.visible { ?u64(tree.id) } else { ?u64(none) }
	} else {
		?u64(none)
	}
	opened_source := host.opened_server_ids(store.get().id, buffer.get().id)
	has_opened := opened_source != none
	opened := if servers := opened_source { servers.clone() } else { []u64{} }
	statuses := host.language_server_statuses(project.get().id)
	return CommandIterator{ store: store, adapters: adapters, worktree: worktree, opened: opened, has_opened: has_opened, statuses: statuses }
}

pub fn (mut available CommandIterator) next(mut host Host) ?AvailableCommand {
	for {
		if available.command_index < available.commands.len {
			index := available.command_index
			available.command_index++
			return AvailableCommand{ server_name: available.server_name.clone(), server_id: available.server_id, command: available.commands[index].clone() }
		}
		if available.status_index >= available.statuses.len { return none }
		index := available.status_index
		available.status_index++
		status := &available.statuses[index]
		if status.name !in available.adapters { continue }
		if available.has_opened {
			if status.id !in available.opened { continue }
		} else if buffer_tree := available.worktree {
			if server_tree := status.worktree {
				if buffer_tree != server_tree { continue }
			}
		}
		commands := host.execute_command_provider(available.store.get().id, status.id) or { continue }
		available.commands = commands
		available.command_index = 0
		available.server_id = status.id
		available.server_name = status.name.clone()
	}
	return none
}

@[markused]
fn (mut available CommandIterator) drop() {
	if available.dropped { return }
	available.dropped = true
	available.store.drop()
	unsafe {
		available.adapters.free()
		available.statuses.free()
		available.commands.free()
		available.server_name.free()
		available.opened.free()
	}
}

fn compare_commands(left &AvailableCommand, right &AvailableCommand) int {
	if left.server_name < right.server_name { return -1 }
	if left.server_name > right.server_name { return 1 }
	if left.server_id < right.server_id { return -1 }
	if left.server_id > right.server_id { return 1 }
	return if left.command < right.command {
		-1
	} else if left.command > right.command {
		1
	} else {
		0
	}
}

fn ordered_command_set(commands &[]AvailableCommand) []AvailableCommand {
	mut ordered := commands.clone()
	ordered.sort_with_compare(compare_commands)
	mut unique := []AvailableCommand{}
	for index in 0 .. ordered.len {
		if index > 0 && adjacent_commands_equal(&ordered, index) { continue }
		unique << ordered[index].clone()
	}
	return unique
}

fn adjacent_commands_equal(commands &[]AvailableCommand, index int) bool {
	return commands[index - 1].server_name == commands[index].server_name && commands[index - 1].server_id == commands[index].server_id && commands[index - 1].command == commands[index].command
}

fn is_rust_whitespace(ch rune) bool {
	return ch in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680, 0x2000, 0x2001,
		0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a, 0x2028, 0x2029,
		0x202f, 0x205f, 0x3000]
}

fn trim_rust_space(text &string) string {
	chars := text.runes()
	mut start := 0
	mut end := chars.len
	for start < end && is_rust_whitespace(chars[start]) { start++ }
	for end > start && is_rust_whitespace(chars[end - 1]) { end-- }
	return chars[start..end].string()
}
