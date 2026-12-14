// SPDX-License-Identifier: GPL-3.0-or-later
module terminaltool

import modules.foundation.utilpaths

pub fn input_to_request(input Input) TerminalRequest {
	return TerminalRequest{ command: input.command.clone(), cd: input.cd.clone(), timeout_ms: input.timeout_ms, selection: OutputSelection{ head_lines: input.head_lines, tail_lines: input.tail_lines } }
}

pub fn sandboxed_input_to_request(input SandboxedInput) TerminalRequest {
	return TerminalRequest{ command: input.command.clone(), cd: input.cd.clone(), timeout_ms: input.timeout_ms, selection: OutputSelection{ head_lines: input.head_lines, tail_lines: input.tail_lines }, has_sandbox: true, sandbox: SandboxInput{ allow_hosts: input.allow_hosts.clone(), allow_all_hosts: input.allow_all_hosts, fs_write_paths: input.fs_write_paths.clone(), allow_fs_write_all: input.allow_fs_write_all, unsandboxed: input.unsandboxed, reason: input.reason.clone() } }
}

pub fn terminal_kind() ToolKind { return .execute }

pub fn sandboxed_terminal_kind() ToolKind { return .execute }

pub fn terminal_allow_in_restricted_mode() bool { return false }

pub fn sandboxed_terminal_allow_in_restricted_mode() bool { return false }

pub fn terminal_initial_title(parsed bool, command &string) string {
	return if parsed { command.clone() } else { ''.clone() }
}

pub fn terminal_tool_initial_title(parsed bool, input &Input) string {
	return terminal_initial_title(parsed, &input.command)
}

pub fn sandboxed_terminal_tool_initial_title(parsed bool, input &SandboxedInput) string {
	return terminal_initial_title(parsed, &input.command)
}

pub fn (selection OutputSelection) is_enabled() bool {
	return selection.head_lines != none || selection.tail_lines != none
}

// Rust str::lines strips LF and CRLF terminators, preserves an unterminated
// final CR, and emits no extra line for a trailing LF.
pub fn rust_lines(output &string) []string {
	mut lines := []string{}
	mut start := 0
	for i in 0 .. output.len {
		if (*output)[i] != `\n` { continue }
		end := if i > start && (*output)[i - 1] == `\r` { i - 1 } else { i }
		lines << (*output)[start..end]
		start = i + 1
	}
	if start < output.len { lines << (*output)[start..] }
	return lines
}

pub fn select_terminal_output_lines(output &string, selection OutputSelection) string {
	if !selection.is_enabled() { return output.clone() }
	lines := rust_lines(output)
	mut head := ''
	mut tail := ''
	if count := selection.head_lines {
		end := if count > u64(lines.len) { lines.len } else { int(count) }
		head = lines[..end].clone().join('\n')
	}
	if count := selection.tail_lines {
		start := if count > u64(lines.len) { 0 } else { lines.len - int(count) }
		tail = lines[start..].clone().join('\n')
	}
	if selection.head_lines != none && selection.tail_lines != none { return '${head}\n\n${tail}' }
	return if selection.head_lines != none { head.clone() } else { tail.clone() }
}

pub fn process_content(output ProcessOutput, command &string, timed_out bool, user_stopped bool, selection OutputSelection) string {
	trimmed := utilpaths.trim_unicode(&output.output)
	selected := select_terminal_output_lines(&trimmed, selection)
	empty := selected.len == 0
	fenced := '```\n${selected}\n```'
	content := if output.truncated {
		'Command output too long. The first ${fenced.len} bytes:\n\n${fenced}'
	} else {
		fenced.clone()
	}
	if user_stopped {
		instruction := 'Since the user intentionally interrupted this command, ask them what they would like to do next rather than automatically retrying or assuming something went wrong.'
		if empty {
			return 'The user stopped this command. No output was captured before stopping.\n\n${instruction}'
		}
		return 'The user stopped this command. Output captured before stopping:\n\n${content}\n\n${instruction}'
	}
	if timed_out {
		if empty { return 'Command "${*command}" timed out. No output was captured.' }
		return 'Command "${*command}" timed out. Output captured before timeout:\n\n${content}'
	}
	if code := output.exit_code {
		if code == 0 {
			return if empty { 'Command executed successfully.'.clone() } else { content.clone() }
		}
		if empty { return 'Command "${*command}" failed with exit code ${code}.' }
		return 'Command "${*command}" failed with exit code ${code}.\n\n${content}'
	}
	if empty { return 'Command terminated unexpectedly. No output was captured.'.clone() }
	return 'Command terminated unexpectedly. Output captured:\n\n${content}'
}

pub fn local_style(platform Platform) utilpaths.PathStyle {
	return if platform == .windows { .windows } else { .unix }
}

