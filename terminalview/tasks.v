// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

pub fn terminal_view_deploy(workspace &NativeHandle, local bool, mut host Host) ! {
	paths := default_working_directory(workspace, mut host)!
	receiver := reply_handle(host.call(HostCall{ kind: .add_center_terminal, handles: [clone_native(workspace)], factory: [DeploymentFactory{ local: local, paths: paths.values.clone() }] })!)!
	host.detached << new_task(Work{ kind: .deploy, receiver: [receiver] })
}

// The terminal-panel adapter invokes this source-local factory for its project.
pub fn start_deployed_terminal(factory &DeploymentFactory, project &NativeHandle, mut host Host) !NativeHandle {
	if factory.local {
		return reply_handle(host.call(HostCall{ kind: .begin_create_local, handles: [clone_native(project)] })!)
	}
	return reply_handle(host.call(HostCall{ kind: .begin_create_shell, handles: [clone_native(project)], paths: factory.paths.clone() })!)
}

pub fn terminal_view_clone_on_split(view &TerminalView, workspace_id ?u64, mut host Host) !AsyncTask {
	return clone_with_project(upgrade_native(&view.project), view, workspace_id, mut host)
}

fn clone_with_project(projects []NativeHandle, view &TerminalView, workspace_id ?u64, mut host Host) !AsyncTask {
	defer { drop_owned(projects) }
	if projects.len == 0 { return ready_task() }
	project := host.call(HostCall{ kind: .project_snapshot, handles: [clone_native(&projects[0])] })!
	if project.projects.len == 0 { return error('missing project snapshot for terminal clone') }
	receiver := reply_handle(host.call(HostCall{
		kind:    .begin_clone_terminal
		handles: [
			clone_native(&projects[0]),
			clone_native(&view.terminal),
		]
		paths:   project.projects[0].active_project_directory.clone()
	})!)!
	return new_task(Work{ kind: .clone_split, receiver: [receiver], view: view.self_handle.clone(), workspace_id: workspace_id })
}

pub fn terminal_view_serialized_item_kind() string { return 'Terminal' }

pub fn terminal_view_cleanup(workspace_id u64, alive_items []u64, mut host Host) !AsyncTask {
	receiver := reply_handle(host.call(HostCall{ kind: .begin_cleanup, ids: alive_items, count: workspace_id, texts: ['terminals'] })!)!
	return new_task(Work{ kind: .cleanup, receiver: [receiver] })
}

pub fn terminal_view_serialize(mut view TerminalView, item_id u64, mut host Host) !Tasks {
	terminal := host.read_terminal(&view.terminal)!
	if terminal.task.len > 0 || !view.needs_serialize { return Tasks{} }
	workspace_id := view.workspace_id or { return Tasks{} }
	view.needs_serialize = false
	mut work := Work{ kind: .serialize, workspace_id: workspace_id, item_id: item_id, title: view.custom_title.clone(), paths: terminal.working_directory.clone() }
	start_serialization(mut work, mut host)!
	return Tasks{ values: [new_task(work)] }
}

fn start_serialization(mut work Work, mut host Host) ! {
	workspace_id := work.workspace_id or { return error('serialization requires a workspace id') }
	if work.paths.len > 0 {
		work.phase = 0
		work.receiver = [reply_handle(host.call(HostCall{
			kind:  .begin_save_cwd
			ids:   [
				work.item_id,
				workspace_id,
			]
			paths: work.paths.clone()
		})!)!]
	} else {
		start_title_save(mut work, mut host)!
	}
}

fn start_title_save(mut work Work, mut host Host) ! {
	workspace_id := work.workspace_id or { return error('serialization requires a workspace id') }
	work.phase = 1
	work.receiver = [reply_handle(host.call(HostCall{
		kind:  .begin_save_title
		ids:   [
			work.item_id,
			workspace_id,
		]
		texts: work.title.clone()
	})!)!]
}

pub fn terminal_view_should_serialize(view &TerminalView, _ ItemEvent) bool {
	return view.needs_serialize
}

pub fn terminal_view_deserialize(project NativeHandle, workspace WeakNative, workspace_id u64, item_id u64, mut _host Host) !AsyncTask {
	return new_task(Work{ kind: .deserialize, project: [clone_native(&project)], workspace: [clone_weak_native(&workspace)], workspace_id: workspace_id, item_id: item_id })
}

fn start_deserialization(mut work Work, mut host Host) ! {
	// The source window.spawn body starts on its first executor poll.
	workspace_id := work.workspace_id or { return error('deserialization requires a workspace id') }
	if host.ui_available {
		cwd_reply := host.call(HostCall{ kind: .db_get_cwd, ids: [work.item_id, workspace_id] }) or {
			log_error(err.msg(), mut host)
			HostReply{}
		}
		if cwd_reply.paths.len > 0 && cwd_reply.paths[0].bytes.len > 0 {
			work.paths = cwd_reply.paths.clone()
		} else {
			fallback := directory_from_weak(upgrade_native(&work.workspace[0]), mut host)!
			work.paths = fallback.values.clone()
		}
		title_reply := host.call(HostCall{ kind: .db_get_title, ids: [work.item_id, workspace_id] }) or {
			log_error(err.msg(), mut host)
			HostReply{}
		}
		if title_reply.texts.len > 0 && unicode_trim(&title_reply.texts[0]).len > 0 {
			work.title = title_reply.texts.clone()
		}
	}
	work.receiver = [reply_handle(host.call(HostCall{ kind: .begin_create_shell, handles: work.project.clone(), paths: work.paths.clone() })!)!]
	work.phase = 1
}

