// SPDX-License-Identifier: GPL-3.0-or-later
module memoryview

import encoding.hex
import encoding.utf8
import sync.arc

pub enum OperationKind {
	access_size
	memory_reference
	data_breakpoint
}

pub struct MemoryOperation implements Owned {
	kind     OperationKind
	target   WeakHandle
	session  WeakHandle
	address  u64
	frame    ?u64
	contexts []arc.Arc[DataBreakpointContext]
	tasks    []Lease
mut:
	completed bool
}

pub struct MemoryContinuation implements Owned {
pub:
	kind      OperationKind
	target    WeakHandle
	address   u64
	size      u64
	frame     ?u64
	reference ?MemoryReference
}

pub struct OperationPoll implements Owned {
pub:
	ready         bool
	continuations []MemoryContinuation
}

pub fn (weak &WeakHandle) matches(id u64) bool {
	mut live := weak.upgrade() or { return false }
	defer { live.drop() }
	return live.id() == id
}

pub fn (mut op MemoryOperation) poll(mut runtime Runtime) OperationPoll {
	if op.completed { return OperationPoll{ ready: true } }
	match op.kind {
		.access_size {
			result := if op.tasks.len > 0 {
				runtime.poll_access_size(&op.tasks[0])
			} else {
				AccessResult{ ready: true }
			}
			if !result.ready {
				runtime.register_wait(&op.tasks[0])
				return OperationPoll{}
			}
			op.completed = true
			return OperationPoll{ ready: true, continuations: [MemoryContinuation{ kind: .access_size, target: op.target.clone(), address: op.address, size: result.size or { 1 } }] }
		}
		.memory_reference {
			result := runtime.poll_memory_reference(&op.tasks[0])
			if !result.ready {
				runtime.register_wait(&op.tasks[0])
				return OperationPoll{}
			}
			op.completed = true
			if reference := result.reference {
				return OperationPoll{ ready: true, continuations: [MemoryContinuation{ kind: .memory_reference, target: op.target.clone(), frame: op.frame, reference: reference.clone() }] }
			}
			return OperationPoll{ ready: true }
		}
		.data_breakpoint {
			result := runtime.poll_data_breakpoint(&op.tasks[0])
			if !result.ready {
				runtime.register_wait(&op.tasks[0])
				return OperationPoll{}
			}
			op.completed = true
			if data_id := result.data_id {
				mut session := op.session.upgrade() or { return OperationPoll{ ready: true } }
				defer { session.drop() }
				runtime.create_data_breakpoint(&session, op.contexts[0].clone(), data_id.clone(), Breakpoint{ data_id: data_id.clone() })
			}
			return OperationPoll{ ready: true }
		}
	}
}

pub fn (continuation &MemoryContinuation) apply(mut view MemoryView, mut runtime Runtime) {
	if !continuation.target.matches(view.identity.id()) { return }
	match continuation.kind {
		.access_size {
			view.set_selection(SelectedMemoryRange{ kind: .drag_complete, value: Drag{ start_address: continuation.address, end_address: continuation.address + continuation.size - 1 } })
			view.jump_to_address(continuation.address, mut runtime)
		}
		.memory_reference {
			reference := continuation.reference or { return }
			mut sizeof_expr := ?string(none)
			if typ := reference.typ {
				mut valid := true
				for character in typ.runes() {
					if !(utf8.is_space(character) || runtime.unicode_is_alphabetic(character) || character == `*`) {
						valid = false
						break
					}
				}
				if valid { sizeof_expr = typ.clone() }
			}
			view.go_to_memory_reference(&reference.reference, sizeof_expr, continuation.frame, mut runtime)
		}
		.data_breakpoint {}
	}
}

pub fn (mut view MemoryView) go_to_memory_reference(reference &string, evaluate_name ?string, frame ?u64, mut runtime Runtime) {
	address := runtime.parse_address(reference) or { return }
	mut tasks := []Lease{}
	if expression := evaluate_name {
		tasks << runtime.access_size(&view.session, frame, expression.clone())
	}
	runtime.defer_operation(MemoryOperation{ kind: .access_size, target: view.identity.downgrade(), session: view.session.downgrade(), address: address, tasks: tasks })
}

pub fn (mut view MemoryView) toggle_data_breakpoint(mut runtime Runtime) {
	selection := view.selection() or { return }
	if selection.kind != .drag_complete { return }
	range := selection.value.memory_range()
	context := arc.new(DataBreakpointContext{ address: range.start.str(), bytes: range.end - range.start })
	task := runtime.data_breakpoint_info(&view.session, context.clone())
	runtime.defer_operation(MemoryOperation{ kind: .data_breakpoint, target: view.identity.downgrade(), session: view.session.downgrade(), contexts: [context], tasks: [task] })
}