// PathStyle::normalize_lexically is intentionally permissive, unlike the
// strict util::paths::normalize_lexically used by requested write grants.
// This small missing path-crate leaf follows its pinned implementation.
pub fn normalize_styled(raw &string, style utilpaths.PathStyle) utilpaths.Path {
	path := utilpaths.path(raw.clone(), style)
	components := utilpaths.components(&path)
	mut normalized := []utilpaths.Component{}
	for component in components.values {
		match component.kind {
			.current {}
			.parent {
				if normalized.len > 0 && normalized.last().kind == .normal {
					normalized.delete_last()
				} else if normalized.len > 0 && normalized.last().kind == .root {
				} else {
					normalized << component
				}
			}
			.prefix, .root, .normal { normalized << component }
		}
	}
	if normalized.len == 0 && raw.len != 0 { return utilpaths.path('.', style) }
	mut result := ''
	mut need_separator := false
	for component in normalized {
		if component.kind == .root {
			result += utilpaths.separator(style)
			need_separator = false
		} else if component.kind == .prefix {
			result += (*raw)[component.start..component.end]
			need_separator = false
		} else {
			if need_separator { result += utilpaths.separator(style) }
			result += (*raw)[component.start..component.end]
			need_separator = true
		}
	}
	return utilpaths.path(result.clone(), style)
}

pub fn resolve_cd_in_worktrees(cd &string, style utilpaths.PathStyle, roots &[]Worktree) Text {
	cd_path := normalize_styled(cd, style)
	absolute := utilpaths.is_absolute(&cd_path)
	for root in roots {
		if !root.has_root_dir { continue }
		root_path := normalize_styled(&root.root_dir, style)
		prefix := if absolute {
			root_path.clone()
		} else {
			utilpaths.path(root.root_name.clone(), style)
		}
		subpath := utilpaths.path_strip_prefix(&cd_path, &prefix) or { continue }
		mut resolved := root_path.clone()
		if subpath.raw.len != 0 {
			joined := utilpaths.path_join(&root_path, &subpath)
			resolved = normalize_styled(&joined.raw, style)
		}
		if utilpaths.path_starts_with(&resolved, &root_path) {
			return Text{ present: true, value: resolved.raw.clone() }
		}
	}
	return Text{}
}

pub fn working_dir(cd &string, project &ProjectSnapshot, host &Host) !Text {
	if *cd == '.' || cd.len == 0 {
		if project.worktrees.len > 1 {
			return error("'.' is ambiguous in multi-root workspaces. Please specify a root directory explicitly.")
		}
		if project.worktrees.len == 1 {
			return Text{ present: true, value: project.worktrees[0].abs_path.clone() }
		}
		return Text{}
	}
	resolved := resolve_cd_in_worktrees(cd, project.path_style, &project.worktrees)
	if resolved.present { return resolved.clone() }
	display := host.debug_string(host.context_id, cd)
	return error('`cd` directory ${display} was not in any root directory in the project.')
}

pub fn join_write_paths(raw_paths &[]string, base &Text, platform Platform) []string {
	style := local_style(platform)
	mut paths := []string{}
	for raw in raw_paths {
		path := utilpaths.path(raw.clone(), style)
		mut absolute := path.clone()
		if !utilpaths.is_absolute(&path) {
			if !base.present { continue }
			base_path := utilpaths.path(base.value.clone(), style)
			absolute = utilpaths.path_join(&base_path, &path)
		}
		normalized := utilpaths.normalize_lexically(&absolute) or { continue }
		paths << normalized.raw.clone()
	}
	return paths
}

pub fn resolve_write_paths(raw_paths &[]string, cwd &Text, project &ProjectSnapshot, platform Platform) []string {
	if raw_paths.len == 0 { return []string{} }
	mut base := cwd.clone()
	if !base.present && project.worktrees.len > 0 {
		base = Text{ present: true, value: project.worktrees[0].abs_path.clone() }
	}
	return join_write_paths(raw_paths, &base, platform)
}

pub fn build_network_request(sandbox &SandboxInput, host &Host) !NetworkRequest {
	if option_true(sandbox.allow_all_hosts) { return NetworkRequest{ kind: .any_host } }
	if sandbox.allow_hosts.len == 0 { return NetworkRequest{} }
	mut patterns := []HostPattern{cap: sandbox.allow_hosts.len}
	for raw in sandbox.allow_hosts {
		pattern := host.parse_host(host.context_id, &raw) or {
			return error("`allow_hosts` contains an invalid pattern '${raw}': ${err.msg()}. Hostnames only — no IP literals; leading-`*.` wildcards are supported (e.g. `*.example.com`).")
		}
		patterns << pattern.clone()
	}
	return NetworkRequest{ kind: .hosts, hosts: patterns.clone() }
}

pub fn network_request_to_sandbox_network_access(network &NetworkRequest, platform Platform) NetworkAccess {
	match network.kind {
		.none { return NetworkAccess{} }
		.any_host { return NetworkAccess{ kind: .all } }
		.hosts {
			if platform in [.macos, .linux, .windows] {
				return NetworkAccess{ kind: .restricted, hosts: network.hosts.clone() }
			}
			return NetworkAccess{}
		}
	}
}

pub fn needs_escalation(request &SandboxRequest) bool {
	return request.unsandboxed || request.allow_fs_write_all || request.network.kind != .none || request.write_paths.len > 0
}

pub fn sandbox_note_text(note &SandboxNote) Text {
	match note.kind {
		.none { return Text{} }
		.disabled_for_thread {
			return Text{ present: true, value: 'Note: this command ran WITHOUT an OS sandbox because the user allowed unsandboxed execution for the rest of this thread.' }
		}
		.creation_failed {
			return Text{ present: true, value: 'Note: this command ran WITHOUT an OS sandbox because one could not be created (${note.error}).' }
		}
	}
}

pub fn option_true(value ?bool) bool {
	if enabled := value { return enabled }
	return false
}
