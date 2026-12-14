// SPDX-License-Identifier: GPL-3.0-or-later
module notebookui

import sync.arc

pub fn init(host &Host) ! {
	flags := host.flags(host.resource.get())!
	if flags.notebook_enabled || flags.valid_local_dev_environment {
		host.emit(Command{ action: .register_project_item })!
	}
	subscription := host.observe_flag(host.resource.get(), FlagObserver{ host: host.clone() })!
	host.emit(Command{ action: .detach_task, target: subscription })!
}

pub fn (observer &FlagObserver) changed(enabled bool) ! {
	if enabled { observer.host.emit(Command{ action: .register_project_item })! }
	// There is no way to unregister a project item; disabling requires a restart.
}

pub fn new_editor(project Handle, item NotebookItem, host Host) !NotebookEditor {
	mut inputs := ConstructionInputs{ projects: [project], items: [item], hosts: [host] }
	defer { inputs.drop() }
	return construct_editor(inputs.project(), inputs.item(), inputs.host())
}

fn construct_editor(project &Handle, item &NotebookItem, host &Host) !NotebookEditor {
	mut build := Construction{}
	defer { build.drop() }
	build.handles << host.create_entity(host.resource.get(), .focus)!
	build.infos << host.project_info(host.resource.get(), project)!
	build.handles << host.schedule(host.resource.get(), item.notebook_language(host.clone()))!
	build.notebooks << item.notebook()
	for index in 0 .. build.notebooks[0].cells.len {
		data := build.notebooks[0].cells[index].clone()
		id := data.id.clone()
		loaded := host.make_cell(LoadCell{ cell: data, languages: build.infos[0].languages.clone(), language_task: build.handles[1].clone() })!
		build.order << id.clone()
		build.loaded << loaded.clone()
		build.cells[id] = loaded
	}
	build.handles << host.new_list(host.resource.get(), uint(build.order.len), 1000.0)!
	build.handles << host.create_entity(host.resource.get(), .editor)!
	build.handles << host.create_entity(host.resource.get(), .picker)!
	path := item.path()
	editor := NotebookEditor{
		inner: arc.new(EditorCore{
			gate:        new_gate()
			host:        host.clone()
			entity:      build.handles[3].clone()
			project:     project.clone()
			languages:   build.infos[0].languages.clone()
			worktree_id: path.worktree_id
			focus:       build.handles[0].clone()
			picker:      build.handles[4].clone()
			item:        item.clone()
			state:       EditorState{ language_task: build.handles[1].clone(), list: build.handles[2].clone(), order: build.order.clone(), original_order: build.order.clone(), cells: build.cells.clone() }
		})
	}
	for index in 0 .. build.loaded.len {
		loaded := build.loaded[index].clone()
		editor.subscribe_cell(&loaded) or {
			drop_owned(loaded)
			drop_owned(editor)
			return err
		}
		drop_owned(loaded)
	}
	editor.launch_kernel() or {
		drop_owned(editor)
		return err
	}
	editor.refresh_language() or {
		drop_owned(editor)
		return err
	}
	editor.refresh_kernelspecs() or {
		drop_owned(editor)
		return err
	}
	host.listen(Subscription{ target: item.entity().clone(), listener: Listener{ kind: .item_changed, view: editor.downgrade() } }) or {
		drop_owned(editor)
		return err
	}
	return editor
}

fn (editor &NotebookEditor) subscribe_cell(cell &Cell) ! {
	if cell.kind == .raw { return }
	host := editor.host()
	host.listen(Subscription{
		target:   cell.entity.clone()
		listener: Listener{
			kind:    if cell.kind == .code {
				.code_cell
			} else {
				.markdown_cell
			}
			view:    editor.downgrade()
			cell_id: cell.id.clone()
		}
	})!
	if native_editor := cell.editor_clone() {
		host.listen(Subscription{ target: native_editor, listener: Listener{ kind: .editor_focus, view: editor.downgrade(), cell_id: cell.id.clone() } })!
	}
}

