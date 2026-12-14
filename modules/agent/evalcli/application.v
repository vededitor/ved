// SPDX-License-Identifier: GPL-3.0-or-later
module evalcli

import modules.project.lsplogstore as native
import x.json2

pub fn main_entry(args Args, mut host Host) ApplicationTask {
	mut task := ApplicationTask{ args: args, termination: new_termination() }
	if task.args.printenv {
		host.print_env()
		task.done = true
		task.stage = .done
		return task
	}
	host.init_logger()
	host.install_signal_handler(task.termination.clone()) or { panic('failed to set signal handler: ${err}') }
	task.instruction = read_instruction(&task.args, mut host) or {
		message := 'Error reading instruction: ${err}'
		host.stderr(&message, true)
		task.complete(exit_error, mut host)
		return task
	}
	task.workdir = host.canonicalize(&task.args.workdir) or {
		message := 'Invalid --workdir "${task.args.workdir}": ${err}'
		host.stderr(&message, true)
		task.complete(exit_error, mut host)
		return task
	}
	host.create_dir_all(&task.args.output_dir) or {
		message := 'Error creating output dir ${task.args.output_dir}: ${err}'
		host.stderr(&message, true)
		task.complete(exit_error, mut host)
		return task
	}
	task.output_dir = host.canonicalize(&task.args.output_dir) or {
		message := 'Invalid --output-dir "${task.args.output_dir}": ${err}'
		host.stderr(&message, true)
		task.complete(exit_error, mut host)
		return task
	}
	task.app_state << host.headless_init()
	host.set_staff(!task.args.no_staff)
	// Eval hook: enable additional feature-flag-gated tools (e.g. the LSP
	// navigation tools behind `lsp-tool` / `rename-tool`) so experiments can
	// measure the agent with tools that aren't yet GA. Comma-separated flag
	// names; unset in production.
	flag_name := 'ZED_EVAL_ENABLE_FLAGS'
	if raw := host.env(&flag_name) {
		mut flags := []string{}
		for part in raw.split(',') {
			flag := trim_space(&part)
			if flag.len > 0 { flags << flag }
		}
		if flags.len > 0 { host.update_flags(!task.args.no_staff, flags) }
	}
	task.openai_override = openai_compatible_providers_override(mut host)
	task.anthropic_override = anthropic_available_models_override(mut host)
	return task
}

fn (mut task ApplicationTask) complete(code int, mut host Host) {
	task.exit_code = code
	task.done = true
	task.stage = .done
	host.quit(code)
}

fn (task &ApplicationTask) openai_settings() ?string {
	if value := task.openai_override { return value.clone() }
	return none
}

fn (task &ApplicationTask) anthropic_settings() ?string {
	if value := task.anthropic_override { return value.clone() }
	return none
}

pub fn (mut task ApplicationTask) poll(mut host Host) PollState {
	if task.done { return .ready }
	// Each settings change below is applied in its own `cx.update` call (rather than
	// inline in the synchronous body of `app.run`) so that GPUI flushes the resulting
	// `NotifyGlobalObservers` effect before we move on. Without this, the
	// openai_compatible/anthropic provider registration (driven by an
	// `observe_global::<SettingsStore>` callback in language_models::init) wouldn't
	// have run yet by the time we collect `auth_tasks`, so a newly-added provider's
	// `authenticate()` would never get called and it would be permanently stuck
	// unauthenticated.
	// In V, separate poll stages and the Host update contract provide that flush.
	match task.stage {
		.openai_settings {
			if text := task.openai_settings() {
				apply_openai_compatible_providers(&text, mut host) or {
					message := 'Error applying ${openai_compatible_providers_env}: ${err}'
					host.stderr(&message, true)
					task.complete(exit_error, mut host)
					return .ready
				}
			}
			task.stage = .anthropic_settings
			return .pending
		}
		.anthropic_settings {
			if text := task.anthropic_settings() {
				apply_anthropic_available_models(&text, mut host) or {
					message := 'Error applying ${anthropic_available_models_env}: ${err}'
					host.stderr(&message, true)
					task.complete(exit_error, mut host)
					return .ready
				}
			}
			task.stage = .authenticate
			return .pending
		}
		.authenticate {
			providers := host.providers()
			for provider in providers {
				task.auth_tasks << host.start_authentication(&provider.id)
				task.auth_done << false
			}
			task.stage = .await_auth
			return .pending
		}
		.await_auth {
			mut pending := false
			for i in 0 .. task.auth_tasks.len {
				if task.auth_done[i] { continue }
				auth := task.auth_tasks[i].clone()
				if host.poll_authentication(&auth) == .ready {
					task.auth_done[i] = true
				} else {
					pending = true
				}
			}
			if pending { return .pending }
			task.auth_tasks = []native.Entity{}
			task.started_at = host.now_ns()
			reasoning := if value := task.args.reasoning_effort {
				?string(value.clone())
			} else {
				none
			}
			openai := if value := task.openai_override { ?string(value.clone()) } else { none }
			anthropic := if value := task.anthropic_override {
				?string(value.clone())
			} else {
				none
			}
			task.runs << run_agent(task.app_state[0].clone(), task.termination.clone(), task.workdir.clone(), task.instruction.clone(), task.args.model.clone(), task.args.timeout, task.args.thinking, reasoning, task.output_dir.clone(), openai, anthropic)
			task.stage = .run
			return .pending
		}
		.run {
			mut run := task.runs.pop()
			if run.poll(mut host) == .pending {
				task.runs << run
				return .pending
			}
			duration := f64(host.now_ns() - task.started_at) / 1_000_000_000.0
			result, code := eval_result(&run.outcome, &run.stats, duration, &task.args)
			match run.outcome.kind {
				.timeout {
					message := 'Timeout: agent exceeded ${run.outcome.seconds}s time limit'
					host.stderr(&message, true)
				}
				.interrupted {
					message := 'Interrupted: received SIGTERM, saved partial output'
					host.stderr(&message, true)
				}
				.failed {
					message := 'Error: ${run.outcome.error_message}'
					host.stderr(&message, true)
				}
				.completed {}
			}
			json := result_json(&result)
			path := join_path(&task.output_dir, 'result.json')
			host.write_file(&path, &json) or {
				message := 'Error writing result.json: ${err}'
				host.stderr(&message, true)
			}
			message := '[eval-cli] result: ${json}'
			host.stderr(&message, true)
			task.complete(code, mut host)
			return .ready
		}
		.done { return .ready }
	}
}

