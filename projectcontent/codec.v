// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from pinned project.rs by generate_types.py.
module projectcontent

import json2

pub fn (value ScanSymlinksSetting) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ScanSymlinksSetting) serde_name() string {
	return match value {
		.always { 'always' }
		.expanded { 'expanded' }
	}
}

pub fn scan_symlinks_setting_from_json(source &string) !ScanSymlinksSetting {
	name := unit_variant(source)!
	return match name {
		'always' { .always }
		'expanded' { .expanded }
		else { return error('unknown ScanSymlinksSetting variant') }
	}
}

pub fn (value SemanticTokenFontWeight) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value SemanticTokenFontWeight) serde_name() string {
	return match value {
		.normal { 'normal' }
		.bold { 'bold' }
	}
}

pub fn semantic_token_font_weight_from_json(source &string) !SemanticTokenFontWeight {
	name := unit_variant(source)!
	return match name {
		'normal' { .normal }
		'bold' { .bold }
		else { return error('unknown SemanticTokenFontWeight variant') }
	}
}

pub fn (value SemanticTokenFontStyle) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value SemanticTokenFontStyle) serde_name() string {
	return match value {
		.normal { 'normal' }
		.italic { 'italic' }
	}
}

pub fn semantic_token_font_style_from_json(source &string) !SemanticTokenFontStyle {
	name := unit_variant(source)!
	return match name {
		'normal' { .normal }
		'italic' { .italic }
		else { return error('unknown SemanticTokenFontStyle variant') }
	}
}

pub fn (value GitGutterSetting) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value GitGutterSetting) serde_name() string {
	return match value {
		.tracked_files { 'tracked_files' }
		.hide { 'hide' }
	}
}

pub fn git_gutter_setting_from_json(source &string) !GitGutterSetting {
	name := unit_variant(source)!
	return match name {
		'tracked_files' { .tracked_files }
		'hide' { .hide }
		else { return error('unknown GitGutterSetting variant') }
	}
}

pub fn (value InlineBlameLocation) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value InlineBlameLocation) serde_name() string {
	return match value {
		.inline { 'inline' }
		.status_bar { 'status_bar' }
	}
}

pub fn inline_blame_location_from_json(source &string) !InlineBlameLocation {
	name := unit_variant(source)!
	return match name {
		'inline' { .inline }
		'status_bar' { .status_bar }
		else { return error('unknown InlineBlameLocation variant') }
	}
}

pub fn (value GitDateStyle) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value GitDateStyle) serde_name() string {
	return match value {
		.relative { 'relative' }
		.absolute { 'absolute' }
	}
}

pub fn git_date_style_from_json(source &string) !GitDateStyle {
	name := unit_variant(source)!
	return match name {
		'relative' { .relative }
		'absolute' { .absolute }
		else { return error('unknown GitDateStyle variant') }
	}
}

pub fn (value GitHunkStyleSetting) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value GitHunkStyleSetting) serde_name() string {
	return match value {
		.staged_hollow { 'staged_hollow' }
		.unstaged_hollow { 'unstaged_hollow' }
	}
}

pub fn git_hunk_style_setting_from_json(source &string) !GitHunkStyleSetting {
	name := unit_variant(source)!
	return match name {
		'staged_hollow' { .staged_hollow }
		'unstaged_hollow' { .unstaged_hollow }
		else { return error('unknown GitHunkStyleSetting variant') }
	}
}

pub fn (value GitDiffBaseSetting) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value GitDiffBaseSetting) serde_name() string {
	return match value {
		.head { 'head' }
		.default_branch { 'default_branch' }
	}
}

pub fn git_diff_base_setting_from_json(source &string) !GitDiffBaseSetting {
	name := unit_variant(source)!
	return match name {
		'head' { .head }
		'default_branch' { .default_branch }
		else { return error('unknown GitDiffBaseSetting variant') }
	}
}

pub fn (value GitPathStyle) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value GitPathStyle) serde_name() string {
	return match value {
		.file_name_first { 'file_name_first' }
		.file_path_first { 'file_path_first' }
	}
}

pub fn git_path_style_from_json(source &string) !GitPathStyle {
	name := unit_variant(source)!
	return match name {
		'file_name_first' { .file_name_first }
		'file_path_first' { .file_path_first }
		else { return error('unknown GitPathStyle variant') }
	}
}

pub fn (value DirenvSettings) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value DirenvSettings) serde_name() string {
	return match value {
		.shell_hook { 'shell_hook' }
		.direct { 'direct' }
		.disabled { 'disabled' }
	}
}

pub fn direnv_settings_from_json(source &string) !DirenvSettings {
	name := unit_variant(source)!
	return match name {
		'shell_hook' { .shell_hook }
		'direct' { .direct }
		'disabled' { .disabled }
		else { return error('unknown DirenvSettings variant') }
	}
}

pub fn (value DiagnosticSeverityContent) to_json() string {
	return json2.encode(value.serde_name())
}

pub fn (value DiagnosticSeverityContent) serde_name() string {
	return match value {
		.off { 'off' }
		.error { 'error' }
		.warning { 'warning' }
		.info { 'info' }
		.hint { 'hint' }
		.all { 'all' }
	}
}

