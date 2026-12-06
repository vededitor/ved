module acppatch

import encoding.utf8

pub struct PatchFile implements IClone {
pub:
	old_path ?string
	new_path ?string
	hunks []PatchHunk
}
pub struct PatchHunk implements IClone {
pub:
	old_start u32
	old_count u32
	new_start u32
	new_count u32
	old_text string
	new_text string
}
pub struct PatchError {
	message string
pub:
	reason string
}
pub fn (err PatchError) msg() string { return err.message }
pub fn (_ PatchError) code() int { return 0 }

pub fn parse_patch(text &string) ![]PatchFile {
	if !text.starts_with('diff --git ') && !text.starts_with('--- ') && !text.starts_with('@@ ') {
		return error('expected a Git or unified patch without a commit envelope')
	}
	mut boundaries := [0]
	mut search := 0
	for {
		offset := text.index_after('\ndiff --git ',search) or { break }
		boundaries << offset + 1
		search = offset + 1
	}
	boundaries << text.len
	mut files := []PatchFile{}
	for index in 0 .. boundaries.len - 1 {
		section := (*text)[boundaries[index]..boundaries[index + 1]]
		check_coordinate_bounds(&section)!
		normalized := normalize_quoted_paths(&section)!
		patch := parse_normalized(&normalized) or { return PatchError{message:'invalid Git patch',reason:err.msg()} }
		if patch.hunks.len == 0 {
			// File operations, including binary and rename-only changes, come from ACP's
			// structured changes. They do not need to be inferred from Git's preamble.
			continue
		}
		mut old_path := ?string(none)
		mut new_path := ?string(none)
		if patch.original != none || patch.modified != none {
			old_path = patch_path(patch.original,'a/')!.value
			new_path = patch_path(patch.modified,'b/')!.value
			if old_path == none && new_path == none { return error('both patch paths are /dev/null') }
		}
		mut hunks := []PatchHunk{cap:patch.hunks.len}
		for hunk_index in 0 .. patch.hunks.len {
			mut old_text := []u8{}
			mut new_text := []u8{}
			for line_index in 0 .. patch.hunks[hunk_index].lines.len {
				line := &patch.hunks[hunk_index].lines[line_index]
				match line.kind {
					.context { old_text << line.text.bytes(); new_text << line.text.bytes() }
					.delete { old_text << line.text.bytes() }
					.insert { new_text << line.text.bytes() }
				}
			}
			hunks << PatchHunk{old_start:patch.hunks[hunk_index].old_range.start,old_count:patch.hunks[hunk_index].old_range.count,new_start:patch.hunks[hunk_index].new_range.start,new_count:patch.hunks[hunk_index].new_range.count,old_text:old_text.bytestr(),new_text:new_text.bytestr()}
		}
		files << PatchFile{old_path:old_path,new_path:new_path,hunks:hunks}
	}
	return files
}

