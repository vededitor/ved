module anthropicclient

import strconv
import encoding.utf8

pub fn supports_fast_mode(model_id &string) bool {
	return *model_id in ['claude-fable-5-2', 'claude-mythos-5-2', 'claude-opus-5-5', 'claude-opus-5',
		'claude-opus-4-8']
}

pub fn thinking_opt_out_fallback(model_id &string) ?Thinking {
	return match *model_id {
		'claude-sonnet-5-5' { ?Thinking(Thinking{ kind: .between_tools }) }
		'claude-opus-5', 'claude-sonnet-5', 'claude-haiku-5-5' {
			?Thinking(Thinking{ kind: .disabled })
		}
		else { none }
	}
}

pub fn defaults_to_between_tools_on_opt_out(model_id &string) bool {
	if value := thinking_opt_out_fallback(model_id) { return value.kind == .between_tools }
	return false
}

pub struct ModelVersion implements IClone {
pub:
	family string
	major  u8
	minor  u8
}

pub struct Version {
pub:
	major u8
	minor u8
}

fn adaptive_minimum(family &string) ?Version {
	return match *family {
		'opus' { ?Version(Version{ major: 4, minor: 7 }) }
		'sonnet', 'fable', 'mythos' { ?Version(Version{ major: 5 }) }
		'haiku' { ?Version(Version{ major: 5, minor: 5 }) }
		else { none }
	}
}

fn binding_minimum(family &string) ?Version {
	return match *family {
		'opus', 'sonnet', 'haiku' { ?Version(Version{ major: 5, minor: 5 }) }
		'fable', 'mythos' { ?Version(Version{ major: 5, minor: 1 }) }
		else { none }
	}
}

fn system_minimum(family &string) ?Version {
	return match *family {
		'opus' { ?Version(Version{ major: 4, minor: 8 }) }
		'sonnet', 'haiku' { ?Version(Version{ major: 5, minor: 5 }) }
		'fable', 'mythos' { ?Version(Version{ major: 5 }) }
		else { none }
	}
}

fn effort_minimum(family &string) ?Version {
	return match *family {
		'opus' { ?Version(Version{ major: 5 }) }
		'sonnet', 'haiku' { ?Version(Version{ major: 5, minor: 5 }) }
		'fable', 'mythos' { ?Version(Version{ major: 5, minor: 1 }) }
		else { none }
	}
}

pub fn requires_adaptive_thinking(model_id &string) bool {
	return model_version_at_least(model_id, adaptive_minimum)
}

pub fn rejects_custom_temperature(model_id &string) bool {
	return *model_id == 'claude-mythos-preview' || model_version_at_least(model_id, adaptive_minimum)
}

pub fn binds_thinking_blocks_to_prefix(model_id &string) bool {
	return model_version_at_least(model_id, binding_minimum)
}

pub fn supports_forced_tool_use(model_id &string) bool {
	return *model_id !in ['claude-fable-5-2', 'claude-mythos-5-2', 'claude-opus-5-5', 'claude-fable-5-1',
		'claude-mythos-5-1', 'claude-sonnet-5-5']
}

pub fn supports_mid_conversation_system_messages(model_id &string) bool {
	return *model_id == 'claude-mythos-preview' || model_version_at_least(model_id, system_minimum)
}

pub fn model_version_at_least(model_id &string, minimum fn (&string) ?Version) bool {
	version := parse_claude_model_version(model_id) or { return false }
	cutoff := minimum(&version.family) or { return false }
	return version.major > cutoff.major || (version.major == cutoff.major && version.minor >= cutoff.minor)
}

pub fn parse_claude_model_version(model_id &string) ?ModelVersion {
	if !model_id.starts_with('claude-') { return none }
	rest := &model_id[7..]
	separator := rest.index('-') or { return none }
	family := rest[..separator].clone()
	version := &rest[separator + 1..]
	point := version.index('-') or { version.len }
	major := rust_unsigned(&version[..point]) or { return none }
	minor_text := if point < version.len { version[point + 1..].clone() } else { '0'.to_owned() }
	minor := rust_unsigned(&minor_text) or { return none }
	if major > 255 || minor > 255 { return none }
	return ModelVersion{ family: family, major: u8(major), minor: u8(minor) }
}

pub fn supports_per_message_effort(model_id &string) bool {
	return model_version_at_least(model_id, effort_minimum)
}

