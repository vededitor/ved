module debuggervariablelist

import encoding.utf8
import sync.arc

pub enum WorkKind {
	menu
	copy_value
	add_watcher
	toggle_data
	memory
}

pub struct Work implements Drop {
pub mut:
	kind         WorkKind
	operation    []Operation
	target       []arc.Weak[Native]
	focus        []arc.Arc[Native]
	session      []arc.Weak[Native]
	context      []arc.Arc[DataContext]
	entry        []ListEntry
	access       []Access
	fallback     string
	capabilities Capabilities
	position     Point
	done         bool
}

@[markused]
pub fn (mut work Work) drop() {
	work.operation = []
	work.target = []
	work.focus = []
	work.session = []
	work.context = []
	work.entry = []
	work.access = []
	work.fallback = ''
	work.done = true
}

pub enum UpdateKind {
	menu
	refresh
}

pub struct UiUpdate implements Drop {
pub mut:
	kind     UpdateKind
	target   []arc.Weak[Native]
	menu     []arc.Arc[Native]
	items    []MenuItem
	position Point
}

@[markused]
pub fn (mut update UiUpdate) drop() {
	update.target = []
	update.menu = []
	update.items = []
}

pub fn (mut update UiUpdate) apply(mut list VariableList, mut host Host, mut cx UiContext) ! {
	if update.target.len == 0 { return }
	mut owner := update.target[0].upgrade() or { return }
	defer { owner.drop() }
	if owner.get().id != list.identity.get().id { return }
	match update.kind {
		.refresh { list.build_entries(mut host, mut cx) }
		.menu {
			if update.menu.len == 0 { return }
			host.invoke(Request{ call: .focus, entity: update.menu[0].get().id })!
			cx.focused = update.menu[0].get().id
			subscription := allocate(Request{ call: .subscribe_menu, entity: update.menu[0].get().id, weak: [list.identity.downgrade()] }, mut host)!
			list.open_context_menu = [OpenMenu{ menu: update.menu.pop(), position: update.position, subscription: subscription, items: update.items.clone() }]
		}
	}
}

pub fn menu_items(entry &ListEntry, caps Capabilities, information &[]DataInfo) []MenuItem {
	mut items := []MenuItem{}
	if entry.entry.kind == .variable {
		items << MenuItem{ label: 'Copy Name', action: .copy_name }
		items << MenuItem{ label: 'Copy Value', action: .copy_value }
		if caps.set_variable { items << MenuItem{ label: 'Edit Value', action: .edit } }
		if caps.read_memory { items << MenuItem{ label: 'Go To Memory', action: .go_memory } }
		items << MenuItem{ label: 'Watch Variable', action: .add_watch }
		if information.len > 0 {
			items << MenuItem{ separator: true }
			if (*information)[0].has_access_types {
				for access in (*information)[0].access_types {
					label := match access {
						.read { 'Read' }
						.write { 'Write' }
						.read_write { 'Read/Write' }
					}
					items << MenuItem{ label: 'Toggle ${label} Data Breakpoint', action: .toggle_data, access: [access] }
				}
			} else {
				items << MenuItem{ label: 'Toggle Data Breakpoint', action: .toggle_data }
			}
		}
	} else if entry.entry.kind == .watcher {
		items << MenuItem{ label: 'Copy Name', action: .copy_name }
		items << MenuItem{ label: 'Copy Value', action: .copy_value }
		if caps.set_variable { items << MenuItem{ label: 'Edit Value', action: .edit } }
		items << MenuItem{ label: 'Remove Watch', action: .remove_watch }
	}
	return items.clone()
}

pub fn (mut work Work) poll(mut host Host, mut cx UiContext) !bool {
	if work.done { return true }
	mut response := Poll{}
	mut failure := ''
	if work.operation.len > 0 {
		response = host.poll(&work.operation[0]) or {
			failure = err.msg()
			Poll{}
		}
		if response.pending { return false }
		work.operation[0].completed = true
		work.operation = []
	}
	match work.kind {
		.copy_value {
			text := if failure.len == 0 && response.has_text {
				response.text.clone()
			} else {
				work.fallback.clone()
			}
			host.invoke(Request{ call: .write_clipboard, text: text })!
		}
		.menu {
			items := menu_items(&work.entry[0], work.capabilities, &response.data_info)
			menu := allocate(Request{ call: .new_menu, menu: items.clone(), retained: work.focus.clone() }, mut host)!
			cx.updates << UiUpdate{ kind: .menu, target: work.target.clone(), menu: [menu], position: work.position, items: items }
		}
		.add_watcher {
			if failure.len > 0 {
				cx.logs << failure.clone()
			} else {
				cx.updates << UiUpdate{ kind: .refresh, target: work.target.clone() }
			}
		}
		.toggle_data {
			if response.data_info.len > 0 && response.data_info[0].has_data_id && work.session.len > 0 {
				if mut session := work.session[0].upgrade() {
					defer { session.drop() }
					info := &response.data_info[0]
					// Because user's can manually add this action to the keymap
					// we check if access type is supported
					access := if info.has_access_types && work.access.len > 0 && work.access[0] in info.access_types {
						work.access.clone()
					} else {
						[]Access{}
					}
					host.invoke(Request{ call: .create_data_breakpoint, entity: session.get().id, text: info.data_id.clone(), context: work.context.clone(), access: access })!
					cx.notifications++
				}
			}
		}
		.memory {
			if work.target.len > 0 {
				if mut running := work.target[0].upgrade() {
					defer { running.drop() }
					host.invoke(Request{ call: .activate_memory, entity: running.get().id })!
				}
			}
		}
	}
	work.drop()
	return true
}