pub fn (mut view MemoryView) confirm(mut runtime Runtime) {
	if selection := view.selection() {
		if selection.kind == .drag_complete {
			if !view.is_writing_memory {
				if !runtime.capabilities(&view.session).write_memory {
					adapter := runtime.adapter_name(&view.session)
					if mut workspace := view.workspace.upgrade() {
						defer { workspace.drop() }
						runtime.show_toast(&workspace, Toast{ text: 'Debug Adapter `${adapter}` does not support writing to memory', icon: 'XCircle', icon_color: 'Error', small_icon: true, dismiss_after_ms: 2000 })
					}
					return
				}
				view.change_query_bar_mode(true, mut runtime)
			} else if runtime.editor_snapshot(&view.query_editor).focused {
				text := runtime.editor_snapshot(&view.query_editor).text
				mut all_hex := true
				for b in text.bytes() {
					if !((b >= `0` && b <= `9`) || (b >= `a` && b <= `f`) || (b >= `A` && b <= `F`)) {
						all_hex = false
						break
					}
				}
				encoded := if all_hex { text.clone() } else { hex.encode(text.bytes()) }
				if encoded.len % 2 == 0 {
					if decoded := hex.decode(encoded) {
						range := selection.value.memory_range()
						runtime.write_memory(&view.session, range.start, &decoded)
					}
				}
				view.change_query_bar_mode(false, mut runtime)
			}
			runtime.notify()
			return
		}
	}
	if !runtime.editor_snapshot(&view.query_editor).focused { return }
	view.jump_to_query_bar_address(mut runtime)
}

pub fn (mut view MemoryView) jump_to_query_bar_address(mut runtime Runtime) {
	text := runtime.editor_snapshot(&view.query_editor).text
	address := runtime.parse_address(&text) or {
		view.jump_to_expression(text.clone(), mut runtime)
		return
	}
	view.jump_to_address(address, mut runtime)
}

pub fn (mut view MemoryView) jump_to_expression(expression string, mut runtime Runtime) {
	mut stack := view.stack_frame_list.upgrade() or { return }
	defer { stack.drop() }
	frame := runtime.selected_stack_frame(&stack)
	formatted := '?' + '$' + '{' + expression + '}'
	task := runtime.memory_reference(&view.session, frame, formatted)
	runtime.defer_operation(MemoryOperation{ kind: .memory_reference, target: view.identity.downgrade(), session: view.session.downgrade(), frame: frame, tasks: [task] })
}

pub fn (mut view MemoryView) go_to_address(mut runtime Runtime) {
	selection := view.selection() or { return }
	if selection.kind != .drag_complete { return }
	memory := runtime.read_memory(&view.session, selection.value.memory_range())
	mut bytes := []u8{}
	for i in 0 .. memory.len {
		b := memory[i].byte or { return }
		bytes << b
	}
	if bytes.len > 8 { return }
	mut query := '0x' + '00'.repeat(8 - bytes.len)
	for i in 0 .. bytes.len { query += '${bytes[bytes.len - 1 - i]:02x}' }
	runtime.set_editor_text(&view.query_editor, query)
	view.jump_to_query_bar_address(mut runtime)
}

pub enum ActionKind {
	cancel
	go_to_address
	confirm
	toggle_data_breakpoint
	page_down
	page_up
	set_width
	drag_start
	drag_over
	drop
	right_down
	scroll
	drag_move
}

pub struct MenuEntry implements IClone {
pub:
	title    string
	disabled bool
	action   ActionKind
}

pub fn (mut view MemoryView) deploy_memory_context_menu(range AddressRange, position Point, mut runtime Runtime) {
	too_large := range.end - range.start > 8
	caps := runtime.capabilities(&view.session)
	supports_breakpoints := caps.data_breakpoints && caps.data_breakpoint_bytes
	mut unreadable := false
	if !too_large || supports_breakpoints {
		memory := runtime.read_memory(&view.session, range)
		for i in 0 .. memory.len {
			if memory[i].byte == none {
				unreadable = true
				break
			}
		}
	}
	mut entries := [MenuEntry{ title: 'Go To Selected Address', disabled: too_large || unreadable, action: .go_to_address }]
	if supports_breakpoints {
		entries << MenuEntry{ title: 'Set Data Breakpoint', disabled: unreadable, action: .toggle_data_breakpoint }
	}
	menu := runtime.create_context_menu(entries, &view.focus)
	runtime.focus_menu(&menu)
	weak := view.identity.downgrade()
	subscription := runtime.subscribe_menu_dismiss(&menu, &weak)
	for view.open_context_menu.len > 0 {
		mut old := view.open_context_menu.pop()
		old.drop()
	}
	view.open_context_menu << OpenMenu{ menu: menu, position: position, subscription: subscription }
}

pub fn (mut menu OpenMenu) drop() {
	menu.menu.drop()
	menu.subscription.drop()
}

pub fn (mut view MemoryView) dismiss_context_menu(mut runtime Runtime) {
	if view.open_context_menu.len > 0 && runtime.menu_contains_focus(&view.open_context_menu[0].menu) {
		runtime.focus_view(&view.focus)
	}
	for view.open_context_menu.len > 0 {
		mut old := view.open_context_menu.pop()
		old.drop()
	}
	runtime.notify()
}
