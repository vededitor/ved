// SPDX-License-Identifier: GPL-3.0-or-later
// Typed project, GPUI task, event stream, action log and image boundaries.
module readfiletool

import sync.arc

pub const name = 'read_file'
pub const max_line_len = 2000
pub const line_truncation_marker = '... (line truncated to 2000 chars)'

pub struct ReadFileToolInput implements IClone {
pub:
	path       string
	start_line ?u32
	end_line   ?u32
}

pub enum ContentKind {
	text
	image
}

pub struct ResultContent implements IClone {
pub:
	kind  ContentKind
	text  string
	image ?arc.Arc[string]
}

pub struct InputPayload implements Owned {
pub:
	input         ?ReadFileToolInput
	error_message string
}

pub struct Point {
pub:
	row    u32
	column u32
}

pub struct BufferSnapshot implements IClone {
pub:
	id     u64
	exists bool = true
	text   string
}

pub enum Operation {
	receive_input
	find_short_project_path
	resolve_global_skill
	load_global_skill
	canonicalize_worktree_roots
	resolve_project_path
	absolute_path
	global_excluded
	global_private
	worktree_excluded
	worktree_private
	is_directory
	authorize_symlink
	update_location
	is_image
	open_image
	process_image
	open_buffer_or_cancel
	buffer_outline
	buffer_read
	set_agent_location
	update_content
}

pub struct Request implements IClone {
pub:
	op               Operation
	path             string
	canonical_target string
	roots            []string
	project_path     string
	buffer_id        u64
	position         Point
	line             ?u32
	content          ResultContent
	tag              string
}

pub struct Reply implements IClone {
pub:
	present          bool
	flag             bool
	path             string
	canonical_target ?string
	roots            []string
	text             string
	buffer           BufferSnapshot
	image            ?arc.Arc[string]
}

pub struct Native implements Owned {
pub:
	state   string
	handler fn (&string, &Request) !Reply = missing_native
}

pub struct Host implements IClone {
pub:
	native arc.Arc[Native]
}

pub fn host(state string, handler fn (&string, &Request) !Reply) Host {
	return Host{ native: arc.new(Native{ state: state, handler: handler }) }
}

pub fn placeholder_host() Host { return host('', missing_native) }

fn missing_native(_ &string, request &Request) !Reply {
	return error('readfiletool external service is not connected: ${request.op}')
}

fn (host &Host) call(request &Request) !Reply {
	native := host.native.get()
	return native.handler(&native.state, request)!
}

pub struct ReadFileTool implements Owned {
pub:
	project               Host
	action_log            Host
	update_agent_location bool
}

pub fn new(project Host, action_log Host, update_agent_location bool) ReadFileTool {
	return ReadFileTool{ project: project, action_log: action_log, update_agent_location: update_agent_location }
}

pub struct ReadTask implements Owned {
	tool         arc.Arc[ReadFileTool]
	input        InputPayload
	event_stream Host
}

// Scheduling/awaiting is supplied by the embedding runtime. Moving ReadTask
// transfers the retained tool, input, project, action log and event owners.
pub fn run(tool arc.Arc[ReadFileTool], input InputPayload, event_stream Host) ReadTask {
	return ReadTask{ tool: tool, input: input, event_stream: event_stream }
}

pub fn kind() string { return 'read' }

pub fn tool_content_err(message string) ResultContent { return ResultContent{ text: message } }
