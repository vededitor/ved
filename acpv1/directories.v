// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn session_directories_from_work_dirs(work_dirs []string, supports_additional_directories bool) !SessionDirectories {
	if work_dirs.len == 0 { return error('Working directory cannot be empty') }
	mut additional := []string{}
	if supports_additional_directories { additional = work_dirs[1..].clone() }
	return SessionDirectories{ cwd: work_dirs[0].clone(), additional_directories: additional }
}

pub fn (directories &SessionDirectories) into_new_session_request(mcp_servers []json2.Any) json2.Any {
	return json2.Any(directories.request_fields(mcp_servers))
}

pub fn (directories &SessionDirectories) into_load_session_request(session_id string, mcp_servers []json2.Any) json2.Any {
	mut fields := directories.request_fields(mcp_servers)
	fields['sessionId'] = session_id.clone()
	return json2.Any(fields)
}

pub fn (directories &SessionDirectories) into_resume_session_request(session_id string, mcp_servers []json2.Any) json2.Any {
	mut fields := directories.request_fields(mcp_servers)
	fields['sessionId'] = session_id.clone()
	return json2.Any(fields)
}

fn (directories &SessionDirectories) request_fields(mcp_servers []json2.Any) map[string]json2.Any {
	mut additional := []json2.Any{}
	for path in directories.additional_directories { additional << json2.Any(path.clone()) }
	return {
		'cwd':                   json2.Any(directories.cwd.clone())
		'additionalDirectories': json2.Any(additional)
		'mcpServers':            json2.Any(cfg_clone_options(mcp_servers))
	}
}
