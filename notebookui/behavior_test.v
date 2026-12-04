// SPDX-License-Identifier: GPL-3.0-or-later
module notebookui

import sync.arc

struct Recorded implements IClone {
	action    NativeAction
	target    u64
	secondary u64
	language  u64
	text      string
	path      string
	index     uint
	end       uint
	inserted  uint
	flag      bool
	version   u64
	direction MovementDirection
	position  CellPosition
	ui_action Action
}

struct ObservedListener implements IClone {
	target   u64
	listener Listener
}

struct Fixture {
mut:
	tracked           []Handle
	handles           []Handle
	next_id           u64 = 100
	jobs              []Job
	open_jobs         []OpenJob
	launched_views    map[u64]NotebookEditor
	listeners         []ObservedListener
	commands          []Recorded
	sequence          []string
	logs              []string
	data              map[u64]CellData
	infos             map[u64]CellSnapshot
	sent              []Message
	notebooks         []NotebookData
	saved             []NotebookData
	launch_specs      []KernelSpecification
	launch_kinds      []string
	working_dirs      []string
	json_ids          []bool
	json_assignments  []string
	cursor_rows       []u32
	max_row           u32 = 4
	next_uuid         int
	message_number    int
	parse_calls       int
	json_parse_calls  int
	serialize_calls   int
	absolute_path     string         = '/work/notebook.ipynb'
	buffer_text       string         = 'fixture notebook'
	worktree_path     string         = '/work'
	worktree_found    bool           = true
	entry_id          ?u64           = u64(44)
	status            KernelStatus   = .idle
	parse_format      NotebookFormat = .v4
	parse_first_error bool
	parse_error       bool
	serialize_error   bool
	save_error        bool
	launch_error      bool
	send_error        bool
	language_error    bool
	metadata_error    bool
	feature           bool
	dev_env           bool
}

fn fx_handle(kind EntityKind, id u64) Handle { return native_handle(kind, id, NativeResource{}) }

fn fx_state(resource &NativeResource) &Fixture { return unsafe { &Fixture(voidptr(resource.id)) } }

fn fx_release(id u64) {
	mut state := unsafe { &Fixture(voidptr(id)) }
	assert state.jobs.len == 0 && state.open_jobs.len == 0 && state.launched_views.len == 0
	unsafe {
		state.handles.free()
		state.tracked.free()
		state.jobs.free()
		state.open_jobs.free()
		state.launched_views.free()
		state.listeners.free()
		state.commands.free()
		state.sequence.free()
		state.logs.free()
		state.data.free()
		state.infos.free()
		state.sent.free()
		state.notebooks.free()
		state.saved.free()
		state.launch_specs.free()
		state.launch_kinds.free()
		state.working_dirs.free()
		state.json_ids.free()
		state.json_assignments.free()
		state.cursor_rows.free()
		state.absolute_path.free()
		state.buffer_text.free()
		state.worktree_path.free()
		free(state)
	}
}

fn fx_host() Host {
	state := &Fixture{
		handles:   [fx_handle(.project, 1), fx_handle(.languages, 2), fx_handle(.filesystem, 3)]
		notebooks: [NotebookData{}]
	}
	return Host{
		resource:                arc.new(NativeResource{ id: unsafe { u64(voidptr(state)) }, release: fx_release })
		create_entity:           fx_create
		new_list:                fx_list
		project_info:            fx_project
		worktree_path:           fx_worktree
		temporary_directory:     fx_temp
		absolute_path:           fx_absolute
		path_extension:          fx_extension
		path_file_name:          fx_file_name
		flags:                   fx_flags
		observe_flag:            fx_observe
		subscribe:               fx_subscribe
		schedule:                fx_schedule
		schedule_open:           fx_schedule_open
		refresh_python_specs:    fx_refresh_specs
		language_for_name:       fx_language
		load_cell:               fx_load
		cell_info:               fx_info
		cell_data:               fx_data
		cursor:                  fx_cursor
		active_spec:             fx_active
		as_local_spec:           fx_as_local
		launch_native:           fx_native
		launch_remote:           fx_remote
		launch_ssh:              fx_ssh
		launch_wsl:              fx_wsl
		await_kernel:            fx_await_kernel
		kernel_status:           fx_status
		execute_message:         fx_execute
		interrupt_message:       fx_interrupt
		send_message:            fx_send
		convert_kernel_metadata: fx_metadata
		convert_language_info:   fx_language_info
		parse_notebook:          fx_parse
		upgrade_format:          fx_upgrade
		serialize_notebook:      fx_serialize
		parse_json:              fx_parse_json
		json_cells:              fx_json_cells
		json_has_id:             fx_json_has
		json_set_id:             fx_json_set
		serialize_json:          fx_serialize_json
		uuid:                    fx_uuid
		open_buffer:             fx_open_buffer
		buffer_text:             fx_buffer_text
		entry_id:                fx_entry
		command:                 fx_command
		platform_os:             fx_os
		log:                     fx_log
		force_shutdown:          fx_shutdown
	}
}

