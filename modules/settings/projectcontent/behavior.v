// SPDX-License-Identifier: GPL-3.0-or-later
// crates/settings_content/src/project.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module projectcontent

import os
import json2

pub const semantic_token_rules_file_name = 'semantic_token_rules.json'

pub fn default_lsp_settings() LspSettings { return LspSettings{ enable_lsp_tasks: true } }

pub fn parse_json(source &string) ParseResult[ProjectSettingsContent] {
	clean := lenient_json(source) or { return ParseResult[ProjectSettingsContent]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[ProjectSettingsContent]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	value := decode_project_settings_content(&clean, mut context) or {
		context.issues << err.msg()
		return ParseResult[ProjectSettingsContent]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[ProjectSettingsContent]{ payload: value, status: status, issues: context.issues }
}

pub fn parse_json_with_comments(source &string) !ProjectSettingsContent {
	clean := lenient_json(source)!
	return project_settings_content_from_json(&clean)
}

pub fn project_settings_content_from_json(source &string) !ProjectSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	return decode_project_settings_content(source, mut context)
}

fn decode_project_settings_content(source &string, mut context ParseContext) !ProjectSettingsContent {
	// flattened_deserialize! materializes an entire JSON Value tree, so the
	// final duplicate wins at every nesting depth before typed decoding.
	normalized := collapse_json_duplicates(source)!
	mut fields := map[string]string{}
	for member in json_members(&normalized, json_root_span(&normalized)!)! {
		fields[member.name.clone()] = normalized[member.value.start..member.value.end]
	}
	mut value := ProjectSettingsContent{}
	mut rest := []string{}
	mut language := []string{}
	worktree_keys := ['prevent_sharing_in_public_channels', 'file_scan_exclusions',
		'file_scan_inclusions', 'scan_symlinks', 'file_scan_depth', 'private_files', 'hidden_files',
		'read_only_files']
	for key, field in &fields {
		raw := field
		child_path := key.clone()
		match key {
			'lsp' {
				value.lsp = LspSettingsMap{ values: lsp_settings_map_from_json(raw, &child_path, mut context)! }
			}
			'dap' { value.dap = dap_settings_content_map_from_json(raw, &child_path, mut context)! }
			'context_servers' {
				value.context_servers = context_server_settings_content_map_from_json(raw, &child_path, mut context)!
			}
			'terminal' {
				if *field == 'null' { continue }
				decoded := project_terminal_settings_content_from_json(raw) or {
					if !context.recover { return error('terminal: ' + err.msg()) }
					context.issues << 'terminal: ' + err.msg()
					continue
				}
				value.terminal = decoded
			}
			'context_server_timeout' {
				if *field == 'null' { continue }
				decoded := u64_json(raw) or {
					if !context.recover { return error(key + ': ' + err.msg()) }
					context.issues << key + ': ' + err.msg()
					continue
				}
				value.context_server_timeout = decoded
			}
			'load_direnv' {
				if *field == 'null' { continue }
				decoded := direnv_settings_from_json(raw) or {
					if !context.recover { return error(key + ': ' + err.msg()) }
					context.issues << key + ': ' + err.msg()
					continue
				}
				value.load_direnv = decoded
			}
			'git_hosting_providers' {
				if *field == 'null' { continue }
				decoded := extending_git_hosting_provider_config_from_json(raw, &child_path, mut context) or {
					if !context.recover { return error(key + ': ' + err.msg()) }
					context.issues << key + ': ' + err.msg()
					continue
				}
				value.git_hosting_providers = decoded
			}
			'disable_ai' {
				if *field == 'null' { continue }
				decoded := saturating_bool_from_json(raw) or {
					if !context.recover { return error(key + ': ' + err.msg()) }
					context.issues << key + ': ' + err.msg()
					continue
				}
				value.disable_ai = decoded
			}
			else {
				part := json2.encode(key.clone()) + ':' + *field
				rest << part.clone()
				if key !in worktree_keys { language << part }
			}
		}
	}
	remainder := '{' + rest.join(',') + '}'
	path := ''
	value.worktree = decode_worktree_settings_content(&remainder, &path, mut context)!
	value.all_languages = AllLanguageSettingsContent{ fields: JsonValue{ raw: '{' + language.join(',') + '}' } }
	return value
}

pub fn (value &ProjectSettingsContent) to_json() string {
	mut fields := []string{}
	languages := value.all_languages.to_json()
	worktree := value.worktree.to_json()
	if languages.len > 2 { fields << languages[1..languages.len - 1] }
	if worktree.len > 2 { fields << worktree[1..worktree.len - 1] }
	fields << '"lsp":' + value.lsp.to_json()
	fields << '"dap":' + dap_settings_content_map_json(&value.dap)
	fields << '"context_servers":' + context_server_settings_content_map_json(&value.context_servers)
	if terminal := value.terminal { fields << '"terminal":' + terminal.to_json() }
	if timeout := value.context_server_timeout {
		fields << '"context_server_timeout":' + timeout.str()
	}
	if direnv := value.load_direnv { fields << '"load_direnv":' + direnv.to_json() }
	if providers := value.git_hosting_providers {
		fields << '"git_hosting_providers":' + providers.to_json()
	}
	if disabled := value.disable_ai { fields << '"disable_ai":' + disabled.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn load_semantic_token_rules(file_path &string) !SemanticTokenRules {
	content := os.read_file(*file_path) or { return error('Could not read semantic token rules from ${*file_path}: ${err.msg()}') }
	return parse_semantic_token_rules(&content) or { return error('Failed to parse semantic token rules from ${*file_path}: ${err.msg()}') }
}

pub fn parse_semantic_token_rules(file_content &string) !SemanticTokenRules {
	clean := lenient_json(file_content) or { return error('failed to parse semantic token rules: ${err.msg()}') }
	json_validate(&clean) or { return error('failed to parse semantic token rules: ${err.msg()}') }
	mut context := ParseContext{}
	path := ''
	return decode_semantic_token_rules(&clean, &path, mut context) or { return error('failed to parse semantic token rules: ${err.msg()}') }
}

fn decode_semantic_token_rules(source &string, path &string, mut context ParseContext) !SemanticTokenRules {
	return SemanticTokenRules{ rules: semantic_token_rule_array_from_json(source, path, mut context)! }
}

pub fn (value &SemanticTokenRules) to_json() string {
	return semantic_token_rule_array_json(&value.rules)
}

pub fn (mut value SemanticTokenRules) merge_from(other &SemanticTokenRules) {
	mut combined := []SemanticTokenRule{}
	for rule in &other.rules { combined << rule.clone() }
	for rule in &value.rules { combined << rule.clone() }
	value.rules = combined
}

pub fn (value &SemanticTokenRule) no_style_defined() bool {
	return value.style.len == 0 && value.foreground_color == none && value.background_color == none && value.underline == none && value.strikethrough == none && value.font_weight == none && value.font_style == none
}

pub fn (mut value ContextServerSettingsContent) set_enabled(enabled bool) {
	value.enabled = enabled
}

pub fn (value &ContextServerCommand) debug_string() string {
	mut argument_texts := []string{}
	for arg in &value.args { argument_texts << debug_quote(arg) }
	mut environment := 'None'.to_owned()
	if env := value.env {
		mut pairs := []string{}
		for key, item in &env {
			filtered := if should_redact(&key) { '[REDACTED]'.to_owned() } else { item.clone() }
			pairs << '(' + debug_quote(&key) + ', ' + debug_quote(&filtered) + ')'
		}
		environment = 'Some([' + pairs.join(', ') + '])'
	}
	return 'ContextServerCommand { path: ' + debug_quote(&value.path) + ', args: [' + argument_texts.join(', ') + '], env: ' + environment + ' }'
}

pub fn (value &GitEnabledSettings) is_git_status_enabled() bool {
	return !(value.disable_git or { false }) && (value.enable_status or { true })
}

pub fn (value &GitEnabledSettings) is_git_diff_enabled() bool {
	return !(value.disable_git or { false }) && (value.enable_diff or { true })
}
