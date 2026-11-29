// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

// Interpret the selected outcome and enqueue any concrete settings mutation.
// Errors deny the tool call; a denied always-rule is still persisted first.
pub fn (stream ToolCallEventStream) persist_permission_outcome(mut runtime PermissionRuntime, outcome SelectedPermissionOutcome) ! {
	id := outcome.option_id
	for prefix in ['always_allow:', 'always_deny:', 'always_allow_mcp:', 'always_deny_mcp:'] {
		if id.starts_with(prefix) {
			mode := if prefix.starts_with('always_allow') {
				PermissionMode.allow
			} else {
				PermissionMode.deny
			}
			stream.persist_always_permission(mut runtime, id[prefix.len..], mode, outcome.params)!
			if mode == .deny { return error('Permission to run tool denied by user') }
			return
		}
	}
	// Simple allow/deny happens once and does not change settings.
	if id == 'allow' || id == 'deny' {
		assert outcome.params == none, 'unexpected params for once-only permission'
		if id == 'allow' { return }
		return error('Permission to run tool denied by user')
	}
	// Rust's debug assertion is represented by a diagnostic plus the same denial
	// in release behavior, so an unknown option can never grant permission.
	runtime.permission_log('unexpected permission option_id: ${id}')
	return error('Permission to run tool denied by user')
}

// Terminal params select individual patterns; absent params set the default.
pub fn (stream ToolCallEventStream) persist_always_permission(mut runtime PermissionRuntime, tool string, mode PermissionMode, params ?[]string) ! {
	state := runtime.permission_stream(stream)!
	if !state.config.filesystem_available { return }
	mut changes := []PermissionSetting{}
	if patterns := params {
		assert patterns.len > 0, 'empty sub_patterns for tool ${tool}; callers should pass None instead'
		for pattern in patterns {
			match mode {
				.allow {
					changes << PermissionSetting{ kind: .tool_allow_pattern, tool: tool.clone(), mode: mode, pattern: pattern.clone() }
				}
				.deny {
					changes << PermissionSetting{ kind: .tool_deny_pattern, tool: tool.clone(), mode: mode, pattern: pattern.clone() }
				}
				.confirm {
					// No matching rule defaults to confirm, so falling through is fine.
				}
			}
		}
	} else {
		changes << PermissionSetting{ kind: .tool_default, tool: tool.clone(), mode: mode }
	}
	runtime.effects << PermissionEffect{ kind: .settings_update, settings: changes }
}

pub fn (stream ToolCallEventStream) persist_sandbox_always_permission(mut runtime PermissionRuntime, request SandboxRequest, dependencies &PermissionDependencies) ! {
	state := runtime.permission_stream(stream)!
	if !state.config.filesystem_available {
		runtime.permission_log('Cannot persist "allow always" sandbox permission: no filesystem available')
		return
	}
	mut changes := []PermissionSetting{}
	match request.network {
		.none {}
		.any_host { changes << PermissionSetting{ kind: .network_all_hosts } }
		.hosts {
			// Rebuild with subsumption pruning: *.github.com retires the narrower
			// api.github.com grant. Preserve unparsable hand-edited entries.
			mut patterns := []string{}
			mut unparsable := []string{}
			for raw in dependencies.sandbox_network_hosts()! {
				parsed := dependencies.parse_permission_host(raw.clone())!
				if pattern := parsed.pattern {
					patterns = dependencies.insert_permission_host(patterns.clone(), pattern)!
				} else {
					unparsable << raw.clone()
				}
			}
			for host in request.network_hosts {
				patterns = dependencies.insert_permission_host(patterns.clone(), host)!
			}
			mut hosts := unparsable.clone()
			hosts << patterns
			changes << PermissionSetting{ kind: .network_hosts, hosts: hosts }
		}
	}
	if request.allow_fs_write_all { changes << PermissionSetting{ kind: .fs_write_all } }
	if request.unsandboxed { changes << PermissionSetting{ kind: .unsandboxed } }
	for path in request.write_paths {
		// Persist both requested and vetted canonical paths across restarts.
		// Re-resolving a path string later could authorize a different target.
		changes << PermissionSetting{ kind: .write_path, path: path.clone() }
	}
	runtime.effects << PermissionEffect{ kind: .settings_update, settings: changes }
}

// This persistent flag disables sandboxing on future model-facing turns too.
pub fn (stream ToolCallEventStream) persist_sandbox_unsandboxed_permission(mut runtime PermissionRuntime) ! {
	state := runtime.permission_stream(stream)!
	if !state.config.filesystem_available {
		runtime.permission_log('Cannot persist "allow always" unsandboxed permission: no filesystem available')
		return
	}
	runtime.effects << PermissionEffect{ kind: .settings_update, settings: [PermissionSetting{ kind: .unsandboxed }] }
}
