// SPDX-License-Identifier: GPL-3.0-or-later
module acpv2

import modules.agent.acp.acpv1
import json2

pub fn (mut c AcpV2Connection) update_settings(settings &acpv1.SettingsSnapshot) {
	c.settings = settings.clone()
}

pub fn (c &AcpV2Connection) initial_config_options() []json2.Any {
	if !c.settings.available { return []json2.Any{} }
	defaults := c.settings.agents[c.id] or { return []json2.Any{} }
	mut ids := defaults.config_options.keys()
	ids.sort()
	mut result := []json2.Any{}
	for id in ids {
		value := defaults.config_options[id] or { continue }
		result << json2.Any({
			'configId': json2.Any(id.clone())
			'value':    default_value(&value)
		})
	}
	return result
}

fn default_value(value &acpv1.AgentConfigOptionValue) json2.Any {
	if value.kind == .boolean {
		return json2.Any({
			'type':  json2.Any('boolean')
			'value': json2.Any(value.boolean)
		})
	}
	return json2.Any({
		'type':  json2.Any('id')
		'value': json2.Any(value.value_id.clone())
	})
}

pub fn (c &AcpV2Connection) session_config_options(session_id string) ?V2SessionConfigOptions {
	session := c.sessions[session_id] or { return none }
	if session.config_cell_id == 0 { return none }
	return V2SessionConfigOptions{ session_id: session_id.clone(), thread_id: session.thread_id, cell_id: session.config_cell_id, read_only: c.is_subagent_session(session_id.clone()) }
}

pub fn (options &V2SessionConfigOptions) validate(c &AcpV2Connection, config_id string, value &json2.Any) ! {
	if options.read_only { return error('Subagent session configuration is read-only') }
	owner := c.session_owners[options.session_id] or { return error('Session has been released') }
	owner.ensure_ready(c, options.thread_id, options.session_id)!
	cell := c.config_cells[options.cell_id] or { return error('Session has been released') }
	for option in cell.options {
		id := string_field(&option, 'configId') or { continue }
		if id == config_id && config_option_supports_value(&option, value) { return }
	}
	return error('Config option or value is not offered by this session')
}

pub fn (options &V2SessionConfigOptions) description_format() string { return 'markdown' }

pub fn (options &V2SessionConfigOptions) config_options(c &AcpV2Connection) []json2.Any {
	cell := c.config_cells[options.cell_id] or { return []json2.Any{} }
	return clone_values(cell.options)
}

pub fn (options &V2SessionConfigOptions) watch(c &AcpV2Connection) ?ConfigWatch {
	cell := c.config_cells[options.cell_id] or { return none }
	return ConfigWatch{ cell_id: options.cell_id, revision: cell.revision }
}

pub fn (options &V2SessionConfigOptions) set_config_option(mut c AcpV2Connection, config_id string, value &json2.Any) Task {
	options.validate(c, config_id, value) or { return c.failed_task(err.msg()) }
	return c.ordered_prepared_response(&Operation{
		kind:           .set_config
		method:         'session/set_config_option'
		params:         json2.Any({
			'sessionId': json2.Any(options.session_id.clone())
			'configId':  json2.Any(config_id.clone())
			'value':     acpv1.clone_protocol(value)
		})
		session_id:     options.session_id.clone()
		thread_id:      options.thread_id
		config_cell_id: options.cell_id
		config_id:      config_id
		config_value:   acpv1.clone_protocol(value)
	})
}

fn (mut c AcpV2Connection) complete_config_response(mut op Operation) ! {
	session := c.sessions[op.session_id] or { return error('Session has been released or replaced') }
	if session.thread_id != op.thread_id || !c.thread_alive(op.thread_id) {
		return error('Session has been released or replaced')
	}
	mut cell := c.config_cells[op.config_cell_id] or { return error('Session has been released or replaced') }
	options := array_field(&op.response, 'configOptions')
	cell.options = clone_values(options)
	cell.revision++
	watcher_open := cell.watcher_open
	c.config_cells[cell.id] = cell
	if !watcher_open { return error('Config watcher has closed') }
	thread_state := c.threads[op.thread_id] or { return error('Session has been released or replaced') }
	if !c.retain_thread(op.thread_id) { return error('Session has been released or replaced') }
	op.temporary_thread = true
	op.native_id = c.native.enqueue(&NativeRequest{ kind: .config_options_updated, thread_id: op.thread_id, native_lease: thread_state.capture.native_lease, payload: json2.Any(clone_values(options)) })!
	op.response = json2.Any(clone_values(options))
	op.phase = .waiting_native
}