pub fn (listener &Listener) invoke(target &Handle, event &CellEvent) ! {
	editor := listener.view.upgrade() or { return }
	defer { drop_owned(editor) }
	match listener.kind {
		.code_cell {
			match event.kind {
				.run { editor.execute_cell(event.cell_id.clone())! }
				.focused_in { editor.select_cell_by_id(&listener.cell_id)! }
				else {}
			}
		}
		.markdown_cell {
			if event.kind in [.finished_editing, .run] {
				// Run is handled separately by move_to_next_cell. Just reparse here.
				host := editor.host()
				host.emit(Command{ action: .reparse_markdown, target: target.clone() })!
			}
		}
		.editor_focus {
			if event.kind == .editor_focused { editor.select_cell_by_id(&listener.cell_id)! }
		}
		.item_changed { editor.refresh_language()! }
	}
}

pub fn (editor &NotebookEditor) refresh_kernelspecs() ! {
	host := editor.host()
	task := host.refresh_python_specs(host.resource.get(), editor.project(), editor.inner.get().worktree_id)!
	host.emit(Command{ action: .detach_and_log, target: task })!
}

pub fn (editor &NotebookEditor) refresh_language() ! {
	host := editor.host()
	item := editor.notebook_item()
	defer { drop_owned(item) }
	task := host.schedule(host.resource.get(), Job{ kind: .refresh_language, host: host.clone(), view: editor.downgrade(), languages: item.inner.get().languages.clone(), language_name: item.language_name() })!
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	core.state.language_task = task
	core.gate.mutex.unlock()
}

pub fn (editor &NotebookEditor) has_structural_changes() bool {
	core := editor.inner.get()
	core.gate.mutex.lock()
	changed := core.state.order != core.state.original_order
	core.gate.mutex.unlock()
	return changed
}

pub fn (editor &NotebookEditor) has_content_changes() !bool {
	host := editor.host()
	cells := editor.cells()
	defer { drop_owned(cells) }
	for index in 0 .. cells.len {
		info := host.cell_info(host.resource.get(), &cells[index].entity)!
		defer { drop_owned(info) }
		if info.dirty { return true }
	}
	return false
}

pub fn (editor &NotebookEditor) to_notebook() !NotebookData {
	host := editor.host()
	order := editor.cell_order()
	defer { drop_owned(order) }
	mut cells := []CellData{cap: order.len}
	for index in 0 .. order.len {
		if cell := editor.cell_by_id(&order[index]) {
			defer { drop_owned(cell) }
			cells << host.cell_data(host.resource.get(), &cell.entity)!
		}
	}
	item := editor.notebook_item()
	defer { drop_owned(item) }
	notebook := item.notebook()
	defer { drop_owned(notebook) }
	return NotebookData{ nbformat: 4, nbformat_minor: 5, cells: cells, metadata: notebook.metadata.clone() }
}

pub fn (editor &NotebookEditor) mark_as_saved() ! {
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	core.state.original_order = core.state.order.clone()
	core.gate.mutex.unlock()
	host := editor.host()
	cells := editor.cells()
	defer { drop_owned(cells) }
	for index in 0 .. cells.len {
		if cells[index].kind == .raw { continue }
		info := host.cell_info(host.resource.get(), &cells[index].entity)!
		defer { drop_owned(info) }
		if info.singleton {
			host.emit(Command{ action: .did_save_cell, target: cells[index].entity.clone(), version: info.buffer_version })!
		}
	}
	editor.notify()!
}

pub fn (editor &NotebookEditor) get_selected_cell() ?Cell {
	core := editor.inner.get()
	core.gate.mutex.lock()
	index := int(core.state.selected)
	if core.state.selected < uint(core.state.order.len) {
		id := core.state.order[index].clone()
		if id in core.state.cells {
			value := core.state.cells[id].clone()
			core.gate.mutex.unlock()
			return value
		}
	}
	core.gate.mutex.unlock()
	return none
}

pub fn (editor &NotebookEditor) has_outputs() !bool {
	host := editor.host()
	cells := editor.cells()
	defer { drop_owned(cells) }
	for index in 0 .. cells.len {
		if cells[index].kind != .code { continue }
		info := host.cell_info(host.resource.get(), &cells[index].entity)!
		defer { drop_owned(info) }
		if info.has_outputs { return true }
	}
	return false
}