fn fx_create(resource &NativeResource, kind EntityKind) !Handle {
	mut state := fx_state(resource)
	state.next_id++
	return fx_track(resource, fx_handle(kind, state.next_id))
}

fn fx_list(resource &NativeResource, count uint, viewport f32) !Handle {
	assert viewport == 1000.0
	mut state := fx_state(resource)
	state.sequence << 'list:${count}'
	return fx_create(resource, .list)
}

fn fx_project(resource &NativeResource, _ &Handle) !ProjectInfo {
	state := fx_state(resource)
	return ProjectInfo{ languages: state.handles[1].clone(), filesystem: state.handles[2].clone() }
}

fn fx_worktree(resource &NativeResource, _ &Handle, id u64) !OptionalText {
	assert id == 7
	state := fx_state(resource)
	return OptionalText{ found: state.worktree_found, text: state.worktree_path.clone() }
}

fn fx_temp(_ &NativeResource) !string { return '/temporary' }

fn fx_absolute(resource &NativeResource, _ &Handle, _ &ProjectPath) !OptionalText {
	state := fx_state(resource)
	return OptionalText{ found: state.absolute_path.len > 0, text: state.absolute_path.clone() }
}

fn fx_extension(_ &NativeResource, path &string) !string {
	name := path.all_after_last('/')
	if !name.contains('.') { return '' }
	return name.all_after_last('.').clone()
}

fn fx_file_name(_ &NativeResource, path &string) !string { return path.all_after_last('/').clone() }

fn fx_flags(resource &NativeResource) !Flags {
	state := fx_state(resource)
	return Flags{ notebook_enabled: state.feature, valid_local_dev_environment: state.dev_env }
}

fn fx_observe(resource &NativeResource, observer FlagObserver) !Handle {
	drop_owned(observer)
	return fx_create(resource, .subscription)
}

fn fx_subscribe(resource &NativeResource, request &Subscription) !Handle {
	mut state := fx_state(resource)
	state.listeners << ObservedListener{ target: request.target.id, listener: request.listener.clone() }
	return fx_create(resource, .subscription)
}

fn fx_schedule(resource &NativeResource, job Job) !Handle {
	mut state := fx_state(resource)
	state.sequence << 'schedule:${job.kind}'
	state.jobs << job
	return fx_create(resource, .task)
}

fn fx_schedule_open(resource &NativeResource, job OpenJob) !Handle {
	mut state := fx_state(resource)
	state.open_jobs << job
	return fx_create(resource, .task)
}

fn fx_refresh_specs(resource &NativeResource, _ &Handle, id u64) !Handle {
	assert id == 7
	mut state := fx_state(resource)
	state.sequence << 'refresh-specs'
	return fx_create(resource, .task)
}

fn fx_language(resource &NativeResource, _ &Handle, name &string) !Handle {
	mut state := fx_state(resource)
	state.sequence << 'language:${*name}'
	if state.language_error { return error('unknown language') }
	return fx_create(resource, .language)
}

fn fx_load(resource &NativeResource, request &LoadCell) !Cell {
	mut state := fx_state(resource)
	state.next_id++
	id := state.next_id
	state.data[id] = request.cell.clone()
	state.infos[id] = CellSnapshot{ singleton: true, text: request.cell.source.clone(), buffer_version: 3 }
	state.sequence << 'load:${request.cell.id}:${request.is_new}'
	mut editor := ?Handle(none)
	if request.cell.kind != .raw { editor = fx_track(resource, fx_handle(.editor, id + 10000)) }
	return new_cell(request.cell.kind, request.cell.id.clone(), fx_track(resource, fx_handle(.cell, id)), editor)
}

fn fx_info(resource &NativeResource, cell &Handle) !CellSnapshot {
	state := fx_state(resource)
	if cell.id in state.infos { return state.infos[cell.id].clone() }
	return error('cell missing')
}

fn fx_data(resource &NativeResource, cell &Handle) !CellData {
	state := fx_state(resource)
	if cell.id in state.data { return state.data[cell.id].clone() }
	return error('cell missing')
}

fn fx_cursor(resource &NativeResource, _ &Handle) !CursorSnapshot {
	state := fx_state(resource)
	return CursorSnapshot{ selection_rows: state.cursor_rows.clone(), max_row: state.max_row }
}

fn fx_active(_ &NativeResource, _ u64) !OptionalKernelSpecification {
	return optional_kernel_specification(none)
}

fn fx_as_local(_ &NativeResource, specification &KernelSpecification) !KernelSpecification {
	return KernelSpecification{ kind: .jupyter, name: specification.name.clone(), display_name: specification.display_name.clone(), language: specification.language.clone(), argv: specification.argv.clone(), path: specification.path.clone() }
}

fn fx_launch(resource &NativeResource, request &LaunchKernel, kind string) !Handle {
	mut state := fx_state(resource)
	state.next_id++
	id := state.next_id
	state.launch_specs << request.specification.clone()
	state.launch_kinds << kind
	state.working_dirs << request.working_directory.clone()
	state.launched_views[id] = request.view.clone()
	assert request.view.strong_count() >= 3
	return fx_track(resource, fx_handle(.task, id))
}

