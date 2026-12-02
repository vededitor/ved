// SPDX-License-Identifier: GPL-3.0-or-later
module messageeditor

import sync.arc
import encoding.base64

pub fn validate_slash_commands(text &string, commands &[]Command, skills &[]AvailableSkill, agent_id &string, host &Host) ! {
	if parsed := host.parse_command(text) {
		validate_parsed_command(&parsed, commands, skills, agent_id)!
	}
}

// message_editor.rs adapted L814-L839
// Accept a registered command or skill name directly, including server-prefixed MCP names. Otherwise split the last colon into scope and bare skill name. Skill names have no colons, but worktree scope labels may have them. Empty scope denotes a global skill, so /:name is valid when that global skill is registered. Both bare name and scope must match one available skill; this accepts disambiguated popup entries while rejecting unsupported commands.
// end message_editor.rs adapted
pub fn validate_parsed_command(parsed &ParsedCommand, commands &[]Command, skills &[]AvailableSkill, agent_id &string) ! {
	if parsed.range.start != 0 || !parsed.has_command { return }
	name := parsed.name.clone()
	mut direct := false
	for command in commands {
		if command.name == name {
			direct = true
			break
		}
	}
	if !direct {
		for skill in skills {
			if skill.name == name {
				direct = true
				break
			}
		}
	}
	// Accept either a registered bare name or a trusted native skill scope.
	// Split on the LAST colon: a worktree name itself may contain colons.
	// An empty scope is meaningful and represents a global skill.
	mut scope_match := false
	if !direct {
		if colon := name.last_index(':') {
			scope := name[..colon]
			bare := name[colon + 1..]
			if bare.len > 0 {
				for skill in skills {
					if skill.name == bare && skill.source == scope {
						scope_match = true
						break
					}
				}
			}
		}
	}
	if !direct && !scope_match {
		return unsupported_command_error(&name, commands, skills, agent_id)
	}
}

fn unsupported_command_error(name &string, commands &[]Command, skills &[]AvailableSkill, agent_id &string) IError {
	available := format_available_commands(commands, skills)
	return error('/${*name} is not a recognized command in ${*agent_id}. Messages that start with `/` are interpreted as commands.\n\nIf you are trying to send a message and not run a command, try preceding the `/` with a space.\n\nAvailable commands for ${*agent_id}: ${available}')
}

// Error lists use the exact qualified syntax inserted by completion. In
// particular /:name distinguishes a global skill from project-local namesakes.
// message_editor.rs adapted L872-L877
// List trusted skills as /scope:name, including /:name for globals, before ordinary /command names. These are the exact popup forms and distinguish global and project-local skills sharing the same name.
// end message_editor.rs adapted
pub fn format_available_commands(commands &[]Command, skills &[]AvailableSkill) string {
	if commands.len == 0 && skills.len == 0 { return 'none'.to_owned() }
	mut names := []string{}
	for skill in skills { names << '/${skill.source}:${skill.name}' }
	for command in commands { names << '/${command.name}' }
	return names.join(', ')
}

