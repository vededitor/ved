// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

import encoding.base64

fn opt_false(value OptBool) bool { return value.present && value.value }

fn opt_true(value OptBool) bool { return !value.present || value.value }

fn success(reply &Reply) bool { return reply.state != .failed }

fn log_response(reply &Reply, host &Host) bool {
	if reply.state == .failed {
		log_message(host, .error, reply.error)
		return false
	}
	return true
}

fn process_response(mut state State, data &TaskState, host &Host, target &WeakSession, response &Reply) Outcome {
	match data.callback {
		.identity {
			return Outcome{ ready: true, present: success(response), reply: response.clone() }
		}
		.empty {
			return Outcome{ ready: true, present: log_response(response, host), reply: response.clone() }
		}
		.manual_restart {
			if !log_response(response, host) {
				emit(host, target, SessionEvent{ kind: .restart })
				return Outcome{ ready: true, present: false }
			}
		}
		.clear_active_debug_line {
			if !log_response(response, host) { return Outcome{ ready: true, present: false } }
			clear_active_debug_line_state(&state, host)
		}
		.step, .continue_command {
			if !log_response(response, host) {
				thread_states_process_stop(mut state.active_snapshot.thread_states, ThreadId{ value: data.args.thread_id })
				notify(host, target)
				return Outcome{ ready: true, present: false }
			}
			if data.callback == .continue_command {
				if opt_true(response.all_threads_continued) {
					thread_states_continue_all(mut state.active_snapshot.thread_states)
				} else {
					thread_states_process_continue(mut state.active_snapshot.thread_states, ThreadId{ value: data.args.thread_id })
				}
			}
			clear_active_debug_line_state(&state, host)
			if data.callback == .continue_command {
				invalidate_generic_state(mut state, host)
				notify(host, target)
			}
		}
		.threads {
			if !log_response(response, host) { return Outcome{ ready: true, present: false } }
			state.active_snapshot.threads.clear()
			state.active_snapshot.thread_ids.clear()
			for debug_thread in response.threads {
				if debug_thread.id !in state.active_snapshot.threads {
					state.active_snapshot.thread_ids << debug_thread.id
				}
				state.active_snapshot.threads[debug_thread.id] = thread_from(debug_thread.clone())
			}
			invalidate_type_state(mut state, CommandKind.stack_trace.str())
			emit(host, target, SessionEvent{ kind: .threads })
			notify(host, target)
		}
		.modules {
			if !log_response(response, host) { return Outcome{ ready: true, present: false } }
			state.active_snapshot.modules = response.modules.clone()
			emit(host, target, SessionEvent{ kind: .modules })
			notify(host, target)
		}
		.loaded_sources {
			if !log_response(response, host) { return Outcome{ ready: true, present: false } }
			state.active_snapshot.loaded_sources = response.sources.clone()
			emit(host, target, SessionEvent{ kind: .loaded_sources })
			notify(host, target)
		}
		.stack_frames {
			id := data.args.thread_id
			if id in state.active_snapshot.threads {
				mut debug_thread := state.active_snapshot.threads[id].clone()
				debug_thread.stack_frames.clear()
				debug_thread.stack_frames_error.clear()
				if success(response) {
					for frame in response.frames {
						debug_thread.stack_frames << stack_frame_from(frame.clone())
					}
				} else {
					debug_thread.stack_frames_error = [response.error.clone()]
				}
				state.active_snapshot.threads[id] = debug_thread.clone()
			} else if host.debug_assertions {
				panic("Sent request for thread_id that doesn't exist")
			}
			if success(response) {
				for frame in response.frames {
					// session.rs:L2541-L2542
					// JavaScript adapters use fake frames as await separators. Their zero ID
					// collides with real frames, so exclude only the complete separator shape.
					if frame.id == 0 && frame.line == 0 && frame.column == 0 && frame.presentation_label {
						continue
					}
					if frame.id !in state.active_snapshot.stack_frames {
						state.active_snapshot.frame_ids << frame.id
					}
					state.active_snapshot.stack_frames[frame.id] = stack_frame_from(frame.clone())
				}
			}
			invalidate_type_state(mut state, CommandKind.scopes.str())
			invalidate_type_state(mut state, CommandKind.variables.str())
			emit(host, target, SessionEvent{ kind: .stack_trace })
		}
		.scopes {
			if !log_response(response, host) { return Outcome{ ready: true, present: false } }
			for scope in response.scopes {
				if !scope.expensive {
					variables_state(mut state, scope.variables_reference, host, target)
				}
			}
			frame_id := data.args.frame_id.value
			found := frame_id in state.active_snapshot.stack_frames
			if found {
				mut frame := state.active_snapshot.stack_frames[frame_id].clone()
				frame.scopes = response.scopes.clone()
				state.active_snapshot.stack_frames[frame_id] = frame.clone()
			}
			emit(host, target, SessionEvent{ kind: .variables })
			if !found && host.debug_assertions {
				panic("Sent scopes request for stack_frame_id that doesn't exist or hasn't been fetched")
			}
		}
		.variables {
			if !log_response(response, host) { return Outcome{ ready: true, present: false } }
			variables := normalize_variables(state.adapter, Variables{ values: response.variables.clone() })
			state.active_snapshot.variables[data.args.reference] = variables.values.clone()
			emit(host, target, SessionEvent{ kind: .variables })
			emit(host, target, SessionEvent{ kind: .invalidate_inline_value })
		}
		.location {
			if !log_response(response, host) { return Outcome{ ready: true, present: false } }
			if response.location.len > 0 {
				state.active_snapshot.locations[data.args.reference] = response.location[0].clone()
			}
		}
		.write_memory {
			clear_memory(&state, host)
			invalidate_type_state(mut state, CommandKind.read_memory.str())
			invalidate_type_state(mut state, CommandKind.variables.str())
			emit(host, target, SessionEvent{ kind: .variables })
			return Outcome{ ready: true, present: success(response), reply: response.clone() }
		}
		.set_variable {
			if !log_response(response, host) { return Outcome{ ready: true, present: false } }
			invalidate_type_state(mut state, CommandKind.variables.str())
			invalidate_type_state(mut state, CommandKind.read_memory.str())
			clear_memory(&state, host)
			refresh_watchers_state(mut state, data.args.frame_id.value, host, target)
			emit(host, target, SessionEvent{ kind: .variables })
		}
		.data_size {
			if !success(response) { return Outcome{ ready: true, present: false } }
			parsed := sync_call(host, Request{ op: .parse_u64, texts: [response.result.clone()] })
			return Outcome{ ready: true, present: parsed.numbers.len > 0, reply: parsed.clone() }
		}
		.memory_reference {
			return Outcome{ ready: true, present: success(response) && response.memory_reference.len > 0, reply: response.clone() }
		}
		.variable_value {
			return Outcome{ ready: true, present: success(response), reply: response.clone() }
		}
		.completions {
			if !log_response(response, host) {
				return Outcome{ ready: true, ok: false, error: 'failed to fetch completions' }
			}
		}
		.memory_page {
			assert data.captures.len == 1
			builder := data.captures[0].clone()
			if success(response) {
				effect(host, Request{ op: .memory_known, handles: [builder.clone()], replies: [response.clone()] })
				if response.unreadable_bytes.present {
					effect(host, Request{ op: .memory_unknown, handles: [builder.clone()], numbers: [response.unreadable_bytes.value] })
				}
				// session.rs:L1973-L1976
				// If the page is incomplete, schedule the next smaller-range request.
				// Recursion happens through the request callback, so successive requests
				// do not accumulate recursive calls on the native stack.
				memory_read_fetch_page_recursive_state(mut state, builder.clone(), host, target)
			} else {
				effect(host, Request{ op: .memory_unknown, handles: [builder.clone()], numbers: [data.args.count.value] })
				// No recursive retry here: this is the exact source failure branch.
			}
		}
	}
	return Outcome{ ready: true, reply: response.clone() }
}