pub fn (editor &NotebookEditor) clear_outputs() ! {
	host := editor.host()
	cells := editor.cells()
	defer { drop_owned(cells) }
	for index in 0 .. cells.len {
		if cells[index].kind == .code {
			host.emit(Command{ action: .clear_cell_outputs, target: cells[index].entity.clone() })!
			host.emit(Command{ action: .notify_cell, target: cells[index].entity.clone() })!
		}
	}
	editor.notify()!
}

pub fn (editor &NotebookEditor) run_cells() ! {
	order := editor.cell_order()
	defer { drop_owned(order) }
	for index in 0 .. order.len { editor.execute_cell(order[index].clone())! }
}

pub fn (editor &NotebookEditor) run_current_cell() ! {
	cell := editor.get_selected_cell() or { return }
	defer { drop_owned(cell) }
	match cell.kind {
		.code { editor.execute_cell(cell.id.clone())! }
		.markdown {
			host := editor.host()
			info := host.cell_info(host.resource.get(), &cell.entity)!
			defer { drop_owned(info) }
			if info.editing {
				host.emit(Command{ action: .run_markdown, target: cell.entity.clone() })!
				editor.enter_command_mode()!
			}
		}
		.raw {}
	}
}

pub fn (editor &NotebookEditor) run_and_advance() ! {
	if cell := editor.get_selected_cell() {
		defer { drop_owned(cell) }
		match cell.kind {
			.code { editor.execute_cell(cell.id.clone())! }
			.markdown {
				host := editor.host()
				info := host.cell_info(host.resource.get(), &cell.entity)!
				defer { drop_owned(info) }
				if info.editing {
					host.emit(Command{ action: .run_markdown, target: cell.entity.clone() })!
				}
			}
			.raw {}
		}
	}
	count := editor.cell_count()
	is_last := editor.selected_index() == if count == 0 { uint(0) } else { count - 1 }
	if is_last {
		editor.add_code_block()!
		editor.enter_command_mode()!
	} else {
		editor.advance_in_command_mode()!
	}
}

pub fn (editor &NotebookEditor) enter_edit_mode() ! {
	editor.set_mode(.edit)
	if cell := editor.get_selected_cell() {
		defer { drop_owned(cell) }
		if cell.kind != .raw {
			host := editor.host()
			if cell.kind == .markdown {
				host.emit(Command{ action: .set_editing, target: cell.entity.clone(), flag: true })!
				host.emit(Command{ action: .notify_cell, target: cell.entity.clone() })!
			}
			if native_editor := cell.editor_clone() {
				host.emit(Command{ action: .focus, target: native_editor })!
			}
		}
	}
	editor.notify()!
}

pub fn (editor &NotebookEditor) enter_command_mode() ! {
	editor.set_mode(.command)
	editor.focus()!
	editor.notify()!
}

pub fn (editor &NotebookEditor) handle_enter_command_mode() ! { editor.enter_command_mode()! }

pub fn (editor &NotebookEditor) advance_in_command_mode() ! {
	count := editor.cell_count()
	if count == 0 { return }
	selected := editor.selected_index()
	if selected < count - 1 { editor.set_selected_index(selected + 1, true)! }
	editor.set_mode(.command)
	editor.focus()!
	editor.notify()!
}

pub fn (editor &NotebookEditor) move_to_next_cell() ! {
	order := editor.cell_order()
	defer { drop_owned(order) }
	selected := editor.selected_index()
	if order.len == 0 || selected >= uint(order.len - 1) { return }
	editor.set_selected_index(selected + 1, false)!
	if cell := editor.get_selected_cell() {
		defer { drop_owned(cell) }
		if cell.kind == .code {
			if native_editor := cell.editor_clone() {
				host := editor.host()
				host.emit(Command{ action: .focus, target: native_editor })!
			}
		}
		// Markdown is selected without automatically entering edit mode.
	}
	editor.notify()!
	// At the end, creating a new cell remains optional future behavior.
}

pub fn (editor &NotebookEditor) open_notebook() ! {
	println('Open notebook triggered')
}

