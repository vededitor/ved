// SPDX-License-Identifier: GPL-3.0-or-later
module agentskills

import encoding.base64
import encoding.utf8
import os

pub fn project_skills_relative_path() string {
	return '.agents/skills'
}

pub fn global_skills_dir() string {
	home := os.home_dir()
	agents := join_path(&home, &agents_dir_name)
	return join_path(&agents, &skills_dir_name)
}

pub fn is_agents_skills_path(path &string) bool {
	components := native_path_components(path, native_windows_paths())
	mut previous := ''
	for part in components.parts {
		current := part.text.to_lower()
		if previous == agents_dir_name && current == skills_dir_name { return true }
		previous = current
	}
	return false
}

pub fn encode_skill_share_link(content &string) string {
	data := base64.url_encode_str(*content)
	return '${skill_share_link_prefix}?data=${data}'
}

fn hex_value(byte u8) int {
	if byte >= 48 && byte <= 57 { return int(byte) - 48 }
	if byte >= 65 && byte <= 70 { return int(byte) - 65 + 10 }
	if byte >= 97 && byte <= 102 { return int(byte) - 97 + 10 }
	return -1
}

// URL form decoding is forgiving, matching url.query_pairs: '+' is a space
// and malformed percent escapes remain literal rather than discarding a pair.
fn form_decode(value &string) string {
	mut bytes := []u8{cap: value.len}
	mut i := 0
	for i < value.len {
		ch := (*value)[i]
		if ch == 43 {
			bytes << u8(32)
		} else if ch == 37 && i + 2 < value.len {
			high := hex_value((*value)[i + 1])
			low := hex_value((*value)[i + 2])
			if high >= 0 && low >= 0 {
				bytes << u8(high * 16 + low)
				i += 3
				continue
			}
			bytes << ch
		} else {
			bytes << ch
		}
		i++
	}
	return bytes.bytestr()
}

fn base64_digit(ch u8) !u8 {
	if ch >= 65 && ch <= 90 { return ch - 65 }
	if ch >= 97 && ch <= 122 { return ch - 97 + 26 }
	if ch >= 48 && ch <= 57 { return ch - 48 + 52 }
	if ch == 45 { return u8(62) }
	if ch == 95 { return u8(63) }
	return error('skill share link `data` is not valid base64')
}

fn decode_unpadded_url_base64(text &string) ![]u8 {
	if text.len % 4 == 1 { return error('skill share link `data` is not valid base64') }
	mut buffer := u32(0)
	mut bits := 0
	mut bytes := []u8{cap: text.len * 3 / 4}
	for ch in text.bytes() {
		digit := base64_digit(ch)!
		buffer = (buffer << 6) | u32(digit)
		bits += 6
		if bits >= 8 {
			bits -= 8
			bytes << u8(buffer >> bits)
			buffer &= (u32(1) << bits) - 1
		}
	}
	// Rust's URL_SAFE_NO_PAD rejects non-zero unused trailing bits.
	if buffer != 0 { return error('skill share link `data` is not valid base64') }
	return bytes
}

pub fn decode_skill_share_link(link &string) !string {
	url := parse_skill_share_url(link) or {
		return error('skill share link is not a valid URL: ${err.msg()}')
	}
	if url.scheme.len == 0 { return error('skill share link is not a valid URL') }
	if url.scheme != 'zed' || url.hostname() != 'skill' { return error('not a skill share link') }
	mut found := false
	mut data := ''
	for pair in url.raw_query.split('&') {
		if pair.len == 0 { continue }
		separator := pair.index('=') or { pair.len }
		key := pair[..separator]
		if form_decode(&key) != 'data' { continue }
		value := if separator < pair.len { pair[separator + 1..] } else { '' }
		data = form_decode(&value)
		found = true
		break
	}
	if !found { return error('skill share link is missing the `data` parameter') }
	bytes := decode_unpadded_url_base64(&data)!
	if bytes.len > max_skill_file_size {
		return error('shared skill exceeds the maximum size of 102400 bytes')
	}
	content := bytes.bytestr()
	if !utf8.validate_str(content) { return error('skill share link `data` is not valid UTF-8') }
	return content
}

pub fn parse_builtin_skill(name &string, content &string, codec &YamlCodec) !Skill {
	parsed := extract_frontmatter(content, codec)!
	validate_name(&parsed.metadata.name)!
	validate_description(&parsed.metadata.description)!
	// Rust formats this synthetic directory before joining the file name.
	directory := '<built-in>/${*name}'
	path := join_path(&directory, &skill_file_name)
	return Skill{
		name:                     parsed.metadata.name.clone()
		description:              parsed.metadata.description.clone()
		source:                   builtin_source()
		directory_path:           directory
		skill_file_path:          path
		disable_model_invocation: parsed.metadata.disable_model_invocation
		embedded_body:            trim_unicode(parsed.body())
	}
}

pub fn builtin_skills(codec &YamlCodec) []Skill {
	content := $embed_file('builtin/create-skill/SKILL.md').to_string()
	name := 'create-skill'
	mut skills := []Skill{}
	if skill := parse_builtin_skill(&name, &content, codec) { skills << skill }
	return skills
}

// The source returns &'static str. Returning an owned copy in V keeps the same
// unbounded validity without exposing an untracked embedded buffer reference.
pub fn builtin_skill_content(path &string) ?string {
	builtin_directory := '<built-in>/create-skill'
	expected := join_path(&builtin_directory, &skill_file_name)
	if path_equal(path, &expected) {
		return $embed_file('builtin/create-skill/SKILL.md').to_string().clone()
	}
	return none
}