pub fn session_id(session &Session) u64 {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].id
	}
}

pub fn capabilities(session &Session) Capabilities {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].capabilities.clone()
	}
}

pub fn binary(session &Session) []DebugBinary {
	core := session.core.get()
	rlock core.storage {
		if core.storage.values[0].running.len > 0 {
			return [core.storage.values[0].running[0].binary.clone()]
		}
	}
	return []DebugBinary{}
}

pub fn adapter(session &Session) string {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].adapter.clone()
	}
}

pub fn label(session &Session) []string {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].label.clone()
	}
}

pub fn is_terminated(session &Session) bool {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].terminated
	}
}

pub fn has_ever_stopped(session &Session) bool {
	core := session.core.get()
	rlock core.storage {
		return state_has_ever_stopped(&core.storage.values[0])
	}
}

pub fn historic_snapshots(session &Session) Snapshots {
	core := session.core.get()
	rlock core.storage {
		return Snapshots{ values: core.storage.values[0].snapshots.clone() }
	}
}

pub fn active_snapshot_index(session &Session) OptU64 {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].selected_snapshot_index
	}
}

pub fn threads(session &Session) ThreadViews {
	fetch(session, new_command(.threads, Arguments{}, true), .threads)
	state := session_state(session)
	mut values := []ThreadView{}
	for id in state.thread_ids {
		values << ThreadView{ thread: state.threads[id].clone(), status: thread_states_status(&state.thread_states, ThreadId{ value: id }) }
	}
	return ThreadViews{ values: values.clone() }
}

