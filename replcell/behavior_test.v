module replcell

import sync.arc

fn registry() arc.Arc[LanguageRegistry] { return arc.new(LanguageRegistry{ id: 1 }) }

fn code_cell() CodeCell {
	return new_code_cell(CellSource{}, 'cell-1'.to_owned(), map[string]string{}, 'print(1)'.to_owned(), registry(), ready_language_task(none))
}

fn test_execution_messages_outputs_and_kernel_failure() {
	mut cell := code_cell()
	mut app := App{}
	assert cell.execution_count() == none
	assert (cell.control() or { panic('control') }).kind == .run_cell
	cell.start_execution(1_000_000_000)
	assert cell.is_executing()
	cell.click_control(mut app)
	assert app.events[0].kind == 'interrupt-kernel'
	cell.handle_message(&JupyterMessage{ kind: .execute_input, execution_count: 7 }, 1_000_000_000, mut app)
	cell.handle_message(&JupyterMessage{ kind: .stream, text: 'hello' }, 1_000_000_000, mut app)
	cell.handle_message(&JupyterMessage{
		kind:      .error
		ename:     'Error'
		evalue:    'failed'
		traceback: [
			'one',
			'two',
		]
	}, 1_000_000_000, mut app)
	cell.handle_message(&JupyterMessage{ kind: .execute_reply }, 2_250_000_000, mut app)
	assert !cell.is_executing()
	assert cell.execution_duration() or { -1 } == 1_250_000_000
	assert cell.execution_count() or { -1 } == 7
	assert cell.outputs_to_nbformat().len == 2
	assert (cell.control() or { panic('control') }).kind == .rerun_cell
	cell.clear_outputs()
	assert !cell.has_outputs()
	assert cell.execution_duration() == none
	cell.start_execution(3_000_000_000)
	message := 'Python is not installed'.to_owned()
	cell.show_kernel_error(&message, mut app)
	assert !cell.is_executing()
	outputs := cell.outputs_to_nbformat()
	assert outputs[0].ename == 'Kernel Error'
	assert outputs[0].traceback == ['Python is not installed']
}

fn test_markdown_editing_serialization_and_controls() {
	mut app := App{}
	mut cell := new_markdown_cell('markdown'.to_owned(), {
		'x': '1'
	}, ''.to_owned(), registry(), mut app)
	assert cell.is_editing()
	cell.editor().get().set_text('first\nlast'.to_owned())
	assert cell.is_dirty()
	cell.reparse_markdown()
	assert *cell.source() == 'first\nlast'
	cell.run(mut app)
	assert !cell.is_editing()
	assert app.events.map(it.kind) == ['markdown-finished-editing', 'markdown-run', 'notify']
	serialized := cell.to_nbformat_cell()
	assert serialized.source == ['first\n', 'last\n']
	assert serialized.attachments == none
	cell.preview_clicked(mut app)
	assert cell.is_editing()
	cell.blurred(mut app)
	assert !cell.is_editing()
	cell.set_selected(true)
	cell.set_cell_position(.first)
	node := cell.render(&RenderSettings{})
	assert node.children[0].kind == 'spacer'
}

fn test_raw_cell_and_duration_formats() {
	mut cell := new_raw_cell('raw'.to_owned(), map[string]string{}, 'x\r\ny\n'.to_owned())
	cell.set_cell_position(.last)
	assert cell.to_nbformat_cell().source == ['x\n', 'y\n']
	assert cell.render(&RenderSettings{}).children.last().kind == 'spacer'
	assert format_duration(999_000_000) == '999ms'
	assert format_duration(1_250_000_000) == '1.2s'
	assert format_duration(61_500_000_000) == '1m 1.5s'
	assert CellControlType.collapse_cell.id() == 'CellControlType::CollapseCelln'
	assert CellControlType.stop_cell.icon_name() == 'Stop'
}

fn test_cell_entities_share_editor_and_move_focus() {
	languages := registry()
	input := NotebookCell{ kind: .code, id: 'shared', source: ['a', 'b'] }
	mut app := App{}
	cell := load(&input, &languages, ready_language_task(none), mut app)
	other := cell.clone()
	editor := cell.editor() or { panic('editor') }
	editor.get().set_text('edited'.to_owned())
	assert other.current_source() == 'edited'
	assert other.is_dirty()
	cell.move_to(.end, mut app)
	value := editor.get()
	rlock value.state {
		assert value.state.cursor == 6
		assert value.state.focused
	}
	assert cell.id() == 'shared'
}

fn release_cell_editor() arc.Weak[Editor] {
	languages := registry()
	input := NotebookCell{ kind: .code, id: 'drop', source: ['text'] }
	mut app := App{}
	cell := load(&input, &languages, ready_language_task(none), mut app)
	editor := cell.editor() or { panic('editor') }
	return editor.downgrade()
}

fn test_cell_drop_releases_editor_and_weak_reparse_task() {
	weak := release_cell_editor()
	if _ := weak.upgrade() {
		assert false, 'editor remains owned after cell drop'
	}
}

fn test_buffer_injection_reparse_and_expiry() {
	source := 'code'.to_owned()
	mut buffer, task := new_cell_buffer(&source, registry())
	value := buffer.get()
	assert value.configuration.size_by_content
	assert value.configuration.modal_editing
	assert !value.configuration.scale_ui_elements_with_buffer_font_size
	assert !value.configuration.show_active_line_background
	assert !value.configuration.show_gutter
	assert !value.configuration.mouse_wheel_zoom
	assert !value.configuration.scrollbars
	assert !value.configuration.minimap
	lock value.state {
		value.state.unknown_injections = true
	}
	assert task.registry_changed()
	rlock value.state {
		assert value.state.reparse_count == 1
	}
	buffer.drop()
	assert !task.registry_changed()
}
