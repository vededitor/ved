// SPDX-License-Identifier: GPL-3.0-or-later
module splitcommit

import math
import strconv

fn is_rust_whitespace(c rune) bool {
	return (c >= 9 && c <= 13) || (c >= 0x2000 && c <= 0x200a)
		|| c in [rune(32), 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000]
}

fn rune_width(c rune) int {
	return if c < 0x80 {
		1
	} else if c < 0x800 {
		2
	} else if c < 0x10000 {
		3
	} else {
		4
	}
}

fn trim_unicode(text &string) string {
	runes := text.runes()
	mut first := 0
	mut start := 0
	for first < runes.len && is_rust_whitespace(runes[first]) {
		start += rune_width(runes[first])
		first++
	}
	mut last := runes.len
	mut end := text.len
	for last > first && is_rust_whitespace(runes[last - 1]) {
		last--
		end -= rune_width(runes[last])
	}
	return text[start..end]
}

pub fn floor_char_boundary(text &string, index u64) u64 {
	if index >= u64(text.len) { return u64(text.len) }
	mut boundary := int(index)
	for boundary > 0 && ((*text)[boundary] & 0xc0) == 0x80 { boundary-- }
	return u64(boundary)
}

fn parse_index(text &string) !u64 {
	mut index := 0
	if text.len > 0 && (*text)[0] == `+` { index++ }
	if index == text.len { return error('invalid index') }
	mut value := u64(0)
	for index < text.len {
		byte := (*text)[index]
		if byte < `0` || byte > `9` { return error('invalid index') }
		digit := u64(byte - `0`)
		if value > (~u64(0) - digit) / 10 { return error('invalid index') }
		value = value * 10 + digit
		index++
	}
	return value
}

fn parse_fraction(text &string) !f64 {
	mut index := 0
	if text.len > 0 && (*text)[0] in [`+`, `-`] { index++ }
	mut digits := 0
	for index < text.len && (*text)[index] >= `0` && (*text)[index] <= `9` {
		digits++
		index++
	}
	if index < text.len && (*text)[index] == `.` {
		index++
		for index < text.len && (*text)[index] >= `0` && (*text)[index] <= `9` {
			digits++
			index++
		}
	}
	if digits == 0 { return error('invalid fraction') }
	if index < text.len && (*text)[index] in [`e`, `E`] {
		index++
		if index < text.len && (*text)[index] in [`+`, `-`] { index++ }
		start := index
		for index < text.len && (*text)[index] >= `0` && (*text)[index] <= `9` { index++ }
		if start == index { return error('invalid fraction') }
	}
	if index != text.len { return error('invalid fraction') }
	return strconv.atof64(text.clone(), allow_overflow: true)
}

pub fn parse_split_point_value(value &string) !SplitPointValue {
	if value.contains('.') {
		fraction := parse_fraction(value) or { return error("invalid split point fraction '${*value}'") }
		return SplitPointValue{ tag: .fraction, fraction: fraction }
	}
	index := parse_index(value) or { return error("invalid split point index '${*value}'") }
	return SplitPointValue{ tag: .index, index: index }
}

pub fn parse_split_point(value &string) !SplitPoint {
	if colon := value.index(':') {
		kind_text := &value[..colon]
		kind := parse_split_point_kind(kind_text)!
		if colon + 1 == value.len { return error("missing split point after kind '${kind}:'") }
		rest := &value[colon + 1..]
		parsed := parse_split_point_value(rest)!
		return SplitPoint{ tag: .kind_with_split, kind: kind, value: parsed }
	}
	if kind := parse_split_point_kind(value) { return SplitPoint{ tag: .kind, kind: kind } }
	parsed := parse_split_point_value(value)!
	return if parsed.tag == .fraction {
		SplitPoint{ tag: .fraction, fraction: parsed.fraction }
	} else {
		SplitPoint{ tag: .index, index: parsed.index }
	}
}

pub fn resolve_split_point_value(value SplitPointValue, num_edits u64) u64 {
	if value.tag == .index { return min_u64(value.index, num_edits) }
	product := value.fraction * f64(num_edits)
	// Rust's float-to-usize cast saturates negative/NaN at zero and overflow at MAX.
	if math.is_nan(product) || product <= 0 { return 0 }
	if product >= f64(num_edits) { return num_edits }
	return min_u64(u64(math.floor(product)), num_edits)
}