fn fx_native(resource &NativeResource, request &LaunchKernel) !Handle {
	return fx_launch(resource, request, 'native')
}

fn fx_remote(resource &NativeResource, request &LaunchKernel) !Handle {
	return fx_launch(resource, request, 'remote')
}

fn fx_ssh(resource &NativeResource, request &LaunchKernel) !Handle {
	return fx_launch(resource, request, 'ssh')
}

fn fx_wsl(resource &NativeResource, request &LaunchKernel) !Handle {
	return fx_launch(resource, request, 'wsl')
}

fn fx_await_kernel(resource &NativeResource, task &Handle) !Handle {
	mut state := fx_state(resource)
	state.launched_views.delete(task.id)
	if state.launch_error { return error('launch broke') }
	return fx_create(resource, .kernel)
}

fn fx_status(resource &NativeResource, _ &Handle) !KernelStatus { return fx_state(resource).status }

fn fx_execute(resource &NativeResource, code &string) !Message {
	mut state := fx_state(resource)
	state.message_number++
	return Message{ kind: .execute_request, msg_id: 'request-${state.message_number}', payload_json: code.clone() }
}

fn fx_interrupt(_ &NativeResource) !Message {
	return Message{ kind: .interrupt_request, msg_id: 'interrupt' }
}

fn fx_send(resource &NativeResource, _ &Handle, message &Message) ! {
	mut state := fx_state(resource)
	state.sent << message.clone()
	if state.send_error { return error('closed channel') }
}

fn fx_metadata(resource &NativeResource, metadata &KernelMetadata) !KernelMetadata {
	if fx_state(resource).metadata_error { return error('invalid metadata') }
	return metadata.clone()
}

fn fx_language_info(resource &NativeResource, json &string) !LanguageInfo {
	if fx_state(resource).metadata_error { return error('invalid language info') }
	return LanguageInfo{ found: true, name: 'julia', json: json.clone() }
}

fn fx_parse(resource &NativeResource, _ &string) !ParsedNotebook {
	mut state := fx_state(resource)
	state.parse_calls++
	if state.parse_error || (state.parse_first_error && state.parse_calls == 1) {
		return error('parse failed')
	}
	return ParsedNotebook{ kind: state.parse_format, notebook: state.notebooks[0].clone(), quirks: ['missing IDs'], opaque_json: 'opaque format' }
}

fn fx_upgrade(resource &NativeResource, parsed &ParsedNotebook) !NotebookData {
	mut state := fx_state(resource)
	state.sequence << 'upgrade:${parsed.kind}'
	return parsed.notebook.clone()
}

fn fx_serialize(resource &NativeResource, notebook &NotebookData, pretty bool) !string {
	assert pretty
	mut state := fx_state(resource)
	state.serialize_calls++
	state.saved << notebook.clone()
	if state.serialize_error { return error('invalid serialization') }
	return 'pretty serialized notebook'
}

fn fx_parse_json(resource &NativeResource, _ &string) !Handle {
	mut state := fx_state(resource)
	state.json_parse_calls++
	return fx_create(resource, .json_value)
}

fn fx_json_cells(resource &NativeResource, _ &Handle) ![]Handle {
	state := fx_state(resource)
	mut result := []Handle{}
	for index in 0 .. state.json_ids.len {
		result << fx_track(resource, fx_handle(.json_value, u64(100000 + index)))
	}
	return result
}

fn fx_json_has(resource &NativeResource, cell &Handle) !bool {
	return fx_state(resource).json_ids[int(cell.id - 100000)]
}

fn fx_json_set(resource &NativeResource, cell &Handle, id &string) ! {
	mut state := fx_state(resource)
	state.json_ids[int(cell.id - 100000)] = true
	state.json_assignments << id.clone()
}

fn fx_serialize_json(_ &NativeResource, _ &Handle) !string { return 'repaired json' }

fn fx_uuid(resource &NativeResource) !string {
	mut state := fx_state(resource)
	state.next_uuid++
	return 'uuid-${state.next_uuid}'
}

fn fx_open_buffer(resource &NativeResource, _ &Handle, path &ProjectPath) !Handle {
	mut state := fx_state(resource)
	state.sequence << 'open:${path.path}'
	return fx_create(resource, .buffer)
}

fn fx_buffer_text(resource &NativeResource, _ &Handle) !string {
	return fx_state(resource).buffer_text.clone()
}

fn fx_entry(resource &NativeResource, _ &Handle, _ &ProjectPath) !OptionalId {
	return OptionalId{ value: fx_state(resource).entry_id }
}

fn fx_os(_ &NativeResource) !string { return 'Linux' }

fn fx_log(resource &NativeResource, text &string) {
	mut state := fx_state(resource)
	state.logs << text.clone()
}

