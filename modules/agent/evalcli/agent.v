// SPDX-License-Identifier: GPL-3.0-or-later
module evalcli

import modules.project.lsplogstore as native

pub fn run_agent(app_state native.Entity, termination Termination, workdir string, instruction string, model_name string, timeout ?u64, thinking_override ?bool, reasoning_effort ?string, output_dir ?string, openai_override ?string, anthropic_override ?string) AgentRun {
	mut selected := SelectedModel{}
	mut parse_error := ''
	selected = selected_model(&model_name) or {
		parse_error = err.msg()
		SelectedModel{}
	}
	return AgentRun{ app_state: app_state, termination: termination, workdir: workdir, instruction: instruction, model_name: model_name, timeout: timeout, thinking_override: thinking_override, reasoning_effort: reasoning_effort, output_dir: output_dir, openai_override: openai_override, anthropic_override: anthropic_override, selected: selected.clone(), wait: wait_for_model(selected), outcome: AgentOutcome{ kind: if parse_error.len > 0 {
		.failed
	} else {
		.completed
	}, error_message: parse_error.clone() }, done: parse_error.len > 0 }
}

fn (run &AgentRun) output_path() ?string {
	if path := run.output_dir { return path.clone() }
	return none
}

pub fn agent_settings(selected &SelectedModel, model &Model, thinking_override ?bool, effort_override ?string, openai_override ?string, anthropic_override ?string, disabled_tools &string) string {
	enable_thinking := thinking_override or { model.supports_thinking }
	effort := if enable_thinking {
		if value := effort_override { '"${value}"' } else { '"high"' }
	} else {
		'null'
	}
	// set_user_settings replaces the whole user settings buffer, so the
	// openai_compatible/anthropic blocks applied earlier (before model
	// discovery) have to be folded back in here, or they would be dropped
	// by this call.
	mut model_fields := []string{}
	if value := openai_override { model_fields << '"openai_compatible": ${value}' }
	if value := anthropic_override { model_fields << '"anthropic": {"available_models": ${value}}' }
	// Disable specific tools (e.g. `fetch`/`search_web` on air-gapped
	// benchmarks) the canonical way: via the agent profile. The model only
	// sees a built-in tool when the active profile enables it (see
	// Thread::enabled_tools), so we define a dedicated "eval" profile that
	// mirrors the built-in "write" profile minus the disabled tools, and make
	// it the default profile. A fresh profile key is NOT deep-merged against
	// the defaults, so it can't inherit "write"'s tools — the full set is
	// listed explicitly here. Keep WRITE_TOOLS in sync with the "write"
	// profile in assets/settings/default.json.
	mut disabled := []string{}
	for part in disabled_tools.split(',') {
		name := trim_space(&part)
		if name.len > 0 && name !in disabled { disabled << name }
	}
	mut profile := ''
	if disabled.len > 0 {
		tools := ['copy_path', 'create_directory', 'create_thread', 'delete_path', 'diagnostics',
			'apply_code_action', 'edit_file', 'write_file', 'fetch', 'find_path', 'find_references',
			'get_code_actions', 'go_to_definition', 'list_agents_and_models', 'list_directory',
			'move_path', 'rename_symbol', 'read_file', 'grep', 'skill', 'spawn_agent', 'terminal',
			'search_web']
		mut enabled := []string{}
		for tool in tools { if tool !in disabled { enabled << '"${tool}": true' } }
		profile = ',"default_profile": "eval", "profiles": {"eval": {"name": "Eval", "enable_all_context_servers": true, "tools": {${enabled.join(', ')}}}}'
	}
	return '{"language_models": {${model_fields.join(',')}}, "agent": {"tool_permissions": {"default": "allow"}, "default_model": {"provider": "${selected.provider}", "model": "${model.id}", "enable_thinking": ${enable_thinking}, "effort": ${effort}}${profile}}, "autosave": "off", "format_on_save": "off"}'
}