pub fn (mut c AcpV2Connection) apply_new_session_defaults(operation_id u64) ! {
	mut op := c.operations[operation_id] or { return error('Unknown new-session operation') }
	if op.kind != .new_session || !op.application_acknowledged {
		return error('New session creation must be acknowledged before defaults')
	}
	op.phase = .defaults
	c.operations[operation_id] = op
}

fn (mut c AcpV2Connection) progress_defaults(mut op Operation) bool {
	if op.abandoned {
		if op.default_operation != 0 {
			if child := c.operations[op.default_operation] {
				for id in child.callers { c.abandon_task(id) }
			}
		}
		c.finish_operation(mut op)
		return true
	}
	if op.phase == .warning_notice {
		reply := c.native.take_reply(op.native_id) or { return false }
		if failure := reply.failure { c.logs << failure.message.clone() }
		op.phase = .defaults
		return true
	}
	if op.phase == .waiting_default {
		child := c.operations[op.default_operation] or {
			c.fail_defaults(mut op, ordinary('Default configuration task was released'))
			return true
		}
		if child.phase != .done { return false }
		if failure := child.failure {
			contextual := 'Failed to apply default config option ${op.default_config_id}: ${failure.message}'
			if failure.kind in [.response_callback_dropped, .disconnect] || is_connection_closed(c) {
				c.fail_defaults(mut op, Failure{ kind: failure.kind, message: contextual, protocol: failure.protocol })
				return true
			}
			c.logs << contextual
			message := if protocol := failure.protocol {
				protocol.message.clone()
			} else {
				failure.message.clone()
			}
			thread_state := c.threads[op.thread_id] or {
				c.fail_defaults(mut op, ordinary('New session was released before applying defaults'))
				return true
			}
			op.native_id = c.native.enqueue(&NativeRequest{
				kind:         .push_notice
				thread_id:    op.thread_id
				native_lease: thread_state.capture.native_lease
				payload:      json2.Any({
					'severity':    json2.Any('warning')
					'message':     json2.Any('Saved config default was not applied')
					'description': json2.Any('${op.default_config_id}: ${message}')
				})
			}) or {
				c.fail_defaults(mut op, ordinary(err.msg()))
				return true
			}
			op.phase = .warning_notice
			return true
		}
		op.phase = .defaults
		return true
	}
	options := c.session_config_options(op.session_id) or {
		c.fail_defaults(mut op, ordinary('New session was released before applying defaults'))
		return true
	}
	if !c.settings.available {
		c.finish_operation(mut op)
		return true
	}
	defaults := c.settings.agents[c.id] or {
		c.finish_operation(mut op)
		return true
	}
	for option in options.config_options(c) {
		config_id := string_field(&option, 'configId') or { continue }
		if config_id in op.attempted { continue }
		default_option := defaults.config_options[config_id] or { continue }
		kind := string_field(&option, 'type') or { continue }
		current := field(&option, 'currentValue') or { continue }
		if kind == 'boolean' {
			if default_option.kind != .boolean || current !is bool { continue }
			if current is bool {
				if current == default_option.boolean { continue }
			}
		} else if kind == 'select' {
			if default_option.kind != .value_id || current !is string { continue }
			if current is string {
				if current == default_option.value_id { continue }
			}
		} else {
			continue
		}
		value := default_value(&default_option)
		if !config_option_supports_value(&option, &value) { continue }
		// Re-read dependent offers after each reply, but never retry a rejected or
		// normalized default for the same option and fight the agent's decisions.
		op.attempted << config_id.clone()
		op.default_config_id = config_id.clone()
		task := options.set_config_option(mut c, config_id, &value)
		record := c.tasks[task.id] or {
			c.fail_defaults(mut op, ordinary('Default configuration task was released'))
			return true
		}
		op.default_operation = record.operation_id
		op.phase = .waiting_default
		return true
	}
	c.finish_operation(mut op)
	return true
}

fn (mut c AcpV2Connection) fail_defaults(mut op Operation, failure Failure) {
	op.failure = failure
	c.cleanup_new_session(mut op)
	c.finish_operation(mut op)
}

pub fn (watch &ConfigWatch) changed(c &AcpV2Connection) bool {
	cell := c.config_cells[watch.cell_id] or { return false }
	return cell.revision != watch.revision
}

pub fn (watch &ConfigWatch) is_closed(c &AcpV2Connection) bool {
	cell := c.config_cells[watch.cell_id] or { return true }
	return !cell.watcher_open
}