// Cow retains a borrowed source until normalization actually changes headers.
// The owned alternative is one complete replacement; it never aliases source.
struct NormalizedSection['a] {
	source &'a string
	owned []string
}
fn parse_normalized['a](section &NormalizedSection['a]) !ParsedPatch {
	if section.owned.len == 0 { return parse_diffy(section.source) }
	return parse_diffy(&section.owned[0])
}
fn normalize_quoted_paths['a](section &'a string) !NormalizedSection['a] {
	if section.starts_with('@@ ') { return NormalizedSection['a]{source:section} }
	header_end := if offset := section.index('\n@@ ') { offset + 1 } else { section.len }
	headers := (*section)[..header_end]
	hunks := (*section)[header_end..]
	if !headers.contains('--- "') && !headers.contains('+++ "') { return NormalizedSection['a]{source:section} }
	// diffy understands escaped quotes, backslashes and whitespace, but not Git's
	// octal byte escapes or \a, \b, \f and \v. Normalize only filename headers.
	mut normalized := []u8{cap:section.len}
	for line in inclusive_lines(&headers) {
		space := line.index(' ') or { normalized << line.bytes(); continue }
		prefix := line[..space]
		filename_and_suffix := line[space + 1..]
		if prefix !in ['---','+++'] || !filename_and_suffix.starts_with('"') { normalized << line.bytes(); continue }
		mut filename_end := filename_and_suffix.len
		for i, byte in filename_and_suffix { if byte in [`\t`,`\n`] { filename_end = i; break } }
		quoted := filename_and_suffix[..filename_end]
		suffix := filename_and_suffix[filename_end..]
		if quoted.len < 2 || !quoted.ends_with('"') { return error('unterminated quoted patch filename') }
		filename := quoted[1..quoted.len - 1]
		normalized << prefix.bytes()
		normalized << ' "'.bytes()
		mut offset := 0
		for offset < filename.len {
			byte := filename[offset]
			offset++
			if byte != `\\` { normalized << byte; continue }
			if offset == filename.len { return error('unterminated patch filename escape') }
			escape := filename[offset]
			offset++
			mut decoded := u8(0)
			if escape >= `0` && escape <= `7` {
				mut value := u32(escape - `0`)
				for _ in 0 .. 2 {
					if offset == filename.len || filename[offset] < `0` || filename[offset] > `7` { return error('invalid octal patch filename escape') }
					value = value * 8 + u32(filename[offset] - `0`)
					offset++
					if value > 255 { return error('octal patch filename escape exceeds one byte') }
				}
				decoded = u8(value)
			} else {
				decoded = match escape {
					`a` { u8(7) } `b` { u8(8) } `f` { u8(12) } `v` { u8(11) }
					`n` { u8(`\n`) } `r` { u8(`\r`) } `t` { u8(`\t`) }
					`\\` { u8(`\\`) } `"` { u8(`"`) }
					else { return error('invalid patch filename escape') }
				}
			}
			match decoded {
				0 { normalized << '\\0'.bytes() }
				`\n` { normalized << '\\n'.bytes() }
				`\r` { normalized << '\\r'.bytes() }
				`\t` { normalized << '\\t'.bytes() }
				`\\` { normalized << '\\\\'.bytes() }
				`"` { normalized << '\\"'.bytes() }
				else { normalized << decoded }
			}
		}
		normalized << u8(`"`)
		normalized << suffix.bytes()
	}
	normalized << hunks.bytes()
	value := normalized.bytestr()
	if !utf8.validate_str(value) { return error('patch filename is not UTF-8') }
	return NormalizedSection['a]{source:section,owned:[value]}
}
struct OptionalPath { value ?string }
fn patch_path(path ?string, prefix string) !OptionalPath {
	value := path or { return error('missing patch filename') }
	if value == '/dev/null' { return OptionalPath{} }
	stripped := if value.starts_with(prefix) { value[prefix.len..] } else { value.clone() }
	if stripped.len == 0 { return error('empty patch path or parent traversal') }
	for component in stripped.replace('\\','/').split('/') {
		if component == '..' { return error('empty patch path or parent traversal') }
	}
	if stripped.contains('\x00') { return error('patch path contains NUL') }
	return OptionalPath{value:stripped.clone()}
}
fn check_coordinate_bounds(section &string) ! {
	// diffy adds usize coordinates while checking hunk ordering. Bound them before
	// parsing so an untrusted header cannot overflow there, even in a debug build.
	for line in section.split_into_lines() {
		if !line.starts_with('@@ ') { continue }
		fields := unicode_fields(&line)
		for index in 1 .. int_min(fields.len,3) {
			field := fields[index]
			mut offset := 0
			for offset < field.len && field[offset] in [`-`,`+`] { offset++ }
			range := field[offset..]
			comma := range.index(',') or { range.len }
			start_text := range[..comma]
			count_text := if comma == range.len { '1' } else { range[comma + 1..] }
			start := decimal_u32(&start_text) or { return error('invalid hunk start') }
			count := decimal_u32(&count_text) or { return error('invalid hunk length') }
			if start == 0 && count != 0 { return error('nonempty hunk starts at line zero') }
			if u64(start) + u64(count) > 4294967295 { return error('hunk coordinate overflow') }
		}
	}
}
fn int_min(a int,b int) int { return if a < b {a}else{b} }
fn decimal_u32(text &string) !u32 {
	mut offset := if text.starts_with('+') { 1 } else { 0 }
	if offset == text.len { return error('invalid integer') }
	mut value := u64(0)
	for offset < text.len {
		byte := (*text)[offset]
		if byte < `0` || byte > `9` { return error('invalid integer') }
		value = value * 10 + u64(byte - `0`)
		if value > 4294967295 { return error('integer out of range') }
		offset++
	}
	return u32(value)
}
fn unicode_whitespace(value rune) bool {
	return value in [rune(9),10,11,12,13,32,0x85,0xa0,0x1680,0x2028,0x2029,0x202f,0x205f,0x3000] || (value >= 0x2000 && value <= 0x200a)
}
fn unicode_fields(text &string) []string {
	mut normalized := []rune{}
	for character in text.runes() { normalized << if unicode_whitespace(character) { rune(32) } else { character } }
	return normalized.string().fields()
}
fn inclusive_lines(text &string) []string {
	mut result := []string{}
	mut start := 0
	for index, byte in *text {
		if byte == `\n` { result << (*text)[start..index + 1].clone(); start = index + 1 }
	}
	if start < text.len { result << (*text)[start..].clone() }
	return result
}