fn (mut run AgentRun) fail(message string) PollState {
	run.outcome = AgentOutcome{ kind: .failed, error_message: message }
	run.done = true
	run.stage = .done
	run.native_tasks = []native.Entity{}
	return .ready
}

fn (mut run AgentRun) start_session(mut host Host) PollState {
	run.agent << host.create_agent(&run.app_state)
	agent := run.agent[0].clone()
	run.connection << host.create_connection(&agent)
	connection := run.connection[0].clone()
	project := run.project[0].clone()
	run.native_tasks = [host.new_session(&connection, &project, &run.workdir)]
	run.stage = .session
	return .pending
}

fn (mut run AgentRun) begin_stats(mut host Host) PollState {
	run.send_tasks = []native.Entity{}
	run.timeout_timers = []native.Entity{}
	run.signal_timers = []native.Entity{}
	run.native_tasks = []native.Entity{}
	connection := run.connection[0].clone()
	acp := run.acp_thread[0].clone()
	if thread_handle := host.thread_for_session(&connection, &acp) {
		run.native_tasks << host.to_db(&thread_handle)
		run.thread_handle << thread_handle
		run.stage = .stats
		return .pending
	}
	fallback := host.acp_usage(&acp)
	usage := if value := fallback {
		?TokenUsage(TokenUsage{ input_tokens: value.input_tokens, output_tokens: value.output_tokens })
	} else {
		none
	}
	run.stats = RunStats{ token_usage: usage }
	run.stage = .done
	run.done = true
	return .ready
}