fn fx_shutdown(resource &NativeResource, _ &Handle) !Handle {
	mut state := fx_state(resource)
	state.sequence << 'force-shutdown'
	return fx_create(resource, .task)
}

fn fx_command(resource &NativeResource, command &Command) ! {
	mut state := fx_state(resource)
	mut target_id := u64(0)
	mut secondary_id := u64(0)
	mut language_id := u64(0)
	if target := command.target_clone() {
		target_id = target.id
		drop_owned(target)
	}
	if secondary := command.secondary_clone() {
		secondary_id = secondary.id
		drop_owned(secondary)
	}
	if language := command.language_clone() {
		language_id = language.id
		drop_owned(language)
	}
	state.commands << Recorded{ action: command.action, target: target_id, secondary: secondary_id, language: language_id, text: command.text.clone(), path: command.path.path.clone(), index: command.index, end: command.end, inserted: command.inserted, flag: command.flag, version: command.version, direction: command.direction, position: command.position, ui_action: command.ui_action }
	state.sequence << '${command.action}'
	if target_id in state.infos {
		match command.action {
			.did_save_cell { state.infos[target_id].dirty = false }
			.set_editing { state.infos[target_id].editing = command.flag }
			.run_markdown { state.infos[target_id].editing = false }
			.clear_cell_outputs { state.infos[target_id].has_outputs = false }
			else {}
		}
	}
	if command.action in [.save_buffer, .save_buffer_as] && state.save_error {
		return error('disk denied')
	}
	if command.action == .emit_item {
		listeners := state.listeners.clone()
		for index in 0 .. listeners.len {
			if listeners[index].target == target_id && listeners[index].listener.kind == .item_changed {
				target := command.target_clone() or { panic('item target missing') }
				listeners[index].listener.invoke(&target, &CellEvent{ kind: .item_changed })!
			}
		}
	}
}

fn fx_drain(host &Host) ! {
	mut state := fx_state(host.resource.get())
	for state.jobs.len > 0 {
		mut job := state.jobs.pop_left()
		output := job.run() or {
			drop_owned(job)
			return err
		}
		drop_owned(output)
		drop_owned(job)
	}
}

fn fx_open_next(host &Host) !NotebookItem {
	mut state := fx_state(host.resource.get())
	mut job := state.open_jobs.pop_left()
	item := job.run() or {
		drop_owned(job)
		return err
	}
	drop_owned(job)
	return item
}

fn fx_editor(host &Host, data []CellData) !NotebookEditor {
	state := fx_state(host.resource.get())
	item := new_notebook_item(ProjectPath{ worktree_id: 7, path: 'book.ipynb' }, state.handles[1].clone(), NotebookData{ cells: data, metadata: Metadata{ language_info: LanguageInfo{ found: true, name: 'python', json: '{"name":"python"}' } } }, 20, fx_track(host.resource.get(), fx_handle(.notebook, 22)))
	editor := new_editor(state.handles[0].clone(), item, host.clone())!
	fx_drain(host)!
	return editor
}

fn fx_count(host &Host, action NativeAction) int {
	state := fx_state(host.resource.get())
	mut count := 0
	for index in 0 .. state.commands.len { if state.commands[index].action == action { count++ } }
	return count
}

fn fx_last(host &Host, action NativeAction) Recorded {
	state := fx_state(host.resource.get())
	for index := state.commands.len - 1; index >= 0; index-- {
		if state.commands[index].action == action { return state.commands[index].clone() }
	}
	panic('missing action ${action}')
}

fn fx_find(node &Node, id string) ?Node {
	if node.id == id { return node.clone() }
	for index in 0 .. node.children.len {
		if result := fx_find(&node.children[index], id.clone()) { return result }
	}
	return none
}

fn test_cell_selection_order_modes_and_dirty_state() ! {
	host := fx_host()
	editor := fx_editor(&host, [CellData{ id: 'a', kind: .code, source: 'a()' },
		CellData{ id: 'b', kind: .markdown, source: '# b' }, CellData{ id: 'c', kind: .raw }])!
	assert editor.cell_order() == ['a', 'b', 'c'] && editor.cell_count() == 3
	assert editor.mode() == .command && editor.selected_index() == 0
	assert !editor.is_dirty()!
	first := fx_get_cell(&editor, 'a') or { panic('cell absent') }
	mut state := fx_state(host.resource.get())
	state.infos[first.entity.id].dirty = true
	assert editor.has_content_changes()!
	editor.mark_as_saved()!
	assert !editor.is_dirty()! && fx_count(&host, .did_save_cell) == 2
	editor.select_next(.select_and_move)!
	assert editor.selected_index() == 1 && fx_last(&host, .move_cell_cursor).direction == .start
	editor.enter_edit_mode()!
	assert editor.mode() == .edit
	editor.run_current_cell()!
	assert editor.mode() == .command && fx_count(&host, .run_markdown) == 1
	editor.move_cell_up()!
	assert editor.cell_order() == ['b', 'a', 'c'] && editor.selected_index() == 0 && editor.has_structural_changes()
	editor.move_cell_down()!
	assert editor.cell_order() == ['a', 'b', 'c'] && !editor.has_structural_changes()
	editor.select_last()!
	editor.select_next(.select_only)!
	assert editor.selected_index() == 2
	editor.select_first()!
	editor.select_previous(.select_and_move)!
	assert editor.selected_index() == 0 && fx_last(&host, .move_cell_cursor).direction == .end
	editor.set_selected_index(~uint(0), false)!
	assert editor.get_selected_cell() == none
	editor.move_cell_down()!
	editor.delete_cell()!
	assert editor.cell_order() == ['a', 'b'] && editor.selected_index() == 1
	assert fx_last(&host, .list_splice).index == 2
	editor.delete_cell()!
	editor.delete_cell()!
	editor.delete_cell()!
	assert editor.cell_count() == 0 && editor.selected_index() == 0 && editor.mode() == .command
	drop_owned(first)
	drop_owned(editor)
	assert host.resource.strong_count() == 1
	fx_assert_released(&host, @FN)
}