pub fn is_service_file(input &string) bool {
	mut path := trim_unicode(input)
	if path.starts_with('a/') || path.starts_with('b/') { path = path[2..] }
	// trim_start_matches("./") removes repeated full prefixes, not individual bytes.
	for path.starts_with('./') { path = path[2..] }
	if path.len == 0 || path == '/dev/null' { return true }
	pieces := path.split('/')
	name := &pieces[pieces.len - 1]
	if *name in ['package.json', 'package-lock.json', 'pnpm-lock.yaml', 'Cargo.lock', 'yarn.lock',
		'bun.lock', 'bun.lockb', 'go.sum', 'composer.lock', 'Gemfile.lock', 'Pipfile.lock',
		'poetry.lock', 'uv.lock', '.gitlab-ci.yml', '.travis.yml', 'azure-pipelines.yml', 'Jenkinsfile'] {
		return true
	}
	if name.ends_with('.min.js') || name.ends_with('.bundle.js') || name.contains('.generated.')
		|| name.ends_with('.pb.go') {
		return true
	}
	if path == '.github/workflows' || path.starts_with('.github/workflows/')
		|| path == '.circleci' || path.starts_with('.circleci/') {
		return true
	}
	for piece in pieces {
		if piece in ['dist', 'build', 'coverage', 'node_modules', 'vendor'] { return true }
	}
	return false
}

pub fn line_indicates_submodule_gitlink(input &string) bool {
	line := trim_unicode(input)
	if line in ['new file mode 160000', 'deleted file mode 160000', 'old mode 160000', 'new mode 160000'] {
		return true
	}
	if line.starts_with('index ') {
		// Rust split_whitespace uses Unicode White_Space, including non-ASCII separators.
		rest := &line[6..]
		characters := rest.runes()
		mut start := 0
		mut offset := 0
		for c in characters {
			offset += rune_width(c)
			if is_rust_whitespace(c) { start = offset }
		}
		if rest[start..] == '160000' { return true }
	}
	return line.len > 0 && line[0] in [`+`, `-`] && line[1..].starts_with('Subproject commit ')
}

pub fn has_submodule_gitlink_hunk(commit &string) bool {
	for line in rust_lines(commit) { if line_indicates_submodule_gitlink(&line) { return true } }
	return false
}

pub fn position_weight(text &string, offset u64) u32 {
	if offset == 0 || offset > u64(text.len) || floor_char_boundary(text, offset) != offset {
		return 1
	}
	left := text[..int(offset)].runes()
	if left.len == 0 { return 1 }
	previous := left[left.len - 1]
	right := text[int(offset)..].runes()
	if previous in [rune(`,`), `;`, `:`, `(`, `[`, `{`] { return 10 }
	if previous in [rune(`)`), `]`, `}`] { return 8 }
	if previous in [rune(`.`), `+`, `-`, `*`, `/`, `=`, `<`, `>`, `&`, `|`, `!`] { return 5 }
	previous_word := rust_is_alphanumeric(previous) || previous == `_`
	next_word := right.len > 0 && (rust_is_alphanumeric(right[0]) || right[0] == `_`)
	if previous_word && !next_word { return 8 }
	if is_rust_whitespace(previous) { return 6 }
	if previous_word && next_word { return 1 }
	return 3
}

pub fn push_typed_text_candidates(mut candidates []CandidateSplit, edit_start u64,
	final_line &string, final_line_start u64, typed_text &string) {
	mut offset := u64(0)
	for character in typed_text.runes() {
		offset += u64(rune_width(character))
		final_offset := final_line_start + offset
		prefix := final_line[..int(final_offset)]
		if trim_unicode(&prefix).len == 0 { continue }
		candidates << CandidateSplit{ edit_byte_offset: edit_start + offset, weight: position_weight(final_line, final_offset) }
	}
}

pub fn push_deleted_text_candidates(mut candidates []CandidateSplit, edit_start u64, deleted_text &string) {
	mut offset := edit_start
	for character in deleted_text.runes() {
		offset += u64(rune_width(character))
		candidates << CandidateSplit{ edit_byte_offset: offset, weight: 2 }
	}
}

pub fn weighted_select_candidate(candidates &[]CandidateSplit, seed u64) ?CandidateSplit {
	if candidates.len == 0 { return none }
	mut total := u64(0)
	for candidate in candidates { total += u64(candidate.weight) }
	if total == 0 { return candidates[int(seed % u64(candidates.len))] }
	target := seed % total
	mut cumulative := u64(0)
	for candidate in candidates {
		cumulative += u64(candidate.weight)
		if target < cumulative {
			return CandidateSplit{ edit_byte_offset: candidate.edit_byte_offset, weight: candidate.weight }
		}
	}
	return candidates[candidates.len - 1]
}