pub fn diagnostic_severity_content_from_json(source &string) !DiagnosticSeverityContent {
	name := unit_variant(source)!
	return match name {
		'off' { .off }
		'error' { .error }
		'warning' { .warning }
		'info' { .info }
		'hint' { .hint }
		'all' { .all }
		else { return error('unknown DiagnosticSeverityContent variant') }
	}
}

pub fn (value GitHostingProviderKind) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value GitHostingProviderKind) serde_name() string {
	return match value {
		.github { 'github' }
		.gitlab { 'gitlab' }
		.bitbucket { 'bitbucket' }
		.gitea { 'gitea' }
		.forgejo { 'forgejo' }
		.gerrit { 'gerrit' }
		.source_hut { 'source_hut' }
		.tangled { 'tangled' }
		.gitiles { 'gitiles' }
	}
}

pub fn git_hosting_provider_kind_from_json(source &string) !GitHostingProviderKind {
	name := unit_variant(source)!
	return match name {
		'github' { .github }
		'gitlab' { .gitlab }
		'bitbucket' { .bitbucket }
		'gitea' { .gitea }
		'forgejo' { .forgejo }
		'gerrit' { .gerrit }
		'source_hut' { .source_hut }
		'tangled' { .tangled }
		'gitiles' { .gitiles }
		else { return error('unknown GitHostingProviderKind variant') }
	}
}

pub fn worktree_settings_content_from_json(source &string) !WorktreeSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_worktree_settings_content(source, &path, mut context)
}