fn test_insert_subscriptions_run_and_cursor_boundary_actions() ! {
	host := fx_host()
	editor := fx_editor(&host, []CellData{})!
	editor.run_and_advance()!
	assert editor.cell_count() == 1 && editor.mode() == .command
	editor.add_markdown_block()!
	assert editor.cell_count() == 2 && editor.mode() == .edit
	markdown := editor.get_selected_cell() or { panic('markdown missing') }
	mut state := fx_state(host.resource.get())
	assert state.infos[markdown.entity.id].editing
	listeners := state.listeners.clone()
	for index in 0 .. listeners.len {
		if listeners[index].target == markdown.entity.id {
			listeners[index].listener.invoke(&markdown.entity, &CellEvent{ kind: .run, cell_id: 'ignored' })!
		}
	}
	assert fx_count(&host, .reparse_markdown) == 1
	editor.select_first()!
	code := editor.get_selected_cell() or { panic('code missing') }
	code_editor := code.editor_clone() or { panic('editor missing') }
	for index in 0 .. listeners.len {
		if listeners[index].target == code_editor.id {
			listeners[index].listener.invoke(&code_editor, &CellEvent{ kind: .editor_focused })!
		}
	}
	assert editor.mode() == .edit && editor.selected_index() == 0
	state.cursor_rows = [u32(1), 4]
	editor.invoke(.notebook_move_down)!
	assert editor.selected_index() == 1 && fx_last(&host, .move_cell_cursor).direction == .start
	state.cursor_rows = [u32(0), 3]
	editor.invoke(.notebook_move_up)!
	assert editor.selected_index() == 0 && fx_last(&host, .move_cell_cursor).direction == .end
	state.cursor_rows = []u32{}
	editor.invoke(.notebook_move_down)!
	assert fx_last(&host, .dispatch_action).ui_action == .move_down
	editor.move_to_next_cell()!
	assert editor.selected_index() == 1
	editor.run_and_advance()!
	assert editor.cell_count() == 3 && editor.mode() == .command
	drop_owned(code_editor)
	drop_owned(code)
	drop_owned(markdown)
	drop_owned(listeners)
	drop_owned(editor)
	assert host.resource.strong_count() == 1
	fx_assert_released(&host, @FN)
}

fn test_kernel_execution_routing_failures_and_restart_policy() ! {
	host := fx_host()
	editor := fx_editor(&host, [CellData{ id: 'a', kind: .code, source: 'print(1)' },
		CellData{ id: 'b', kind: .markdown }])!
	mut state := fx_state(host.resource.get())
	editor.run_cells()!
	assert state.sent.len == 1 && state.sent[0].payload_json == 'print(1)' && editor.execution_request_count() == 1
	message := Message{ kind: .other, parent_id: OptionalText{ found: true, text: state.sent[0].msg_id.clone() }, payload_json: 'output' }
	editor.route(&message)!
	assert fx_count(&host, .handle_cell_message) == 1
	editor.route(&Message{ kind: .status, execution_state: 'busy' })!
	assert fx_last(&host, .set_execution_state).text == 'busy'
	editor.route(&Message{ kind: .kernel_info_reply, language_info_json: '{"name":"julia"}' })!
	item := editor.notebook_item()
	assert item.language_name().text == 'julia'
	fx_drain(&host)!
	state.send_error = true
	editor.execute_cell('a')!
	assert editor.execution_request_count() == 1
	assert fx_last(&host, .show_kernel_error).text.contains('closed channel')
	editor.interrupt_kernel()!
	assert state.sent[state.sent.len - 1].kind == .interrupt_request
	state.send_error = false
	editor.restart_kernel()!
	assert editor.execution_request_count() == 1 && editor.kernel_status()! == .starting
	editor.execute_cell('a')!
	assert fx_last(&host, .show_kernel_error).text == 'the kernel is still starting'
	fx_drain(&host)!
	editor.change_kernel(default_kernel_specification())!
	assert editor.execution_request_count() == 0
	state.launch_error = true
	fx_drain(&host)!
	assert editor.kernel_status()! == .error
	editor.execute_cell('a')!
	assert fx_last(&host, .show_kernel_error).text == 'the kernel failed to launch: launch broke'
	assert state.logs[state.logs.len - 1].contains('notebook: cannot execute cell')
	editor.set_kernel(Kernel{ kind: .restarting })
	editor.execute_cell('a')!
	assert fx_last(&host, .show_kernel_error).text == 'the kernel is restarting'
	editor.set_kernel(Kernel{ kind: .shutting_down })
	editor.execute_cell('a')!
	assert fx_last(&host, .show_kernel_error).text == 'the kernel is shut down'
	drop_owned(item)
	drop_owned(message)
	drop_owned(editor)
	assert host.resource.strong_count() == 1
	fx_assert_released(&host, @FN)
}