pub fn (editor &NotebookEditor) move_cell_up() ! {
	println('Move cell up triggered')
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	index := int(core.state.selected)
	changed := index > 0
	if changed {
		core.state.order[index], core.state.order[index - 1] = core.state.order[index - 1], core.state.order[index]
		core.state.selected--
	}
	core.gate.mutex.unlock()
	if changed { editor.notify()! }
}

pub fn (editor &NotebookEditor) move_cell_down() ! {
	println('Move cell down triggered')
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	index := int(core.state.selected)
	changed := core.state.order.len > 0 && core.state.selected < uint(core.state.order.len - 1)
	if changed {
		core.state.order[index], core.state.order[index + 1] = core.state.order[index + 1], core.state.order[index]
		core.state.selected++
	}
	core.gate.mutex.unlock()
	if changed { editor.notify()! }
}

pub fn (editor &NotebookEditor) delete_cell() ! {
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	if core.state.order.len == 0 {
		core.gate.mutex.unlock()
		return
	}
	index := uint(if core.state.selected < uint(core.state.order.len) {
		core.state.selected
	} else {
		uint(core.state.order.len - 1)
	})
	id := core.state.order[int(index)].clone()
	core.state.order.delete(int(index))
	core.state.cells.delete(id)
	remaining := core.state.order.len
	core.state.selected = if remaining == 0 {
		uint(0)
	} else {
		if index < uint(remaining) { index } else { uint(remaining - 1) }
	}
	selected := core.state.selected
	core.gate.mutex.unlock()
	host := editor.host()
	host.emit(Command{ action: .list_splice, target: editor.list(), index: index, end: index + 1 })!
	if remaining > 0 { editor.jump_to_cell(selected)! }
	editor.set_mode(.command)
	editor.focus()!
	editor.notify()!
}

pub fn (editor &NotebookEditor) insert_cell_at_current_position(id string, cell Cell) ! {
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	index := if core.state.order.len == 0 { uint(0) } else { core.state.selected + 1 }
	core.state.order.insert(int(index), id.clone())
	core.state.cells[id] = cell
	core.state.selected = index
	core.gate.mutex.unlock()
	host := editor.host()
	host.emit(Command{ action: .list_splice, target: editor.list(), index: index, end: index, inserted: 1 })!
	editor.jump_to_cell(index)!
}

pub fn (editor &NotebookEditor) add_markdown_block() ! { editor.add_block(.markdown)! }

pub fn (editor &NotebookEditor) add_code_block() ! { editor.add_block(.code)! }

fn (editor &NotebookEditor) add_block(kind CellKind) ! {
	host := editor.host()
	id := host.uuid(host.resource.get())!
	loaded := host.make_cell(LoadCell{ is_new: true, cell: CellData{ id: id.clone(), kind: kind, metadata_json: '{}' }, languages: editor.inner.get().languages.clone(), language_task: editor.language_task() })!
	defer { drop_owned(loaded) }
	editor.subscribe_cell(&loaded)!
	editor.insert_cell_at_current_position(id, loaded.clone())!
	if kind == .markdown {
		host.emit(Command{ action: .set_editing, target: loaded.entity.clone(), flag: true })!
		host.emit(Command{ action: .notify_cell, target: loaded.entity.clone() })!
	}
	if native_editor := loaded.editor_clone() {
		host.emit(Command{ action: .focus, target: native_editor })!
	}
	editor.set_mode(.edit)
	editor.notify()!
}

pub fn (editor &NotebookEditor) select_cell_by_id(id &string) ! {
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	index := core.state.order.index(*id)
	if index >= 0 {
		core.state.selected = uint(index)
		core.state.mode = .edit
	}
	core.gate.mutex.unlock()
	if index >= 0 { editor.notify()! }
}

pub fn (editor &NotebookEditor) set_selected_index(index uint, jump bool) ! {
	// let previous_index = self.selected_cell_index
	// In the future an on_cell_change event may be fired here.
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	core.state.selected = index
	core.gate.mutex.unlock()
	if jump { editor.jump_to_cell(index)! }
}