fn directory_from_weak(workspaces []NativeHandle, mut host Host) !Paths {
	defer { drop_owned(workspaces) }
	if workspaces.len == 0 { return Paths{} }
	return default_working_directory(&workspaces[0], mut host)
}

pub fn terminal_view_added_to_workspace(mut view TerminalView, workspace &NativeHandle, mut host Host) ! {
	terminal := host.read_terminal(&view.terminal)!
	if terminal.task.len > 0 { return }
	reply := host.call(HostCall{ kind: .workspace_database_id, handles: [clone_native(workspace)] })!
	if new_id := reply.optional_id {
		if old_id := view.workspace_id {
			host_effect(HostCall{ kind: .log_debug, texts: ['Updating workspace id for the terminal, old: ${old_id}, new: ${new_id}'] }, mut host)!
			receiver := reply_handle(host.call(HostCall{
				kind: .begin_update_workspace_id
				ids:  [
					new_id,
					old_id,
					view.self_handle[0].id,
				]
			})!)!
			host.detached << new_task(Work{ kind: .update_workspace, receiver: [receiver] })
		}
	}
	view.workspace_id = reply.optional_id
}

pub fn poll_task(task &AsyncTask, mut host Host) !WorkStatus {
	mut core := task.core.get()
	lock core.state {
		if core.state.values[0].status != .pending { return core.state.values[0].status }
		advance_work(mut core.state.values[0], mut host) or {
			core.state.values[0].error_text = err.msg()
			finish_work(mut core.state.values[0], .failed)
		}
		return core.state.values[0].status
	}
}

fn advance_work(mut work Work, mut host Host) ! {
	if work.kind == .rename_blur {
		run_rename_blur(upgrade_view(&work.view[0]), work, mut host)!
		finish_work(mut work, .done)
		return
	}
	if work.kind == .split_drop {
		run_split_drop(mut work, mut host)!
		finish_work(mut work, .done)
		return
	}
	if work.kind == .deserialize && work.phase == 0 { start_deserialization(mut work, mut host)! }
	if work.receiver.len == 0 { return error('pending terminal task has no native receiver') }
	reply := host.call(HostCall{ kind: .poll_native_task, handles: work.receiver.clone() }) or {
		if work.kind in [.clone_split, .deploy] {
			log_error(err.msg(), mut host)
			finish_work(mut work, .done)
			return
		}
		return err
	}
	if reply.pending { return }
	work.receiver.clear()
	match work.kind {
		.clone_split { complete_clone(upgrade_view(&work.view[0]), mut work, &reply, mut host)! }
		.deserialize { complete_deserialize(mut work, &reply, mut host)! }
		.serialize {
			if work.phase == 0 {
				start_title_save(mut work, mut host)!
				return
			}
		}
		.native_search { work.result_matches = reply.matches.clone() }
		else {}
	}
	finish_work(mut work, .done)
}

fn complete_clone(views []ViewRef, mut work Work, reply &HostReply, mut host Host) ! {
	defer { drop_owned(views) }
	if views.len == 0 || !host.ui_available { return }
	if reply.handles.len != 1 { return error('terminal clone did not return a terminal owner') }
	core := views[0].core.get()
	rlock core.state {
		work.result_views = [new_view(clone_native(&reply.handles[0]), clone_weak_native(&core.state.values[0].workspace), work.workspace_id, clone_weak_native(&core.state.values[0].project), mut host)!]
	}
}

fn complete_deserialize(mut work Work, reply &HostReply, mut host Host) ! {
	if !host.ui_available { return error('terminal view window has closed') }
	if reply.handles.len != 1 { return error('terminal creation did not return a terminal owner') }
	view := new_view(clone_native(&reply.handles[0]), clone_weak_native(&work.workspace[0]), work.workspace_id, downgrade_native(&work.project[0]), mut host)!
	if work.title.len > 0 { restore_title(&view, &work.title) }
	work.result_views = [view]
}

fn restore_title(view &ViewRef, title &[]string) {
	mut core := view.core.get()
	lock core.state {
		core.state.values[0].custom_title = title.clone()
	}
}

fn run_rename_blur(views []ViewRef, work &Work, mut host Host) ! {
	defer { drop_owned(views) }
	if views.len == 0 || work.editor.len == 0 { return }
	mut core := views[0].core.get()
	lock core.state {
		if core.state.values[0].rename_editor.len == 0 || core.state.values[0].rename_editor[0].id != work.editor[0].id {
			return
		}
		if !terminal_view_rename_editor_is_focused(&core.state.values[0], mut host)! {
			terminal_view_finish_renaming(mut core.state.values[0], false, mut host)!
		}
	}
}

fn finish_work(mut work Work, status WorkStatus) {
	work.status = status
	work.receiver.clear()
	work.view.clear()
	work.workspace.clear()
	work.project.clear()
	work.panel.clear()
	work.source_pane.clear()
	work.this_pane.clear()
	work.new_pane.clear()
	work.editor.clear()
	work.paths.clear()
	work.title.clear()
}

pub fn task_result(task &AsyncTask) TaskResult {
	core := task.core.get()
	rlock core.state {
		return TaskResult{ status: core.state.values[0].status, error_text: core.state.values[0].error_text.clone(), views: core.state.values[0].result_views.clone(), matches: core.state.values[0].result_matches.clone() }
	}
}

pub fn poll_detached(mut host Host) ! {
	mut pending := []AsyncTask{}
	for host.detached.len > 0 { pending << host.detached.pop() }
	for pending.len > 0 {
		task := pending.pop()
		status := poll_task(&task, mut host)!
		if status == .pending {
			host.detached << task
		} else {
			discard_task(task)
		}
	}
}

fn discard_task(task AsyncTask) { _ = task.core.strong_count() }
