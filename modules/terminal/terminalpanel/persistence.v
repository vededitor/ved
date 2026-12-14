// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpanel

pub fn load(workspace &WeakNative, host Host, mut runtime Runtime) !TerminalPanel {
	owners := upgrade_native(workspace)
	if owners.values.len != 1 { return error('failed to read workspace') }
	panel := panel_new(&owners.values[0], host.clone())!
	effect(&host, Request{ op: .set_terminal_provider, weak: [clone_weak_native(workspace)], strong_panels: [clone_panel(&panel)] }) or {}
	mut core := panel.core.get()
	lock core.storage {
		core.storage.states[0].restoring = true
	}
	task := start_restore(workspace, &panel, true, mut runtime)
	lock core.storage {
		core.storage.states[0].restoration = [task]
	}
	return panel
}

pub fn finish_restoration(panel &TerminalPanel, restored bool, mut runtime Runtime) !Tasks {
	mut core := panel.core.get()
	lock core.storage {
		core.storage.states[0].restoring = false
	}
	host := panel_host(panel)
	all := panes(panel)!
	mut has_terminals := false
	for pane in all.values {
		view := pane_snapshot(&host, &pane)!
		if view.items.len > 0 {
			has_terminals = true
			break
		}
	}
	if restored || has_terminals { serialize(panel, mut runtime)! }
	notify(panel)!
	state := panel_snapshot(panel)
	if state.active && has_no_terminals(panel)! {
		mut cwd := Texts{}
		if ws := workspace_snapshot(&host, &state.workspace[0]) {
			cwd.values = ws.default_cwd.clone()
		}
		task := add_terminal_shell(panel, false, cwd, .always, mut runtime)!
		return Tasks{ values: [task] }
	}
	return Tasks{}
}

pub fn restore_serialized_state(workspace &WeakNative, panel &TerminalPanel, mut runtime Runtime) Task {
	return start_restore(workspace, panel, false, mut runtime)
}

fn start_restore(workspace &WeakNative, panel &TerminalPanel, finish bool, mut runtime Runtime) Task {
	return new_task(TaskState{ kind: .restore, target: [downgrade_panel(panel)], workspace: [clone_weak_native(workspace)], host: panel_host(panel), finish_restoration_on_end: finish }, mut runtime)
}

fn advance_restore(mut state TaskState, mut runtime Runtime) ! {
	if state.stage == 0 {
		ws := workspace_snapshot(&state.host, &state.workspace[0]) or {
			begin_cleanup(mut state)!
			return
		}
		keys := serialization_key(&ws, &state.host)!
		if ws.database_id == none || keys.values.len == 0 {
			begin_cleanup(mut state)!
			return
		}
		state.database_id = ws.database_id
		state.key = keys.values[0].clone()
		reply := call(&state.host, Request{ op: .read_kvp, texts: [state.key.clone()] }) or {
			state.host.log(err.msg())
			begin_cleanup(mut state)!
			return
		}
		state.pending = pending_from_reply(&reply)!
		state.stage = 1
		return
	}
	if state.stage == 1 {
		reply := poll_pending(mut state.pending, &state.host)!
		if reply.state == .pending { return }
		if reply.state == .failed {
			state.host.log(reply.error_text.clone())
			begin_cleanup(mut state)!
			return
		}
		if reply.texts.len == 0 {
			begin_cleanup(mut state)!
			return
		}
		decoded := call(&state.host, Request{ op: .decode_serialized_panel, texts: reply.texts.clone() }) or {
			state.host.log(err.msg())
			begin_cleanup(mut state)!
			return
		}
		if decoded.state == .failed {
			state.host.log(decoded.error_text.clone())
			begin_cleanup(mut state)!
			return
		}
		state.started_ns = state.host.monotonic_ns()
		ws := workspace_snapshot(&state.host, &state.workspace[0])!
		mut ids := []i64{}
		if id := state.database_id { ids << id }
		deserialized := call(&state.host, Request{ op: .deserialize_panel, texts: decoded.texts.clone(), handles: ws.project.clone(), weak: state.workspace.clone(), panels: state.target.clone(), ints: ids })!
		state.pending = pending_from_reply(&deserialized)!
		state.stage = 2
		return
	}
	if state.stage == 2 {
		reply := poll_pending(mut state.pending, &state.host)!
		if reply.state == .pending { return }
		if reply.state == .failed {
			state.host.log(reply.error_text.clone())
		} else {
			state.restored = reply.integer > 0
			elapsed := state.host.monotonic_ns() - state.started_ns
			state.host.log('terminal panel: restored ${reply.integer} serialized terminal(s) in ${state.host.duration_debug(elapsed)}')
		}
		begin_cleanup(mut state)!
		return
	}
	if state.stage == 3 {
		reply := poll_pending(mut state.pending, &state.host)!
		if reply.state == .pending { return }
		if reply.state == .failed { state.host.log(reply.error_text.clone()) }
		mark_new_terminals_after_cleanup(state)!
		focus_restored_panel(state)!
		finish_restore_task(mut state, mut runtime)!
		return
	}
	if state.stage == 4 {
		focus_restored_panel(state)!
		finish_restore_task(mut state, mut runtime)!
		return
	}
	if state.stage == 5 {
		outcome := task_outcome(&state.children[0])
		if outcome.kind == .pending { return }
		if outcome.kind == .failed { state.host.log(outcome.error_text.clone()) }
		state.outcome = Outcome{ kind: .success, flag: state.restored }
	}
}

