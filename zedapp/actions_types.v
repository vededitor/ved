// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

// Payloads retain the source action's absent-vs-explicit window preference.
pub struct WorkspaceAction implements IClone {
pub mut:
	name                     string
	url                      string
	create_new_window        ?bool
	from_existing_connection bool
	persist                  bool
}

pub struct OpenPathResult implements IClone {
pub mut:
	paths              []string
	open_in_new_window bool
}

pub struct HostOpenPathResult implements IClone {
pub:
	value ?OpenPathResult
}

enum ActionJobKind {
	input_latency
	accessibility
	browser
	remote
	scheme
	new_window
	new_file
	close_project
	server_settings
	font_update
}

enum ActionJobPhase {
	snapshot
	format_report
	language
	create_buffer
	parse_url
	remote_prompt
	child_task
	scheme_registration
	open_window
	remove_group
	server_buffer
	server_path
	font_begin
	font_apply
}

struct ActionJob implements IClone {
mut:
	task              Task
	kind              ActionJobKind
	phase             ActionJobPhase
	request_id        u64
	child_task        Task
	workspace_id      u64
	window_id         u64
	project_id        u64
	project_captured  bool
	buffer_captured   u64
	app_state_id      u64
	fs_id             u64
	text              string
	language          ?string
	create_new_window bool
	font_action       string
}

enum QuitPhase {
	prompt_start
	prompt_answer
	prepare
}

struct QuitJob implements IClone {
mut:
	task       Task
	phase      QuitPhase
	request_id u64
	windows    []u64
}

struct LogJob implements IClone {
mut:
	task             Task
	workspace_id     u64
	window_id        u64
	old_request      u64
	new_request      u64
	language_request u64
	old_reply        ?HostReply
	new_reply        ?HostReply
	language_reply   ?HostReply
	buffer_request   u64
	project_id       u64
	project_captured bool
	text             string
	language         ?string
	path             string
}

pub struct AboutIcon implements IClone {
pub:
	resource string
	format   string = 'png'
}

pub struct AboutWindow implements IClone {
pub mut:
	focus_id      u64
	ok_focus_id   u64
	copy_focus_id u64
	app_icon      AboutIcon
	message       string
	commit        ?string
	full_version  string
}

struct AboutOpenJob implements IClone {
mut:
	task       Task
	request_id u64
	about      AboutWindow
}

pub struct ActionsRuntime implements IClone {
pub mut:
	registered_app_states map[u64]u64
	registered_actions    map[u64][]string
	jobs                  map[u64]ActionJob
	quit_jobs             map[u64]QuitJob
	log_jobs              map[u64]LogJob
	about_open_jobs       map[u64]AboutOpenJob
	about_windows         map[u64]AboutWindow
}

pub struct DebugError {}

pub fn (_ &DebugError) primary_message() string {
	return 'Error: Prepare rename via rust-analyzer failed: No references found at position'
}

pub fn (_ &DebugError) severity() string { return 'warning' }

pub fn (_ &DebugError) primary_action() string { return 'dismiss' }

pub struct SecondDebugError {}

pub fn (_ &SecondDebugError) primary_message() string {
	return 'This is some error to ignore.'
}

pub fn (_ &SecondDebugError) severity() string { return 'error' }

pub fn (_ &SecondDebugError) primary_action() string { return 'dismiss' }
