module toolpermissionssetup

fn save_rule(mut list RuleList, pattern string) {
	list.present = true
	for i in 0 .. list.entries.len { if list.entries[i].pattern == pattern { return } }
	list.entries << RuleContent{ pattern: pattern }
}

fn update_rule(mut list RuleList, old_pattern &string, pattern string) {
	if !list.present { return }
	for i in 0 .. list.entries.len { if list.entries[i].pattern == pattern { return } }
	for i in 0 .. list.entries.len {
		if list.entries[i].pattern == *old_pattern {
			list.entries[i].pattern = pattern
			return
		}
	}
}

fn delete_rule(mut list RuleList, pattern &string) {
	if !list.present { return }
	for i := list.entries.len - 1; i >= 0; i-- {
		if list.entries[i].pattern == *pattern { list.entries.delete(i) }
	}
}

pub fn (mut write SettingsWrite) apply(mut settings SettingsContent) {
	settings.agent_present = true
	settings.permissions_present = true
	match write.kind {
		.global_default { settings.default_mode = write.rule_type }
		.tool_default {
			if write.tool_name !in settings.tools {
				settings.tools[write.tool_name.clone()] = ToolRulesContent{}
			}
			settings.tools[write.tool_name].default_mode = write.rule_type
		}
		.save {
			if write.tool_name !in settings.tools {
				settings.tools[write.tool_name.clone()] = ToolRulesContent{}
			}
			assert write.pattern.len == 1, 'Settings callback must be invoked once.'
			pattern := write.pattern.pop()
			match write.rule_type {
				.allow { save_rule(mut settings.tools[write.tool_name].always_allow, pattern) }
				.deny { save_rule(mut settings.tools[write.tool_name].always_deny, pattern) }
				.confirm { save_rule(mut settings.tools[write.tool_name].always_confirm, pattern) }
			}
		}
		.update {
			if write.tool_name !in settings.tools { return }
			assert write.pattern.len == 1, 'Settings callback must be invoked once.'
			pattern := write.pattern.pop()
			match write.rule_type {
				.allow {
					update_rule(mut settings.tools[write.tool_name].always_allow, &write.old_pattern, pattern)
				}
				.deny {
					update_rule(mut settings.tools[write.tool_name].always_deny, &write.old_pattern, pattern)
				}
				.confirm {
					update_rule(mut settings.tools[write.tool_name].always_confirm, &write.old_pattern, pattern)
				}
			}
		}
		.delete {
			if write.tool_name !in settings.tools { return }
			match write.rule_type {
				.allow {
					delete_rule(mut settings.tools[write.tool_name].always_allow, &write.old_pattern)
				}
				.deny {
					delete_rule(mut settings.tools[write.tool_name].always_deny, &write.old_pattern)
				}
				.confirm {
					delete_rule(mut settings.tools[write.tool_name].always_confirm, &write.old_pattern)
				}
			}
		}
	}
}

pub fn save_pattern(tool_name &string, rule_type ToolPermissionMode, pattern string, mut host Host) {
	host.schedule_settings_write(SettingsWrite{ fs: host.fs(), kind: .save, tool_name: tool_name.clone(), rule_type: rule_type, pattern: [pattern] })
}

pub fn update_pattern(tool_name &string, rule_type ToolPermissionMode, old_pattern &string, new_pattern string, mut host Host) bool {
	settings := host.permissions()
	permissions := settings.get()
	if *tool_name in permissions.tools {
		rules := borrow_rules(permissions.tools[*tool_name])
		match rule_type {
			.allow {
				for i in 0 .. rules.always_allow.len {
					if rules.always_allow[i].pattern == new_pattern { return false }
				}
			}
			.deny {
				for i in 0 .. rules.always_deny.len {
					if rules.always_deny[i].pattern == new_pattern { return false }
				}
			}
			.confirm {
				for i in 0 .. rules.always_confirm.len {
					if rules.always_confirm[i].pattern == new_pattern { return false }
				}
			}
		}
	}
	host.schedule_settings_write(SettingsWrite{ fs: host.fs(), kind: .update, tool_name: tool_name.clone(), rule_type: rule_type, old_pattern: old_pattern.clone(), pattern: [new_pattern] })
	return true
}

pub fn delete_pattern(tool_name &string, rule_type ToolPermissionMode, pattern &string, mut host Host) {
	host.schedule_settings_write(SettingsWrite{ fs: host.fs(), kind: .delete, tool_name: tool_name.clone(), rule_type: rule_type, old_pattern: pattern.clone() })
}

pub fn set_global_default_permission(mode ToolPermissionMode, mut host Host) {
	host.schedule_settings_write(SettingsWrite{ fs: host.fs(), kind: .global_default, rule_type: mode })
}

pub fn set_default_mode(tool_name &string, mode ToolPermissionMode, mut host Host) {
	host.schedule_settings_write(SettingsWrite{ fs: host.fs(), kind: .tool_default, tool_name: tool_name.clone(), rule_type: mode })
}