pub fn modules(session &Session) Modules {
	fetch(session, new_command(.modules, Arguments{}, true), .modules)
	state := session_state(session)
	return Modules{ values: state.modules.clone() }
}

pub fn loaded_sources(session &Session) Sources {
	fetch(session, new_command(.loaded_sources, Arguments{}, true), .loaded_sources)
	state := session_state(session)
	return Sources{ values: state.loaded_sources.clone() }
}

// session.rs:L1855
// CodeLLDB exposes the pointed-to value's size, improving navigation to its memory.
pub fn data_access_size(session &Session, frame_id OptU64, evaluate_name string) Task {
	child := request(session, new_command(.evaluate, Arguments{ text: '?\${sizeof(${evaluate_name})}', frame_id: frame_id, eval_context: [EvalContext.repl] }, false), .identity)
	core := session.core.get()
	return map_optional_task(child, .data_size, &core.host)
}

pub fn memory_reference_of_expr(session &Session, frame_id OptU64, expression string) Task {
	child := request(session, new_command(.evaluate, Arguments{ text: expression.clone(), frame_id: frame_id, eval_context: [EvalContext.repl] }, false), .identity)
	core := session.core.get()
	return map_optional_task(child, .memory_reference, &core.host)
}

pub fn write_memory(session &Session, address u64, bytes []u8) {
	command := new_command(.write_memory, Arguments{ text: address.str(), value: base64.encode(bytes) }, false)
	task := request(session, command, .write_memory)
	detach_task(task)
}

pub fn read_memory(session &Session, start u64, end u64) Natives {
	// session.rs:L1929-L1932
	// Reading memory is page-based and must account for unreadable regions. Start
	// with one request per page; the page builder can request smaller remaining spans.
	// The source describes retrying failed reads, but its callback marks that span
	// unknown without scheduling another request; process_response preserves this.
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		pages := sync_call(&core.host, Request{
			op:      .memory_page_range
			numbers: [
				start,
				end,
			]
		})
		for page in pages.numbers {
			read_single_page_memory_state(mut core.storage.values[0], page, &core.host, &target)
		}
		result := sync_call(&core.host, Request{
			op:      .memory_iterator
			handles: core.storage.values[0].memory.clone()
			numbers: [
				start,
				end,
			]
		})
		return Natives{ values: result.handles.clone() }
	}
}