pub fn poll_detached(mut host Host, mut cx UiContext) ! {
	mut pending := []Work{}
	cx.detached.reverse_in_place()
	for cx.detached.len > 0 {
		mut work := cx.detached.pop()
		if !work.poll(mut host, mut cx)! { pending << work }
	}
	cx.detached = pending
}

pub fn (mut list VariableList) apply_updates(mut host Host, mut cx UiContext) ! {
	mut retained := []UiUpdate{}
	cx.updates.reverse_in_place()
	for cx.updates.len > 0 {
		mut update := cx.updates.pop()
		if update.target.len == 0 { continue }
		mut owner := update.target[0].upgrade() or { continue }
		matches := owner.get().id == list.identity.get().id
		owner.drop()
		if matches { update.apply(mut list, mut host, mut cx)! } else { retained << update }
	}
	cx.updates = retained
}

pub fn (mut list VariableList) deploy_list_entry_context_menu(entry ListEntry, position Point, mut host Host, mut cx UiContext) ! {
	caps := host.capabilities(&list.session)
	mut operations := []Operation{}
	if entry.entry.kind == .variable && caps.data_breakpoints {
		if state := list.entry_states[entry.path.key()] {
			context := arc.new(DataContext{ variables_reference: state.parent_reference, name: entry.entry.variable.name.clone() })
			operations << host.start(&list.session, Request{ call: .data_info, context: [context] })!
		}
	}
	cx.detached << Work{ kind: .menu, operation: operations, target: [list.identity.downgrade()], focus: [list.focus.clone()], entry: [entry], capabilities: caps, position: position }
}

pub fn (mut list VariableList) dismiss_context_menu(mut host Host, mut cx UiContext) ! {
	if list.open_context_menu.len > 0 && cx.menu_contains_focus {
		host.invoke(Request{ call: .focus, entity: list.focus.get().id })!
		cx.focused = list.focus.get().id
	}
	list.open_context_menu = []
	cx.notifications++
}

pub fn (mut list VariableList) toggle_data_breakpoint(access []Access, mut host Host, mut cx UiContext) ! {
	index := list.selected_index() or { return }
	entry := &list.entries[index]
	if entry.entry.kind != .variable { return }
	state := list.entry_states[entry.path.key()] or { return }
	context := arc.new(DataContext{ variables_reference: state.parent_reference, name: entry.entry.variable.name.clone() })
	operation := host.start(&list.session, Request{ call: .data_info, context: [context.clone()] })!
	cx.detached << Work{ kind: .toggle_data, operation: [operation], session: [list.session.downgrade()], context: [context], access: access }
}

pub fn (mut list VariableList) copy_variable_value(mut host Host, mut cx UiContext) ! {
	index := list.selected_index() or { return }
	entry := &list.entries[index]
	match entry.entry.kind {
		.watcher {
			host.invoke(Request{ call: .write_clipboard, text: entry.entry.watcher.value.clone() })!
		}
		.scope {}
		.variable {
			variable := &entry.entry.variable
			expression := if variable.has_evaluate_name {
				variable.evaluate_name.clone()
			} else {
				variable.name.clone()
			}
			operation := host.start(&list.session, Request{ call: .evaluate, text: expression, frame: list.selected_stack_frame_id })!
			cx.detached << Work{ kind: .copy_value, operation: [operation], fallback: variable.value.clone() }
		}
	}
}

pub fn (mut list VariableList) add_watcher(mut host Host, mut cx UiContext) ! {
	index := list.selected_index() or { return }
	entry := &list.entries[index]
	if entry.entry.kind != .variable { return }
	frame := list.selected_stack_frame_id or { return }
	variable := &entry.entry.variable
	expression := if variable.has_evaluate_name {
		variable.evaluate_name.clone()
	} else {
		variable.name.clone()
	}
	operation := host.start(&list.session, Request{ call: .add_watcher, text: expression, frame: frame })!
	cx.detached << Work{ kind: .add_watcher, operation: [operation], target: [list.identity.downgrade()] }
}

pub fn (mut list VariableList) jump_to_variable_memory(mut host Host, mut cx UiContext) ! {
	index := list.selected_index() or { return }
	entry := &list.entries[index]
	if entry.entry.kind != .variable || !entry.entry.variable.has_memory_reference { return }
	variable := &entry.entry.variable
	mut use_type := variable.has_type_hint
	if use_type {
		for character in variable.type_hint.runes() {
			if character != `*` && !utf8.is_space(character) && !host.is_alphabetic(character) {
				use_type = false
				break
			}
		}
	}
	expression := if use_type {
		variable.type_hint.clone()
	} else if variable.has_evaluate_name {
		variable.evaluate_name.trim_string_left('/nat ')
	} else {
		''.to_owned()
	}
	host.invoke(Request{
		call:   .go_to_memory
		entity: list.memory_view.get().id
		text:   variable.memory_reference.clone()
		other:  expression
		flag:   use_type || variable.has_evaluate_name
		frame:  list.selected_stack_frame_id
	})!
	cx.detached << Work{ kind: .memory, target: [list.weak_running.clone()] }
}
