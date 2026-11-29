// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

pub struct ProcessOutput implements IClone {
pub:
	text      string
	exit_code ?int
	signal    ?string
	truncated bool
}

pub struct TerminalExitStatus implements IClone {
pub:
	exit_code ?int
	signal    ?string
}

pub struct ExternalTask {
pub:
	id u64
}

pub struct EnvironmentVariable implements IClone {
pub:
	name  string
	value string
}

pub struct TerminalRequest implements IClone {
pub:
	command           string
	extra_env         []EnvironmentVariable
	cwd               ?string
	output_byte_limit ?u64
	sandbox_wrap      ?string
}

pub struct SiblingThreadRequest implements IClone {
pub:
	title            string
	prompt           string
	agent_id         ?string
	model            ?string
	use_new_worktree bool
	worktree_name    ?string
	base_ref         ?string
}

pub struct SiblingThreadInfo implements IClone {
pub:
	title    string
	agent_id string
	model    ?string
	warning  ?string
}

pub struct AvailableAgents implements IClone {
pub:
	agents []AvailableAgent
}

pub struct AvailableAgent implements IClone {
pub:
	id        string
	name      string
	is_native bool
	models    []AvailableModel
}

pub struct AvailableModel implements IClone {
pub:
	id         string
	name       string
	is_default bool
}

pub interface TerminalHandle {
	id(cx &ThreadRuntime) !string
	current_output(cx &ThreadRuntime) !ProcessOutput
	wait_for_exit(cx &ThreadRuntime) !ExternalTask
	kill(mut cx ThreadRuntime) !
	was_stopped_by_user(cx &ThreadRuntime) !bool
}

pub interface SubagentHandle {
	id() string
	num_entries(cx &ThreadRuntime) int
	send(message string, mut cx ThreadRuntime) ExternalTask
}

pub interface ThreadEnvironment {
	create_terminal(request TerminalRequest, mut cx ThreadRuntime) ExternalTask
	create_subagent(label string, model ?string, mut cx ThreadRuntime) !string
	resume_subagent(session_id string, mut cx ThreadRuntime) !string
	create_sibling_thread(request SiblingThreadRequest, mut cx ThreadRuntime) !ExternalTask
	list_available_agents(cx &ThreadRuntime) !AvailableAgents
}

pub struct ThreadEnvironmentDefaults {}

pub fn (_ ThreadEnvironmentDefaults) resume_subagent(session_id string, mut cx ThreadRuntime) !string {
	return error('Resuming subagent sessions is not supported')
}

pub fn (_ ThreadEnvironmentDefaults) create_sibling_thread(request SiblingThreadRequest, mut cx ThreadRuntime) !ExternalTask {
	return error('Creating sibling threads is not supported in this environment')
}

pub fn (_ ThreadEnvironmentDefaults) list_available_agents(cx &ThreadRuntime) !AvailableAgents {
	return error('Listing available agents is not supported in this environment')
}

// Rust str::trim uses Unicode White_Space, not V's ASCII-only trim_space.
fn unicode_white_space(ch rune) bool {
	return ch in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (ch >= rune(0x2000) && ch <= rune(0x200a))
}

pub fn unicode_trim(text string) string {
	chars := text.runes()
	mut start := 0
	mut end := chars.len
	for start < end && unicode_white_space(chars[start]) { start++ }
	for end > start && unicode_white_space(chars[end - 1]) { end-- }
	return chars[start..end].string()
}
