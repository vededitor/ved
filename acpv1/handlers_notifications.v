// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn (c &AcpConnection) client_foreground_blocked() bool {
	return c.handlers.foreground_blocked
}

pub fn (mut c AcpConnection) apply_v1_subagent_update(parent_thread_id u64, update json2.Any) {
	c.retain_thread(parent_thread_id) or {
		c.logs << err.msg()
		return
	}
	mut pending := PendingHandler{
		thread_id:         parent_thread_id
		owns_thread_lease: true
		step:              .subagent_convert
		update:            clone_protocol(&update)
		blocks_foreground: true
	}
	c.h_start(mut pending, .convert_subagent_update, update)
}

fn (mut c AcpConnection) h_complete_subagent(mut pending PendingHandler, reply HandlerReply) {
	match pending.step {
		.subagent_convert {
			mut converted := h_object(&reply.value) or {
				c.h_finish_error(pending, h_error(err.msg()))
				return
			}
			parent := c.thread_snapshot(pending.thread_id) or {
				c.h_finish_error(pending, h_error('Subagent parent was released'))
				return
			}
			if c.is_replaying(parent.session_id) {
				// MaybeUndefined::Undefined is omission, distinct from explicit null.
				converted.delete('state')
				converted.delete('capabilities')
			}
			pending.update = json2.Any(converted)
			pending.step = .subagent_apply
			c.h_start(mut pending, .apply_subagent_update, clone_protocol(&pending.update))
		}
		.subagent_apply {
			// A v1 subagent has no stream or prompt response of its own that
			// reports activity, so the parent's snapshot is the only source.
			state := h_field(&pending.update, 'state') or {
				c.h_finish(pending, h_empty())
				return
			}
			if reply.thread_id == 0 || !c.thread_alive(reply.thread_id) {
				c.h_finish_error(pending, h_error('Subagent adapter returned no live thread'))
				return
			}
			c.retain_thread(reply.thread_id) or {
				c.h_finish_error(pending, h_error(err.msg()))
				return
			}
			pending.extra_thread_lease = pending.thread_id
			pending.thread_id = reply.thread_id
			pending.step = .subagent_state
			if state is json2.Null {
				c.h_start(mut pending, .clear_session_state, h_empty())
			} else {
				c.h_start(mut pending, .update_session_state, state)
			}
		}
		.subagent_state { c.h_finish(pending, h_empty()) }
		else { c.h_finish_error(pending, h_error('Invalid subagent continuation')) }
	}
}

