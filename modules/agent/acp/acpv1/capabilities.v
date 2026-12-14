// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn client_capabilities_for_agent(agent_id string) json2.Any {
	mut meta := {
		'terminal_output': json2.Any(true)
		'terminal-auth':   json2.Any(true)
	}
	if agent_id == 'cursor' { meta[parameterized_model_picker_meta_key] = json2.Any(true) }
	empty := json2.Any(map[string]json2.Any{})
	return json2.Any({
		'fs':          json2.Any({
			'readTextFile':  json2.Any(true)
			'writeTextFile': json2.Any(true)
		})
		'terminal':    json2.Any(true)
		'auth':        json2.Any({
			'terminal': json2.Any(true)
		})
		'session':     json2.Any({
			'configOptions': json2.Any({
				'boolean': clone_protocol(&empty)
			})
			'compaction':    clone_protocol(&empty)
			'notices':       clone_protocol(&empty)
		})
		'elicitation': json2.Any({
			'form': clone_protocol(&empty)
			'url':  clone_protocol(&empty)
		})
		'subagents':   clone_protocol(&empty)
		'plan':        clone_protocol(&empty)
		'_meta':       json2.Any(meta)
	})
}

pub fn capabilities_from_v1(value json2.Any) !AgentCapabilities {
	p_object(&value) or { return error('Invalid ACP agent capabilities') }
	session := p_field(&value, 'sessionCapabilities') or { json2.Any(map[string]json2.Any{}) }
	auth := p_field(&value, 'auth') or { json2.Any(map[string]json2.Any{}) }
	load := p_field(&value, 'loadSession') or { json2.Any(false) }
	return AgentCapabilities{ load_session: p_bool(&load) or { false }, session_close: p_has(&session, 'close'), session_resume: p_has(&session, 'resume'), session_additional_directories: p_has(&session, 'additionalDirectories'), session_options: p_has(&session, 'options'), session_list: p_has(&session, 'list'), session_delete: p_has(&session, 'delete'), auth_status: p_has(&auth, 'status'), auth_logout: p_has(&auth, 'logout'), prompt: p_field(&value, 'promptCapabilities') or { json2.Any(map[string]json2.Any{}) }, raw: value }
}

pub fn (c &AcpConnection) prompt_capabilities() json2.Any {
	mut result := map[string]json2.Any{}
	for key in ['image', 'audio', 'embeddedContext'] {
		flag := p_field(&c.capabilities.prompt, key.clone()) or { continue }
		if p_bool(&flag) or { false } { result[key] = json2.Any(map[string]json2.Any{}) }
	}
	if meta := p_field(&c.capabilities.prompt, '_meta') { result['_meta'] = meta }
	return json2.Any(result)
}

pub fn client_builder(name string) ClientBuilder {
	// Each handler forwards its owned inputs onto the foreground dispatch queue.
	// Queue identity replaces the cloned Send sender captured by every Rust closure.
	return ClientBuilder{
		name:                  name
		request_handlers:      ['session/request_permission', 'fs/write_text_file', 'fs/read_text_file',
			'terminal/create', 'terminal/kill', 'terminal/release', 'terminal/output',
			'terminal/wait_for_exit', 'elicitation/create']
		notification_handlers: [
			'auth/status_update',
			'session/update',
			'elicitation/complete',
		]
	}
}

pub fn (c &AcpConnection) with_v2_client_ingress(builder ClientBuilder) ClientBuilder {
	// Supported v2 ingress retains the same foreground owner and does not
	// change the v1 protocol used by this connection's transport.
	return ClientBuilder{
		name:                  builder.name.clone()
		transport_version:     builder.transport_version
		foreground_runtime_id: c.runtime_handle.id
		request_handlers:      builder.request_handlers.clone()
		notification_handlers: builder.notification_handlers.clone()
		v2_ingress:            true
	}
}

pub fn connect_client_future(name string, runtime_id u64) RuntimeHandle {
	builder := client_builder(name)
	return RuntimeHandle{
		id:      runtime_id
		builder: ClientBuilder{
			name:                  builder.name.clone()
			transport_version:     builder.transport_version
			foreground_runtime_id: runtime_id
			request_handlers:      builder.request_handlers.clone()
			notification_handlers: builder.notification_handlers.clone()
		}
		started: true
	}
}

pub fn (c &AcpConnection) subscribe_debug_messages() DebugSubscription {
	mut history := []DebugMessage{}
	for message in c.debug_messages { history << message.clone() }
	return DebugSubscription{ history: history, cursor: c.debug_messages.len }
}

pub fn (c &AcpConnection) read_debug_messages(mut subscription DebugSubscription) []DebugMessage {
	mut result := []DebugMessage{}
	for index in subscription.cursor .. c.debug_messages.len {
		result << c.debug_messages[index].clone()
	}
	subscription.cursor = c.debug_messages.len
	return result
}

pub fn (c &AcpConnection) agent_id() string { return c.id.clone() }

pub fn (c &AcpConnection) telemetry_id() string { return c.telemetry_id_value.clone() }

pub fn (c &AcpConnection) agent_version() ?string {
	return cfg_optional_string(c.agent_version_value)
}
