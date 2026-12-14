// SPDX-License-Identifier: GPL-3.0-or-later
module acpv2

import modules.agent.acp.acpv1
import json2

pub struct SessionListRequest implements IClone {
pub:
	cwd    ?string
	cursor ?string
	meta   ?json2.Any
}

pub fn (c &AcpV2Connection) session_list() ?V2SessionList {
	capabilities := c.session_capabilities() or { return none }
	return V2SessionList{ delete_supported: has(&capabilities, 'delete') }
}

pub fn (list &V2SessionList) list_sessions(mut c AcpV2Connection, request &SessionListRequest) Task {
	mut params := map[string]json2.Any{}
	if cwd := request.cwd { params['cwd'] = json2.Any(cwd.clone()) }
	if cursor := request.cursor { params['cursor'] = json2.Any(cursor.clone()) }
	if meta := request.meta { params['_meta'] = acpv1.clone_protocol(&meta) }
	return c.scoped_request('session/list', &json2.Any(params))
}

pub fn (list &V2SessionList) supports_delete() bool { return list.delete_supported }

pub fn (list &V2SessionList) delete_session(mut c AcpV2Connection, session_id string) Task {
	if !list.supports_delete() { return c.failed_task('Deleting sessions is not supported') }
	if session := c.sessions[session_id] {
		if session.subagent_root != none {
			return c.failed_task('Cannot delete a subagent session')
		}
	}
	return c.scoped_request('session/delete', &json2.Any({
		'sessionId': json2.Any(session_id)
	}))
}

pub fn (list &V2SessionList) into_any() V2SessionList { return list.clone() }

pub fn session_list_response(value &json2.Any) !acpv1.AgentSessionListResponse {
	mut sessions := []acpv1.AgentSessionInfo{}
	for session in array_field(value, 'sessions') {
		id := required_string(&session, 'sessionId')!
		cwd := required_string(&session, 'cwd')!
		mut paths := [cwd]
		for additional in array_field(&session, 'additionalDirectories') {
			if additional is string {
				if additional !in paths { paths << additional.clone() }
			}
		}
		// List metadata is a snapshot: null-valued keys remain ordinary data.
		sessions << acpv1.AgentSessionInfo{ session_id: id, work_dirs: paths, title: string_field(&session, 'title'), updated_at: string_field(&session, 'updatedAt'), meta: field(&session, '_meta') }
	}
	return acpv1.AgentSessionListResponse{ sessions: sessions, next_cursor: string_field(value, 'nextCursor'), meta: field(value, '_meta') }
}

fn clone_list_response(value ?acpv1.AgentSessionListResponse) ?acpv1.AgentSessionListResponse {
	if response := value { return response.clone() }
	return none
}
