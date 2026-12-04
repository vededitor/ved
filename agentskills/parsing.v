// SPDX-License-Identifier: GPL-3.0-or-later
module agentskills

import encoding.utf8
import os
import sync.arc

// serde_yaml_ng is an external dependency. The first callback must deserialize
// the first YAML document in a stream (including quoted/multiline scalars).
// Keeping the stream boundary here preserves retrying false closing delimiters.
pub struct YamlCodec implements Copy {
pub:
	decode_first_document fn (&string) !SkillMetadata = missing_yaml_decode
	encode_metadata       fn (&SkillMetadata) !string = missing_yaml_encode
}

fn missing_yaml_decode(_ &string) !SkillMetadata {
	return error('agentskills: connect serde_yaml_ng first-document decoder')
}

fn missing_yaml_encode(_ &SkillMetadata) !string {
	return error('agentskills: connect serde_yaml_ng metadata serializer')
}

// Inputs are borrowed. The returned body is copied into a real shared owner.
// Current V does not reject every aggregate reference escape, so no transient
// input reference is stored in this result; body() borrows its retained owner.
pub struct ParsedContent implements IClone {
pub:
	metadata      SkillMetadata
	body_owner    arc.Arc[string]
	load_warnings []SkillLoadWarning
}

pub fn (parsed &'a ParsedContent) body['a]() &'a string {
	return parsed.body_owner.get()
}

fn unicode_whitespace(ch rune) bool {
	return ch in [rune(0x9), 0xa, 0xb, 0xc, 0xd, 0x20, 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f,
		0x205f, 0x3000] || (ch >= 0x2000 && ch <= 0x200a)
}

fn trim_start_offset(text &string) int {
	mut offset := 0
	for offset < text.len {
		ch, width := utf8.decode_rune_at(*text, offset)
		if !unicode_whitespace(ch) { break }
		offset += width
	}
	return offset
}

fn trim_unicode(text &string) string {
	start := trim_start_offset(text)
	mut end := start
	mut offset := start
	for offset < text.len {
		ch, width := utf8.decode_rune_at(*text, offset)
		offset += width
		if !unicode_whitespace(ch) { end = offset }
	}
	return (*text)[start..end]
}

pub fn validate_name(name &string) ! {
	if name.len == 0 { return error('Skill name cannot be empty') }
	if name.len > max_skill_name_len {
		return error('Skill name must be at most 64 characters')
	}
	if (*name)[0] == 45 || (*name)[name.len - 1] == 45 {
		return error('Skill name must not start or end with a hyphen')
	}
	for ch in name.bytes() {
		if !(ch >= 97 && ch <= 122) && !(ch >= 48 && ch <= 57) && ch != 45 {
			return error('Skill name must contain only lowercase letters, numbers, and hyphens')
		}
	}
}

pub fn validate_description(description &string) ! {
	if trim_unicode(description).len == 0 { return error('Skill description cannot be empty') }
	if description.runes().len > max_skill_description_len {
		return error('Skill description must be at most 1024 characters')
	}
}

pub fn validate_description_for_loading(description &string) ![]SkillLoadWarning {
	if trim_unicode(description).len == 0 { return error('Skill description cannot be empty') }
	length := description.runes().len
	if length > max_skill_description_len {
		return [SkillLoadWarning{ actual_len: u64(length), max_len: u64(max_skill_description_len) }]
	}
	return []SkillLoadWarning{}
}

pub fn extract_frontmatter(content &string, codec &YamlCodec) !ParsedContent {
	start := trim_start_offset(content)
	if content.len - start < 3 || (*content)[start..start + 3] != '---' {
		return error('SKILL.md must start with YAML frontmatter (---)')
	}
	mut candidates := []int{}
	for i := start; i < content.len; i++ {
		if (*content)[i] != 10 { continue }
		line_start := i + 1
		if line_start + 3 > content.len { continue }
		if (*content)[line_start..line_start + 3] != '---' { continue }
		after_dashes := line_start + 3
		mut end := after_dashes
		if after_dashes == content.len {
			end = after_dashes
		} else if (*content)[after_dashes] == 10 {
			end++
		} else if after_dashes + 1 < content.len && (*content)[after_dashes] == 13
			&& (*content)[after_dashes + 1] == 10 {
			end += 2
		} else {
			continue
		}
		candidates << end
	}
	if candidates.len == 0 {
		return error('SKILL.md missing closing frontmatter delimiter (---)')
	}
	mut last_error := 'could not parse YAML frontmatter'
	for end in candidates {
		prefix := (*content)[start..end]
		metadata := codec.decode_first_document(&prefix) or {
			last_error = err.msg()
			continue
		}
		return ParsedContent{ metadata: metadata, body_owner: arc.new((*content)[end..]) }
	}
	return error('Invalid YAML frontmatter: ${last_error}')
}