pub fn (mut c AcpConnection) handle_session_notification(notification json2.Any) {
	session_id := h_text(&notification, 'sessionId') or {
		c.logs << 'Received session notification without sessionId'
		return
	}
	update := h_field(&notification, 'update') or {
		c.logs << 'Received session notification without update'
		return
	}
	kind := h_text(&update, 'sessionUpdate') or {
		c.logs << 'Received session notification without sessionUpdate'
		return
	}
	// Extract everything while briefly borrowing the canonical session owner.
	session := c.session_snapshot(session_id.clone()) or {
		c.logs << 'Received session notification for unknown session: ${session_id}'
		return
	}
	if session.subagent_root != none && c.is_replaying(session_id.clone())
		&& kind == 'config_option_update' {
		return
	}
	// Borrow is dropped here. Apply mode/config/session-list updates without
	// holding it; these cells remain live even when a load's thread was abandoned.
	if kind == 'current_mode_update' {
		if mode_id := session.mode_id {
			if value := h_text(&update, 'currentModeId') {
				c.replace_current_mode(mode_id, value) or {
					c.logs << err.msg()
					return
				}
			}
		}
	}
	if kind == 'config_option_update' {
		if config_id := session.config_id {
			options_value := h_field(&update, 'configOptions') or {
				c.logs << 'Missing configOptions'
				return
			}
			options := parse_config_options(options_value) or {
				c.logs << err.msg()
				return
			}
			c.replace_config_options(config_id, options) or {
				c.logs << err.msg()
				return
			}
		}
	}
	if kind == 'session_info_update' && c.session_list_available {
		AcpSessionList{}.send_info_update(session_id.clone(), clone_protocol(&update), mut c)
	}
	// Abandoned loads can keep replaying until their wire operation settles.
	if !c.thread_alive(session.thread_id) { return }
	if kind in ['subagent_update', 'session_message', 'session_message_chunk']
		&& !c.accepts_subagent_updates {
		c.logs << 'Ignoring a subagents update for ${session_id}: Zed did not advertise the subagents capability'
		return
	}
	if kind == 'subagent_update' {
		c.apply_v1_subagent_update(session.thread_id, update)
		return
	}
	c.retain_thread(session.thread_id) or {
		c.logs << err.msg()
		return
	}
	mut pending := PendingHandler{
		thread_id:         session.thread_id
		owns_thread_lease: true
		step:              .notification_forward
		update:            clone_protocol(&update)
		blocks_foreground: true
	}
	// Pre-handle: a ToolCall's terminal_info creates/registers a display-only terminal.
	if kind == 'tool_call' {
		if meta := h_field(&update, '_meta') {
			if info := h_field(&meta, 'terminal_info') {
				if terminal_id := h_text(&info, 'terminal_id') {
					mut args := {
						'terminalId':      json2.Any(terminal_id)
						'label':           json2.Any(h_text(&update, 'title') or { '' })
						'cursorShape':     json2.Any('default')
						'alternateScroll': json2.Any('on')
						'scrollbackLines': json2.Any(0)
						'outputByteLimit': json2.Any(json2.Null{})
					}
					if cwd := h_text(&info, 'cwd') { args['cwd'] = json2.Any(cwd) }
					pending.step = .notification_pre
					c.h_start(mut pending, .create_display_terminal, json2.Any(args))
					return
				}
			}
		}
	}
	c.h_start(mut pending, .forward_session_update, update)
}

fn (mut c AcpConnection) h_notification_continue(mut pending PendingHandler) {
	if pending.step == .notification_pre {
		// Forward the update to acp_thread only after terminal registration.
		pending.step = .notification_forward
		c.h_start(mut pending, .forward_session_update, clone_protocol(&pending.update))
		return
	}
	if pending.step == .notification_forward {
		// Post-handle: stream terminal output/exit on ToolCallUpdate metadata.
		if h_text(&pending.update, 'sessionUpdate') or { '' } == 'tool_call_update' {
			if meta := h_field(&pending.update, '_meta') {
				if output := h_field(&meta, 'terminal_output') {
					if terminal_id := h_text(&output, 'terminal_id') {
						if data := h_text(&output, 'data') {
							pending.step = .notification_output
							c.h_start(mut pending, .terminal_output_event, json2.Any({
								'terminalId': json2.Any(terminal_id)
								'data':       json2.Any(data)
							}))
							return
						}
					}
				}
			}
		}
		pending.step = .notification_output
	}
	if pending.step == .notification_output {
		if h_text(&pending.update, 'sessionUpdate') or { '' } == 'tool_call_update' {
			if meta := h_field(&pending.update, '_meta') {
				if exit := h_field(&meta, 'terminal_exit') {
					if terminal_id := h_text(&exit, 'terminal_id') {
						mut status := map[string]json2.Any{}
						if code_value := h_field(&exit, 'exit_code') {
							if code := h_u64(&code_value) {
								status['exitCode'] = json2.Any(u32(code))
							}
						}
						if signal := h_text(&exit, 'signal') {
							status['signal'] = json2.Any(signal)
						}
						pending.step = .notification_exit
						c.h_start(mut pending, .terminal_exit_event, json2.Any({
							'terminalId': json2.Any(terminal_id)
							'status':     json2.Any(status)
						}))
						return
					}
				}
			}
		}
	}
	c.h_finish(pending, h_empty())
}