fn capability_enabled(value ?SupportedCapability) bool {
	if item := value { return item.supported }
	return false
}

pub fn model_from_listed(entry ListModelEntry) Model {
	input := &entry
	mut thinking_types := ?ThinkingTypes(none)
	mut thinking_supported := false
	mut images := false
	mut compaction := false
	mut efforts := []Effort{}
	if capabilities := input.capabilities {
		if thinking := capabilities.thinking {
			thinking_supported = thinking.supported
			thinking_types = owned_option(thinking.types)
		}
		images = capability_enabled(capabilities.image_input)
		if effort := capabilities.effort {
			if capability_enabled(effort.low) { efforts << .low }
			if capability_enabled(effort.medium) { efforts << .medium }
			if capability_enabled(effort.high) { efforts << .high }
			if capability_enabled(effort.xhigh) { efforts << .xhigh }
			if capability_enabled(effort.max) { efforts << .max }
		}
		if management := capabilities.context_management {
			compaction = management.supported && capability_enabled(management.compact_20260112)
		}
	}
	mut adaptive := false
	mut manual := true
	if types := thinking_types {
		adaptive = types.adaptive.supported
		manual = types.enabled.supported
	}
	mode := if adaptive {
		AnthropicModelMode{ kind: .adaptive_thinking }
	} else if thinking_supported && manual {
		AnthropicModelMode{ kind: .thinking, budget_tokens: u32(4096) }
	} else {
		AnthropicModelMode{}
	}
	fast := supports_fast_mode(&input.id)
	mut headers := []string{}
	if fast { headers << fast_mode_beta_header.to_owned() }
	if compaction { headers << compaction_beta_header.to_owned() }
	if binds_thinking_blocks_to_prefix(&input.id) {
		headers << thinking_binding_controls_beta_header.to_owned()
	}
	if supports_per_message_effort(&input.id) {
		headers << per_message_effort_beta_header.to_owned()
	}
	return Model{ id: input.id.clone(), display_name: input.display_name.clone(), max_input_tokens: input.max_input_tokens, max_output_tokens: input.max_tokens, default_temperature: 1.0, mode: mode, thinking_types: thinking_types, supports_thinking: thinking_supported, supports_adaptive_thinking: adaptive, supports_images: images, supports_speed: fast, supports_compaction: compaction, supported_effort_levels: efforts, extra_beta_headers: headers }
}

pub fn (model &Model) beta_headers() ?string {
	mut values := []string{}
	for header in model.extra_beta_headers {
		trimmed := trim_unicode(&header)
		if trimmed.len > 0 { values << trimmed }
	}
	if values.len == 0 { return none }
	return values.join(',')
}

pub fn (model &'a Model) request_id['a](has_tools bool) &'a string {
	if has_tools && model.tool_override.len > 0 { return &model.tool_override[0] }
	return &model.id
}

pub fn (entry ApiListModelEntry) into_listed() ?ListModelEntry {
	input := &entry
	mut missing := ''
	if input.max_input_tokens == none && input.max_tokens == none {
		missing = '`max_input_tokens` and `max_tokens`'
	} else if input.max_input_tokens == none {
		missing = '`max_input_tokens`'
	} else if input.max_tokens == none {
		missing = '`max_tokens`'
	}
	if missing.len > 0 {
		eprintln('Filtering out Anthropic model `${input.id}` because the API returned null for ${missing}')
		return none
	}
	return ListModelEntry{ id: input.id.clone(), display_name: input.display_name.clone(), max_input_tokens: input.max_input_tokens or { return none }, max_tokens: input.max_tokens or { return none }, capabilities: owned_option(input.capabilities) }
}

fn rust_unsigned(value &string) !u64 {
	start := if value.starts_with('+') { 1 } else { 0 }
	if start == value.len { return error('invalid unsigned integer') }
	for byte in value[start..].bytes() {
		if byte < `0` || byte > `9` { return error('invalid unsigned integer') }
	}
	return strconv.parse_uint(value[start..].clone(), 10, 64)!
}

fn trim_unicode(value &string) string {
	mut start := 0
	mut end := value.len
	for ch in value.runes() {
		if !utf8.is_space(ch) { break }
		start += ch.str().len
	}
	for ch in value.runes().reverse() {
		if !utf8.is_space(ch) { break }
		end -= ch.str().len
	}
	if end < start { end = start }
	return value[start..end].clone()
}
