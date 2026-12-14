// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpanel

@[markused]
pub fn (mut runtime Runtime) drop() { release_runtime(mut runtime) }

// Executor shutdown cancels its queued futures before dropping the queue. This
// also breaks the temporary panel -> serialization future -> panel retention
// after the source's weak upgrade and before the background write completes.
fn release_runtime(mut runtime Runtime) {
	for scheduler in runtime.schedulers { close_scheduler(&scheduler) }
	for weak in runtime.queue {
		owners := upgrade_task(&weak)
		if owners.values.len == 1 { cancel_task(&owners.values[0]) }
	}
	runtime.detached.clear()
	runtime.queue.clear()
	runtime.schedulers.clear()
}

pub fn cancel_task(task &Task) {
	mut state := task_snapshot(task)
	if state.outcome.kind != .pending { return }
	if state.counted {
		state.counted = false
		panels := upgrade_panel(&state.target[0])
		if panels.values.len == 1 {
			finish_pending_terminal(&panels.values[0]) or { state.host.log(err.msg()) }
		}
	}
	state.outcome = Outcome{ kind: .failed, error_text: 'terminal panel executor task was cancelled' }
	state.pending.receivers.clear()
	state.pending.ready.clear()
	state.waits.clear()
	state.children.clear()
	state.captures.clear()
	state.matches.clear()
	state.project.clear()
	state.factory.captures.clear()
	state.provider_panel.clear()
	state.senders.clear()
	save_task(task, &state)
}

// One foreground executor turn. New continuations run on the following turn.
pub fn poll_runtime(mut runtime Runtime) {
	for scheduler in runtime.schedulers { drain_cancellations(&scheduler) }
	mut old := runtime.queue.clone()
	runtime.queue.clear()
	for old.len > 0 {
		weak := old.pop_left()
		owners := upgrade_task(&weak)
		if owners.values.len == 1 {
			poll_task(&owners.values[0], mut runtime)
			outcome := task_outcome(&owners.values[0])
			if outcome.kind == .pending { runtime.queue << clone_weak_task(&weak) }
		}
	}
	mut retained := []Task{}
	for task in runtime.detached {
		outcome := task_outcome(&task)
		if outcome.kind == .pending {
			retained << clone_task(&task)
		} else if outcome.kind == .failed {
			state := task_snapshot(&task)
			state.host.log(outcome.error_text.clone())
		}
	}
	runtime.detached = retained
}

pub fn poll_task(task &Task, mut runtime Runtime) {
	mut state := task_snapshot(task)
	if state.outcome.kind != .pending { return }
	advance_task(mut state, mut runtime) or {
		if state.kind == .create_pane {
			state.host.log(err.msg())
			state.outcome = Outcome{ kind: .absent }
		} else if state.kind == .restore && state.finish_restoration_on_end {
			state.host.log(err.msg())
			state.restored = false
			finish_restore_task(mut state, mut runtime) or { state.outcome = Outcome{ kind: .absent } }
		} else {
			state.outcome = Outcome{ kind: .failed, error_text: err.msg() }
		}
	}
	if state.outcome.kind != .pending && state.counted {
		state.counted = false
		panels := upgrade_panel(&state.target[0])
		if panels.values.len == 1 {
			finish_pending_terminal(&panels.values[0]) or { state.host.log(err.msg()) }
			if state.outcome.kind == .terminal {
				serialize(&panels.values[0], mut runtime) or { state.host.log(err.msg()) }
			}
		}
	}
	if state.outcome.kind != .pending {
		state.pending.receivers.clear()
		state.pending.ready.clear()
		state.waits.clear()
		state.captures.clear()
		state.matches.clear()
		state.project.clear()
		state.project_weak.clear()
		state.factory.captures.clear()
		state.children.clear()
		state.provider_panel.clear()
		state.senders.clear()
	}
	save_task(task, &state)
}

