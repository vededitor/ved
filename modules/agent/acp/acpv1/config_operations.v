// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn (c &AcpConnection) config_cell(cell_id u64) ?ConfigOptions {
	if value := c.config_cells[cell_id] { return value.clone() }
	return none
}

pub fn (c &AcpConnection) mode_state(cell_id u64) ?SessionModeState {
	if value := c.mode_cells[cell_id] { return value.clone() }
	return none
}

fn (c &AcpConnection) cfg_operation(id u64) ?ConfigOperation {
	if operation := c.config_operations[id] { return operation.clone() }
	return none
}

pub fn (mut options ConfigOptions) replace_options(values &[]json2.Any) {
	options.options = cfg_clone_options(values)
	options.revision++
}

pub fn (mut c AcpConnection) replace_config_options(cell_id u64, values &[]json2.Any) ! {
	mut options := c.config_cell(cell_id) or { return error('Configuration cell was released') }
	options.replace_options(values)
	c.config_cells[cell_id] = options.clone()
}

pub fn (mut c AcpConnection) replace_current_mode(cell_id u64, mode_id string) ! {
	mut state := c.mode_state(cell_id) or { return error('Mode cell was released') }
	state.current_mode_id = mode_id.clone()
	c.mode_cells[cell_id] = state.clone()
}

pub fn (options &ConfigOptions) set_config_option(session_id string, config_id string, value json2.Any, mut c AcpConnection) !u64 {
	mut fields := cfg_v2_value_to_v1(value)!
	fields['sessionId'] = session_id.clone()
	fields['configId'] = config_id.clone()
	request_id := c.rpc.send_request('session/set_config_option', json2.Any(fields))!
	c.config_operations[request_id] = ConfigOperation{ kind: .set_option, cell_id: options.id, request_id: request_id }
	return request_id
}

pub fn (modes &AcpSessionModes) current_mode(c &AcpConnection) ?string {
	state := c.mode_state(modes.cell_id) or { return none }
	return state.current_mode_id.clone()
}

pub fn (modes &AcpSessionModes) all_modes(c &AcpConnection) []json2.Any {
	state := c.mode_state(modes.cell_id) or { return []json2.Any{} }
	mut values := []json2.Any{}
	for mode in state.available_modes { values << mode_from_v1(mode) }
	return values
}

pub fn (modes &AcpSessionModes) set_mode(mode_id string, mut c AcpConnection) !u64 {
	state := c.mode_state(modes.cell_id) or { return error('Mode cell was released') }
	old_mode := state.current_mode_id.clone()
	c.replace_current_mode(modes.cell_id, mode_id)!
	request_id := c.rpc.send_request('session/set_mode', json2.Any({
		'sessionId': json2.Any(modes.session_id.clone())
		'modeId':    json2.Any(mode_id.clone())
	})) or {
		c.replace_current_mode(modes.cell_id, old_mode) or {}
		return err
	}
	c.config_operations[request_id] = ConfigOperation{ kind: .set_mode, cell_id: modes.cell_id, request_id: request_id, old_mode: old_mode }
	return request_id
}

pub fn (options &AcpSessionConfigOptions) config_options(c &AcpConnection) []json2.Any {
	cell := c.config_cell(options.cell_id) or { return []json2.Any{} }
	return cfg_clone_options(cell.options)
}

pub fn (options &AcpSessionConfigOptions) set_config_option(config_id string, value json2.Any, mut c AcpConnection) !u64 {
	if options.read_only { return error('Subagent configuration options are read-only') }
	cell := c.config_cell(options.cell_id) or { return error('Configuration cell was released') }
	return cell.set_config_option(options.session_id, config_id, value, mut c)
}

pub fn (options &AcpSessionConfigOptions) watch(c &AcpConnection) ?ConfigWatch {
	cell := c.config_cell(options.cell_id) or { return none }
	return ConfigWatch{ cell_id: options.cell_id, revision: cell.revision }
}

pub fn (watch &ConfigWatch) changed(c &AcpConnection) bool {
	cell := c.config_cell(watch.cell_id) or { return false }
	return cell.revision != watch.revision
}

pub fn (c &AcpConnection) config_operation_result(id u64) !ConfigOperationPoll {
	operation := c.cfg_operation(id) or { return error('Unknown configuration task') }
	if failure := operation.failure { return error(failure) }
	return ConfigOperationPoll{ ready: operation.done, options: cfg_clone_options(operation.result) }
}

pub fn (mut c AcpConnection) progress_config_operations() {
	for id in c.config_operations.keys() {
		mut operation := c.cfg_operation(id) or { continue }
		if operation.done { continue }
		reply := c.rpc.poll_request(id) or { continue }
		operation.done = true
		if failure := reply.failure {
			operation.failure = failure.message.clone()
			operation.rpc_failure = failure.clone()
			if operation.kind == .set_mode {
				c.replace_current_mode(operation.cell_id, operation.old_mode) or {}
			}
		} else if operation.kind == .set_option {
			result := cfg_field(reply.value, 'configOptions') or {
				operation.failure = 'Missing configOptions response'
				c.config_operations[id] = operation.clone()
				continue
			}
			options := parse_config_options(result) or {
				operation.failure = err.msg()
				c.config_operations[id] = operation.clone()
				continue
			}
			c.replace_config_options(operation.cell_id, options) or {
				operation.failure = err.msg()
				c.config_operations[id] = operation.clone()
				continue
			}
			operation.result = cfg_clone_options(options)
		}
		c.config_operations[id] = operation.clone()
	}
}

pub fn (c &AcpConnection) config_operation_failure(id u64) ?RpcFailure {
	operation := c.cfg_operation(id) or { return none }
	return cfg_optional_failure(operation.rpc_failure)
}