pub fn (mut run AgentRun) poll(mut host Host) PollState {
	if run.done { return .ready }
	match run.stage {
		.discover {
			if run.wait.poll(mut host) == .pending { return .pending }
			if run.wait.error_message.len > 0 { return run.fail(run.wait.error_message.clone()) }
			run.stage = .setup
			return .pending
		}
		.setup {
			model := find_available_model(&run.selected, mut host) or { return run.fail(model_not_found_error(&run.model_name, mut host)) }
			host.set_default_model(model.clone())
			name := 'ZED_EVAL_DISABLE_TOOLS'
			disabled := host.env(&name) or { '' }
			effort := if value := run.reasoning_effort { ?string(value.clone()) } else { none }
			openai := if value := run.openai_override { ?string(value.clone()) } else { none }
			anthropic := if value := run.anthropic_override { ?string(value.clone()) } else { none }
			settings := agent_settings(&run.selected, &model, run.thinking_override, effort, openai, anthropic, &disabled)
			host.set_user_settings(&settings) or { return run.fail('updating agent settings: ${err}') }
			run.project << host.create_project(&run.app_state, false)
			project := run.project[0].clone()
			run.native_tasks = [host.create_worktree(&project, &run.workdir, true)]
			run.stage = .worktree
			return .pending
		}
		.worktree, .output_worktree {
			pending := run.native_tasks[0].clone()
			mut result := host.poll_native(&pending)
			if result.state == .pending { return .pending }
			is_output := run.stage == .output_worktree
			if result.error_message.len > 0 {
				prefix := if is_output { 'creating output worktree' } else { 'creating worktree' }
				return run.fail('${prefix}: ${result.error_message}')
			}
			assert result.values.len == 1, 'worktree future must yield one owned worktree'
			worktree := result.values.pop()
			if !host.is_local_worktree(&worktree) {
				return run.fail(if is_output {
					'expected local output worktree'
				} else {
					'expected local worktree'
				})
			}
			run.native_tasks = [host.scan_complete(&worktree)]
			if is_output {
				run.output_worktree << worktree
				run.stage = .output_scan
			} else {
				run.worktree << worktree
				run.stage = .scan
			}
			return .pending
		}
		.scan, .output_scan {
			pending := run.native_tasks[0].clone()
			result := host.poll_native(&pending)
			if result.state == .pending { return .pending }
			if result.error_message.len > 0 { return run.fail(result.error_message.clone()) }
			run.native_tasks = []native.Entity{}
			if run.stage == .scan {
				if output := run.output_path() {
					if !path_is_within(&output, &run.workdir) {
						project := run.project[0].clone()
						run.native_tasks << host.create_worktree(&project, &output, true)
						run.stage = .output_worktree
						return .pending
					}
				}
			}
			return run.start_session(mut host)
		}
		.session {
			pending := run.native_tasks[0].clone()
			mut result := host.poll_native(&pending)
			if result.state == .pending { return .pending }
			if result.error_message.len > 0 {
				return run.fail('creating ACP session: ${result.error_message}')
			}
			assert result.values.len == 1, 'session future must yield one owned ACP thread'
			thread_handle := result.values.pop()
			run.subscription << host.subscribe_thread(&thread_handle, ThreadEventHandler{ thread_handle: thread_handle.downgrade() })
			connection := run.connection[0].clone()
			run.send_tasks << host.send_and_wait(&connection, &thread_handle, run.instruction.clone())
			if seconds := run.timeout { run.timeout_timers << host.start_timeout(seconds) }
			run.acp_thread << thread_handle
			run.native_tasks = []native.Entity{}
			run.stage = .race
			return .pending
		}
		.race {
			// select_biased: completed send wins, then SIGTERM, then timeout.
			send := run.send_tasks[0].clone()
			result := host.poll_send(&send)
			if result.state == .ready {
				if result.error_message.len > 0 {
					run.outcome = AgentOutcome{ kind: .failed, error_message: 'agent run failed: ${result.error_message}' }
				} else {
					message := '[eval-cli] stopped: ${result.stop_debug}'
					host.stderr(&message, true)
					run.outcome = match result.stop_kind {
						.error {
							AgentOutcome{ kind: .failed, error_message: result.stop_error or { 'Agent stopped because of an error' } }
						}
						.max_tokens {
							AgentOutcome{ kind: .failed, error_message: 'Model hit maximum token limit' }
						}
						else { AgentOutcome{ kind: .completed } }
					}
				}
				return run.begin_stats(mut host)
			}
			mut check_signal := run.signal_timers.len == 0
			if run.signal_timers.len > 0 {
				timer := run.signal_timers[0].clone()
				check_signal = host.poll_timer(&timer) == .ready
			}
			if check_signal {
				run.signal_timers = []native.Entity{}
				if run.termination.requested() {
					message := '[eval-cli] received SIGTERM, cancelling...'
					host.stderr(&message, true)
					run.cancel_for_signal = true
					thread_handle := run.acp_thread[0].clone()
					run.native_tasks = [host.cancel_thread(&thread_handle)]
					run.stage = .cancel
					return .pending
				}
				run.signal_timers << host.start_timer(100)
			}
			if run.timeout_timers.len > 0 {
				timer := run.timeout_timers[0].clone()
				if host.poll_timer(&timer) == .ready {
					run.cancel_for_signal = false
					thread_handle := run.acp_thread[0].clone()
					run.native_tasks = [host.cancel_thread(&thread_handle)]
					run.stage = .cancel
					return .pending
				}
			}
			return .pending
		}
		.cancel {
			pending := run.native_tasks[0].clone()
			result := host.poll_native(&pending)
			if result.state == .pending { return .pending }
			if result.error_message.len > 0 {
				prefix := if run.cancel_for_signal {
					'cancelling agent after SIGTERM'
				} else {
					'cancelling agent after timeout'
				}
				run.outcome = AgentOutcome{ kind: .failed, error_message: '${prefix}: ${result.error_message}' }
			} else {
				run.outcome = AgentOutcome{ kind: if run.cancel_for_signal {
					.interrupted
				} else {
					.timeout
				}, seconds: run.timeout or { 0 } }
			}
			return run.begin_stats(mut host)
		}
		.stats {
			pending := run.native_tasks[0].clone()
			mut result := host.poll_db(&pending)
			if result.state == .pending { return .pending }
			assert result.values.len == 1, 'database conversion must yield one owned snapshot'
			snapshot := result.values.pop()
			acp := run.acp_thread[0].clone()
			run.stats = collect_stats(&snapshot, host.acp_usage(&acp))
			run.native_tasks = []native.Entity{}
			if directory := run.output_path() {
				thread_handle := run.thread_handle[0].clone()
				markdown := host.to_markdown(&thread_handle)
				path := join_path(&directory, 'thread.md')
				host.write_file(&path, &markdown) or {
					message := 'Error writing thread.md: ${err}'
					host.stderr(&message, true)
				}
				run.native_tasks << host.to_db(&thread_handle)
				run.stage = .write_outputs
				return .pending
			}
			run.stage = .done
			run.done = true
			return .ready
		}
		.write_outputs {
			pending := run.native_tasks[0].clone()
			mut result := host.poll_db(&pending)
			if result.state == .pending { return .pending }
			assert result.values.len == 1
			snapshot := result.values.pop()
			if json := host.serialize_db(&snapshot) {
				if directory := run.output_path() {
					path := join_path(&directory, 'thread.json')
					host.write_file(&path, &json) or {
						message := 'Error writing thread.json: ${err}'
						host.stderr(&message, true)
					}
				}
			} else {
				message := 'Error serializing thread.json: ${err}'
				host.stderr(&message, true)
			}
			run.native_tasks = []native.Entity{}
			run.stage = .done
			run.done = true
			return .ready
		}
		.done {
			run.done = true
			return .ready
		}
	}
}

