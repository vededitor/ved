// SPDX-License-Identifier: GPL-3.0-or-later
module notebookui

pub fn default_kernel_specification() KernelSpecification {
	return KernelSpecification{
		kind:         .jupyter
		name:         'python3'
		path:         'python3'
		display_name: 'Python 3'
		language:     'python'
		argv:         [
			'python3',
			'-m',
			'ipykernel_launcher',
			'-f',
			'{connection_file}',
		]
	}
}

pub fn (editor &NotebookEditor) launch_kernel() ! {
	current := editor.kernel_specification()
	defer { drop_owned(current) }
	if specification := current.get_clone() {
		editor.launch_kernel_with_spec(specification)!
		return
	}
	host := editor.host()
	active := host.active_spec(host.resource.get(), editor.inner.get().worktree_id)!
	defer { drop_owned(active) }
	if specification := active.get_clone() {
		editor.launch_kernel_with_spec(specification)!
	} else {
		editor.launch_kernel_with_spec(default_kernel_specification())!
	}
}

pub fn (editor &NotebookEditor) launch_kernel_with_spec(specification KernelSpecification) ! {
	host := editor.host()
	project_info := host.project_info(host.resource.get(), editor.project())!
	defer { drop_owned(project_info) }
	worktree_path := host.worktree_path(host.resource.get(), editor.project(), editor.inner.get().worktree_id)!
	working_directory := if worktree_path.found {
		worktree_path.text.clone()
	} else {
		host.temporary_directory(host.resource.get())!
	}
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	core.state.specification = optional_kernel_specification(specification.clone())
	core.gate.mutex.unlock()
	candidate := KernelMetadata{ found: true, name: specification.name.clone(), display_name: specification.display_name.clone(), language: OptionalText{ found: true, text: specification.language.clone() } }
	if metadata := host.convert_kernel_metadata(host.resource.get(), &candidate) {
		item := editor.notebook_item()
		defer { drop_owned(item) }
		item.set_kernel_metadata(metadata)
		host.emit(Command{ action: .emit_item, target: item.entity().clone() })!
	}
	launch_spec := if specification.kind == .python_environment {
		host.as_local_spec(host.resource.get(), &specification)!
	} else {
		specification.clone()
	}
	launch_task := host.start_kernel(LaunchKernel{ specification: launch_spec, entity_id: editor.entity().id, working_directory: working_directory, filesystem: project_info.filesystem.clone(), project: editor.project().clone(), view: editor.clone() })!
	completion := host.schedule(host.resource.get(), Job{ kind: .launch_kernel, host: host.clone(), view: editor.downgrade(), task: launch_task })!
	editor.set_kernel(Kernel{ kind: .starting, starting: completion })
	editor.notify()!
}

pub fn (editor &NotebookEditor) change_kernel(specification KernelSpecification) ! {
	host := editor.host()
	kernel := editor.kernel()
	defer { drop_owned(kernel) }
	if running := kernel.running_clone() {
		defer { drop_owned(running) }
		task := host.force_shutdown(host.resource.get(), &running)!
		host.emit(Command{ action: .detach_task, target: task })!
	}
	mut core := unsafe { editor.inner.get() }
	core.gate.mutex.lock()
	core.state.execution_requests.clear()
	core.gate.mutex.unlock()
	editor.launch_kernel_with_spec(specification)!
}

pub fn (editor &NotebookEditor) restart_kernel() ! {
	current := editor.kernel_specification()
	defer { drop_owned(current) }
	if specification := current.get_clone() {
		host := editor.host()
		kernel := editor.kernel()
		defer { drop_owned(kernel) }
		if running := kernel.running_clone() {
			defer { drop_owned(running) }
			task := host.force_shutdown(host.resource.get(), &running)!
			host.emit(Command{ action: .detach_task, target: task })!
		}
		editor.set_kernel(Kernel{ kind: .restarting })
		editor.notify()!
		editor.launch_kernel_with_spec(specification)!
	}
}

pub fn (editor &NotebookEditor) interrupt_kernel() ! {
	kernel := editor.kernel()
	defer { drop_owned(kernel) }
	if running := kernel.running_clone() {
		defer { drop_owned(running) }
		host := editor.host()
		message := host.interrupt_message(host.resource.get())!
		host.send_message(host.resource.get(), &running, &message) or {}
		editor.notify()!
	}
}