fn read_single_page_memory_state(mut state State, page u64, host &Host, target &WeakSession) {
	reply := sync_call(host, Request{ op: .memory_build_page, handles: state.memory.clone(), numbers: [page] })
	if reply.handles.len == 0 { return }
	memory_read_fetch_page_recursive_state(mut state, reply.handles[0].clone(), host, target)
}

pub fn read_single_page_memory(session &Session, page u64) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		read_single_page_memory_state(mut core.storage.values[0], page, &core.host, &target)
	}
}

fn memory_read_fetch_page_recursive_state(mut state State, builder Native, host &Host, target &WeakSession) {
	next := sync_call(host, Request{ op: .memory_next_request, handles: [builder.clone()] })
	if next.memory_requests.len == 0 {
		// session.rs:L1954
		// Fetching is complete: build the page and insert it into the memory cache.
		page := sync_call(host, Request{ op: .memory_build, handles: [builder.clone()] })
		effect(host, Request{ op: .memory_insert, handles: state.memory.clone(), replies: [page.clone()] })
		return
	}
	req := next.memory_requests[0]
	command := new_command(.read_memory, Arguments{ text: '0x${req.address:X}', offset: OptI64{ present: true }, count: OptU64{ present: true, value: req.size } }, true)
	fetch_state(mut state, command, .memory_page, host, target, Natives{ values: [builder.clone()] })
}

pub fn stack_frames(session &Session, thread_id ThreadId) !Frames {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		mut state := &core.storage.values[0]
		// session.rs:L2502-L2505
		// TODO(debugger): Use a stronger stale-data check. The cached thread ID can
		// belong to an older thread while a newer thread's request is already sent.
		// This has only appeared in tests so far, but can cause subtle future bugs.
		if thread_states_status(&state.active_snapshot.thread_states, thread_id) == .stopped && CommandKind.threads.str() in state.request_types && thread_id.value in state.active_snapshot.threads {
			fetch_state(mut state, new_command(.stack_trace, Arguments{ thread_id: thread_id.value }, true), .stack_frames, &core.host, &target, Natives{})
		}
		selected := selected_state(state)
		if thread_id.value in selected.threads {
			debug_thread := selected.threads[thread_id.value].clone()
			if debug_thread.stack_frames_error.len > 0 {
				return error(debug_thread.stack_frames_error[0])
			}
			return Frames{ values: debug_thread.stack_frames.clone() }
		}
		return Frames{}
	}
}

pub fn scopes(session &Session, frame_id u64) Scopes {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		mut state := &core.storage.values[0]
		if CommandKind.threads.str() in state.request_types && CommandKind.stack_trace.str() in state.request_types {
			fetch_state(mut state, new_command(.scopes, Arguments{ frame_id: OptU64{ present: true, value: frame_id } }, true), .scopes, &core.host, &target, Natives{})
		}
		selected := selected_state(state)
		if frame_id in selected.stack_frames {
			return Scopes{ values: selected.stack_frames[frame_id].scopes.clone() }
		}
		return Scopes{}
	}
}

pub fn variables_by_stack_frame_id(session &Session, frame_id u64, globals bool, locals bool) Variables {
	state := session_state(session)
	if frame_id !in state.stack_frames { return Variables{} }
	core := session.core.get()
	mut values := []Variable{}
	for scope in state.stack_frames[frame_id].scopes {
		name := sync_call(&core.host, Request{ op: .rust_lowercase, texts: [scope.name.clone()] })
		if (name.result.contains('local') && locals) || (name.result.contains('global') && globals) {
			if scope.variables_reference in state.variables {
				values << state.variables[scope.variables_reference].clone()
			}
		}
	}
	return Variables{ values: values.clone() }
}