fn rust_whitespace(r rune) bool {
	return r in [`\t`, `\n`, `\x0b`, `\x0c`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (r >= 0x2000 && r <= 0x200a)
}

fn whitespace_prefix(text &string) int {
	mut offset := 0
	for r in text.runes() {
		if !rust_whitespace(r) { break }
		offset += r.str().len
	}
	return offset
}

fn trim_end(text &string) string {
	mut offset := 0
	mut end := 0
	for r in text.runes() {
		offset += r.str().len
		if !rust_whitespace(r) { end = offset }
	}
	return (*text)[..end]
}

// Walk resolved creases in display order, retaining leading/trailing trimming
// only around plain text. An unresolved crease leaves its original text intact.
// message_editor.rs adapted L2168-L2169
// Traverse creases in display order and interleave plain text from the buffer with resolved mention blocks, retaining the same whitespace and cursor advancement rules.
// end message_editor.rs adapted
pub fn build_chunks_from_creases(text &string, creases &[]Crease, supports_embedded_context bool) ContentResult {
	mut index := whitespace_prefix(text)
	mut chunks := []ContentBlock{}
	mut tracked := []NativeHandle{}
	for crease in creases {
		if crease.uri.len == 0 { continue }
		assert crease.range.start >= 0 && crease.range.end <= text.len && crease.range.start <= crease.range.end
		if crease.range.start > index {
			chunks << ContentBlock{ kind: .text, text: (*text)[index..crease.range.start] }
		}
		chunks << mention_to_content_block(&crease.uri[0], &crease.mention, supports_embedded_context, mut tracked)
		index = crease.range.end
	}
	if index < text.len {
		last := trim_end(&(*text)[index..])
		if last.len > 0 { chunks << ContentBlock{ kind: .text, text: last } }
	}
	return ContentResult{ blocks: chunks, tracked_buffers: tracked }
}

pub fn mention_to_content_block(uri &Uri, mentions &[]Mention, supports_embedded_context bool, mut tracked []NativeHandle) ContentBlock {
	if mentions.len > 0 {
		match mentions[0].kind {
			.text {
				for i in 0 .. mentions[0].tracked_buffers.len {
					tracked << mentions[0].tracked_buffers[i].clone()
				}
				if supports_embedded_context {
					return ContentBlock{ kind: .resource, text: mentions[0].content.clone(), uri: uri.uri.clone() }
				}
			}
			.image {
				valid_uri := uri.kind in [.file, .pasted_image]
				$if debug {
					assert valid_uri, 'unexpected mention URI for image'
				}
				return ContentBlock{
					kind:      .image
					data:      mentions[0].image_data.clone()
					mime_type: mentions[0].mime_type.clone()
					has_uri:   valid_uri
					uri:       if valid_uri {
						uri.uri.clone()
					} else {
						''
					}
				}
			}
			.link {}
		}
	}
	return ContentBlock{ kind: .resource_link, name: uri.name.clone(), uri: uri.uri.clone() }
}

// Rust's STANDARD decoder rejects missing/extra padding and nonzero trailing
// bits. Validate before V's decoder, which otherwise tolerates malformed input.
fn base64_value(ch u8) int {
	if ch >= `A` && ch <= `Z` { return int(ch - `A`) }
	if ch >= `a` && ch <= `z` { return int(ch - `a`) + 26 }
	if ch >= `0` && ch <= `9` { return int(ch - `0`) + 52 }
	if ch == `+` { return 62 }
	if ch == `/` { return 63 }
	return -1
}

fn valid_base64(text &string) bool {
	if text.len % 4 != 0 { return false }
	mut padding := 0
	for i in 0 .. text.len {
		ch := (*text)[i]
		if ch == `=` {
			padding++
			if i < text.len - 2 || padding > 2 { return false }
		} else if padding > 0 || base64_value(ch) < 0 {
			return false
		}
	}
	if padding == 2 && base64_value((*text)[text.len - 3]) % 16 != 0 { return false }
	if padding == 1 && base64_value((*text)[text.len - 2]) % 4 != 0 { return false }
	return true
}

pub fn image_preview_task_for_mention(mention &Mention) ?arc.Arc[Image] {
	if mention.kind != .image { return none }
	if !valid_base64(&mention.image_data) {
		eprintln('failed to decode image mention: invalid STANDARD base64 data')
		return none
	}
	bytes := base64.decode(mention.image_data)
	return arc.new(Image{ bytes: bytes, format: mention.mime_type.clone() })
}

// Parse balanced Markdown mention links and report UTF-8 byte offsets.
// Invalid links advance to the same recovery position as the Rust parser.
// message_editor.rs adapted L2282-L2283
// Parse Markdown mention links in the form [@name](uri). Each result owns its URI and reports the original UTF-8 byte range of the entire link.
// end message_editor.rs adapted
pub fn parse_mention_links(text &string, style PathStyle, host &Host) []ParsedMention {
	mut result := []ParsedMention{}
	mut search_start := 0
	for search_start < text.len {
		relative := (*text)[search_start..].index('[@') or { break }
		start := search_start + relative
		// message_editor.rs adapted L2291-L2292
		// Begin at the opening square bracket and balance nested brackets to find the name terminator. On a malformed name resume after the initial [@.
		// end message_editor.rs adapted
		name_relative := find_matching_bracket(&(*text)[start..], `[`, `]`) or {
			search_start = start + 2
			continue
		}
		name_end := start + name_relative
		// message_editor.rs adapted L2299-L2299
		// Require an opening parenthesis immediately after the matching name bracket; otherwise resume after that bracket.
		// end message_editor.rs adapted
		if name_end + 1 >= text.len || (*text)[name_end + 1] != `(` {
			search_start = name_end + 1
			continue
		}
		uri_start := name_end + 2
		// message_editor.rs adapted L2305-L2305
		// Balance parentheses in the URI, including nested parentheses, and resume at the URI start when no terminator exists.
		// end message_editor.rs adapted
		uri_relative := find_matching_bracket(&(*text)[name_end + 1..], `(`, `)`) or {
			search_start = uri_start
			continue
		}
		uri_end := name_end + 1 + uri_relative
		// message_editor.rs adapted L2316-L2316
		// Ask the external MentionUri parser to validate the URI for the project path style; invalid URIs are skipped and scanning resumes after the complete link.
		// end message_editor.rs adapted
		if uri := host.parse_uri(&(*text)[uri_start..uri_end], style) {
			result << ParsedMention{ range: Range{ start: start, end: uri_end + 1 }, uri: uri }
		}
		search_start = uri_end + 1
	}
	return result
}

// The input begins at the opening bracket. Unicode names are traversed by
// UTF-8 bytes because the delimiters themselves are ASCII, as in all call sites.
// message_editor.rs adapted L2327-L2329
// Starting at an opening bracket, count nested delimiters and return the matching closing bracket position relative to the input. The returned index is a UTF-8 byte offset.
// end message_editor.rs adapted
pub fn find_matching_bracket(text &string, open u8, close u8) ?int {
	mut depth := 0
	for index in 0 .. text.len {
		if (*text)[index] == open {
			depth++
		} else if (*text)[index] == close {
			depth--
			if depth == 0 { return index }
		}
	}
	return none
}

fn line_start(text &string, offset int) int {
	mut start := offset
	for start > 0 && (*text)[start - 1] != `\n` { start-- }
	return start
}

fn next_line(text &string, offset int) int {
	mut end := offset
	for end < text.len {
		if (*text)[end] == `\n` { return end + 1 }
		end++
	}
	return text.len
}

pub fn serialize_snapshot_selection(snapshot &Snapshot, expand_empty_to_line bool) ?SerializedSelection {
	mut mentions := []Crease{}
	for crease in snapshot.creases { if crease.uri.len > 0 { mentions << crease.clone() } }
	if mentions.len == 0 { return none }
	mut nonempty := false
	for selection in snapshot.selections {
		if selection.range.start != selection.range.end { nonempty = true }
	}
	if !expand_empty_to_line && !nonempty { return none }
	mut text := ''
	mut ranges := []Range{}
	mut found := false
	mut first := true
	mut previous_line := false
	for selection in snapshot.selections {
		mut start := selection.range.start
		mut end := selection.range.end
		entire_line := (start == end && expand_empty_to_line) || snapshot.line_mode
		if entire_line {
			start = line_start(&snapshot.text, start)
			if start != end && end == line_start(&snapshot.text, end) {
				end = int_min(end, snapshot.text.len)
			} else {
				end = next_line(&snapshot.text, end)
			}
		}
		if first {
			first = false
		} else if !previous_line {
			text += '\n'
		}
		previous_line = entire_line
		mut cursor := start
		for crease in mentions {
			if crease.range.start < end && start < crease.range.end {
				if cursor < crease.range.start { text += snapshot.text[cursor..crease.range.start] }
				text += crease.uri[0].link
				cursor = crease.range.end
				found = true
			}
		}
		if cursor < end { text += snapshot.text[cursor..end] }
		ranges << Range{ start: start, end: end }
	}
	if !found { return none }
	return SerializedSelection{ text: text, ranges: ranges }
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }
