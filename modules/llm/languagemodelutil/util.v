// Zed crates/language_model_core/src/util.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module languagemodelutil

import strconv
import x.json2

// Parses tool call arguments JSON, treating empty strings as empty objects.
//
// Many LLM providers return empty strings for tool calls with no arguments.
// This helper normalizes that behavior by converting empty strings to {}.
pub fn parse_tool_arguments(arguments &string) !json2.Any {
	if arguments.len == 0 {
		return json2.Any(map[string]json2.Any{})
	}
	return json2.raw_decode(*arguments)
}

// Missing partial_json_fixer sibling: a host supplies JSON completion.
// The input is borrowed; the returned complete JSON string is owned.
pub interface PartialJsonFixer {
	fix_json(partial &string) string
}

// partial_json_fixer::fix_json converts a trailing \ inside a string into \\
// (a literal backslash). When used for incremental parsing (comparing successive
// parses to extract deltas), this produces a spurious backslash character that
// doesn't exist in the final text, corrupting the output.
//
// This function strips any trailing incomplete escape sequence before fixing,
// so each intermediate parse produces a true prefix of the final string value.
pub fn fix_streamed_json(partial_json &string, fixer &PartialJsonFixer) string {
	trimmed := strip_trailing_incomplete_escape(partial_json)
	return fixer.fix_json(&trimmed)
}

fn strip_trailing_incomplete_escape(value &string) string {
	mut trailing := 0
	for i := value.len - 1; i >= 0; i-- {
		if (*value)[i] != u8(92) { break }
		trailing++
	}
	if trailing % 2 == 1 {
		return (*value)[..value.len - 1].clone()
	}
	return value.clone()
}

// Parses a "prompt is too long: N tokens ..." message and extracts the token count.
pub fn parse_prompt_too_long(message &string) ?u64 {
	prefix := 'prompt is too long: '
	if !message.starts_with(prefix) { return none }
	rest := (*message)[prefix.len..]
	end := rest.index(' tokens') or { return none }
	token_count := rest[..end]
	return strconv.parse_uint(token_count, 10, 64) or { none }
}

// Recognizes OpenAI-style context window overflow errors, which arrive either
// with the context_length_exceeded error code or a "Your input exceeds the
// context window of this model" message.
pub fn is_context_window_exceeded_message(message &string) bool {
	return message.contains('context_length_exceeded') || message.contains('exceeds the context window')
}