fn variables_state(mut state State, reference u64, host &Host, target &WeakSession) {
	fetch_state(mut state, new_command(.variables, Arguments{ reference: reference }, true), .variables, host, target, Natives{})
}

pub fn variables(session &Session, reference u64) Variables {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		variables_state(mut core.storage.values[0], reference, &core.host, &target)
		state := selected_state(&core.storage.values[0])
		if reference in state.variables {
			return Variables{ values: state.variables[reference].clone() }
		}
		return Variables{}
	}
}

pub fn normalize_variables(adapter string, variables Variables) Variables {
	if adapter != 'Debugpy' { return Variables{ values: variables.values.clone() } }
	// session.rs:L2759
	// Debugpy encodes string variables using Python repr() escaping.
	mut result := variables.values.clone()
	for mut variable in result {
		if variable.type_name.len != 1 || variable.type_name[0] != 'str' { continue }
		chars := variable.value.runes()
		mut unescaped := []rune{}
		mut index := 0
		for index < chars.len {
			character := chars[index]
			index++
			if character != `\\` {
				unescaped << character
				continue
			}
			if index >= chars.len { break }
			next := chars[index]
			index++
			match next {
				`\\` { unescaped << `\\` }
				`n` { unescaped << `\n` }
				`t` { unescaped << `\t` }
				`r` { unescaped << `\r` }
				`'` { unescaped << `'` }
				`"` { unescaped << `"` }
				else {
					unescaped << `\\`
					unescaped << next
				}
			}
		}
		variable.value = unescaped.string()
	}
	return Variables{ values: result.clone() }
}

pub fn watchers(session &Session) Watchers {
	core := session.core.get()
	rlock core.storage {
		return Watchers{ values: core.storage.values[0].watchers.clone() }
	}
}

pub fn remove_watcher(session &Session, expression string) {
	core := session.core.get()
	lock core.storage {
		core.storage.values[0].watchers.delete(expression)
		core.storage.values[0].watcher_order = core.storage.values[0].watcher_order.filter(it != expression)
	}
}

pub fn data_breakpoint_info(session &Session, context Native, mode []string) Task {
	return request(session, new_command(.data_breakpoint_info, Arguments{ context: [context.clone()], mode: mode.clone() }, true), .identity)
}

pub fn set_variable_value(session &Session, frame_id u64, reference u64, name string, value string) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		state := &core.storage.values[0]
		if !opt_false(state.capabilities.supports_set_variable) { return }
		// frame_id is a local callback capture; the adapter ignores it for SetVariable.
		task := request_inner(state, new_command(.set_variable, Arguments{ text: name.clone(), value: value.clone(), reference: reference, frame_id: OptU64{ present: true, value: frame_id } }, false), .set_variable, &core.host, &target, Natives{})
		detach_task(task)
	}
}

// session.rs:L2947
// Evaluate an expression to obtain its complete value for copying.
pub fn evaluate_variable_value(session &Session, frame_id OptU64, expression string) Task {
	caps := capabilities(session)
	mut context := EvalContext.variables
	if opt_false(caps.supports_clipboard_context) { context = .clipboard }
	child := request(session, new_command(.evaluate, Arguments{ text: expression.clone(), frame_id: frame_id, eval_context: [context] }, false), .identity)
	core := session.core.get()
	return map_optional_task(child, .variable_value, &core.host)
}

pub fn location(session &Session, reference u64) Locations {
	fetch(session, new_command(.locations, Arguments{ reference: reference }, true), .location)
	state := session_state(session)
	if reference in state.locations {
		return Locations{ values: [state.locations[reference].clone()] }
	}
	return Locations{}
}

pub fn completions(session &Session, query CompletionsQuery) Task {
	child := request(session, new_command(.completions, Arguments{ query: [query.clone()] }, false), .empty)
	core := session.core.get()
	return map_optional_task(child, .completions, &core.host)
}
