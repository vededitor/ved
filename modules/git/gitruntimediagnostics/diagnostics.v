// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/git_ui/src/git_runtime_diagnostics.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
//! Best-effort runtime diagnostics gathered to accompany the git job queue
//! debug dump. Every individual step is fallible and any failure is logged at
//! `warn` level and silently omitted from the output. The dump itself must
//! never fail just because diagnostics couldn't be collected.
//!
//! What we gather:
//! - All transitive descendant processes of the current Zed process
//!   (cross-platform via `sysinfo`).
//! - On Linux: each descendant's `/proc/<pid>/wchan` (kernel function the
//!   thread is currently sleeping in) and `State:` from `/proc/<pid>/status`.
//! - On macOS: for any descendant whose executable name contains `git`, a
//!   short `sample`-based user-space stack and `lsof` output. Both require
//!   the corresponding system binaries; if they aren't present or the
//!   invocation fails we skip them.
//! - On Windows: just the process tree (no portable way to grab another
//!   process's stack).
//!
//! The output is a `serde_json::Value`. Callers merge it into whatever larger
//! JSON payload they're producing.
//!
//! This is invoked from a developer-only "show git job queue" action, so it
//! is acceptable for the macOS path to spend a few seconds sampling.
module gitruntimediagnostics

import json2

pub enum Platform { linux macos windows other }
pub struct RefreshOptions implements Copy { pub: command bool executable bool }
pub struct Process implements IClone {
pub:
	pid u32
	parent ?u32
	name string
	executable ?string
	command []string
	status string
	run_time_seconds u64
}
pub struct CommandOutput { pub: success bool status string stdout string stderr string }

// The sysinfo, filesystem, process-executor and logging siblings are explicit
// injected boundaries. Implementations return owned snapshots/output.
pub interface Runtime {
	current_pid() !u32
	processes(options RefreshOptions) ![]Process
	read_file(path &string) !string
	exists(path &string) bool
	run(program &string, arguments &[]string) !CommandOutput
	warn(message &string)
}
pub struct UnavailableRuntime {}
pub fn (host &UnavailableRuntime) current_pid() !u32 { return error('sysinfo adapter unavailable') }
pub fn (host &UnavailableRuntime) processes(options RefreshOptions) ![]Process { return error('sysinfo adapter unavailable') }
pub fn (host &UnavailableRuntime) read_file(path &string) !string { return error('filesystem adapter unavailable') }
pub fn (host &UnavailableRuntime) exists(path &string) bool { return false }
pub fn (host &UnavailableRuntime) run(program &string, arguments &[]string) !CommandOutput { return error('command executor adapter unavailable') }
pub fn (host &UnavailableRuntime) warn(message &string) {}

fn warn(host &Runtime, message string) { host.warn(&message) }

pub fn gather(host &Runtime, platform Platform) json2.Any {
	mut diagnostic := map[string]json2.Any{}
	if tree := collect_process_tree(host) { diagnostic['processes'] = tree } else {
		warn(host, 'git runtime diagnostics: failed to collect process tree: ${err.msg()}')
	}
	if platform == .linux {
		if info := collect_linux_proc_info(host) { diagnostic['linux_proc'] = info } else {
			warn(host, 'git runtime diagnostics: failed to read /proc info: ${err.msg()}')
		}
	} else if platform == .macos {
		if info := collect_macos_git_child_diagnostics(host) {
			if info !is json2.Null { diagnostic['macos_git_children'] = info }
		} else { warn(host, 'git runtime diagnostics: failed to collect macOS git-child info: ${err.msg()}') }
	}
	return json2.Any(diagnostic)
}

/// Walk the descendant tree of the current process and return a JSON array
/// describing each descendant. Cross-platform; uses `sysinfo`.
pub fn collect_process_tree(host &Runtime) !json2.Any {
	current_pid := host.current_pid() or { return error('sysinfo::get_current_pid failed: ${err.msg()}') }
	system := host.processes(RefreshOptions{command: true, executable: true})!
	descendants := descendants_of(&system, current_pid)
	mut entries := []json2.Any{}
	for pid in descendants {
		for process in system {
			if process.pid != pid { continue }
			command := sanitize_cmd(process.command.clone())
			mut object := map[string]json2.Any{}
			object['pid'] = pid
			object['ppid'] = if parent := process.parent { json2.Any(parent) } else { json2.Any(json2.Null{}) }
			object['name'] = process.name.clone()
			object['exe'] = if path := process.executable { json2.Any(path.clone()) } else { json2.Any(json2.Null{}) }
			if argv := command {
				mut values := []json2.Any{}
				for argument in argv { values << json2.Any(argument.clone()) }
				object['cmd'] = values
			} else { object['cmd'] = json2.Null{} }
			object['status'] = process.status.clone()
			object['run_time_secs'] = process.run_time_seconds
			entries << json2.Any(object)
			break
		}
	}
	return json2.Any({'zed_pid': json2.Any(current_pid), 'descendant_count': json2.Any(entries.len), 'descendants': json2.Any(entries)})
}

/// Scrub a process's reported argv to avoid leaking environment-variable
/// values. sysinfo's `Process::cmd()` on macOS goes through `KERN_PROCARGS2`
/// and can include envp in addition to argv for some processes, which means
/// the raw output can contain things like `ANTHROPIC_API_KEY=…`. We replace
/// any entry that matches a conservative env-var pattern (uppercase
/// identifier ending in `=`) with `KEY=<redacted>`. If *every* entry got
/// redacted then sysinfo's data for this process is too garbled to trust as
/// argv, so we return `None` so the caller emits a JSON null rather than
/// something misleading.
pub fn sanitize_cmd(command []string) ?[]string {
	mut sanitized := []string{cap: command.len}
	for argument in command { sanitized << redact_env_var_entry(argument.clone()) }
	if sanitized.len == 0 { return none }
	mut all_redacted := true
	for argument in sanitized { if !argument.ends_with('=<redacted>') { all_redacted = false; break } }
	if all_redacted { return none }
	return sanitized
}