fn test_kernel_variants_metadata_fallback_directory_and_language() ! {
	host := fx_host()
	editor := fx_editor(&host, [CellData{ id: 'a', kind: .code }])!
	mut state := fx_state(host.resource.get())
	assert state.launch_specs[0].argv == ['python3', '-m', 'ipykernel_launcher', '-f',
		'{connection_file}']
	assert state.working_dirs[0] == '/work'
	state.worktree_found = false
	kinds := [KernelSpecificationKind.python_environment, .jupyter_server, .ssh_remote, .wsl_remote]
	for kind in kinds {
		editor.change_kernel(KernelSpecification{ kind: kind, name: kind.str(), display_name: 'Chosen', language: 'python' })!
		fx_drain(&host)!
	}
	assert state.launch_kinds == ['native', 'native', 'remote', 'ssh', 'wsl']
	assert state.working_dirs[4] == '/temporary'
	item := editor.notebook_item()
	notebook := item.notebook()
	assert notebook.metadata.kernelspec.name == 'wsl_remote'
	state.language_error = true
	editor.refresh_language()!
	fx_drain(&host)!
	assert fx_last(&host, .set_cell_language).language == 0
	state.metadata_error = true
	editor.change_kernel(KernelSpecification{ kind: .jupyter, name: 'rejected', language: 'bad' })!
	fx_drain(&host)!
	assert item.notebook().metadata.kernelspec.name == 'wsl_remote'
	drop_owned(notebook)
	drop_owned(item)
	drop_owned(editor)
	assert host.resource.strong_count() == 1
	fx_assert_released(&host, @FN)
}

fn test_save_eager_dirty_state_new_path_and_errors() ! {
	host := fx_host()
	editor := fx_editor(&host, [CellData{ id: 'a', kind: .code }, CellData{ id: 'b', kind: .raw }])!
	mut state := fx_state(host.resource.get())
	a := fx_get_cell(&editor, 'a') or { panic('a missing') }
	state.infos[a.entity.id].dirty = true
	editor.move_cell_down()!
	state.serialize_error = true
	task := editor.save(state.handles[0].clone())!
	drop_owned(task)
	assert !editor.has_structural_changes() && !state.infos[a.entity.id].dirty
	if _ := fx_drain(&host) {
		assert false
	} else {
		assert err.msg().contains('Failed to serialize notebook')
	}
	state.serialize_error = false
	state.entry_id = u64(99)
	task2 := editor.save_as(state.handles[0].clone(), ProjectPath{ worktree_id: 7, path: 'saved/new.ipynb' })!
	drop_owned(task2)
	fx_drain(&host)!
	item := editor.notebook_item()
	assert item.path().path == 'saved/new.ipynb' && (item.entry_id() or { u64(0) }) == u64(99)
	assert state.saved[state.saved.len - 1].cells[0].id == 'b'
	assert state.saved[state.saved.len - 1].nbformat == 4 && state.saved[state.saved.len - 1].nbformat_minor == 5
	assert fx_last(&host, .save_buffer_as).path == 'saved/new.ipynb'
	state.entry_id = none
	task3 := editor.save_as(state.handles[0].clone(), ProjectPath{ worktree_id: 7, path: 'no-entry.ipynb' })!
	drop_owned(task3)
	fx_drain(&host)!
	assert item.path().path == 'no-entry.ipynb' && (item.entry_id() or { u64(0) }) == u64(99)
	state.save_error = true
	task4 := editor.save_as(state.handles[0].clone(), ProjectPath{ worktree_id: 7, path: 'failed.ipynb' })!
	drop_owned(task4)
	if _ := fx_drain(&host) {
		assert false
	} else {
		assert err.msg() == 'disk denied'
	}
	assert item.path().path == 'no-entry.ipynb'
	drop_owned(item)
	drop_owned(a)
	drop_owned(editor)
	assert host.resource.strong_count() == 1
	fx_assert_released(&host, @FN)
}

