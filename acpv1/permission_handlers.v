// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn permission_option_from_v1(option json2.Any) !json2.Any {
	mut fields := h_object(&option)!
	kind := h_text(&option, 'kind') or { return error('unsupported permission option kind') }
	if kind !in ['allow_once', 'allow_always', 'reject_once', 'reject_always'] {
		return error('unsupported permission option kind')
	}
	if h_text(&option, 'optionId') == none || h_text(&option, 'name') == none {
		return error('Invalid permission option')
	}
	// v1 and v2 use these same four wire discriminants. Metadata remains owned.
	fields['kind'] = json2.Any(kind)
	return json2.Any(fields)
}

pub fn permission_outcome_to_v1(outcome json2.Any) !json2.Any {
	kind := h_text(&outcome, 'outcome') or { return error('Invalid permission outcome') }
	if kind in ['cancelled', 'interrupted_by_follow_up'] {
		return json2.Any({
			'outcome': json2.Any('cancelled')
		})
	}
	if kind == 'selected' {
		option_id := h_text(&outcome, 'optionId') or { return error('Missing selected permission option') }
		return json2.Any({
			'outcome':  json2.Any('selected')
			'optionId': json2.Any(option_id)
		})
	}
	return error('Invalid permission outcome')
}

pub fn (mut c AcpConnection) handle_request_permission(params json2.Any, responder_id u64) {
	thread_id := c.h_begin_thread(&params, responder_id) or { return }
	mut pending := PendingHandler{
		responder_id: responder_id
		thread_id:    thread_id
		step:         .permission_begin
		params:       clone_protocol(&params)
	}
	options_value := h_field(&params, 'options') or {
		c.h_finish_error(pending, h_invalid('Missing permission options'))
		return
	}
	options := h_array(&options_value) or {
		c.h_finish_error(pending, h_invalid(err.msg()))
		return
	}
	mut converted := []json2.Any{}
	for option in options {
		converted << permission_option_from_v1(option) or {
			c.h_finish_error(pending, h_invalid(err.msg()))
			return
		}
	}
	tool_call := h_field(&params, 'toolCall') or {
		c.h_finish_error(pending, h_invalid('Missing toolCall'))
		return
	}
	if !c.h_require_thread(&pending) { return }
	c.h_start(mut pending, .authorize_permission, json2.Any({
		'toolCall':          tool_call
		'options':           json2.Any(converted)
		'authorizationKind': json2.Any('permission_grant')
		'optionsKind':       json2.Any('flat')
	}))
}

pub fn (mut c AcpConnection) handle_create_elicitation(params json2.Any, responder_id u64) {
	mut pending := PendingHandler{
		responder_id: responder_id
		step:         .elicitation_convert
		params:       clone_protocol(&params)
	}
	// Conversion and handle_elicitation are sibling-module APIs. Keeping all
	// three awaited stages preserves conversion failures and responder wrapping.
	c.h_start(mut pending, .convert_elicitation_request, params)
}

pub fn (mut c AcpConnection) handle_complete_elicitation(params json2.Any) {
	elicitation_id := h_text(&params, 'elicitationId') or {
		c.logs << 'Missing elicitationId'
		return
	}
	mut converted := {
		'elicitationId': json2.Any(elicitation_id)
	}
	if meta := h_field(&params, '_meta') { converted['_meta'] = meta }
	mut pending := PendingHandler{ step: .elicitation_complete, blocks_foreground: true }
	c.h_start(mut pending, .complete_elicitation, json2.Any(converted))
}

pub fn (mut c AcpConnection) handle_write_text_file(params json2.Any, responder_id u64) {
	thread_id := c.h_begin_thread(&params, responder_id) or { return }
	mut pending := PendingHandler{
		responder_id: responder_id
		thread_id:    thread_id
		step:         .write_file
	}
	path := h_text(&params, 'path') or {
		c.h_finish_error(pending, h_invalid('Missing path'))
		return
	}
	content := h_text(&params, 'content') or {
		c.h_finish_error(pending, h_invalid('Missing content'))
		return
	}
	if !c.h_require_thread(&pending) { return }
	c.h_start(mut pending, .write_text_file, json2.Any({
		'path':    json2.Any(path)
		'content': json2.Any(content)
	}))
}

pub fn (mut c AcpConnection) handle_read_text_file(params json2.Any, responder_id u64) {
	thread_id := c.h_begin_thread(&params, responder_id) or { return }
	mut pending := PendingHandler{
		responder_id: responder_id
		thread_id:    thread_id
		step:         .read_file
	}
	if c.h_request_cancelled(&pending) {
		c.h_finish_error(pending, h_cancelled())
		return
	}
	path := h_text(&params, 'path') or {
		c.h_finish_error(pending, h_invalid('Missing path'))
		return
	}
	mut args := {
		'path': json2.Any(path)
		'diff': json2.Any(false)
	}
	if line := h_field(&params, 'line') { args['line'] = line }
	if limit := h_field(&params, 'limit') { args['limit'] = limit }
	if !c.h_require_thread(&pending) { return }
	c.h_start(mut pending, .read_text_file, json2.Any(args))
}