fn begin_cleanup(mut state TaskState) ! {
	ws := workspace_snapshot(&state.host, &state.workspace[0])!
	panels := upgrade_panel(&state.target[0])
	if panels.values.len == 0 || ws.database_id == none {
		state.stage = 4
		return
	}
	all := panes(&panels.values[0])!
	mut alive := []u64{}
	for pane in all.values {
		view := pane_snapshot(&state.host, &pane)!
		for item in view.items { alive << item.item_id }
	}
	state.alive_ids = alive.clone()
	mut ids := []i64{}
	if id := ws.database_id { ids << id }
	reply := call(&state.host, Request{ op: .cleanup_terminals, ints: ids, ids: alive.clone() })!
	state.pending = pending_from_reply(&reply)!
	state.stage = 3
}

fn mark_new_terminals_after_cleanup(state &TaskState) ! {
	panels := upgrade_panel(&state.target[0])
	if panels.values.len == 0 { return }
	all := panes(&panels.values[0])!
	mut views := []Native{}
	for pane in all.values {
		snapshot := pane_snapshot(&state.host, &pane)!
		for item in snapshot.items {
			if item.item_id !in state.alive_ids && (item.is_terminal || item.acts_as_terminal) && item.view.len == 1 {
				views << clone_native(&item.view[0])
			}
		}
	}
	for view in views {
		effect(&state.host, Request{ op: .mark_needs_serialize, handles: [clone_native(&view)] })!
	}
}

fn focus_restored_panel(state &TaskState) ! {
	ws := workspace_snapshot(&state.host, &state.workspace[0]) or { return }
	if ws.has_modal || ws.active_item.len != 0 || !ws.dock_open { return }
	panels := upgrade_panel(&state.target[0])
	if panels.values.len == 0 { return }
	panel_state := panel_snapshot(&panels.values[0])
	effect(&state.host, Request{ op: .focus_active_item, handles: panel_state.active_pane.clone() }) or {}
}

fn finish_restore_task(mut state TaskState, mut runtime Runtime) ! {
	if state.finish_restoration_on_end {
		panels := upgrade_panel(&state.target[0])
		if panels.values.len == 1 {
			children := finish_restoration(&panels.values[0], state.restored, mut runtime)!
			if children.values.len == 1 {
				state.children = children.values.clone()
				state.stage = 5
				return
			}
		}
	}
	state.outcome = Outcome{ kind: .success, flag: state.restored }
}

pub fn serialize(panel &TerminalPanel, mut runtime Runtime) ! {
	state := panel_snapshot(panel)
	if state.restoring { return }
	host := panel_host(panel)
	ws := workspace_snapshot(&host, &state.workspace[0]) or { return }
	keys := serialization_key(&ws, &host)!
	if keys.values.len == 0 { return }
	task := new_task(TaskState{ kind: .serialize, target: [downgrade_panel(panel)], host: host.clone(), key: keys.values[0].clone() }, mut runtime)
	mut core := panel.core.get()
	lock core.storage {
		core.storage.states[0].pending_serialization = [task]
	}
}

fn advance_serialization(mut state TaskState) ! {
	if state.stage == 0 {
		reply := call(&state.host, Request{ op: .timer, ints: [i64(50)] })!
		state.pending = pending_from_reply(&reply)!
		state.stage = 1
		return
	}
	reply := poll_pending(mut state.pending, &state.host)!
	if reply.state == .pending { return }
	if reply.state == .failed {
		state.host.log(reply.error_text.clone())
		state.outcome = Outcome{ kind: .absent }
		return
	}
	if state.stage == 1 {
		panels := upgrade_panel(&state.target[0])
		if panels.values.len == 0 {
			state.outcome = Outcome{ kind: .absent }
			return
		}
		panel_state := panel_snapshot(&panels.values[0])
		serialized := call(&state.host, Request{
			op:      .serialize_pane_group
			handles: [
				clone_native(&panel_state.center[0]),
				clone_native(&panel_state.active_pane[0]),
			]
		})!
		encoded := call(&state.host, Request{ op: .encode_serialized_panel, texts: serialized.texts.clone(), flag: false })!
		if encoded.state == .failed {
			state.host.log(encoded.error_text.clone())
			state.outcome = Outcome{ kind: .success }
			return
		}
		mut texts := [state.key.clone()]
		for value in encoded.texts { texts << value.clone() }
		written := call(&state.host, Request{ op: .write_kvp, texts: texts })!
		state.pending = pending_from_reply(&written)!
		state.provider_panel = [clone_panel(&panels.values[0])]
		state.stage = 2
		return
	}
	state.outcome = Outcome{ kind: .success }
}