fn test_open_blank_single_file_id_repair_upgrades_and_nonnotebooks() ! {
	host := fx_host()
	mut state := fx_state(host.resource.get())
	project := state.handles[0].clone()
	path := ProjectPath{ worktree_id: 7, path: '' }
	state.buffer_text = '\u00a0\u2003\n'
	accepted := try_open(&project, &path, &host)!
	accepted_task := accepted.get_clone() or { panic('open rejected') }
	drop_owned(accepted_task)
	item := fx_open_next(&host)!
	assert item.notebook().cells.len == 0 && state.parse_calls == 0
	assert (item.entry_id() or { u64(0) }) == u64(44)
	state.buffer_text = 'old notebook'
	state.parse_first_error = true
	state.json_ids = [true, false, false]
	state.notebooks[0] = NotebookData{ cells: [CellData{ id: 'repaired', kind: .code }] }
	accepted2 := try_open(&project, &path, &host)!
	accepted_task2 := accepted2.get_clone() or { panic('open rejected') }
	drop_owned(accepted_task2)
	item2 := fx_open_next(&host)!
	assert item2.notebook().cells[0].id == 'repaired' && state.parse_calls == 2
	assert state.json_assignments == ['uuid-1', 'uuid-2'] && state.json_ids == [true, true, true]
	for kind in [NotebookFormat.v4_quirks, .legacy, .v3] {
		data := upgrade_notebook(ParsedNotebook{ kind: kind, notebook: NotebookData{}, quirks: ['duplicate'] }, &host)!
		assert data.nbformat == 4
	}
	if _ := upgrade_notebook(ParsedNotebook{ kind: .unsupported }, &host) {
		assert false
	} else {
		assert err.msg() == 'Unsupported notebook format'
	}
	assert state.logs.len == 1 && state.logs[0].contains('Repairing notebook cell IDs')
	state.absolute_path = '/work/UPPER.IPYNB'
	not_notebook := try_open(&project, &ProjectPath{ worktree_id: 7, path: 'file.txt' }, &host)!
	assert not_notebook.get_clone() == none && state.open_jobs.len == 0
	drop_owned(item)
	drop_owned(item2)
	drop_owned(accepted)
	drop_owned(accepted2)
	drop_owned(not_notebook)
	drop_owned(project)
	assert host.resource.strong_count() == 1
	fx_assert_released(&host, @FN)
}

fn test_reload_keeps_source_metadata_selection_requests_and_no_new_subscriptions() ! {
	host := fx_host()
	editor := fx_editor(&host, [CellData{ id: 'old', kind: .code }])!
	mut state := fx_state(host.resource.get())
	editor.execute_cell('old')!
	editor.set_selected_index(99, false)!
	item := editor.notebook_item()
	initial_metadata := item.notebook().metadata.clone()
	state.notebooks[0] = NotebookData{ cells: [CellData{ id: 'new', kind: .markdown }], metadata: Metadata{ language_info: LanguageInfo{ found: true, name: 'replacement' } } }
	state.json_ids = [false]
	listener_count := state.listeners.len
	task := editor.reload(state.handles[0].clone())!
	drop_owned(task)
	fx_drain(&host)!
	assert editor.cell_order() == ['new'] && !editor.has_structural_changes()
	assert editor.selected_index() == 99 && editor.execution_request_count() == 1
	assert state.listeners.len == listener_count
	assert item.notebook().metadata.language_info.name == initial_metadata.language_info.name
	assert state.json_parse_calls == 1 && state.parse_calls == 1
	drop_owned(initial_metadata)
	drop_owned(item)
	drop_owned(editor)
	assert host.resource.strong_count() == 1
	fx_assert_released(&host, @FN)
}

fn test_render_lazy_strong_owner_weak_actions_and_item_traits() ! {
	host := fx_host()
	editor := fx_editor(&host, [CellData{ id: 'a', kind: .code }])!
	assert editor.strong_count() == 1
	weak := editor.downgrade()
	project := editor.project().clone()
	tree := editor.render()!
	assert editor.strong_count() == 2
	list := fx_find(&tree, 'notebook-cells') or { panic('list missing') }
	assert editor.strong_count() == 3
	cell_node := list.render_item(0)!
	assert fx_last(&host, .render_cell).position == .first && fx_last(&host, .render_cell).flag
	rendered_cell := cell_node.cell_clone() or { panic('cell payload missing') }
	list_handle := list.list_clone() or { panic('list handle missing') }
	drop_owned(rendered_cell)
	drop_owned(list_handle)
	clear := fx_find(&tree, 'clear-all-outputs') or { panic('clear missing') }
	assert clear.disabled
	interrupt := fx_find(&tree, 'interrupt-kernel') or { panic('interrupt missing') }
	assert interrupt.disabled
	assert tree.bindings.len == 22 && 'notebook_mode:command' in tree.styles
	assert editor.can_split() && editor.can_save() && !editor.show_toolbar() && editor.buffer_kind() == 'Singleton'
	assert editor.tab_content_text(100)! == 'book.ipynb' && (editor.tab_icon() or { '' }) == 'Book'
	tab := editor.tab_content(&TabContentParams{ text_color: 'Muted', preview: true })!
	assert 'italic' in tab.styles
	assert editor.pixel_position_of_cursor() == none && editor.as_searchable().get_clone() == none
	split := editor.clone_on_split()!
	fx_drain(&host)!
	split_item := split.notebook_item()
	original_item := editor.notebook_item()
	assert split_item.entity().id == original_item.entity().id
	drop_owned(split_item)
	drop_owned(original_item)
	assert split.cell_count() == 1 && split.strong_count() == 1
	drop_owned(split)
	drop_owned(editor)
	retained_view := weak.upgrade() or { panic('lazy list lost editor') }
	drop_owned(retained_view)
	drop_owned(tree)
	drop_owned(list)
	assert weak.upgrade() == none
	// Dispatch controls retain the app resource and work after the notebook view drops.
	clear.bindings[0].invoke()!
	assert fx_last(&host, .dispatch_action).ui_action == .clear_outputs
	interrupt.bindings[0].invoke()!
	drop_owned(clear)
	drop_owned(interrupt)
	drop_owned(cell_node)
	drop_owned(tab)
	drop_owned(weak)
	drop_owned(project)
	assert host.resource.strong_count() == 1
	fx_assert_released(&host, @FN)
}