fn advance_task(mut state TaskState, mut runtime Runtime) ! {
	match state.kind {
		.ready {}
		.add_dock_shell, .add_dock_task, .add_center, .replace, .create_pane {
			if state.stage == 0 {
				begin_factory(mut state)!
				return
			}
			reply := poll_pending(mut state.pending, &state.host)!
			if reply.state == .pending { return }
			finish_creation(mut state, &reply, mut runtime)!
		}
		.deferred_spawn { advance_deferred_spawn(mut state, mut runtime)! }
		.await_task {
			state.outcome = delivery_outcome(&state.deliveries[0])
		}
		.split, .activate_new_pane { advance_split(mut state)! }
		.restore { advance_restore(mut state, mut runtime)! }
		.serialize { advance_serialization(mut state)! }
		.provider { advance_provider(mut state, mut runtime)! }
		.deferred_activate {
			panels := upgrade_panel(&state.target[0])
			if panels.values.len == 1 {
				panel_state := panel_snapshot(&panels.values[0])
				ws := workspace_snapshot(&state.host, &panel_state.workspace[0]) or {
					state.outcome = Outcome{ kind: .absent }
					return
				}
				task := add_terminal_shell(&panels.values[0], false, Texts{ values: ws.default_cwd.clone() }, .always, mut runtime)!
				detach(task, mut runtime)
			}
			state.outcome = Outcome{ kind: .success }
		}
		.reveal_workspace {
			effect(&state.host, Request{
				op:   if state.force_local {
					Op.focus_panel
				} else {
					Op.open_panel
				}
				weak: state.workspace.clone()
			}) or {}
			state.outcome = Outcome{ kind: .success }
		}
	}
}

fn advance_deferred_spawn(mut state TaskState, mut runtime Runtime) ! {
	if state.stage == 0 {
		matches := TerminalMatches{ values: state.matches.clone() }
		waits := wait_for_terminals_tasks(&matches, &state.host)!
		state.waits = waits.values.clone()
		state.stage = 1
		return
	}
	if state.stage == 1 {
		mut all_ready := true
		for mut wait in state.waits {
			if wait.ready.len == 1 && wait.ready[0].state != .pending { continue }
			reply := poll_pending(mut wait, &state.host)!
			if reply.state == .pending {
				all_ready = false
			} else {
				wait.ready = [reply.clone()]
				wait.receivers.clear()
			}
		}
		if !all_ready { return }
		panels := upgrade_panel(&state.target[0])
		if panels.values.len != 1 { return error('oneshot sender was cancelled') }
		if state.task.use_new_terminal {
			child := spawn_in_new_terminal(&panels.values[0], state.task.clone(), mut runtime)!
			state.children = [child]
		} else {
			child := replace_terminal(&panels.values[0], state.task.clone(), &state.captures[0], state.item_index, &state.captures[1], mut runtime)!
			state.children = [child]
		}
		state.stage = 2
		return
	}
	state.outcome = task_outcome(&state.children[0])
	if state.outcome.kind != .pending { send_outcome(&state.senders[0], &state.outcome) }
}

fn advance_split(mut state TaskState) ! {
	outcome := task_outcome(&state.children[0])
	if outcome.kind == .pending { return }
	if outcome.kind != .pane || outcome.panes.len != 1 {
		state.outcome = Outcome{ kind: .absent }
		return
	}
	panels := upgrade_panel(&state.target[0])
	if panels.values.len == 0 {
		state.outcome = Outcome{ kind: .absent }
		return
	}
	panel_state := panel_snapshot(&panels.values[0])
	source_pane := if state.kind == .activate_new_pane {
		clone_native(&panel_state.active_pane[0])
	} else {
		clone_native(&state.captures[0])
	}
	effect(&state.host, Request{
		op:        .group_split
		handles:   [
			clone_native(&panel_state.center[0]),
			source_pane,
			clone_native(&outcome.panes[0]),
		]
		direction: state.direction
	})!
	focus_pane(&state.host, &outcome.panes[0])!
	state.outcome = Outcome{ kind: .success }
}

fn advance_provider(mut state TaskState, mut runtime Runtime) ! {
	if state.stage == 0 {
		child := spawn_task(&state.provider_panel[0], &state.task, mut runtime)!
		state.children = [child]
		state.stage = 1
		return
	}
	if state.stage == 1 {
		outcome := task_outcome(&state.children[0])
		if outcome.kind == .pending { return }
		if outcome.kind == .failed {
			state.outcome = outcome.clone()
			return
		}
		if outcome.terminal.len == 0 {
			state.outcome = Outcome{ kind: .absent }
			return
		}
		terminals := upgrade_native(&outcome.terminal[0])
		if terminals.values.len == 0 {
			state.outcome = Outcome{ kind: .absent }
			return
		}
		reply := call(&state.host, Request{ op: .wait_terminal_task, handles: terminals.values.clone() })!
		state.pending = pending_from_reply(&reply)!
		state.stage = 2
		return
	}
	reply := poll_pending(mut state.pending, &state.host)!
	if reply.state == .pending { return }
	if reply.state == .failed {
		state.outcome = Outcome{ kind: .failed, error_text: reply.error_text.clone() }
		return
	}
	if status := reply.exit_status {
		state.outcome = Outcome{ kind: .success, exit_status: status }
	} else {
		state.outcome = Outcome{ kind: .absent }
	}
}
