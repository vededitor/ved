// SPDX-License-Identifier: GPL-3.0-or-later
// Pinned zed_actions derive expansion; see action_metadata.json.
module zedactions

import json2

pub fn open_browser_from_json(source &string) !OpenBrowser {
	json_validate(source)!
	keys := ['url']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := OpenBrowser{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'url' {
				value.url = shared_text_from_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	if 'url' !in seen { return error('missing field url') }
	return value
}

pub fn (value &OpenBrowser) to_json() string {
	mut fields := []string{}
	fields << '"url":' + value.url.to_json()
	return '{' + fields.join(',') + '}'
}

pub fn open_zed_url_from_json(source &string) !OpenZedUrl {
	json_validate(source)!
	keys := ['url']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := OpenZedUrl{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'url' {
				value.url = shared_text_from_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	if 'url' !in seen { return error('missing field url') }
	return value
}

pub fn (value &OpenZedUrl) to_json() string {
	mut fields := []string{}
	fields << '"url":' + value.url.to_json()
	return '{' + fields.join(',') + '}'
}

pub fn change_keybinding_from_json(source &string) !ChangeKeybinding {
	json_validate(source)!
	keys := ['action']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := ChangeKeybinding{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'action' {
				value.action = json2.decode[string](*raw, strict: true)!
			}
			else {}
		}
	}
	if 'action' !in seen { return error('missing field action') }
	return value
}

pub fn (value &ChangeKeybinding) to_json() string {
	mut fields := []string{}
	fields << '"action":' + json2.encode(value.action)
	return '{' + fields.join(',') + '}'
}

pub fn extensions_from_json(source &string) !Extensions {
	json_validate(source)!
	keys := ['category_filter', 'id']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := Extensions{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'category_filter' {
				if *raw == 'null' { continue }
				value.category_filter = extension_category_filter_from_json(raw)!
			}
			'id' {
				if *raw == 'null' { continue }
				value.id = json2.decode[string](*raw, strict: true)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &Extensions) to_json() string {
	mut fields := []string{}
	if item := value.category_filter {
		fields << '"category_filter":' + item.to_json()
	} else {
		fields << '"category_filter":null'
	}
	if item := value.id { fields << '"id":' + json2.encode(item) } else { fields << '"id":null' }
	return '{' + fields.join(',') + '}'
}

pub fn decrease_buffer_font_size_from_json(source &string) !DecreaseBufferFontSize {
	json_validate(source)!
	keys := ['persist']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := DecreaseBufferFontSize{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'persist' {
				value.persist = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &DecreaseBufferFontSize) to_json() string {
	mut fields := []string{}
	fields << '"persist":' + value.persist.str()
	return '{' + fields.join(',') + '}'
}

pub fn increase_buffer_font_size_from_json(source &string) !IncreaseBufferFontSize {
	json_validate(source)!
	keys := ['persist']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := IncreaseBufferFontSize{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'persist' {
				value.persist = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &IncreaseBufferFontSize) to_json() string {
	mut fields := []string{}
	fields << '"persist":' + value.persist.str()
	return '{' + fields.join(',') + '}'
}

pub fn open_settings_at_from_json(source &string) !OpenSettingsAt {
	json_validate(source)!
	keys := ['path', 'target']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := OpenSettingsAt{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'path' {
				value.path = json2.decode[string](*raw, strict: true)!
			}
			'target' {
				if *raw == 'null' { continue }
				value.target = open_settings_at_target_from_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	if 'path' !in seen { return error('missing field path') }
	return value
}

pub fn (value &OpenSettingsAt) to_json() string {
	mut fields := []string{}
	fields << '"path":' + json2.encode(value.path)
	if item := value.target {
		fields << '"target":' + item.to_json()
	} else {
		fields << '"target":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn open_settings_page_from_json(source &string) !OpenSettingsPage {
	json_validate(source)!
	keys := ['page', 'target']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := OpenSettingsPage{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'page' {
				value.page = json2.decode[string](*raw, strict: true)!
			}
			'target' {
				if *raw == 'null' { continue }
				value.target = open_settings_at_target_from_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	if 'page' !in seen { return error('missing field page') }
	return value
}

pub fn (value &OpenSettingsPage) to_json() string {
	mut fields := []string{}
	fields << '"page":' + json2.encode(value.page)
	if item := value.target {
		fields << '"target":' + item.to_json()
	} else {
		fields << '"target":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn reset_buffer_font_size_from_json(source &string) !ResetBufferFontSize {
	json_validate(source)!
	keys := ['persist']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := ResetBufferFontSize{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'persist' {
				value.persist = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &ResetBufferFontSize) to_json() string {
	mut fields := []string{}
	fields << '"persist":' + value.persist.str()
	return '{' + fields.join(',') + '}'
}

pub fn decrease_ui_font_size_from_json(source &string) !DecreaseUiFontSize {
	json_validate(source)!
	keys := ['persist']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := DecreaseUiFontSize{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'persist' {
				value.persist = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &DecreaseUiFontSize) to_json() string {
	mut fields := []string{}
	fields << '"persist":' + value.persist.str()
	return '{' + fields.join(',') + '}'
}

pub fn increase_ui_font_size_from_json(source &string) !IncreaseUiFontSize {
	json_validate(source)!
	keys := ['persist']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := IncreaseUiFontSize{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'persist' {
				value.persist = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &IncreaseUiFontSize) to_json() string {
	mut fields := []string{}
	fields << '"persist":' + value.persist.str()
	return '{' + fields.join(',') + '}'
}

pub fn reset_ui_font_size_from_json(source &string) !ResetUiFontSize {
	json_validate(source)!
	keys := ['persist']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := ResetUiFontSize{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'persist' {
				value.persist = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &ResetUiFontSize) to_json() string {
	mut fields := []string{}
	fields << '"persist":' + value.persist.str()
	return '{' + fields.join(',') + '}'
}

pub fn reset_all_zoom_from_json(source &string) !ResetAllZoom {
	json_validate(source)!
	keys := ['persist']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := ResetAllZoom{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'persist' {
				value.persist = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &ResetAllZoom) to_json() string {
	mut fields := []string{}
	fields << '"persist":' + value.persist.str()
	return '{' + fields.join(',') + '}'
}

pub fn create_worktree_from_json(source &string) !CreateWorktree {
	json_validate(source)!
	keys := ['worktree_name', 'branch_target']
	normalized := json_struct_text(source, &keys, 2)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := CreateWorktree{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'worktree_name' {
				if *raw == 'null' { continue }
				value.worktree_name = json2.decode[string](*raw, strict: true)!
			}
			'branch_target' {
				value.branch_target = new_worktree_branch_target_from_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	if 'branch_target' !in seen { return error('missing field branch_target') }
	return value
}

pub fn (value &CreateWorktree) to_json() string {
	mut fields := []string{}
	if item := value.worktree_name {
		fields << '"worktree_name":' + json2.encode(item)
	} else {
		fields << '"worktree_name":null'
	}
	fields << '"branch_target":' + value.branch_target.to_json()
	return '{' + fields.join(',') + '}'
}

pub fn switch_worktree_from_json(source &string) !SwitchWorktree {
	json_validate(source)!
	keys := ['path', 'display_name']
	normalized := json_struct_text(source, &keys, 2)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := SwitchWorktree{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'path' {
				value.path = json2.decode[string](*raw, strict: true)!
			}
			'display_name' {
				value.display_name = json2.decode[string](*raw, strict: true)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	if 'path' !in seen { return error('missing field path') }
	if 'display_name' !in seen { return error('missing field display_name') }
	return value
}

pub fn (value &SwitchWorktree) to_json() string {
	mut fields := []string{}
	fields << '"path":' + json2.encode(value.path)
	fields << '"display_name":' + json2.encode(value.display_name)
	return '{' + fields.join(',') + '}'
}

pub fn open_worktree_in_new_window_from_json(source &string) !OpenWorktreeInNewWindow {
	json_validate(source)!
	keys := ['path']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := OpenWorktreeInNewWindow{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'path' {
				value.path = json2.decode[string](*raw, strict: true)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	if 'path' !in seen { return error('missing field path') }
	return value
}

pub fn (value &OpenWorktreeInNewWindow) to_json() string {
	mut fields := []string{}
	fields << '"path":' + json2.encode(value.path)
	return '{' + fields.join(',') + '}'
}

pub fn theme_selector_toggle_from_json(source &string) !ThemeSelectorToggle {
	json_validate(source)!
	keys := ['themes_filter']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := ThemeSelectorToggle{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'themes_filter' {
				if *raw == 'null' { continue }
				value.themes_filter = strings_from_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &ThemeSelectorToggle) to_json() string {
	mut fields := []string{}
	if item := value.themes_filter {
		fields << '"themes_filter":' + json2.encode(item)
	} else {
		fields << '"themes_filter":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn icon_theme_selector_toggle_from_json(source &string) !IconThemeSelectorToggle {
	json_validate(source)!
	keys := ['themes_filter']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := IconThemeSelectorToggle{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'themes_filter' {
				if *raw == 'null' { continue }
				value.themes_filter = strings_from_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &IconThemeSelectorToggle) to_json() string {
	mut fields := []string{}
	if item := value.themes_filter {
		fields << '"themes_filter":' + json2.encode(item)
	} else {
		fields << '"themes_filter":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn search_new_search_in_directory_from_json(source &string) !SearchNewSearchInDirectory {
	json_validate(source)!
	keys := ['directory']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := SearchNewSearchInDirectory{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'directory' {
				value.directory = json2.decode[string](*raw, strict: true)!
			}
			else {}
		}
	}
	if 'directory' !in seen { return error('missing field directory') }
	return value
}

pub fn (value &SearchNewSearchInDirectory) to_json() string {
	mut fields := []string{}
	fields << '"directory":' + json2.encode(value.directory)
	return '{' + fields.join(',') + '}'
}

pub fn buffer_search_deploy_from_json(source &string) !BufferSearchDeploy {
	json_validate(source)!
	keys := ['focus', 'replace_enabled', 'selection_search_enabled']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := BufferSearchDeploy{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'focus' {
				value.focus = bool_json(raw)!
			}
			'replace_enabled' {
				value.replace_enabled = bool_json(raw)!
			}
			'selection_search_enabled' {
				value.selection_search_enabled = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &BufferSearchDeploy) to_json() string {
	mut fields := []string{}
	fields << '"focus":' + value.focus.str()
	fields << '"replace_enabled":' + value.replace_enabled.str()
	fields << '"selection_search_enabled":' + value.selection_search_enabled.str()
	return '{' + fields.join(',') + '}'
}

pub fn agent_select_agent_from_json(source &string) !AgentSelectAgent {
	json_validate(source)!
	keys := ['agent']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := AgentSelectAgent{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'agent' {
				value.agent = json2.decode[string](*raw, strict: true)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	if 'agent' !in seen { return error('missing field agent') }
	return value
}

pub fn (value &AgentSelectAgent) to_json() string {
	mut fields := []string{}
	fields << '"agent":' + json2.encode(value.agent)
	return '{' + fields.join(',') + '}'
}

pub fn agent_review_branch_diff_from_json(source &string) !AgentReviewBranchDiff {
	json_validate(source)!
	keys := ['diff_text', 'base_ref']
	normalized := json_struct_text(source, &keys, 2)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := AgentReviewBranchDiff{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'diff_text' {
				value.diff_text = shared_text_from_json(raw)!
			}
			'base_ref' {
				value.base_ref = shared_text_from_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	if 'diff_text' !in seen { return error('missing field diff_text') }
	if 'base_ref' !in seen { return error('missing field base_ref') }
	return value
}

pub fn (value &AgentReviewBranchDiff) to_json() string {
	mut fields := []string{}
	fields << '"diff_text":' + value.diff_text.to_json()
	fields << '"base_ref":' + value.base_ref.to_json()
	return '{' + fields.join(',') + '}'
}

pub fn agent_conflict_content_from_json(source &string) !AgentConflictContent {
	json_validate(source)!
	keys := ['file_path', 'conflict_text', 'ours_branch_name', 'theirs_branch_name']
	normalized := json_struct_text(source, &keys, 4)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := AgentConflictContent{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'file_path' {
				value.file_path = json2.decode[string](*raw, strict: true)!
			}
			'conflict_text' {
				value.conflict_text = json2.decode[string](*raw, strict: true)!
			}
			'ours_branch_name' {
				value.ours_branch_name = json2.decode[string](*raw, strict: true)!
			}
			'theirs_branch_name' {
				value.theirs_branch_name = json2.decode[string](*raw, strict: true)!
			}
			else {}
		}
	}
	if 'file_path' !in seen { return error('missing field file_path') }
	if 'conflict_text' !in seen { return error('missing field conflict_text') }
	if 'ours_branch_name' !in seen { return error('missing field ours_branch_name') }
	if 'theirs_branch_name' !in seen { return error('missing field theirs_branch_name') }
	return value
}

pub fn (value &AgentConflictContent) to_json() string {
	mut fields := []string{}
	fields << '"file_path":' + json2.encode(value.file_path)
	fields << '"conflict_text":' + json2.encode(value.conflict_text)
	fields << '"ours_branch_name":' + json2.encode(value.ours_branch_name)
	fields << '"theirs_branch_name":' + json2.encode(value.theirs_branch_name)
	return '{' + fields.join(',') + '}'
}

pub fn agent_resolve_conflicts_with_agent_from_json(source &string) !AgentResolveConflictsWithAgent {
	json_validate(source)!
	keys := ['conflicts']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := AgentResolveConflictsWithAgent{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'conflicts' {
				value.conflicts = conflicts_from_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	if 'conflicts' !in seen { return error('missing field conflicts') }
	return value
}

pub fn (value &AgentResolveConflictsWithAgent) to_json() string {
	mut fields := []string{}
	fields << '"conflicts":' + conflicts_to_json(&value.conflicts)
	return '{' + fields.join(',') + '}'
}

pub fn agent_resolve_conflicted_files_with_agent_from_json(source &string) !AgentResolveConflictedFilesWithAgent {
	json_validate(source)!
	keys := ['conflicted_file_paths']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := AgentResolveConflictedFilesWithAgent{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'conflicted_file_paths' {
				value.conflicted_file_paths = strings_from_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	if 'conflicted_file_paths' !in seen { return error('missing field conflicted_file_paths') }
	return value
}

pub fn (value &AgentResolveConflictedFilesWithAgent) to_json() string {
	mut fields := []string{}
	fields << '"conflicted_file_paths":' + json2.encode(value.conflicted_file_paths)
	return '{' + fields.join(',') + '}'
}

pub fn assistant_inline_assist_from_json(source &string) !AssistantInlineAssist {
	json_validate(source)!
	keys := ['prompt']
	normalized := json_struct_text(source, &keys, 1)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := AssistantInlineAssist{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'prompt' {
				if *raw == 'null' { continue }
				value.prompt = json2.decode[string](*raw, strict: true)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &AssistantInlineAssist) to_json() string {
	mut fields := []string{}
	if item := value.prompt {
		fields << '"prompt":' + json2.encode(item)
	} else {
		fields << '"prompt":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn open_recent_from_json(source &string) !OpenRecent {
	json_validate(source)!
	keys := ['create_new_window']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := OpenRecent{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'create_new_window' {
				if *raw == 'null' { continue }
				value.create_new_window = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &OpenRecent) to_json() string {
	mut fields := []string{}
	if item := value.create_new_window {
		fields << '"create_new_window":' + item.str()
	} else {
		fields << '"create_new_window":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn open_remote_from_json(source &string) !OpenRemote {
	json_validate(source)!
	keys := ['from_existing_connection', 'create_new_window']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := OpenRemote{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'from_existing_connection' {
				value.from_existing_connection = bool_json(raw)!
			}
			'create_new_window' {
				if *raw == 'null' { continue }
				value.create_new_window = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &OpenRemote) to_json() string {
	mut fields := []string{}
	fields << '"from_existing_connection":' + value.from_existing_connection.str()
	if item := value.create_new_window {
		fields << '"create_new_window":' + item.str()
	} else {
		fields << '"create_new_window":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn rerun_from_json(source &string) !Rerun {
	json_validate(source)!
	keys := ['reevaluate_context', 'allow_concurrent_runs', 'use_new_terminal']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := Rerun{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'reevaluate_context' {
				value.reevaluate_context = bool_json(raw)!
			}
			'allow_concurrent_runs' {
				if *raw == 'null' { continue }
				value.allow_concurrent_runs = bool_json(raw)!
			}
			'use_new_terminal' {
				if *raw == 'null' { continue }
				value.use_new_terminal = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &Rerun) to_json() string {
	mut fields := []string{}
	fields << '"reevaluate_context":' + value.reevaluate_context.str()
	if item := value.allow_concurrent_runs {
		fields << '"allow_concurrent_runs":' + item.str()
	} else {
		fields << '"allow_concurrent_runs":null'
	}
	if item := value.use_new_terminal {
		fields << '"use_new_terminal":' + item.str()
	} else {
		fields << '"use_new_terminal":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn wsl_connection_options_from_json(source &string) !WslConnectionOptions {
	json_validate(source)!
	keys := ['distro_name', 'user']
	normalized := json_struct_text(source, &keys, 2)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := WslConnectionOptions{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'distro_name' {
				value.distro_name = json2.decode[string](*raw, strict: true)!
			}
			'user' {
				if *raw == 'null' { continue }
				value.user = json2.decode[string](*raw, strict: true)!
			}
			else {}
		}
	}
	if 'distro_name' !in seen { return error('missing field distro_name') }
	return value
}

pub fn (value &WslConnectionOptions) to_json() string {
	mut fields := []string{}
	fields << '"distro_name":' + json2.encode(value.distro_name)
	if item := value.user {
		fields << '"user":' + json2.encode(item)
	} else {
		fields << '"user":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn wsl_actions_open_folder_in_wsl_from_json(source &string) !WslActionsOpenFolderInWsl {
	json_validate(source)!
	keys := ['create_new_window']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := WslActionsOpenFolderInWsl{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'create_new_window' {
				if *raw == 'null' { continue }
				value.create_new_window = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &WslActionsOpenFolderInWsl) to_json() string {
	mut fields := []string{}
	if item := value.create_new_window {
		fields << '"create_new_window":' + item.str()
	} else {
		fields << '"create_new_window":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn wsl_actions_open_wsl_from_json(source &string) !WslActionsOpenWsl {
	json_validate(source)!
	keys := ['create_new_window']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := WslActionsOpenWsl{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'create_new_window' {
				if *raw == 'null' { continue }
				value.create_new_window = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &WslActionsOpenWsl) to_json() string {
	mut fields := []string{}
	if item := value.create_new_window {
		fields << '"create_new_window":' + item.str()
	} else {
		fields << '"create_new_window":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn agents_sidebar_toggle_thread_switcher_from_json(source &string) !AgentsSidebarToggleThreadSwitcher {
	json_validate(source)!
	keys := ['select_last']
	normalized := json_struct_text(source, &keys, 0)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &keys)!
	mut value := AgentsSidebarToggleThreadSwitcher{}
	mut seen := map[string]bool{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		seen[member.name.clone()] = true
		match member.name {
			'select_last' {
				value.select_last = bool_json(raw)!
			}
			else { return error('unknown action field `${member.name}`') }
		}
	}
	return value
}

pub fn (value &AgentsSidebarToggleThreadSwitcher) to_json() string {
	mut fields := []string{}
	fields << '"select_last":' + value.select_last.str()
	return '{' + fields.join(',') + '}'
}
