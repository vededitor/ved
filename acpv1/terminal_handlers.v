// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2
import rand

// The subagents RFD runs a subagent's terminal that has no cwd in the
// subagent's own working directory.
pub fn terminal_cwd(thread_state &ThreadState, cwd ?string) ?string {
	if value := cwd { return value.clone() }
	if thread_state.parent_session_id == none || thread_state.work_dirs.len == 0 { return none }
	return thread_state.work_dirs[0].clone()
}

pub fn (mut c AcpConnection) handle_create_terminal(params json2.Any, responder_id u64) {
	thread_id := c.h_begin_thread(&params, responder_id) or { return }
	mut pending := PendingHandler{
		responder_id: responder_id
		thread_id:    thread_id
		step:         .terminal_create
		params:       clone_protocol(&params)
	}
	if !c.h_require_thread(&pending) { return }
	thread_state := c.thread_snapshot(thread_id) or {
		c.h_finish_error(pending, h_error('Session thread has been released'))
		return
	}
	command := h_text(&params, 'command') or {
		c.h_finish_error(pending, h_invalid('Missing terminal command'))
		return
	}
	mut args := []json2.Any{}
	mut labels := []string{}
	if args_value := h_field(&params, 'args') {
		items := h_array(&args_value) or {
			c.h_finish_error(pending, h_invalid(err.msg()))
			return
		}
		for item in items {
			arg := h_string(&item) or {
				c.h_finish_error(pending, h_invalid('Terminal arguments must be strings'))
				return
			}
			labels << arg.clone()
			args << json2.Any(arg)
		}
	}
	mut env := map[string]json2.Any{}
	if env_value := h_field(&params, 'env') {
		items := h_array(&env_value) or {
			c.h_finish_error(pending, h_invalid(err.msg()))
			return
		}
		for item in items {
			name := h_text(&item, 'name') or {
				c.h_finish_error(pending, h_invalid('Missing terminal environment name'))
				return
			}
			value := h_text(&item, 'value') or {
				c.h_finish_error(pending, h_invalid('Missing terminal environment value'))
				return
			}
			env[name] = json2.Any(value)
		}
	}
	cwd := terminal_cwd(&thread_state, h_text(&params, 'cwd'))
	mut create_args := {
		'command': json2.Any(command.clone())
		'args':    json2.Any(args)
		'env':     json2.Any(env)
	}
	mut registration := {
		'label': json2.Any('${command} ${labels.join(' ')}')
	}
	if value := cwd {
		create_args['cwd'] = json2.Any(value.clone())
		registration['cwd'] = json2.Any(value.clone())
	}
	if limit := h_field(&params, 'outputByteLimit') { registration['outputByteLimit'] = limit }
	pending.params = json2.Any(registration)
	c.h_start(mut pending, .create_terminal_entity, json2.Any(create_args))
}

fn (mut c AcpConnection) h_begin_terminal(params json2.Any, responder_id u64, step HandlerStep, operation HandlerOperation) {
	thread_id := c.h_begin_thread(&params, responder_id) or { return }
	mut pending := PendingHandler{
		responder_id: responder_id
		thread_id:    thread_id
		step:         step
	}
	if step in [.terminal_kill, .terminal_release, .terminal_output] {
		if !c.h_require_thread(&pending) { return }
		c.retain_thread(thread_id) or {
			c.h_finish_error(pending, h_error(err.msg()))
			return
		}
		pending.owns_thread_lease = true
		pending.blocks_foreground = true
	}
	if step == .terminal_wait && c.h_request_cancelled(&pending) {
		c.h_finish_error(pending, h_cancelled())
		return
	}
	terminal_id := h_text(&params, 'terminalId') or {
		c.h_finish_error(pending, h_invalid('Missing terminalId'))
		return
	}
	if !c.h_require_thread(&pending) { return }
	c.h_start(mut pending, operation, json2.Any({
		'terminalId': json2.Any(terminal_id)
	}))
}

pub fn (mut c AcpConnection) handle_kill_terminal(params json2.Any, responder_id u64) {
	c.h_begin_terminal(params, responder_id, .terminal_kill, .kill_terminal)
}

pub fn (mut c AcpConnection) handle_release_terminal(params json2.Any, responder_id u64) {
	c.h_begin_terminal(params, responder_id, .terminal_release, .release_terminal)
}

pub fn (mut c AcpConnection) handle_terminal_output(params json2.Any, responder_id u64) {
	c.h_begin_terminal(params, responder_id, .terminal_output, .current_terminal_output)
}

pub fn (mut c AcpConnection) handle_wait_for_terminal_exit(params json2.Any, responder_id u64) {
	c.h_begin_terminal(params, responder_id, .terminal_wait, .wait_terminal_exit)
}