pub fn (editor &NotebookEditor) kernel_status() !KernelStatus {
	kernel := editor.kernel()
	defer { drop_owned(kernel) }
	return match kernel.kind {
		.running {
			running := kernel.running_clone() or { return error('notebookui: running kernel has no native owner') }
			defer { drop_owned(running) }
			host := editor.host()
			host.kernel_status(host.resource.get(), &running)!
		}
		.starting { KernelStatus.starting }
		.errored_launch { KernelStatus.error }
		.shutting_down { KernelStatus.shutting_down }
		.shutdown { KernelStatus.shutdown }
		.restarting { KernelStatus.restarting }
	}
}

pub fn (editor &NotebookEditor) execute_cell(id string) ! {
	cell := editor.cell_by_id(&id) or { return }
	defer { drop_owned(cell) }
	if cell.kind != .code { return }
	host := editor.host()
	info := host.cell_info(host.resource.get(), &cell.entity)!
	defer { drop_owned(info) }
	code := if info.singleton { info.text.clone() } else { '' }
	message := host.execute_message(host.resource.get(), &code)!
	message_id := message.msg_id.clone()
	kernel := editor.kernel()
	defer { drop_owned(kernel) }
	mut failure := ''
	match kernel.kind {
		.running {
			running := kernel.running_clone() or { return error('notebookui: running kernel has no native owner') }
			defer { drop_owned(running) }
			host.send_message(host.resource.get(), &running, &message) or {
				failure = 'failed to send execute request to kernel (the kernel process may have died): ${err.msg()}'
			}
		}
		.starting { failure = 'the kernel is still starting' }
		.errored_launch { failure = 'the kernel failed to launch: ${kernel.error_text}' }
		.shutting_down, .shutdown { failure = 'the kernel is shut down' }
		.restarting { failure = 'the kernel is restarting' }
	}
	if target := editor.cell_by_id(&id) {
		defer { drop_owned(target) }
		if target.kind == .code {
			host.emit(Command{ action: .clear_cell_outputs, target: target.entity.clone() })!
			if failure.len > 0 {
				host.emit(Command{ action: .show_kernel_error, target: target.entity.clone(), text: failure.clone() })!
			} else {
				host.emit(Command{ action: .start_execution, target: target.entity.clone() })!
			}
			host.emit(Command{ action: .notify_cell, target: target.entity.clone() })!
		}
	}
	if failure.len > 0 {
		host.report('notebook: cannot execute cell: ${failure}')
	} else {
		mut core := unsafe { editor.inner.get() }
		core.gate.mutex.lock()
		core.state.execution_requests[message_id.clone()] = id.clone()
		core.gate.mutex.unlock()
	}
}

pub fn (editor &NotebookEditor) execution_request_count() int {
	core := editor.inner.get()
	core.gate.mutex.lock()
	count := core.state.execution_requests.len
	core.gate.mutex.unlock()
	return count
}

pub fn (editor &NotebookEditor) route(message &Message) ! {
	host := editor.host()
	kernel := editor.kernel()
	defer { drop_owned(kernel) }
	// Handle kernel status updates (these are broadcast to all).
	if message.kind == .status {
		if running := kernel.running_clone() {
			defer { drop_owned(running) }
			host.emit(Command{ action: .set_execution_state, target: running.clone(), text: message.execution_state.clone() })!
		}
		editor.notify()!
	}
	if message.kind == .kernel_info_reply {
		if running := kernel.running_clone() {
			defer { drop_owned(running) }
			host.emit(Command{ action: .set_kernel_info, target: running.clone(), message: message.clone() })!
		}
		if language_info := host.convert_language_info(host.resource.get(), &message.language_info_json) {
			item := editor.notebook_item()
			defer { drop_owned(item) }
			item.set_language_info(language_info)
			host.emit(Command{ action: .emit_item, target: item.entity().clone() })!
		}
		editor.notify()!
	}
	// Handle cell-specific messages.
	if message.parent_id.found {
		core := editor.inner.get()
		core.gate.mutex.lock()
		mut id := OptionalText{}
		if message.parent_id.text in core.state.execution_requests {
			id = OptionalText{ found: true, text: core.state.execution_requests[message.parent_id.text].clone() }
		}
		core.gate.mutex.unlock()
		if id.found {
			if cell := editor.cell_by_id(&id.text) {
				defer { drop_owned(cell) }
				if cell.kind == .code {
					host.emit(Command{ action: .handle_cell_message, target: cell.entity.clone(), message: message.clone() })!
				}
			}
		}
	}
}

pub fn (editor &NotebookEditor) kernel_errored(message string) ! {
	editor.set_kernel(Kernel{ kind: .errored_launch, error_text: message })
	editor.notify()!
}