pub fn eval_result(outcome &AgentOutcome, stats &RunStats, duration f64, args &Args) (EvalResult, int) {
	status := match outcome.kind {
		.completed { 'completed' }
		.timeout { 'timeout' }
		.interrupted { 'interrupted' }
		.failed { 'error' }
	}
	code := match outcome.kind {
		.completed { exit_ok }
		.timeout { exit_timeout }
		.interrupted { exit_interrupted }
		.failed { exit_error }
	}
	error_message := if outcome.kind == .failed {
		?string(outcome.error_message.clone())
	} else {
		none
	}
	input := if usage := stats.token_usage { ?u64(usage.input_tokens) } else { none }
	output := if usage := stats.token_usage { ?u64(usage.output_tokens) } else { none }
	mut creation := ?u64(none)
	mut read := ?u64(none)
	if usage := stats.token_usage {
		if usage.cache_creation_input_tokens > 0 { creation = usage.cache_creation_input_tokens }
		if usage.cache_read_input_tokens > 0 { read = usage.cache_read_input_tokens }
	}
	calls := if values := stats.tool_calls { ?map[string]u64(values.clone()) } else { none }
	return EvalResult{ status: status, error_message: error_message, duration_secs: duration, timeout_secs: args.timeout, model: args.model.clone(), input_tokens: input, output_tokens: output, cache_creation_input_tokens: creation, cache_read_input_tokens: read, step_count: stats.step_count, tool_call_count: stats.tool_call_count, tool_calls: calls }, code
}

fn add_option(mut fields []string, name string, value ?u64) {
	if number := value { fields << '  "${name}": ${number}' }
}

pub fn result_json(result &EvalResult) string {
	mut fields := ['  "status": ${json2.encode(result.status)}']
	if value := result.error_message { fields << '  "error": ${json2.encode(value)}' }
	fields << '  "duration_secs": ${result.duration_secs}'
	add_option(mut fields, 'timeout_secs', result.timeout_secs)
	fields << '  "model": ${json2.encode(result.model)}'
	add_option(mut fields, 'input_tokens', result.input_tokens)
	add_option(mut fields, 'output_tokens', result.output_tokens)
	add_option(mut fields, 'cache_creation_input_tokens', result.cache_creation_input_tokens)
	add_option(mut fields, 'cache_read_input_tokens', result.cache_read_input_tokens)
	add_option(mut fields, 'step_count', result.step_count)
	add_option(mut fields, 'tool_call_count', result.tool_call_count)
	if calls := result.tool_calls {
		mut keys := calls.keys()
		keys.sort()
		mut entries := []string{}
		for key in keys { entries << '    ${json2.encode(key.clone())}: ${calls[key]}' }
		fields << if entries.len == 0 {
			'  "tool_calls": {}'
		} else {
			'  "tool_calls": {\n${entries.join(',\n')}\n  }'
		}
	}
	return '{\n${fields.join(',\n')}\n}'
}

fn join_path(directory &string, file string) string {
	return '${directory.trim_string_right('/')}/${file}'
}

pub fn path_is_within(path &string, parent &string) bool {
	if *path == *parent { return true }
	base := parent.trim_string_right('/')
	return path.starts_with(base + '/')
}
