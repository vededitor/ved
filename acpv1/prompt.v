// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn (c &AcpConnection) validate_prompt_content(content []json2.Any) ! {
	for block in content {
		content_to_v1(block) or { return error('This prompt contains content not supported by ACP v1') }
	}
}

// Typed conversion for the unavailable acp_thread content helper. All supported
// v1 variants preserve their annotations, MIME strings and opaque metadata.
pub fn content_to_v1(input json2.Any) !json2.Any {
	mut object := p_object(&input) or { return error('Invalid ACP content block') }
	kind := p_string_field(&input, 'type') or { return error('Unsupported content block') }
	if kind !in ['text', 'image', 'audio', 'resource_link', 'resource'] {
		return error('v2 custom content block cannot be represented in v1')
	}
	if kind == 'resource_link' {
		if icons := p_field(&input, 'icons') {
			if icons !is json2.Null && (p_array(&icons) or { return error('Invalid resource icons') }).len > 0 {
				return error('v2 resource link icons cannot be represented in v1')
			}
			object.delete('icons')
		}
		if size := p_field(&input, 'size') {
			if size is u64 {
				if size > u64(max_i64) { object.delete('size') }
			}
		}
	}
	if kind == 'resource' {
		resource := p_field(&input, 'resource') or { return error('Unsupported v2 embedded resource variant') }
		if !p_has(&resource, 'text') && !p_has(&resource, 'blob') {
			return error('Unsupported v2 embedded resource variant')
		}
	}
	if annotations := p_field(&input, 'annotations') {
		if audience := p_field(&annotations, 'audience') {
			if audience !is json2.Null {
				for role in p_array(&audience) or { return error('Invalid annotation audience') } {
					if (p_string(&role) or { '' }) !in ['assistant', 'user'] {
						return error('v2 annotation role cannot be represented in v1')
					}
				}
			}
		}
	}
	return json2.Any(object)
}

pub fn prompt_to_v1(params json2.Any) !json2.Any {
	session_id := p_string_field(&params, 'sessionId') or { return error('Prompt sessionId is missing') }
	content := p_field(&params, 'prompt') or { return error('Prompt content is missing') }
	mut prompt := []json2.Any{}
	for block in p_array(&content) or { return error('Prompt content is not an array') } {
		prompt << content_to_v1(block)!
	}
	mut result := {
		'sessionId': json2.Any(session_id)
		'prompt':    json2.Any(prompt)
	}
	if meta := p_field(&params, '_meta') { result['_meta'] = meta }
	return json2.Any(result)
}

pub fn (mut c AcpConnection) prompt(params json2.Any) !RootTask {
	session_id := p_string_field(&params, 'sessionId') or { return error('Prompt sessionId is missing') }
	converted := prompt_to_v1(params)!
	if mut session := c.session_snapshot(session_id.clone()) {
		if session.subagent_root != none { return error('Cannot prompt a subagent session') }
		session.suppress_abort_err = false
		c.sessions[session_id] = session
	}
	id := c.rpc.send_request('session/prompt', converted)!
	return c.add_root_operation(RootOperation{ kind: .prompt, request_id: id, session_id: session_id })
}