pub fn terminal_exit_status_to_v1(status TerminalExitStatusV2) TerminalExitStatusV1 {
	// v1 exit codes are unsigned, so a negative platform code (such as a
	// Windows NTSTATUS) keeps the 32-bit pattern v1 agents have always received.
	mut code := ?u32(none)
	if value := status.exit_code {
		if value >= -2147483648 && value <= 2147483647 { code = u32(i32(value)) }
	}
	return TerminalExitStatusV1{ exit_code: code, signal: status.signal, meta: status.meta }
}

fn (status &TerminalExitStatusV1) as_json() json2.Any {
	mut result := map[string]json2.Any{}
	if code := status.exit_code { result['exitCode'] = json2.Any(code) }
	if signal := status.signal { result['signal'] = json2.Any(signal.clone()) }
	if meta := status.meta { result['_meta'] = clone_protocol(&meta) }
	return json2.Any(result)
}

pub fn process_output_to_v1(output HandlerProcessOutput) json2.Any {
	mut result := {
		'output':    json2.Any(output.output)
		'truncated': json2.Any(output.truncated)
	}
	if status := output.exit_status {
		converted := terminal_exit_status_to_v1(status)
		result['exitStatus'] = converted.as_json()
	}
	return json2.Any(result)
}

fn h_status_from_json(value &json2.Any) !TerminalExitStatusV2 {
	h_object(value)!
	mut code := ?i64(none)
	if code_value := h_field(value, 'exitCode') {
		if code_value !is json2.Null {
			code = h_i64(&code_value) or { return error('Invalid terminal exit code') }
		}
	}
	mut signal := ?string(none)
	if signal_value := h_field(value, 'signal') {
		if signal_value !is json2.Null {
			signal = h_string(&signal_value) or { return error('Invalid terminal exit signal') }
		}
	}
	return TerminalExitStatusV2{ exit_code: code, signal: signal, meta: h_field(value, '_meta') }
}

fn (mut c AcpConnection) h_complete_terminal(mut pending PendingHandler, reply HandlerReply) {
	match pending.step {
		.terminal_create {
			if !c.thread_alive(pending.thread_id) {
				// The weak update fails after native creation. Dropping the
				// newly created Entity must release that native terminal.
				pending.step = .terminal_dispose
				c.h_start(mut pending, .release_created_terminal_entity, clone_protocol(&reply.value))
				return
			}
			mut registration := h_object(&pending.params) or {
				c.h_finish_error(pending, h_error(err.msg()))
				return
			}
			registration['terminalId'] = json2.Any(rand.uuid_v4())
			registration['terminal'] = clone_protocol(&reply.value)
			pending.step = .terminal_register
			c.retain_thread(pending.thread_id) or {
				c.h_finish_error(pending, h_error(err.msg()))
				return
			}
			pending.owns_thread_lease = true
			pending.blocks_foreground = true
			c.h_start(mut pending, .register_terminal_created, json2.Any(registration))
		}
		.terminal_register {
			terminal_id := h_string(&reply.value) or {
				c.h_finish_error(pending, h_error('Terminal registration omitted terminal ID'))
				return
			}
			c.h_finish(pending, json2.Any({
				'terminalId': json2.Any(terminal_id)
			}))
		}
		.terminal_dispose {
			c.h_finish_error(pending, h_error('Session thread has been released'))
		}
		.terminal_output {
			output := h_text(&reply.value, 'output') or {
				c.h_finish_error(pending, h_error('Terminal output adapter omitted output'))
				return
			}
			truncated_value := h_field(&reply.value, 'truncated') or {
				c.h_finish_error(pending, h_error('Terminal output adapter omitted truncated'))
				return
			}
			truncated := h_bool(&truncated_value) or {
				c.h_finish_error(pending, h_error('Invalid terminal output truncated flag'))
				return
			}
			mut exit_status := ?TerminalExitStatusV2(none)
			if status_value := h_field(&reply.value, 'exitStatus') {
				if status_value !is json2.Null {
					exit_status = h_status_from_json(&status_value) or {
						c.h_finish_error(pending, h_error(err.msg()))
						return
					}
				}
			}
			c.h_finish(pending, process_output_to_v1(HandlerProcessOutput{
				output:      output
				truncated:   truncated
				exit_status: exit_status
			}))
		}
		.terminal_wait {
			status := h_status_from_json(&reply.value) or {
				c.h_finish_error(pending, h_error(err.msg()))
				return
			}
			converted := terminal_exit_status_to_v1(status)
			c.h_finish(pending, converted.as_json())
		}
		else { c.h_finish_error(pending, h_error('Invalid terminal continuation')) }
	}
}
