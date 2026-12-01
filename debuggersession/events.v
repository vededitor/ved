// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

fn handle_stopped_event_state(mut state State, event &DapEvent, host &Host, target &WeakSession) {
	push_history_state(mut state)
	state_stopped(mut state)
	// session.rs:L1467
	// Source TODO(debugger): Avoid the breakpoint-store clone. Here the store is
	// borrowed under the Session lock; the pending verification task keeps it weakly.
	if state.running.len > 0 && state.running[0].tmp_breakpoint.len > 0 {
		path := state.running[0].tmp_breakpoint[0].path.clone()
		state.running[0].tmp_breakpoint.clear()
		assert state.breakpoint_store.len == 1
		task := running_send_breakpoints_from_path(&state.running[0], path, .toggled, &state.breakpoint_store[0], state.id, host)
		detach_task(task)
	}
	if opt_false(event.all_threads_stopped) || !event.thread_id.present {
		thread_states_stop_all(mut state.active_snapshot.thread_states)
		invalidate_type_state(mut state, CommandKind.stack_trace.str())
	}
	// session.rs:L1489-L1490
	// Even after stopping every thread, record the event's thread ID in our own state.
	if event.thread_id.present {
		thread_states_process_stop(mut state.active_snapshot.thread_states, ThreadId{ value: event.thread_id.value })
		command := new_command(.stack_trace, Arguments{ thread_id: event.thread_id.value }, true)
		invalidate_key_state(mut state, &command, host)
	}
	invalidate_generic_state(mut state, host)
	state.active_snapshot.threads.clear()
	state.active_snapshot.thread_ids.clear()
	state.active_snapshot.variables.clear()
	mut focus := event.thread_id
	if opt_false(event.preserve_focus_hint) { focus = OptI64{} }
	emit(host, target, SessionEvent{ kind: .stopped, thread_id: focus })
	emit(host, target, SessionEvent{ kind: .invalidate_inline_value })
	notify(host, target)
}

pub fn handle_stopped_event(session &Session, event DapEvent) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		handle_stopped_event_state(mut core.storage.values[0], &event, &core.host, &target)
	}
}

fn handle_dap_event_state(mut state State, event &DapEvent, host &Host, target &WeakSession) {
	match event.kind {
		.initialized {
			if host.debug_assertions {
				panic('Initialized event should have been handled in LocalMode')
			}
		}
		.stopped { handle_stopped_event_state(mut state, event, host, target) }
		.continued {
			// session.rs:L1529
			// DAP treats an absent all_threads_continued field as true.
			if opt_true(event.all_threads_continued) {
				thread_states_continue_all(mut state.active_snapshot.thread_states)
				clear_active_debug_line_state(&state, host)
			} else {
				thread_states_process_continue(mut state.active_snapshot.thread_states, ThreadId{ value: event.thread_id.value })
			}
			// session.rs:L1540
			// TODO(debugger): Restrict generic invalidation to events continuing all threads.
			invalidate_generic_state(mut state, host)
		}
		.exited { clear_active_debug_line_state(&state, host) }
		.terminated {
			task := shutdown_state(mut state, host, target)
			detach_task(task)
		}
		.thread {
			match event.reason {
				'started' {
					thread_states_process_continue(mut state.active_snapshot.thread_states, ThreadId{ value: event.thread_id.value })
				}
				'exited' {
					thread_states_process_exit(mut state.active_snapshot.thread_states, ThreadId{ value: event.thread_id.value })
				}
				else {
					debug := sync_call(host, Request{
						op:    .debug_format
						texts: [
							'thread_event_reason',
							event.reason.clone(),
						]
					})
					log_message(host, .error, 'Unhandled thread event reason ${debug.result}')
				}
			}
			command := new_command(.threads, Arguments{}, true)
			invalidate_key_state(mut state, &command, host)
			notify(host, target)
		}
		.output {
			if event.output.category.len > 0 && event.output.category[0] == 'telemetry' { return }
			push_output_state(mut state, event.output.clone())
			notify(host, target)
		}
		.breakpoint {
			effect(host, Request{ op: .update_session_breakpoint, handles: state.breakpoint_store.clone(), numbers: [state.id], texts: [event.reason.clone()], replies: [Reply{ breakpoints: [event.breakpoint.clone()] }] })
		}
		.module_event {
			match event.reason {
				'new' { state.active_snapshot.modules << event.module_value.clone() }
				'changed' {
					for i, module_value in state.active_snapshot.modules {
						if dap_id_equal(&module_value.id, &event.module_value.id) {
							state.active_snapshot.modules[i] = event.module_value.clone()
							break
						}
					}
				}
				'removed' {
					mut retained := []DapModule{}
					for module_value in state.active_snapshot.modules {
						if !dap_id_equal(&module_value.id, &event.module_value.id) {
							retained << module_value.clone()
						}
					}
					state.active_snapshot.modules = retained.clone()
				}
				else {}
			}
			// session.rs:L1605-L1606
			// TODO(debugger): Send module invalidation only to downstream clients.
			// Keep the source's local Modules command invalidation disabled here.
		}
		.loaded_source {
			command := new_command(.loaded_sources, Arguments{}, true)
			invalidate_key_state(mut state, &command, host)
		}
		.capabilities {
			merged := sync_call(host, Request{
				op:           .merge_capabilities
				capabilities: [
					state.capabilities.clone(),
					event.capabilities.clone(),
				]
			})
			assert merged.capabilities.len == 1
			state.capabilities = merged.capabilities[0].clone()
			// session.rs:L1614
			// The adapter may have enabled new exception filters or disabled existing ones.
			mut recent := map[string]ExceptionFilter{}
			for filter in state.capabilities.exception_breakpoint_filters {
				recent[filter.filter] = filter.clone()
			}
			mut keys := recent.keys()
			keys.sort()
			for key in keys {
				filter := recent[key].clone()
				if key !in state.exception_breakpoints {
					state.exception_breakpoints[key] = ExceptionEntry{ filter: filter.clone(), enabled: opt_false(filter.default_enabled) }
				}
			}
			// session.rs:L1634
			// Remove exception filters that no longer exist.
			old := state.exception_breakpoints.keys()
			for key in old { if key !in recent { state.exception_breakpoints.delete(key) } }
			if state.running.len > 0 && state.running[0].is_started {
				send_exception_breakpoints_state(&state, host)
			}
			notify(host, target)
		}
		.memory, .process, .progress_end, .progress_start, .progress_update, .invalidated {}
		.other {
			if event.other_event == 'launchBrowserInCompanion' {
				parsed := parse_launch_browser(event.body, host) or {
					log_message(host, .error, 'failed to deserialize launchBrowserInCompanion event')
					return
				}
				launch_browser_state(mut state, parsed, host, target)
			} else if event.other_event == 'killCompanionBrowser' {
				parsed := parse_kill_browser(event.body, host) or {
					log_message(host, .error, 'failed to deserialize killCompanionBrowser event')
					return
				}
				kill_browser_state(&state, parsed, host)
			}
		}
	}
}

pub fn handle_dap_event(session &Session, event DapEvent) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		handle_dap_event_state(mut core.storage.values[0], &event, &core.host, &target)
	}
}

pub fn dap_id_equal(a &DapId, b &DapId) bool {
	if a.is_string != b.is_string { return false }
	if a.is_string { return a.text == b.text }
	return a.number == b.number
}