pub fn collect_stats(snapshot &DbSnapshot, acp_usage ?TokenUsage) RunStats {
	mut counts := map[string]u64{}
	mut steps := u64(0)
	for message in snapshot.messages {
		if !message.is_agent { continue }
		steps++
		for request in message.requests {
			for content in request.content {
				if content.tool_use {
					counts[content.tool_name] = (counts[content.tool_name] or { 0 }) + 1
				}
			}
		}
	}
	mut total := u64(0)
	for _, count in counts { total += count }
	usage := snapshot.cumulative_token_usage
	final_usage := if usage.input_tokens > 0 || usage.output_tokens > 0 {
		?TokenUsage(usage)
	} else if value := acp_usage {
		?TokenUsage(TokenUsage{ input_tokens: value.input_tokens, output_tokens: value.output_tokens })
	} else {
		none
	}
	return RunStats{ token_usage: final_usage, step_count: steps, tool_call_count: total, tool_calls: counts }
}

pub fn log_acp_thread_event(thread_handle &native.Entity, event &AcpEvent, mut host Host) {
	match event.kind {
		.new_entry {
			entries := host.entries(thread_handle)
			if entries.len == 0 || entries[entries.len - 1].kind != .assistant_message { return }
			for chunk in entries[entries.len - 1].chunks {
				if chunk.message {
					for text in chunk.markdowns { if text.len > 0 { host.stderr(&text, false) } }
				}
			}
		}
		.entry_updated {
			entries := host.entries(thread_handle)
			if event.index < 0 || event.index >= entries.len || entries[event.index].kind != .tool_call {
				return
			}
			if name := entries[event.index].tool_name {
				suffix := match entries[event.index].tool_status {
					.completed { '✓' }
					.failed { '✗' }
					.rejected { 'rejected' }
					.canceled { 'canceled' }
					.other { return }
				}
				message := '[tool] ${name} ${suffix}'
				host.stderr(&message, true)
			}
		}
		.stopped {
			message := '\n[eval-cli] stopped: ${event.detail}'
			host.stderr(&message, true)
		}
		.error {
			message := '[eval-cli] error event'
			host.stderr(&message, true)
		}
		.retry {
			message := '[eval-cli] retry: ${event.detail}'
			host.stderr(&message, true)
		}
		.subagent_spawned {
			message := '[eval-cli] subagent spawned: ${event.detail}'
			host.stderr(&message, true)
		}
		.other {}
	}
}

pub fn (handler &ThreadEventHandler) handle(event &AcpEvent, mut host Host) {
	thread_handle := handler.thread_handle.upgrade() or { return }
	log_acp_thread_event(&thread_handle, event, mut host)
}
