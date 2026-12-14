// Zed crates/agent_ui/src/external_source_prompt.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module externalsourceprompt

import strings

pub struct ExternalSourcePrompt implements IClone {
	value string
}
pub fn new(prompt &string) ?ExternalSourcePrompt {
	value := sanitize(prompt) or { return none }
	return ExternalSourcePrompt{value: value}
}
pub fn (prompt &'a ExternalSourcePrompt) as_str['a]() &'a string { return &prompt.value }
pub fn (prompt ExternalSourcePrompt) into_string() string { return prompt.value }

pub fn sanitize(prompt &string) ?string {
	mut output := strings.new_builder(prompt.len)
	mut consecutive_newline_count := 0
	characters := prompt.runes()
	mut i := 0
	for i < characters.len {
		mut character := characters[i]
		i++
		if character == `\r` {
			if i < characters.len && characters[i] == `\n` { i++ }
			character = `\n`
		}
		if is_bidi_control_character(character) || is_disallowed_control_character(character) { continue }
		if character == `\n` {
			consecutive_newline_count++
			if consecutive_newline_count > 2 { continue }
		} else {
			consecutive_newline_count = 0
		}
		output.write_string(character.str())
	}
	if output.len == 0 { return none }
	return output.str()
}
fn is_disallowed_control_character(character rune) bool {
	return (character <= rune(0x1f) || (character >= rune(0x7f) && character <= rune(0x9f))) && character != `\n` && character != `\t`
}
fn is_bidi_control_character(character rune) bool {
	// ALM
	if character == rune(0x061c) { return true }
	// LRM
	if character == rune(0x200e) { return true }
	// RLM
	if character == rune(0x200f) { return true }
	// LRE, RLE, PDF, LRO, RLO
	if character >= rune(0x202a) && character <= rune(0x202e) { return true }
	// LRI, RLI, FSI, PDI
	return character >= rune(0x2066) && character <= rune(0x2069)
}
