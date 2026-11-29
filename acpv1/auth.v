// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn auth_methods_from_v1(methods []json2.Any) ![]json2.Any {
	mut result := []json2.Any{}
	for method in methods {
		mut object := p_object(&method) or { return error('Invalid legacy authentication method') }
		kind := p_string_field(&method, 'type') or { 'agent' }
		if kind !in ['agent', 'terminal'] {
			return error('Unsupported legacy authentication method')
		}
		id := p_string_field(&method, 'id') or { return error('Authentication method is missing id') }
		object.delete('id')
		object['methodId'] = json2.Any(id)
		object['type'] = json2.Any(kind.clone())
		if kind == 'terminal' {
			if env := p_field(&method, 'env') {
				environment := p_object(&env) or { return error('Invalid terminal authentication environment') }
				mut names := environment.keys()
				names.sort()
				mut variables := []json2.Any{}
				for name in names {
					value := environment[name] or { continue }
					variables << json2.Any({
						'name':  json2.Any(name.clone())
						'value': clone_protocol(&value)
					})
				}
				object['env'] = json2.Any(variables)
			}
		}
		result << json2.Any(object)
	}
	return result
}

pub fn (c &AcpConnection) auth_methods() []json2.Any {
	mut result := []json2.Any{}
	for method in c.auth_methods_value { result << clone_protocol(&method) }
	return result
}

pub fn (c &AcpConnection) auth_status() ?AuthStatusWatch {
	if !c.auth_status_enabled { return none }
	return AuthStatusWatch{ revision: c.auth_status_revision, value: p_optional(c.auth_status_value) }
}

fn auth_status_from_v1(value json2.Any) json2.Any {
	mut state := p_string_field(&value, 'state') or { 'unknown' }
	if state !in ['authenticated', 'unauthenticated', 'not_required'] { state = 'unknown' }
	mut accounts := []json2.Any{}
	if raw_accounts := p_field(&value, 'accounts') {
		for account in p_array(&raw_accounts) or { []json2.Any{} } {
			mut mapped := map[string]json2.Any{}
			for key in ['label', 'active', 'description', 'name', 'email', 'organization'] {
				if item := p_field(&account, key.clone()) { mapped[key] = item }
			}
			accounts << json2.Any(mapped)
		}
	}
	return json2.Any({
		'state':    json2.Any(state)
		'accounts': json2.Any(accounts)
	})
}

pub fn (mut c AcpConnection) handle_auth_status_update(value json2.Any) {
	if !c.auth_status_enabled { return }
	c.auth_status_value = auth_status_from_v1(value)
	// Even an identical notification supersedes any outstanding status query.
	c.auth_status_revision++
}

pub fn (mut c AcpConnection) refresh_auth_status() {
	if !c.auth_status_enabled { return }
	if previous := c.auth_request { c.rpc.cancel_request(previous) }
	id := c.rpc.send_request('auth/status', json2.Any(map[string]json2.Any{})) or {
		c.handle_auth_status_update(json2.Any({
			'state': json2.Any('unknown')
		}))
		return
	}
	c.auth_request = id
	c.add_root_operation(RootOperation{ kind: .auth_query, request_id: id, generation: c.auth_status_revision })
}

// Supports the _meta method used before terminal authentication stabilization.
pub fn meta_terminal_auth_task(agent_id string, method_id string, method json2.Any) ?SpawnInTerminal {
	meta := p_field(&method, '_meta') or { return none }
	raw := p_field(&meta, 'terminal-auth') or { return none }
	label := p_string_field(&raw, 'label') or { return none }
	command := p_string_field(&raw, 'command') or { return none }
	mut args := []string{}
	if values := p_field(&raw, 'args') {
		for value in p_array(&values) or { return none } {
			args << p_string(&value) or { return none }
		}
	}
	mut env := map[string]string{}
	if values := p_field(&raw, 'env') {
		for key, value in p_object(&values) or { return none } {
			env[key] = p_string(&value) or { return none }
		}
	}
	return SpawnInTerminal{ id: 'external-agent-${agent_id}-${method_id}-login', label: label, command: command, args: args, env: env }
}

fn terminal_task_json(task &SpawnInTerminal) json2.Any {
	mut env := map[string]json2.Any{}
	for key, value in task.env { env[key] = json2.Any(value.clone()) }
	return json2.Any({
		'id':      json2.Any(task.id.clone())
		'label':   json2.Any(task.label.clone())
		'command': json2.Any(task.command.clone())
		'args':    p_strings(task.args.clone())
		'env':     json2.Any(env)
	})
}

pub fn (mut c AcpConnection) terminal_auth_task(method_id string) ?RootTask {
	methods := c.auth_methods()
	for method in methods {
		if (p_string_field(&method, 'methodId') or { '' }) != method_id { continue }
		kind := p_string_field(&method, 'type') or { '' }
		match kind {
			'terminal' {
				id := c.root_adapter.first_class_terminal_auth(c.id.clone(), method) or {
					return c.add_root_operation(RootOperation{ kind: .terminal_auth, done: true, failure: p_failure(err.msg()) })
				}
				return c.add_root_operation(RootOperation{ kind: .terminal_auth, request_id: id })
			}
			'agent' {
				task := meta_terminal_auth_task(c.id.clone(), method_id.clone(), method) or { return none }
				return c.add_root_operation(RootOperation{ kind: .terminal_auth, done: true, result: terminal_task_json(&task) })
			}
			else { return none }
		}
	}
	return none
}

pub fn (mut c AcpConnection) authenticate(method_id string) !RootTask {
	mut supported := false
	for method in c.auth_methods() {
		if (p_string_field(&method, 'type') or { '' }) == 'agent'
			&& (p_string_field(&method, 'methodId') or { '' }) == method_id {
			supported = true
			break
		}
	}
	if !supported { return error('Authentication method is not supported for agent-managed login') }
	id := c.rpc.send_request('authenticate', json2.Any({
		'methodId': json2.Any(method_id)
	}))!
	return c.add_root_operation(RootOperation{ kind: .authenticate, request_id: id })
}

pub fn (c &AcpConnection) supports_logout() bool { return c.capabilities.auth_logout }

pub fn (mut c AcpConnection) logout() !RootTask {
	if !c.supports_logout() { return error('Logout is not supported by this agent.') }
	id := c.rpc.send_request('logout', json2.Any(map[string]json2.Any{}))!
	return c.add_root_operation(RootOperation{ kind: .logout, request_id: id })
}