pub fn redact_env_var_entry(entry string) string {
	// Match `IDENT=...` where IDENT is at least two characters starting with
	// an uppercase letter or underscore and otherwise uppercase/digit/under.
	// CLI flags (`--foo=bar`, `-x=y`, `/path=value`) don't match.
	// The source predicate also accepts one-character keys; retain that behavior.
	equal_index := entry.index('=') or { return entry }
	if equal_index == 0 { return entry }
	mut valid := (entry[0] >= `A` && entry[0] <= `Z`) || entry[0] == `_`
	for byte in entry[..equal_index] {
		if !((byte >= `A` && byte <= `Z`) || (byte >= `0` && byte <= `9`) || byte == `_`) { valid = false; break }
	}
	if valid { return '${entry[..equal_index]}=<redacted>' }
	return entry
}

pub fn descendants_of(system &[]Process, root u32) []u32 {
	mut parent_map := map[u32][]u32{}
	for process in system {
		if parent := process.parent { parent_map[parent] << process.pid }
	}
	mut result := []u32{}
	mut stack := [root]
	for stack.len > 0 {
		parent := stack.pop()
		if children := parent_map[parent] {
			for child in children { result << child; stack << child }
		}
	}
	return result
}

pub fn collect_linux_proc_info(host &Runtime) !json2.Any {
	current_pid := host.current_pid() or { return error('sysinfo::get_current_pid failed: ${err.msg()}') }
	system := host.processes(RefreshOptions{})!
	descendants := descendants_of(&system, current_pid)
	mut entries := []json2.Any{}
	for pid in descendants {
		mut wchan := json2.Any(json2.Null{})
		wchan_path := '/proc/${pid}/wchan'
		if content := host.read_file(&wchan_path) { wchan = content.trim_space() } else {
			warn(host, 'git runtime diagnostics: failed to read /proc/${pid}/wchan: ${err.msg()}')
		}
		mut state := json2.Any(json2.Null{})
		status_path := '/proc/${pid}/status'
		if content := host.read_file(&status_path) {
			for line in content.split_into_lines() {
				if line.starts_with('State:') {
					mut value := line.clone()
					for value.starts_with('State:') { value = value[6..] }
					state = value.trim_space()
					break
				}
			}
		} else { warn(host, 'git runtime diagnostics: failed to read /proc/${pid}/status: ${err.msg()}') }
		entries << json2.Any({'pid': json2.Any(pid), 'wchan': wchan, 'state': state})
	}
	return json2.Any({'descendants': json2.Any(entries)})
}

pub fn collect_macos_git_child_diagnostics(host &Runtime) !json2.Any {
	sample_path := '/usr/bin/sample'
	sbin_lsof_path := '/usr/sbin/lsof'
	bin_lsof_path := '/usr/bin/lsof'
	sample_available := host.exists(&sample_path)
	lsof_available := host.exists(&sbin_lsof_path) || host.exists(&bin_lsof_path)
	lsof_path := if host.exists(&sbin_lsof_path) { '/usr/sbin/lsof' } else { '/usr/bin/lsof' }
	if !sample_available && !lsof_available { return json2.Null{} }
	current_pid := host.current_pid() or { return error('sysinfo::get_current_pid failed: ${err.msg()}') }
	system := host.processes(RefreshOptions{executable: true})!
	descendants := descendants_of(&system, current_pid)
	// Limit ourselves to git-flavored descendants. We don't want to spend
	// several seconds sampling unrelated children (terminals, language
	// servers, etc.). Match by name containing "git" — covers `git`,
	// `git-remote-https`, `git-credential-osxkeychain`, hook subprocesses
	// named with `git` in them, etc.
	mut git_descendants := []u32{}
	for pid in descendants {
		for process in system { if process.pid == pid { if process.name.contains('git') { git_descendants << pid }; break } }
	}
	if git_descendants.len == 0 { return json2.Null{} }
	mut entries := []json2.Any{}
	for pid in git_descendants {
		mut entry := map[string]json2.Any{}
		entry['pid'] = pid
		if sample_available {
			command_arguments := [pid.str(), '2', '-mayDie']
			if output := run_capturing(host, &sample_path, &command_arguments) { entry['sample'] = truncate(output, 64 * 1024) } else {
				warn(host, 'git runtime diagnostics: `sample ${pid}` failed: ${err.msg()}')
			}
		}
		if lsof_available {
			command_arguments := ['-p', pid.str()]
			if output := run_capturing(host, &lsof_path, &command_arguments) { entry['lsof'] = truncate(output, 64 * 1024) } else {
				warn(host, 'git runtime diagnostics: `lsof -p ${pid}` failed: ${err.msg()}')
			}
		}
		entries << json2.Any(entry)
	}
	return json2.Any(entries)
}

pub fn run_capturing(host &Runtime, program &string, arguments &[]string) !string {
	output := host.run(program, arguments)!
	if !output.success { return error('${*program} exited with status ${output.status}: ${output.stderr}') }
	return output.stdout.clone()
}

pub fn truncate(text string, max_bytes uint) string {
	if uint(text.len) <= max_bytes { return text }
	// Find a UTF-8 char boundary at or before `max_bytes`.
	mut cut := int(max_bytes)
	for cut > 0 && (text[cut] & 0xc0) == 0x80 { cut-- }
	return text[..cut] + '\n…(truncated)'
}