fn decode_worktree_settings_content(source &string, path &string, mut context ParseContext) !WorktreeSettingsContent {
	fields := ['prevent_sharing_in_public_channels', 'file_scan_exclusions', 'file_scan_inclusions',
		'scan_symlinks', 'file_scan_depth', 'private_files', 'hidden_files', 'read_only_files']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := WorktreeSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'prevent_sharing_in_public_channels' {
				value.prevent_sharing_in_public_channels = bool_json(raw)!
			}
			'file_scan_exclusions' {
				if *raw == 'null' { continue }
				decoded := splicing_vec_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.file_scan_exclusions = decoded
			}
			'file_scan_inclusions' {
				if *raw == 'null' { continue }
				decoded := splicing_vec_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.file_scan_inclusions = decoded
			}
			'scan_symlinks' {
				if *raw == 'null' { continue }
				decoded := scan_symlinks_setting_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.scan_symlinks = decoded
			}
			'file_scan_depth' {
				if *raw == 'null' { continue }
				decoded := u32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.file_scan_depth = decoded
			}
			'private_files' {
				if *raw == 'null' { continue }
				decoded := extending_string_from_json(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.private_files = decoded
			}
			'hidden_files' {
				if *raw == 'null' { continue }
				decoded := splicing_vec_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.hidden_files = decoded
			}
			'read_only_files' {
				if *raw == 'null' { continue }
				decoded := splicing_vec_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.read_only_files = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &WorktreeSettingsContent) to_json() string {
	mut fields := []string{}
	fields << '"prevent_sharing_in_public_channels":' + value.prevent_sharing_in_public_channels.str()
	if field_value := value.file_scan_exclusions {
		fields << '"file_scan_exclusions":' + field_value.to_json()
	}
	if field_value := value.file_scan_inclusions {
		fields << '"file_scan_inclusions":' + field_value.to_json()
	}
	if field_value := value.scan_symlinks { fields << '"scan_symlinks":' + field_value.to_json() }
	if field_value := value.file_scan_depth { fields << '"file_scan_depth":' + field_value.str() }
	if field_value := value.private_files { fields << '"private_files":' + field_value.to_json() }
	if field_value := value.hidden_files { fields << '"hidden_files":' + field_value.to_json() }
	if field_value := value.read_only_files {
		fields << '"read_only_files":' + field_value.to_json()
	}
	return '{' + fields.join(',') + '}'
}

pub fn lsp_settings_from_json(source &string) !LspSettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_lsp_settings(source, &path, mut context)
}

fn decode_lsp_settings(source &string, path &string, mut context ParseContext) !LspSettings {
	fields := ['binary', 'initialization_options', 'settings', 'enable_lsp_tasks', 'fetch']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := LspSettings{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'binary' {
				if *raw == 'null' { continue }
				decoded := decode_binary_settings(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.binary = decoded
			}
			'initialization_options' {
				if *raw == 'null' { continue }
				decoded := json_value_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.initialization_options = decoded
			}
			'settings' {
				if *raw == 'null' { continue }
				decoded := json_value_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.settings = decoded
			}
			'enable_lsp_tasks' { value.enable_lsp_tasks = bool_json(raw)! }
			'fetch' {
				if *raw == 'null' { continue }
				decoded := decode_fetch_settings(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.fetch = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &LspSettings) to_json() string {
	mut fields := []string{}
	if field_value := value.binary { fields << '"binary":' + field_value.to_json() }
	if field_value := value.initialization_options {
		fields << '"initialization_options":' + field_value.to_json()
	}
	if field_value := value.settings { fields << '"settings":' + field_value.to_json() }
	fields << '"enable_lsp_tasks":' + value.enable_lsp_tasks.str()
	if field_value := value.fetch { fields << '"fetch":' + field_value.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn binary_settings_from_json(source &string) !BinarySettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_binary_settings(source, &path, mut context)
}

fn decode_binary_settings(source &string, path &string, mut context ParseContext) !BinarySettings {
	fields := ['path', 'arguments', 'env', 'ignore_system_version']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := BinarySettings{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'path' {
				if *raw == 'null' { continue }
				decoded := json2.decode[string](*raw, strict: true) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.path = decoded
			}
			'arguments' {
				if *raw == 'null' { continue }
				decoded := string_array_from_json(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.arguments = decoded
			}
			'env' {
				if *raw == 'null' { continue }
				decoded := string_map_from_json(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.env = decoded
			}
			'ignore_system_version' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.ignore_system_version = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &BinarySettings) to_json() string {
	mut fields := []string{}
	if field_value := value.path { fields << '"path":' + json2.encode(field_value) }
	if field_value := value.arguments { fields << '"arguments":' + string_array_json(&field_value) }
	if field_value := value.env { fields << '"env":' + string_map_json(&field_value) }
	if field_value := value.ignore_system_version {
		fields << '"ignore_system_version":' + field_value.str()
	}
	return '{' + fields.join(',') + '}'
}

pub fn fetch_settings_from_json(source &string) !FetchSettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_fetch_settings(source, &path, mut context)
}

fn decode_fetch_settings(source &string, path &string, mut context ParseContext) !FetchSettings {
	fields := ['pre_release']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := FetchSettings{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'pre_release' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.pre_release = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &FetchSettings) to_json() string {
	mut fields := []string{}
	if field_value := value.pre_release { fields << '"pre_release":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn global_lsp_settings_content_from_json(source &string) !GlobalLspSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_global_lsp_settings_content(source, &path, mut context)
}

fn decode_global_lsp_settings_content(source &string, path &string, mut context ParseContext) !GlobalLspSettingsContent {
	fields := ['button', 'request_timeout', 'max_buffer_line_length', 'notifications',
		'semantic_token_rules']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := GlobalLspSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'button' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.button = decoded
			}
			'request_timeout' {
				if *raw == 'null' { continue }
				decoded := u64_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.request_timeout = decoded
			}
			'max_buffer_line_length' {
				if *raw == 'null' { continue }
				decoded := u32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.max_buffer_line_length = decoded
			}
			'notifications' {
				if *raw == 'null' { continue }
				decoded := decode_lsp_notification_settings_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.notifications = decoded
			}
			'semantic_token_rules' {
				if *raw == 'null' { continue }
				decoded := decode_semantic_token_rules(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.semantic_token_rules = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &GlobalLspSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.button { fields << '"button":' + field_value.str() }
	if field_value := value.request_timeout { fields << '"request_timeout":' + field_value.str() }
	if field_value := value.max_buffer_line_length {
		fields << '"max_buffer_line_length":' + field_value.str()
	}
	if field_value := value.notifications { fields << '"notifications":' + field_value.to_json() }
	if field_value := value.semantic_token_rules {
		fields << '"semantic_token_rules":' + field_value.to_json()
	}
	return '{' + fields.join(',') + '}'
}

pub fn lsp_notification_settings_content_from_json(source &string) !LspNotificationSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_lsp_notification_settings_content(source, &path, mut context)
}

fn decode_lsp_notification_settings_content(source &string, path &string, mut context ParseContext) !LspNotificationSettingsContent {
	fields := ['dismiss_timeout_ms']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := LspNotificationSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'dismiss_timeout_ms' {
				if *raw == 'null' { continue }
				decoded := u64_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.dismiss_timeout_ms = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &LspNotificationSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.dismiss_timeout_ms {
		fields << '"dismiss_timeout_ms":' + field_value.str()
	}
	return '{' + fields.join(',') + '}'
}

pub fn semantic_token_rule_from_json(source &string) !SemanticTokenRule {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_semantic_token_rule(source, &path, mut context)
}

fn decode_semantic_token_rule(source &string, path &string, mut context ParseContext) !SemanticTokenRule {
	fields := ['token_type', 'token_modifiers', 'style', 'foreground_color', 'background_color',
		'underline', 'strikethrough', 'font_weight', 'font_style']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := SemanticTokenRule{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'token_type' {
				if *raw == 'null' { continue }
				decoded := json2.decode[string](*raw, strict: true) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || true { return error(message) }
					context.issues << message
					continue
				}
				value.token_type = decoded
			}
			'token_modifiers' {
				value.token_modifiers = string_array_from_json(raw, &child_path, mut context)!
			}
			'style' { value.style = string_array_from_json(raw, &child_path, mut context)! }
			'foreground_color' {
				if *raw == 'null' { continue }
				decoded := rgba_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || true { return error(message) }
					context.issues << message
					continue
				}
				value.foreground_color = decoded
			}
			'background_color' {
				if *raw == 'null' { continue }
				decoded := rgba_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || true { return error(message) }
					context.issues << message
					continue
				}
				value.background_color = decoded
			}
			'underline' {
				if *raw == 'null' { continue }
				decoded := semantic_token_color_override_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || true { return error(message) }
					context.issues << message
					continue
				}
				value.underline = decoded
			}
			'strikethrough' {
				if *raw == 'null' { continue }
				decoded := semantic_token_color_override_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || true { return error(message) }
					context.issues << message
					continue
				}
				value.strikethrough = decoded
			}
			'font_weight' {
				if *raw == 'null' { continue }
				decoded := semantic_token_font_weight_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || true { return error(message) }
					context.issues << message
					continue
				}
				value.font_weight = decoded
			}
			'font_style' {
				if *raw == 'null' { continue }
				decoded := semantic_token_font_style_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || true { return error(message) }
					context.issues << message
					continue
				}
				value.font_style = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &SemanticTokenRule) to_json() string {
	mut fields := []string{}
	if field_value := value.token_type {
		fields << '"token_type":' + json2.encode(field_value)
	} else {
		fields << '"token_type":null'
	}
	fields << '"token_modifiers":' + string_array_json(&value.token_modifiers)
	fields << '"style":' + string_array_json(&value.style)
	if field_value := value.foreground_color {
		fields << '"foreground_color":' + field_value.to_json()
	} else {
		fields << '"foreground_color":null'
	}
	if field_value := value.background_color {
		fields << '"background_color":' + field_value.to_json()
	} else {
		fields << '"background_color":null'
	}
	if field_value := value.underline {
		fields << '"underline":' + field_value.to_json()
	} else {
		fields << '"underline":null'
	}
	if field_value := value.strikethrough {
		fields << '"strikethrough":' + field_value.to_json()
	} else {
		fields << '"strikethrough":null'
	}
	if field_value := value.font_weight {
		fields << '"font_weight":' + field_value.to_json()
	} else {
		fields << '"font_weight":null'
	}
	if field_value := value.font_style {
		fields << '"font_style":' + field_value.to_json()
	} else {
		fields << '"font_style":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn dap_settings_content_from_json(source &string) !DapSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_dap_settings_content(source, &path, mut context)
}

fn decode_dap_settings_content(source &string, path &string, mut context ParseContext) !DapSettingsContent {
	fields := ['binary', 'args', 'env']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := DapSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'binary' {
				if *raw == 'null' { continue }
				decoded := json2.decode[string](*raw, strict: true) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.binary = decoded
			}
			'args' {
				if *raw == 'null' { continue }
				decoded := string_array_from_json(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.args = decoded
			}
			'env' {
				if *raw == 'null' { continue }
				decoded := string_map_from_json(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.env = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &DapSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.binary { fields << '"binary":' + json2.encode(field_value) }
	if field_value := value.args { fields << '"args":' + string_array_json(&field_value) }
	if field_value := value.env { fields << '"env":' + string_map_json(&field_value) }
	return '{' + fields.join(',') + '}'
}

pub fn session_settings_content_from_json(source &string) !SessionSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_session_settings_content(source, &path, mut context)
}

fn decode_session_settings_content(source &string, path &string, mut context ParseContext) !SessionSettingsContent {
	fields := ['restore_unsaved_buffers', 'trust_all_worktrees']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := SessionSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'restore_unsaved_buffers' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.restore_unsaved_buffers = decoded
			}
			'trust_all_worktrees' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.trust_all_worktrees = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &SessionSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.restore_unsaved_buffers {
		fields << '"restore_unsaved_buffers":' + field_value.str()
	}
	if field_value := value.trust_all_worktrees {
		fields << '"trust_all_worktrees":' + field_value.str()
	}
	return '{' + fields.join(',') + '}'
}

pub fn o_auth_client_settings_from_json(source &string) !OAuthClientSettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_o_auth_client_settings(source, &path, mut context)
}

fn decode_o_auth_client_settings(source &string, path &string, mut context ParseContext) !OAuthClientSettings {
	fields := ['client_id', 'client_secret']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := OAuthClientSettings{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'client_id' { value.client_id = json2.decode[string](*raw, strict: true)! }
			'client_secret' {
				if *raw == 'null' { continue }
				decoded := json2.decode[string](*raw, strict: true) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || true { return error(message) }
					context.issues << message
					continue
				}
				value.client_secret = decoded
			}
			else {}
		}
	}
	if 'client_id' !in present { return error('missing field client_id') }
	return value
}

pub fn (value &OAuthClientSettings) to_json() string {
	mut fields := []string{}
	fields << '"client_id":' + json2.encode(value.client_id)
	if field_value := value.client_secret {
		fields << '"client_secret":' + json2.encode(field_value)
	}
	return '{' + fields.join(',') + '}'
}

pub fn context_server_command_from_json(source &string) !ContextServerCommand {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_context_server_command(source, &path, mut context)
}

fn decode_context_server_command(source &string, path &string, mut context ParseContext) !ContextServerCommand {
	fields := ['command', 'args', 'env', 'timeout']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := ContextServerCommand{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'command' { value.path = json2.decode[string](*raw, strict: true)! }
			'args' { value.args = string_array_from_json(raw, &child_path, mut context)! }
			'env' {
				if *raw == 'null' { continue }
				decoded := string_map_from_json(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.env = decoded
			}
			'timeout' {
				if *raw == 'null' { continue }
				decoded := u64_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.timeout = decoded
			}
			else {}
		}
	}
	if 'command' !in present { return error('missing field command') }
	return value
}

pub fn (value &ContextServerCommand) to_json() string {
	mut fields := []string{}
	fields << '"command":' + json2.encode(value.path)
	fields << '"args":' + string_array_json(&value.args)
	if field_value := value.env { fields << '"env":' + string_map_json(&field_value) }
	if field_value := value.timeout { fields << '"timeout":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn git_settings_from_json(source &string) !GitSettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_git_settings(source, &path, mut context)
}

fn decode_git_settings(source &string, path &string, mut context ParseContext) !GitSettings {
	fields := ['date_format', 'git_gutter', 'gutter_debounce', 'inline_blame', 'blame', 'branch_picker',
		'stash_picker', 'commit_view', 'file_diff', 'hunk_style', 'diff_base', 'path_style',
		'show_stage_restore_buttons', 'worktree_directory', 'auto_fetch', 'disable_git', 'enable_status',
		'enable_diff']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := GitSettings{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'date_format' {
				if *raw == 'null' { continue }
				decoded := json2.decode[string](*raw, strict: true) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.date_format = decoded
			}
			'git_gutter' {
				if *raw == 'null' { continue }
				decoded := git_gutter_setting_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.git_gutter = decoded
			}
			'gutter_debounce' {
				if *raw == 'null' { continue }
				decoded := u64_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.gutter_debounce = decoded
			}
			'inline_blame' {
				if *raw == 'null' { continue }
				decoded := decode_inline_blame_settings(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.inline_blame = decoded
			}
			'blame' {
				if *raw == 'null' { continue }
				decoded := decode_blame_settings(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.blame = decoded
			}
			'branch_picker' {
				if *raw == 'null' { continue }
				decoded := decode_branch_picker_settings_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.branch_picker = decoded
			}
			'stash_picker' {
				if *raw == 'null' { continue }
				decoded := decode_stash_picker_settings(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.stash_picker = decoded
			}
			'commit_view' {
				if *raw == 'null' { continue }
				decoded := decode_commit_view_settings_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.commit_view = decoded
			}
			'file_diff' {
				if *raw == 'null' { continue }
				decoded := decode_file_diff_settings_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.file_diff = decoded
			}
			'hunk_style' {
				if *raw == 'null' { continue }
				decoded := git_hunk_style_setting_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.hunk_style = decoded
			}
			'diff_base' {
				if *raw == 'null' { continue }
				decoded := git_diff_base_setting_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.diff_base = decoded
			}
			'path_style' {
				if *raw == 'null' { continue }
				decoded := git_path_style_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.path_style = decoded
			}
			'show_stage_restore_buttons' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.show_stage_restore_buttons = decoded
			}
			'worktree_directory' {
				if *raw == 'null' { continue }
				decoded := json2.decode[string](*raw, strict: true) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.worktree_directory = decoded
			}
			'auto_fetch' {
				if *raw == 'null' { continue }
				decoded := decode_auto_fetch_settings_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.auto_fetch = decoded
			}
			else {}
		}
	}
	if 'disable_git' in present || 'enable_status' in present || 'enable_diff' in present {
		value.enabled = decode_git_enabled_settings(source, path, mut context)!
	}
	return value
}

pub fn (value &GitSettings) to_json() string {
	mut fields := []string{}
	if field_value := value.date_format { fields << '"date_format":' + json2.encode(field_value) }
	if enabled := value.enabled {
		nested := enabled.to_json()
		if nested.len > 2 { fields << nested[1..nested.len - 1] }
	}
	if field_value := value.git_gutter { fields << '"git_gutter":' + field_value.to_json() }
	if field_value := value.gutter_debounce { fields << '"gutter_debounce":' + field_value.str() }
	if field_value := value.inline_blame { fields << '"inline_blame":' + field_value.to_json() }
	if field_value := value.blame { fields << '"blame":' + field_value.to_json() }
	if field_value := value.branch_picker { fields << '"branch_picker":' + field_value.to_json() }
	if field_value := value.stash_picker { fields << '"stash_picker":' + field_value.to_json() }
	if field_value := value.commit_view { fields << '"commit_view":' + field_value.to_json() }
	if field_value := value.file_diff { fields << '"file_diff":' + field_value.to_json() }
	if field_value := value.hunk_style { fields << '"hunk_style":' + field_value.to_json() }
	if field_value := value.diff_base { fields << '"diff_base":' + field_value.to_json() }
	if field_value := value.path_style { fields << '"path_style":' + field_value.to_json() }
	if field_value := value.show_stage_restore_buttons {
		fields << '"show_stage_restore_buttons":' + field_value.str()
	}
	if field_value := value.worktree_directory {
		fields << '"worktree_directory":' + json2.encode(field_value)
	}
	if field_value := value.auto_fetch { fields << '"auto_fetch":' + field_value.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn auto_fetch_settings_content_from_json(source &string) !AutoFetchSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_auto_fetch_settings_content(source, &path, mut context)
}

fn decode_auto_fetch_settings_content(source &string, path &string, mut context ParseContext) !AutoFetchSettingsContent {
	fields := ['enabled', 'interval_secs']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := AutoFetchSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'enabled' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.enabled = decoded
			}
			'interval_secs' {
				if *raw == 'null' { continue }
				decoded := u64_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.interval_secs = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &AutoFetchSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
	if field_value := value.interval_secs { fields << '"interval_secs":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn git_enabled_settings_from_json(source &string) !GitEnabledSettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_git_enabled_settings(source, &path, mut context)
}

fn decode_git_enabled_settings(source &string, path &string, mut context ParseContext) !GitEnabledSettings {
	fields := ['disable_git', 'enable_status', 'enable_diff']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := GitEnabledSettings{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'disable_git' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.disable_git = decoded
			}
			'enable_status' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.enable_status = decoded
			}
			'enable_diff' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.enable_diff = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &GitEnabledSettings) to_json() string {
	mut fields := []string{}
	if field_value := value.disable_git { fields << '"disable_git":' + field_value.str() }
	if field_value := value.enable_status { fields << '"enable_status":' + field_value.str() }
	if field_value := value.enable_diff { fields << '"enable_diff":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn inline_blame_settings_from_json(source &string) !InlineBlameSettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_inline_blame_settings(source, &path, mut context)
}

fn decode_inline_blame_settings(source &string, path &string, mut context ParseContext) !InlineBlameSettings {
	fields := ['date_style', 'enabled', 'delay_ms', 'location', 'padding', 'min_column',
		'show_commit_summary']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := InlineBlameSettings{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'date_style' {
				if *raw == 'null' { continue }
				decoded := git_date_style_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.date_style = decoded
			}
			'enabled' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.enabled = decoded
			}
			'delay_ms' {
				if *raw == 'null' { continue }
				decoded := delay_ms_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.delay_ms = decoded
			}
			'location' {
				if *raw == 'null' { continue }
				decoded := inline_blame_location_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.location = decoded
			}
			'padding' {
				if *raw == 'null' { continue }
				decoded := u32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.padding = decoded
			}
			'min_column' {
				if *raw == 'null' { continue }
				decoded := u32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.min_column = decoded
			}
			'show_commit_summary' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.show_commit_summary = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &InlineBlameSettings) to_json() string {
	mut fields := []string{}
	if field_value := value.date_style { fields << '"date_style":' + field_value.to_json() }
	if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
	if field_value := value.delay_ms { fields << '"delay_ms":' + field_value.to_json() }
	if field_value := value.location { fields << '"location":' + field_value.to_json() }
	if field_value := value.padding { fields << '"padding":' + field_value.str() }
	if field_value := value.min_column { fields << '"min_column":' + field_value.str() }
	if field_value := value.show_commit_summary {
		fields << '"show_commit_summary":' + field_value.str()
	}
	return '{' + fields.join(',') + '}'
}

pub fn blame_settings_from_json(source &string) !BlameSettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_blame_settings(source, &path, mut context)
}

fn decode_blame_settings(source &string, path &string, mut context ParseContext) !BlameSettings {
	fields := ['date_style', 'show_avatar']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := BlameSettings{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'date_style' {
				if *raw == 'null' { continue }
				decoded := git_date_style_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.date_style = decoded
			}
			'show_avatar' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.show_avatar = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &BlameSettings) to_json() string {
	mut fields := []string{}
	if field_value := value.date_style { fields << '"date_style":' + field_value.to_json() }
	if field_value := value.show_avatar { fields << '"show_avatar":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn branch_picker_settings_content_from_json(source &string) !BranchPickerSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_branch_picker_settings_content(source, &path, mut context)
}

fn decode_branch_picker_settings_content(source &string, path &string, mut context ParseContext) !BranchPickerSettingsContent {
	fields := ['date_style', 'show_author_name']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := BranchPickerSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'date_style' {
				if *raw == 'null' { continue }
				decoded := git_date_style_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.date_style = decoded
			}
			'show_author_name' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.show_author_name = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &BranchPickerSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.date_style { fields << '"date_style":' + field_value.to_json() }
	if field_value := value.show_author_name { fields << '"show_author_name":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn stash_picker_settings_from_json(source &string) !StashPickerSettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_stash_picker_settings(source, &path, mut context)
}

fn decode_stash_picker_settings(source &string, path &string, mut context ParseContext) !StashPickerSettings {
	fields := ['date_style']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := StashPickerSettings{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'date_style' {
				if *raw == 'null' { continue }
				decoded := git_date_style_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.date_style = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &StashPickerSettings) to_json() string {
	mut fields := []string{}
	if field_value := value.date_style { fields << '"date_style":' + field_value.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn commit_view_settings_content_from_json(source &string) !CommitViewSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_commit_view_settings_content(source, &path, mut context)
}

fn decode_commit_view_settings_content(source &string, path &string, mut context ParseContext) !CommitViewSettingsContent {
	fields := ['expand_description', 'expand_files']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := CommitViewSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'expand_description' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.expand_description = decoded
			}
			'expand_files' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.expand_files = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &CommitViewSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.expand_description {
		fields << '"expand_description":' + field_value.str()
	}
	if field_value := value.expand_files { fields << '"expand_files":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn file_diff_settings_content_from_json(source &string) !FileDiffSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_file_diff_settings_content(source, &path, mut context)
}

fn decode_file_diff_settings_content(source &string, path &string, mut context ParseContext) !FileDiffSettingsContent {
	fields := ['show_full_file']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := FileDiffSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'show_full_file' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.show_full_file = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &FileDiffSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.show_full_file { fields << '"show_full_file":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn diagnostics_settings_content_from_json(source &string) !DiagnosticsSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_diagnostics_settings_content(source, &path, mut context)
}

fn decode_diagnostics_settings_content(source &string, path &string, mut context ParseContext) !DiagnosticsSettingsContent {
	fields := ['button', 'include_warnings', 'lsp_pull_diagnostics', 'inline']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := DiagnosticsSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'button' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.button = decoded
			}
			'include_warnings' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.include_warnings = decoded
			}
			'lsp_pull_diagnostics' {
				if *raw == 'null' { continue }
				decoded := decode_lsp_pull_diagnostics_settings_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.lsp_pull_diagnostics = decoded
			}
			'inline' {
				if *raw == 'null' { continue }
				decoded := decode_inline_diagnostics_settings_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.inline = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &DiagnosticsSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.button { fields << '"button":' + field_value.str() }
	if field_value := value.include_warnings { fields << '"include_warnings":' + field_value.str() }
	if field_value := value.lsp_pull_diagnostics {
		fields << '"lsp_pull_diagnostics":' + field_value.to_json()
	}
	if field_value := value.inline { fields << '"inline":' + field_value.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn lsp_pull_diagnostics_settings_content_from_json(source &string) !LspPullDiagnosticsSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_lsp_pull_diagnostics_settings_content(source, &path, mut context)
}

fn decode_lsp_pull_diagnostics_settings_content(source &string, path &string, mut context ParseContext) !LspPullDiagnosticsSettingsContent {
	fields := ['enabled', 'debounce_ms']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := LspPullDiagnosticsSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'enabled' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.enabled = decoded
			}
			'debounce_ms' {
				if *raw == 'null' { continue }
				decoded := delay_ms_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.debounce_ms = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &LspPullDiagnosticsSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
	if field_value := value.debounce_ms { fields << '"debounce_ms":' + field_value.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn inline_diagnostics_settings_content_from_json(source &string) !InlineDiagnosticsSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_inline_diagnostics_settings_content(source, &path, mut context)
}

fn decode_inline_diagnostics_settings_content(source &string, path &string, mut context ParseContext) !InlineDiagnosticsSettingsContent {
	fields := ['enabled', 'update_debounce_ms', 'padding', 'min_column', 'max_severity']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := InlineDiagnosticsSettingsContent{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'enabled' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.enabled = decoded
			}
			'update_debounce_ms' {
				if *raw == 'null' { continue }
				decoded := delay_ms_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.update_debounce_ms = decoded
			}
			'padding' {
				if *raw == 'null' { continue }
				decoded := u32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.padding = decoded
			}
			'min_column' {
				if *raw == 'null' { continue }
				decoded := u32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.min_column = decoded
			}
			'max_severity' {
				if *raw == 'null' { continue }
				decoded := diagnostic_severity_content_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.max_severity = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &InlineDiagnosticsSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
	if field_value := value.update_debounce_ms {
		fields << '"update_debounce_ms":' + field_value.to_json()
	}
	if field_value := value.padding { fields << '"padding":' + field_value.str() }
	if field_value := value.min_column { fields << '"min_column":' + field_value.str() }
	if field_value := value.max_severity { fields << '"max_severity":' + field_value.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn node_binary_settings_from_json(source &string) !NodeBinarySettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_node_binary_settings(source, &path, mut context)
}

fn decode_node_binary_settings(source &string, path &string, mut context ParseContext) !NodeBinarySettings {
	fields := ['path', 'npm_path', 'ignore_system_version']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := NodeBinarySettings{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'path' {
				if *raw == 'null' { continue }
				decoded := json2.decode[string](*raw, strict: true) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.path = decoded
			}
			'npm_path' {
				if *raw == 'null' { continue }
				decoded := json2.decode[string](*raw, strict: true) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.npm_path = decoded
			}
			'ignore_system_version' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover || false { return error(message) }
					context.issues << message
					continue
				}
				value.ignore_system_version = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &NodeBinarySettings) to_json() string {
	mut fields := []string{}
	if field_value := value.path { fields << '"path":' + json2.encode(field_value) }
	if field_value := value.npm_path { fields << '"npm_path":' + json2.encode(field_value) }
	if field_value := value.ignore_system_version {
		fields << '"ignore_system_version":' + field_value.str()
	}
	return '{' + fields.join(',') + '}'
}

pub fn git_hosting_provider_config_from_json(source &string) !GitHostingProviderConfig {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_git_hosting_provider_config(source, &path, mut context)
}

fn decode_git_hosting_provider_config(source &string, path &string, mut context ParseContext) !GitHostingProviderConfig {
	fields := ['provider', 'base_url', 'name']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := GitHostingProviderConfig{}
	mut present := map[string]bool{}
	for member in &members {
		present[member.name.clone()] = true
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		_ = child_path.len
		match member.name {
			'provider' { value.provider = git_hosting_provider_kind_from_json(raw)! }
			'base_url' { value.base_url = json2.decode[string](*raw, strict: true)! }
			'name' { value.name = json2.decode[string](*raw, strict: true)! }
			else {}
		}
	}
	if 'base_url' !in present { return error('missing field base_url') }
	if 'name' !in present { return error('missing field name') }
	if 'provider' !in present { return error('missing field provider') }
	return value
}

pub fn (value &GitHostingProviderConfig) to_json() string {
	mut fields := []string{}
	fields << '"provider":' + value.provider.to_json()
	fields << '"base_url":' + json2.encode(value.base_url)
	fields << '"name":' + json2.encode(value.name)
	return '{' + fields.join(',') + '}'
}

fn context_server_settings_content_map_from_json(source &string, path &string, mut context ParseContext) !map[string]ContextServerSettingsContent {
	mut out := map[string]ContextServerSettingsContent{}
	for member in json_members(source, json_root_span(source)!)! {
		raw := &(*source)[member.value.start..member.value.end]
		child_path := *path + '.' + member.name
		_ = child_path.len
		out[member.name.clone()] = decode_context_server_settings_content(raw, &child_path, mut context)!
	}
	return out
}

fn context_server_settings_content_map_json(values &map[string]ContextServerSettingsContent) string {
	mut parts := []string{}
	for key, value in values { parts << json2.encode(key) + ':' + value.to_json() }
	return '{' + parts.join(',') + '}'
}

fn dap_settings_content_map_from_json(source &string, path &string, mut context ParseContext) !map[string]DapSettingsContent {
	mut out := map[string]DapSettingsContent{}
	for member in json_members(source, json_root_span(source)!)! {
		raw := &(*source)[member.value.start..member.value.end]
		child_path := *path + '.' + member.name
		_ = child_path.len
		out[member.name.clone()] = decode_dap_settings_content(raw, &child_path, mut context)!
	}
	return out
}

fn dap_settings_content_map_json(values &map[string]DapSettingsContent) string {
	mut parts := []string{}
	for key, value in values { parts << json2.encode(key) + ':' + value.to_json() }
	return '{' + parts.join(',') + '}'
}

fn lsp_settings_map_from_json(source &string, path &string, mut context ParseContext) !map[string]LspSettings {
	mut out := map[string]LspSettings{}
	for member in json_members(source, json_root_span(source)!)! {
		raw := &(*source)[member.value.start..member.value.end]
		child_path := *path + '.' + member.name
		_ = child_path.len
		out[member.name.clone()] = decode_lsp_settings(raw, &child_path, mut context)!
	}
	return out
}

fn lsp_settings_map_json(values &map[string]LspSettings) string {
	mut parts := []string{}
	for key, value in values { parts << json2.encode(key) + ':' + value.to_json() }
	return '{' + parts.join(',') + '}'
}

fn string_map_from_json(source &string, path &string, mut context ParseContext) !map[string]string {
	mut out := map[string]string{}
	for member in json_members(source, json_root_span(source)!)! {
		raw := &(*source)[member.value.start..member.value.end]
		child_path := *path + '.' + member.name
		_ = child_path.len
		out[member.name.clone()] = json2.decode[string](*raw, strict: true)!
	}
	return out
}

fn string_map_json(values &map[string]string) string {
	mut parts := []string{}
	for key, value in values { parts << json2.encode(key) + ':' + json2.encode(value) }
	return '{' + parts.join(',') + '}'
}

fn git_hosting_provider_config_array_from_json(source &string, path &string, mut context ParseContext) ![]GitHostingProviderConfig {
	mut out := []GitHostingProviderConfig{}
	for index, span in json_array_spans(source, json_root_span(source)!)! {
		raw := &(*source)[span.start..span.end]
		child_path := *path + '.' + index.str()
		_ = child_path.len
		out << decode_git_hosting_provider_config(raw, &child_path, mut context)!
	}
	return out
}

fn git_hosting_provider_config_array_json(values &[]GitHostingProviderConfig) string {
	mut parts := []string{}
	for value in values { parts << value.to_json() }
	return '[' + parts.join(',') + ']'
}

fn extending_git_hosting_provider_config_from_json(source &string, path &string, mut context ParseContext) !ExtendingVec[GitHostingProviderConfig] {
	return ExtendingVec[GitHostingProviderConfig]{ values: git_hosting_provider_config_array_from_json(source, path, mut context)! }
}

fn semantic_token_rule_array_from_json(source &string, path &string, mut context ParseContext) ![]SemanticTokenRule {
	mut out := []SemanticTokenRule{}
	for index, span in json_array_spans(source, json_root_span(source)!)! {
		raw := &(*source)[span.start..span.end]
		child_path := *path + '.' + index.str()
		_ = child_path.len
		out << decode_semantic_token_rule(raw, &child_path, mut context)!
	}
	return out
}

fn semantic_token_rule_array_json(values &[]SemanticTokenRule) string {
	mut parts := []string{}
	for value in values { parts << value.to_json() }
	return '[' + parts.join(',') + ']'
}

fn string_array_from_json(source &string, path &string, mut context ParseContext) ![]string {
	mut out := []string{}
	for index, span in json_array_spans(source, json_root_span(source)!)! {
		raw := &(*source)[span.start..span.end]
		child_path := *path + '.' + index.str()
		_ = child_path.len
		out << json2.decode[string](*raw, strict: true)!
	}
	return out
}

fn string_array_json(values &[]string) string {
	mut parts := []string{}
	for value in values { parts << json2.encode(value) }
	return '[' + parts.join(',') + ']'
}

fn extending_string_from_json(source &string, path &string, mut context ParseContext) !ExtendingVec[string] {
	return ExtendingVec[string]{ values: string_array_from_json(source, path, mut context)! }
}