pub fn extract_skill_frontmatter(content &string, codec &YamlCodec) !ParsedContent {
	if content.len > max_skill_file_size {
		return error('SKILL.md file exceeds maximum size of 100KB')
	}
	return extract_frontmatter(content, codec)
}

pub fn parse_skill_file_content(content &string, codec &YamlCodec) !ParsedContent {
	parsed := extract_skill_frontmatter(content, codec)!
	validate_name(&parsed.metadata.name)!
	validate_description(&parsed.metadata.description)!
	return parsed
}

pub fn parse_skill_file_content_for_loading(content &string, codec &YamlCodec) !ParsedContent {
	parsed := extract_skill_frontmatter(content, codec)!
	validate_name(&parsed.metadata.name)!
	warnings := validate_description_for_loading(&parsed.metadata.description)!
	return ParsedContent{
		metadata:      parsed.metadata.clone()
		body_owner:    parsed.body_owner.clone()
		load_warnings: warnings
	}
}

fn parent_path(path &string) ?string {
	if path.len == 0 { return none }
	mut trimmed := path.trim_right('/')
	$if windows {
		trimmed = path.trim_right('/\\')
	}
	if trimmed.len == 0 { return none }
	directory := os.dir(trimmed.clone())
	if directory == '.' && !trimmed.contains('/') {
		$if windows {
			if trimmed.contains('\\') { return directory }
		}
		return ''
	}
	return directory
}

pub fn parse_skill_frontmatter(path &string, content &string, source SkillSource, codec &YamlCodec) !Skill {
	parsed := parse_skill_file_content_for_loading(content, codec)!
	directory := parent_path(path) or { return error('SKILL.md file has no parent directory') }
	return Skill{
		name:                     parsed.metadata.name.clone()
		description:              parsed.metadata.description.clone()
		source:                   source
		directory_path:           directory
		skill_file_path:          path.clone()
		load_warnings:            parsed.load_warnings.clone()
		disable_model_invocation: parsed.metadata.disable_model_invocation
	}
}

pub fn slugify_skill_name(input &string) ?string {
	expanded := input.replace('&', '-and-')
	mut bytes := []u8{cap: expanded.len}
	mut last_was_dash := true
	for ch in expanded.runes() {
		mut mapped := u8(0)
		if ch >= 65 && ch <= 90 {
			mapped = u8(ch + 32)
		} else if (ch >= 97 && ch <= 122) || (ch >= 48 && ch <= 57) {
			mapped = u8(ch)
		} else if ch == 32 || ch == 45 {
			mapped = 45
		} else {
			continue
		}
		if mapped == 45 {
			if last_was_dash { continue }
			last_was_dash = true
		} else {
			last_was_dash = false
		}
		bytes << mapped
	}
	mut end := bytes.len
	if end > 0 && bytes[end - 1] == 45 { end-- }
	if end > max_skill_name_len {
		end = max_skill_name_len
		for end > 0 && bytes[end - 1] == 45 { end-- }
	}
	if end == 0 { return none }
	return bytes[..end].bytestr()
}

pub fn read_skill_body_from_content(path &string, content &string, codec &YamlCodec) !string {
	parsed := parse_skill_file_content_for_loading(content, codec) or {
		return SkillLoadError{ path: path.clone(), message: err.msg() }
	}
	return trim_unicode(parsed.body())
}

pub fn format_skill_file(name &string, description &string, body &string,
	disable_model_invocation bool, codec &YamlCodec) !string {
	metadata := SkillMetadata{
		name:                     name.clone()
		description:              description.clone()
		disable_model_invocation: disable_model_invocation
	}
	frontmatter := codec.encode_metadata(&metadata) or {
		return error('failed to serialize skill frontmatter as YAML: ${err.msg()}')
	}
	trimmed_body := trim_unicode(body)
	if trimmed_body.len == 0 { return '---\n${frontmatter}---\n' }
	return '---\n${frontmatter}---\n\n${trimmed_body}\n'
}
