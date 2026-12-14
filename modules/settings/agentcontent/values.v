// SPDX-License-Identifier: GPL-3.0-or-later
module agentcontent

import math
import strconv
import modules.foundation.utilcore

/// Where to position the threads sidebar.
pub enum SidebarDockPosition {
	/// Always show the sidebar on the left side.
	left
	/// Always show the sidebar on the right side.
	right
}

pub enum SidebarSide {
	left
	right
}

/// How thinking blocks should be displayed by default in the agent panel.
pub enum ThinkingBlockDisplay {
	/// Thinking blocks fully expand during streaming, then auto-collapse
	/// when the model finishes thinking. Users can re-expand after collapse.
	auto
	/// Thinking blocks auto-expand with a height constraint during streaming,
	/// then remain in their constrained state when complete. Users can click
	/// to fully expand or collapse.
	preview
	/// Thinking blocks are always fully expanded by default (no height constraint).
	always_expanded
	/// Thinking blocks are always collapsed by default.
	always_collapsed
}

pub enum NotifyWhenAgentWaiting {
	primary_screen
	all_screens
	never
}

pub enum PlaySoundWhenAgentDone {
	never
	when_hidden
	always
}

pub fn (value PlaySoundWhenAgentDone) should_play(visible bool) bool {
	return match value {
		.never { false }
		.when_hidden { !visible }
		.always { true }
	}
}

/// Threshold at which agent auto-compaction runs. See
/// [`AutoCompactSettingsContent::threshold`] for the accepted formats.
///
/// The canonical textual form is stored verbatim so it can round-trip through
/// the settings UI; it is serialized back as a JSON string for percentages and
/// as a JSON integer for token counts.
pub struct AutoCompactThreshold implements IClone {
pub:
	value string
}

pub fn threshold_from_string(value string) AutoCompactThreshold {
	return AutoCompactThreshold{value}
}

pub fn (value AutoCompactThreshold) into_string() string { return value.value }

pub fn (value &'a AutoCompactThreshold) as_ref['a]() &'a string { return &value.value }

fn json_string(value string) utilcore.Json { return utilcore.Json{ kind: .string, text: value } }

fn json_bool(value bool) utilcore.Json { return utilcore.Json{ kind: .boolean, boolean: value } }

fn json_signed(value i64) utilcore.Json {
	return if value < 0 {
		utilcore.Json{ kind: .number, number: utilcore.JsonNumber{ kind: .negative_integer, negative: value } }
	} else {
		utilcore.Json{ kind: .number, number: utilcore.JsonNumber{ kind: .positive_integer, positive: u64(value) } }
	}
}

// Rust str::parse::<i64> rejects whitespace, nondecimal characters and overflow,
// but permits a leading plus sign and leading zeroes.
fn strict_i64(value &string) ?i64 {
	if value.len == 0 { return none }
	start := if (*value)[0] == `+` || (*value)[0] == `-` { 1 } else { 0 }
	if start == value.len { return none }
	negative := (*value)[0] == `-`
	limit := if negative { u64(9223372036854775808) } else { u64(9223372036854775807) }
	mut magnitude := u64(0)
	for i in start .. value.len {
		if (*value)[i] < `0` || (*value)[i] > `9` { return none }
		digit := u64((*value)[i] - `0`)
		if magnitude > (limit - digit) / 10 { return none }
		magnitude = magnitude * 10 + digit
	}
	if negative {
		if magnitude == u64(9223372036854775808) { return i64(-9223372036854775807) - 1 }
		return -i64(magnitude)
	}
	return i64(magnitude)
}

pub fn (value &AutoCompactThreshold) serialize() utilcore.Json {
	if value.value.ends_with('%') { return json_string(value.value.clone()) }
	if tokens := strict_i64(&value.value) { return json_signed(tokens) }
	return json_string(value.value.clone())
}

pub fn threshold_expecting() string {
	return 'a percentage string like "90%" or an integer number of tokens'
}

pub fn threshold_visit_str(value &string) AutoCompactThreshold {
	return threshold_from_string(value.clone())
}

pub fn threshold_visit_i64(value i64) AutoCompactThreshold {
	return threshold_from_string(value.str())
}

pub fn threshold_visit_u64(value u64) AutoCompactThreshold {
	return threshold_from_string(value.str())
}

// Rust Display uses the shortest round-trip decimal without exponent notation.
fn rust_float_text(value f64) string {
	if math.is_nan(value) { return 'NaN'.to_owned() }
	if math.is_inf(value, 1) { return 'inf'.to_owned() }
	if math.is_inf(value, -1) { return '-inf'.to_owned() }
	text := value.str()
	parts := text.to_lower().split('e')
	if parts.len == 1 {
		return if text.ends_with('.0') { text[..text.len - 2] } else { text.clone() }
	}
	negative := parts[0].starts_with('-')
	mantissa := if negative { parts[0][1..] } else { parts[0].clone() }
	exponent := strconv.atoi(parts[1]) or { panic('invalid floating-point exponent') }
	point := mantissa.index('.') or { mantissa.len }
	digits := mantissa.replace('.', '').trim_right('0')
	position := point + exponent
	prefix := if negative { '-' } else { '' }
	if position <= 0 { return prefix + '0.' + '0'.repeat(-position) + digits }
	if position >= digits.len { return prefix + digits + '0'.repeat(position - digits.len) }
	return prefix + digits[..position] + '.' + digits[position..]
}

pub fn threshold_visit_f64(value f64) AutoCompactThreshold {
	return threshold_from_string(rust_float_text(value))
}