fn test_flags_empty_render_weak_language_and_unavailable_adapters() ! {
	host := fx_host()
	mut state := fx_state(host.resource.get())
	init(&host)!
	assert fx_count(&host, .register_project_item) == 0
	state.dev_env = true
	init(&host)!
	assert fx_count(&host, .register_project_item) == 1
	observer := FlagObserver{ host: host.clone() }
	observer.changed(false)!
	observer.changed(true)!
	assert fx_count(&host, .register_project_item) == 2
	editor := fx_editor(&host, []CellData{})!
	empty := editor.render_empty_state()
	weak := editor.downgrade()
	editor.refresh_language()!
	drop_owned(editor)
	assert weak.upgrade() == none
	fx_drain(&host)!
	assert empty.children.len == 2
	add := fx_find(&empty, 'empty-state-add-code') or { panic('button missing') }
	add.bindings[0].invoke()!
	drop_owned(add)
	drop_owned(empty)
	drop_owned(weak)
	drop_owned(observer)
	assert host.resource.strong_count() == 1
	fx_assert_released(&host, @FN)
	missing := placeholder_host()
	if _ := init(&missing) {
		assert false
	} else {
		assert err.msg().contains('NotebookFeatureFlag')
	}
}

struct ReleaseProbe {
mut:
	counter arc.Atomic[int]
}

fn release_probe(id u64) {
	mut probe := unsafe { &ReleaseProbe(voidptr(id)) }
	probe.counter.add(1)
	probe.counter.drop()
	unsafe { free(probe) }
}

fn test_optional_native_owner_clones_release_once_and_outlive_containers() {
	counter := arc.new_atomic(0)
	probe := &ReleaseProbe{ counter: counter.clone() }
	handle := native_handle(.project, 900, NativeResource{ id: unsafe { u64(voidptr(probe)) }, release: release_probe })
	optional := optional_handle(handle.clone())
	first := optional.get_clone() or { panic('first missing') }
	second := optional.get_clone() or { panic('second missing') }
	assert handle.owner.strong_count() == 4
	drop_owned(optional)
	assert handle.owner.strong_count() == 3
	drop_owned(handle)
	assert counter.load() == 0
	assert first.id == 900 && second.resource().id != 0
	drop_owned(first)
	assert counter.load() == 0
	drop_owned(second)
	assert counter.load() == 1
}

fn fx_get_cell(editor &NotebookEditor, id string) ?Cell { return editor.cell_by_id(&id) }

fn fx_track(resource &NativeResource, handle Handle) Handle {
	mut state := fx_state(resource)
	state.tracked << handle.clone()
	return handle
}

fn fx_assert_released(host &Host, label string) {
	state := fx_state(host.resource.get())
	for index in 0 .. state.handles.len {
		assert state.handles[index].owner.strong_count() == 1, '${label}: retained stable native ${state.handles[index].kind}/${state.handles[index].id}'
	}
	for index in 0 .. state.tracked.len {
		assert state.tracked[index].owner.strong_count() == 1, '${label}: retained native ${state.tracked[index].kind}/${state.tracked[index].id}'
	}
}

fn test_partial_construction_unavailable_releases_inputs_and_focus() {
	host := fx_host()
	state := fx_state(host.resource.get())
	for fail_after_focus in [false, true] {
		item := new_notebook_item(ProjectPath{ worktree_id: 7, path: 'book.ipynb' }, state.handles[1].clone(), NotebookData{}, 3, fx_track(host.resource.get(), fx_handle(.notebook, 88)))
		failing := Host{ resource: host.resource.clone(), create_entity: if fail_after_focus {
			fx_create
		} else {
			missing_create_entity
		} }
		if editor := new_editor(state.handles[0].clone(), item, failing) {
			drop_owned(editor)
			assert false
		} else {
			assert err.msg().contains('notebookui: connect')
		}
		assert host.resource.strong_count() == 1
		fx_assert_released(&host, @FN)
	}
}
