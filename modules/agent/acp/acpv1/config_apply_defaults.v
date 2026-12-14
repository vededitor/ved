// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

fn (c &AcpConnection) default_operation(id u64) ?DefaultConfigOperation {
	if operation := c.default_operations[id] { return operation.clone() }
	return none
}

pub fn (mut c AcpConnection) apply_default_config_options(session_id string, config_id u64) !u64 {
	c.config_cell(config_id) or { return error('Configuration cell was released') }
	mut id := u64(1)
	for existing in c.default_operations.keys() { if existing >= id { id = existing + 1 } }
	c.default_operations[id] = DefaultConfigOperation{ session_id: session_id.clone(), cell_id: config_id }
	c.progress_default_operation(id)
	return id
}

pub fn (c &AcpConnection) default_operation_done(id u64) bool {
	operation := c.default_operation(id) or { return true }
	return operation.done
}

pub fn (mut c AcpConnection) cancel_default_operation(id u64) {
	mut operation := c.default_operation(id) or { return }
	if operation.done { return }
	if request_id := operation.waiting {
		// Dropping the Rust default task drops its in-flight set future. A late
		// wire reply must therefore not run the discarded cell-update body.
		if mut pending := c.cfg_operation(request_id) {
			pending.done = true
			pending.failure = 'Default configuration task was cancelled'
			c.config_operations[pending.request_id] = pending.clone()
		}
	}
	if cancelled_request := operation.waiting {
		c.rpc.cancel_request(cancelled_request)
	}
	operation.cancelled = true
	operation.done = true
	c.default_operations[id] = operation.clone()
}

pub fn (mut c AcpConnection) progress_default_operations() {
	for id in c.default_operations.keys() { c.progress_default_operation(id) }
}

fn (mut c AcpConnection) progress_default_operation(id u64) {
	mut operation := c.default_operation(id) or { return }
	if operation.done { return }
	if request_id := operation.waiting {
		pending := c.cfg_operation(request_id) or { return }
		if !pending.done { return }
		if failure := pending.failure { c.logs << failure.clone() }
		operation.waiting = none
	}
	for {
		cell := c.config_cell(operation.cell_id) or {
			operation.done = true
			break
		}
		current_options := cfg_clone_options(cell.options)
		mut found := false
		mut candidate := json2.Any(json2.Null{})
		mut default_value := AgentConfigOptionValue{}
		mut selected_id := ''
		for option in current_options {
			config_id := cfg_field_string(option, 'configId') or { continue }
			// Retry deferred or reset defaults after dependent changes, but do not
			// repeat an attempt in the same state if defaults conflict.
			mut attempted := false
			for attempt in operation.attempts {
				if attempt.config_id == config_id && cfg_same_options(attempt.state, current_options) {
					attempted = true
					break
				}
			}
			if attempted { continue }
			value := c.defaults.config_option(config_id.clone()) or { continue }
			if cfg_default_already_set(option, value) { continue }
			candidate = clone_protocol(&option)
			default_value = value.clone()
			selected_id = config_id.clone()
			found = true
			break
		}
		if !found {
			operation.done = true
			break
		}
		operation.attempts << DefaultAttempt{ config_id: selected_id.clone(), state: cfg_clone_options(current_options) }
		value := cfg_default_to_apply(candidate, default_value) or {
			c.logs << 'Invalid default value for config option ' + selected_id + ' in ' + c.id
			continue
		}
		request_id := cell.set_config_option(operation.session_id, selected_id, value, mut c) or {
			c.logs << err.msg()
			continue
		}
		operation.waiting = request_id
		break
	}
	c.default_operations[id] = operation.clone()
}

fn cfg_default_already_set(option &json2.Any, value &AgentConfigOptionValue) bool {
	kind := cfg_field_string(option, 'type') or { return false }
	current := cfg_field(option, 'currentValue') or { return false }
	if kind == 'select' && value.kind == .value_id && current is string {
		return current == value.value_id
	}
	if kind == 'boolean' && value.kind == .boolean && current is bool {
		return current == value.boolean
	}
	return false
}

fn cfg_default_to_apply(option &json2.Any, value &AgentConfigOptionValue) ?json2.Any {
	kind := cfg_field_string(option, 'type') or { return none }
	if kind == 'boolean' && value.kind == .boolean {
		return json2.Any({
			'type':  json2.Any('boolean')
			'value': json2.Any(value.boolean)
		})
	}
	if kind == 'select' && value.kind == .value_id {
		choices_value := cfg_field(option, 'options') or { return none }
		choices := cfg_array(choices_value) or { return none }
		for choice in choices {
			if choice_id := cfg_field_string(choice, 'value') {
				if choice_id == value.value_id {
					return json2.Any({
						'type':  json2.Any('id')
						'value': json2.Any(value.value_id.clone())
					})
				}
			} else if group_choices := cfg_field(choice, 'options') {
				members := cfg_array(group_choices) or { continue }
				for member in members {
					if choice_id := cfg_field_string(member, 'value') {
						if choice_id == value.value_id {
							return json2.Any({
								'type':  json2.Any('id')
								'value': json2.Any(value.value_id.clone())
							})
						}
					}
				}
			}
		}
	}
	return none
}