pub fn threshold_deserialize(value &utilcore.Json) !AutoCompactThreshold {
	return match value.kind {
		.string { threshold_visit_str(&value.text) }
		.number {
			match value.number.kind {
				.positive_integer { threshold_visit_u64(value.number.positive) }
				.negative_integer { threshold_visit_i64(value.number.negative) }
				.floating_point { threshold_visit_f64(value.number.floating) }
			}
		}
		else { return error(threshold_expecting()) }
	}
}

pub fn threshold_schema_name() string { return 'AutoCompactThreshold' }

pub fn threshold_json_schema() utilcore.Json {
	return utilcore.Json{
		kind:       .object
		properties: {
			'oneOf': utilcore.Json{
				kind:  .array
				items: [
					utilcore.Json{
						kind:       .object
						properties: {
							'type':    json_string('string')
							'pattern': json_string(r'^\d+(\.\d+)?%$')
						}
					},
					utilcore.Json{
						kind:       .object
						properties: {
							'type': json_string('integer')
						}
					},
				]
			}
		}
	}
}

pub struct LanguageModelProviderSetting implements IClone {
pub:
	value string
}

pub fn provider_from_string(value string) LanguageModelProviderSetting {
	return LanguageModelProviderSetting{value}
}

pub fn provider_from_borrowed(value &string) LanguageModelProviderSetting {
	return provider_from_string(value.clone())
}

pub fn provider_schema_name() string { return 'LanguageModelProviderSetting' }

pub fn provider_json_schema() utilcore.Json {
	// list the builtin providers as a subset so that we still auto complete them in the settings
	mut names := []utilcore.Json{}
	for name in ['amazon-bedrock', 'anthropic', 'copilot_chat', 'deepseek', 'google', 'lmstudio',
		'mistral', 'ollama', 'openai', 'openai-subscribed', 'opencode', 'openrouter',
		'vercel_ai_gateway', 'x_ai', 'x_ai_subscribed', 'zed.dev'] {
		names << json_string(name.clone())
	}
	return utilcore.Json{
		kind:       .object
		properties: {
			'anyOf': utilcore.Json{
				kind:  .array
				items: [
					utilcore.Json{
						kind:       .object
						properties: {
							'type': json_string('string')
							'enum': utilcore.Json{ kind: .array, items: names }
						}
					},
					utilcore.Json{
						kind:       .object
						properties: {
							'type': json_string('string')
						}
					},
				]
			}
		}
	}
}

pub fn agent_profile_tools_schema() utilcore.Json {
	mut properties := map[string]utilcore.Json{}
	for name in ['apply_code_action', 'ask_user', 'copy_path', 'create_directory', 'create_thread',
		'delete_path', 'diagnostics', 'edit_file', 'fetch', 'find_path', 'find_references',
		'get_code_actions', 'go_to_definition', 'grep', 'list_agents_and_models', 'list_directory',
		'move_path', 'read_file', 'rename_symbol', 'search_web', 'skill', 'spawn_agent', 'terminal',
		'write_file'] {
		properties[name] = utilcore.Json{
			kind:       .object
			properties: {
				'type': json_string('boolean')
			}
		}
	}
	return utilcore.Json{
		kind:       .object
		properties: {
			'type':                 json_string('object')
			'properties':           utilcore.Json{ kind: .object, properties: properties }
			'additionalProperties': json_bool(false)
		}
	}
}

pub enum ConfigValueKind {
	value_id
	boolean
}

pub struct AgentConfigOptionValue implements IClone {
pub:
	kind     ConfigValueKind
	value_id string
	boolean  bool
}

pub fn config_value_from_string(value string) AgentConfigOptionValue {
	return AgentConfigOptionValue{ value_id: value }
}

pub fn config_value_from_borrowed(value &string) AgentConfigOptionValue {
	return config_value_from_string(value.clone())
}

pub fn config_value_from_bool(value bool) AgentConfigOptionValue {
	return AgentConfigOptionValue{ kind: .boolean, boolean: value }
}

pub fn (value &'a AgentConfigOptionValue) as_value_id['a]() ?&'a string {
	if value.kind == .value_id { return &value.value_id }
	return none
}

pub fn (value &AgentConfigOptionValue) as_bool() ?bool {
	if value.kind == .boolean { return value.boolean }
	return none
}

pub fn (value &AgentConfigOptionValue) str() string {
	return if value.kind == .boolean { value.boolean.str() } else { value.value_id.clone() }
}

pub fn (value &AgentConfigOptionValue) serialize() utilcore.Json {
	return if value.kind == .boolean {
		json_bool(value.boolean)
	} else {
		json_string(value.value_id.clone())
	}
}

pub fn config_value_deserialize(value &utilcore.Json) !AgentConfigOptionValue {
	return match value.kind {
		.boolean { config_value_from_bool(value.boolean) }
		.string { config_value_from_borrowed(&value.text) }
		else { return error('expected a string or a boolean') }
	}
}

pub fn (mut value AgentConfigOptionValue) merge_from(source &AgentConfigOptionValue) {
	value = source.clone()
}

pub enum ToolPermissionMode {
	/// Auto-approve without prompting.
	allow
	/// Auto-reject with an error.
	deny
	/// Prompt for confirmation (default behavior).
	/// The `edit_file` and `write_file` tools don't prompt for files inside
	/// the project unless an `always_confirm` pattern matches.
	confirm
}

pub fn default_tool_permission_mode() ToolPermissionMode { return .confirm }

pub fn (value ToolPermissionMode) display() string {
	return match value {
		.allow { 'Allow' }
		.deny { 'Deny' }
		.confirm { 'Confirm' }
	}
}