pub fn (editor &NotebookEditor) select_next(selection_mode SelectionMode) ! {
	count := editor.cell_count()
	if count == 0 { return }
	index := editor.selected_index()
	next := if index == count - 1 { index } else { index + 1 }
	editor.set_selected_index(next, true)!
	if selection_mode == .select_and_move {
		if cell := editor.get_selected_cell() {
			defer { drop_owned(cell) }
			host := editor.host()
			host.emit(Command{ action: .move_cell_cursor, target: cell.entity.clone(), direction: .start })!
		}
	}
	editor.notify()!
}

pub fn (editor &NotebookEditor) select_previous(selection_mode SelectionMode) ! {
	if editor.cell_count() == 0 { return }
	index := editor.selected_index()
	previous := if index == 0 { uint(0) } else { index - 1 }
	editor.set_selected_index(previous, true)!
	if selection_mode == .select_and_move {
		if cell := editor.get_selected_cell() {
			defer { drop_owned(cell) }
			host := editor.host()
			host.emit(Command{ action: .move_cell_cursor, target: cell.entity.clone(), direction: .end })!
		}
	}
	editor.notify()!
}

pub fn (editor &NotebookEditor) select_first() ! {
	if editor.cell_count() > 0 {
		editor.set_selected_index(0, true)!
		editor.notify()!
	}
}

pub fn (editor &NotebookEditor) select_last() ! {
	count := editor.cell_count()
	if count > 0 {
		editor.set_selected_index(count - 1, true)!
		editor.notify()!
	}
}

pub fn (editor &NotebookEditor) jump_to_cell(index uint) ! {
	host := editor.host()
	host.emit(Command{ action: .list_reveal, target: editor.list(), index: index })!
}

pub fn (editor &NotebookEditor) invoke(action Action) ! {
	match action {
		.open_notebook { editor.open_notebook()! }
		.clear_outputs { editor.clear_outputs()! }
		.run { editor.run_current_cell()! }
		.run_and_advance { editor.run_and_advance()! }
		.run_all { editor.run_cells()! }
		.move_cell_up { editor.move_cell_up()! }
		.move_cell_down { editor.move_cell_down()! }
		.add_markdown { editor.add_markdown_block()! }
		.add_code { editor.add_code_block()! }
		.delete_cell { editor.delete_cell()! }
		.enter_edit_mode { editor.enter_edit_mode()! }
		.enter_command_mode { editor.handle_enter_command_mode()! }
		.select_next { editor.select_next(.select_only)! }
		.select_previous { editor.select_previous(.select_only)! }
		.select_first { editor.select_first()! }
		.select_last { editor.select_last()! }
		.move_down { editor.select_next(.select_and_move)! }
		.move_up { editor.select_previous(.select_and_move)! }
		.notebook_move_down { editor.move_cursor_across_cells(false)! }
		.notebook_move_up { editor.move_cursor_across_cells(true)! }
		.restart_kernel { editor.restart_kernel()! }
		.interrupt_kernel { editor.interrupt_kernel()! }
		.toggle_kernel_picker {
			host := editor.host()
			host.emit(Command{ action: .toggle_kernel_picker, target: editor.inner.get().picker.clone() })!
		}
	}
}

fn (editor &NotebookEditor) move_cursor_across_cells(up bool) ! {
	cell := editor.get_selected_cell() or { return }
	defer { drop_owned(cell) }
	native_editor := cell.editor_clone() or { return }
	defer { drop_owned(native_editor) }
	host := editor.host()
	snapshot := host.cursor(host.resource.get(), &native_editor)!
	defer { drop_owned(snapshot) }
	mut at_boundary := false
	if snapshot.selection_rows.len > 0 {
		at_boundary = if up {
			snapshot.selection_rows[0] == 0
		} else {
			snapshot.selection_rows[snapshot.selection_rows.len - 1] >= snapshot.max_row
		}
	}
	if at_boundary {
		if up {
			editor.select_previous(.select_and_move)!
		} else {
			editor.select_next(.select_and_move)!
		}
	} else {
		host.emit(Command{
			action:    .dispatch_action
			target:    native_editor.clone()
			ui_action: if up {
				.move_up
			} else {
				.move_down
			}
		})!
	}
}
