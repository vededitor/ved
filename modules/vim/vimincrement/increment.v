module vimincrement

import strconv

// Translation of crates/vim/src/normal/increment.rs, pinned in the source map.
// Editor/GPUI operations remain explicit typed adapter methods in Host.
pub enum Mode { normal visual visual_line visual_block }
pub struct Point { pub: row int column int }
pub struct Selection { pub: start Point end Point }
pub fn (s Selection) is_empty() bool { return s.start == s.end }
pub struct Range { pub: start Point end Point }
pub struct Target { pub: range Range text string radix int }
pub struct Edit { pub: range Range text string }
pub struct Anchor { pub: id u64 }
struct SavedAnchor { visual bool anchor Anchor }
pub struct Snapshot { pub: text string }
pub fn (s &Snapshot) offset(point Point) int {
	mut row := 0
	mut offset := 0
	for offset < s.text.len && row < point.row {
		if s.text[offset] == `\n` { row++ }
		offset++
	}
	return int_min(offset + point.column, s.text.len)
}
pub fn (s &Snapshot) point(offset int) Point {
	mut row := 0
	mut column := 0
	for i in 0 .. int_min(offset, s.text.len) {
		if s.text[i] == `\n` { row++; column = 0 } else { column++ }
	}
	return Point{row, column}
}
pub fn (s &Snapshot) line_len(row int) int {
	begin := s.offset(Point{row, 0})
	mut end := begin
	for end < s.text.len && s.text[end] != `\n` { end++ }
	return end - begin
}
pub fn (s &Snapshot) clip_left(point Point) Point {
	mut offset := s.offset(point)
	for offset > 0 && offset < s.text.len && s.text[offset] & 0xc0 == 0x80 { offset-- }
	return s.point(offset)
}
fn int_min(a int, b int) int { return if a < b { a } else { b } }
fn int_max(a int, b int) int { return if a > b { a } else { b } }

pub interface Host {
mut:
	store_visual_marks()
	snapshot() Snapshot
	adjusted_selections() []Selection
	anchor_before(point Point) Anchor
	anchor_after(point Point) Anchor
	begin_transaction()
	edit(edits []Edit)
	resolve_anchor(anchor Anchor) Point
	select_ranges(ranges []Range)
	end_transaction()
	switch_normal_mode(leave_visual bool)
	record_current_action()
	take_count() ?u64
	take_forced_motion()
}
pub type ActionHandler = fn (mut Vim, bool, mut Host)

pub interface ActionRegistry {
mut:
	register_action(name string, handler ActionHandler)
}
pub struct Vim { pub mut: mode Mode }

pub fn register(mut registry ActionRegistry) {
	registry.register_action('vim::Increment', increment_action)
	registry.register_action('vim::Decrement', decrement_action)
}
// Increment the number under the cursor or toggle boolean values.
fn increment_action(mut vim Vim, stepped bool, mut host Host) {
	host.record_current_action()
	count := host.take_count() or { u64(1) }
	host.take_forced_motion()
	step := if stepped { int(count) } else { 0 }
	vim.increment(i64(count), step, mut host)
}
// Decrement the number under the cursor or toggle boolean values.
fn decrement_action(mut vim Vim, stepped bool, mut host Host) {
	host.record_current_action()
	count := host.take_count() or { u64(1) }
	host.take_forced_motion()
	step := if stepped { -int(count) } else { 0 }
	vim.increment(-i64(count), step, mut host)
}
pub fn (mut vim Vim) increment(initial_delta i64, step int, mut host Host) {
	mut delta := initial_delta
	host.store_visual_marks()
	mut edits := []Edit{}
	mut anchors := []SavedAnchor{}
	snapshot := host.snapshot()
	selections := host.adjusted_selections()
	for selection in selections {
		if !selection.is_empty() && (vim.mode != .visual_block || anchors.len == 0) {
			anchors << SavedAnchor{true, host.anchor_before(selection.start)}
		}
		for row in selection.start.row .. selection.end.row + 1 {
			start := if row == selection.start.row { selection.start } else { Point{row, 0} }
			end := if row == selection.end.row { selection.end } else { Point{row, snapshot.line_len(row)} }
			if target := find_target(&snapshot, start, end, !selection.is_empty()) {
				replacement := match target.radix {
					10 { increment_decimal_string(&target.text, delta) }
					16 { increment_hex_string(&target.text, delta) }
					2 { increment_binary_string(&target.text, delta) }
					0 { increment_toggle_string(&target.text) }
					else { panic('invalid increment radix') }
				}
				delta += i64(step)
				edits << Edit{target.range, replacement}
				if selection.is_empty() { anchors << SavedAnchor{false, host.anchor_after(target.range.end)} }
			} else if selection.is_empty() {
				anchors << SavedAnchor{true, host.anchor_after(start)}
			}
		}
	}
	host.begin_transaction()
	host.edit(edits)
	updated := host.snapshot()
	mut ranges := []Range{}
	for saved in anchors {
		mut point := host.resolve_anchor(saved.anchor)
		if !saved.visual && point.column > 0 {
			point = updated.clip_left(Point{point.row, point.column - 1})
		}
		ranges << Range{point, point}
	}
	host.select_ranges(ranges)
	host.end_transaction()
	vim.mode = .normal
	host.switch_normal_mode(true)
}

pub fn increment_decimal_string(num &string, delta i64) string {
	negative := num.starts_with('-')
	change := if negative { -delta } else { delta }
	digits := if negative { num[1..] } else { num.clone() }
	leading_zero := digits.starts_with('0')
	mut result := ~u64(0)
	mut new_negative := negative
	if value := strconv.parse_uint(digits, 10, 64) {
		wrapped := value + u64(change)
		if change < 0 && wrapped > value { result = (~u64(0) - wrapped) + 1; new_negative = !negative }
		else if change > 0 && wrapped < value { result = ~u64(0) - wrapped; new_negative = !negative }
		else { result = wrapped }
	}
	formatted := result.str()
	padding := if leading_zero { int_max(digits.len - formatted.len, 0) } else { 0 }
	sign := if new_negative && result != 0 { '-' } else { '' }
	return sign + '0'.repeat(padding) + formatted
}
pub fn increment_hex_string(num &string, delta i64) string {
	mut result := ~u64(0)
	if value := strconv.parse_uint(*num, 16, 64) { result = value + u64(delta) }
	mut output := result.hex()
	if !should_use_lowercase(num) { output = output.to_upper() }
	return '0'.repeat(int_max(num.len - output.len, 0)) + output
}
pub fn should_use_lowercase(num &string) bool {
	mut upper := false
	for ch in num.bytes() {
		if ch >= `a` && ch <= `z` { return true }
		if ch >= `A` && ch <= `Z` { upper = true }
	}
	return !upper
}
pub fn increment_binary_string(num &string, delta i64) string {
	mut result := ~u64(0)
	if value := strconv.parse_uint(*num, 2, 64) { result = value + u64(delta) }
	output := strconv.format_uint(result, 2)
	return '0'.repeat(int_max(num.len - output.len, 0)) + output
}
fn digit(ch rune, radix int) bool {
	value := if ch >= `0` && ch <= `9` { int(ch - `0`) } else if ch >= `a` && ch <= `f` { 10 + int(ch - `a`) } else if ch >= `A` && ch <= `F` { 10 + int(ch - `A`) } else { 99 }
	return value < radix
}
fn alphabetic(ch rune) bool { return (ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`) }
fn whitespace(ch rune) bool { return ch in [` `, `\t`, `\n`, `\r`, `\v`, `\f`, 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000] || (ch >= 0x2000 && ch <= 0x200a) }

pub fn find_target(snapshot &Snapshot, start Point, end Point, need_range bool) ?Target {
	start_offset := snapshot.offset(start)
	end_offset := snapshot.offset(end)
	runes := snapshot.text.runes()
	mut offsets := []int{cap: runes.len + 1}
	mut total := 0
	for ch in runes { offsets << total; total += rune_byte_len(ch) }
	offsets << total
	mut start_index := runes.len
	for i, offset in offsets { if offset >= start_offset { start_index = i; break } }
	// Determine whether the character initially under the cursor is numeric.
	mut first_char_is_num := start_index < runes.len && digit(runes[start_index], 16)
	mut pre_char := ''
	mut index := if start_index < runes.len { start_index } else { runes.len - 1 }
	mut offset := if start_index < runes.len { offsets[start_index + 1] } else { total }
	// Backward scan to find the start of the number, but stop at start_offset.
	// Track rune starts so multibyte characters cannot produce invalid boundaries.
	for index >= 0 {
		ch := runes[index]
		offset = offsets[index]
		// Respect the start-of-buffer, whitespace, and selection search boundaries.
		if offset == 0 || whitespace(ch) || (need_range && offset <= start_offset) { break }
		// Ctrl-A/Ctrl-X do not require whitespace before a number. A dash ends
		// this scan so 05 in 2025-05-10 remains the selected number; the leading
		// dash is then folded into that number as its negative sign.
		if ch == `-` { break }
		// Avoid allowing hexadecimal letters in a preceding word to influence it.
		if first_char_is_num && !digit(ch, 16) && ch !in [`b`, `B`, `x`, `X`, `-`] {
			if is_numeric_string(&pre_char) { break } else { first_char_is_num = false }
		}
		pre_char = ch.str() + pre_char
		index--
	}
	if index < 0 { index = 0; offset = 0 }
	// Skip a preceding newline; the forward scan stops at subsequent newlines.
	if index < runes.len && runes[index] == `\n` { index++; offset++ }
	mut begin := -1
	mut finish := -1
	mut target := ''
	mut radix := 10
	mut is_num := false
	for index < runes.len {
		ch := runes[index]
		// Stop at the end of a selection.
		if need_range && offset >= end_offset { break }
		has_next := index + 1 < runes.len
		next := if has_next { runes[index + 1] } else { rune(0) }
		if target == '0' && ch in [`b`, `B`] && has_next && digit(next, 2) {
			radix = 2; begin = -1; target = ''
		} else if target == '0' && ch in [`x`, `X`] && has_next && digit(next, 16) {
			radix = 16; begin = -1; target = ''
		} else if ch == `.` {
			// Dots separate digit runs, not floating-point components. When the
			// cursor is in the current run, keep it (0.8|1.46 becomes 0.82.46).
			// When the cursor follows the run (111.|.2), reset to find the next run.
			on_number := is_num && begin >= 0 && (begin >= start_offset || start_offset < offset)
			if on_number { finish = offset; break }
			is_num = false; begin = -1; target = ''
		} else if digit(ch, radix) || ((begin < 0 || !is_num) && ch == `-` && has_next && digit(next, radix)) {
			if !is_num { is_num = true; begin = offset; target = '' }
			else if begin < 0 { begin = offset }
			target += ch.str()
		} else if alphabetic(ch) && !is_num {
			if begin < 0 { begin = offset }
			target += ch.str()
		} else if begin >= 0 && (is_num || is_toggle_word(&target)) {
			// End the current match.
			finish = offset; break
		} else if ch == `\n` { break }
		// Reset to match the next word.
		else { is_num = false; begin = -1; target = '' }
		offset += rune_byte_len(ch)
		index++
	}
	if begin >= 0 && (is_num || is_toggle_word(&target)) {
		if !is_num { radix = 0 }
		return Target{Range{snapshot.point(begin), snapshot.point(if finish >= 0 { finish } else { offset })}, target, radix}
	}
	return none
}
pub fn is_numeric_string(s &string) bool {
	mut rest := s.clone()
	if rest.starts_with('-') { rest = rest[1..] }
	if rest == '' { return false }
	mut radix := 10
	if rest.starts_with('0b') || rest.starts_with('0B') { rest = rest[2..]; radix = 2 }
	else if rest.starts_with('0x') || rest.starts_with('0X') { rest = rest[2..]; radix = 16 }
	for ch in rest.runes() { if !digit(ch, radix) { return false } }
	return true
}
pub fn is_toggle_word(word &string) bool { return word.to_lower() in ['true', 'false', 'yes', 'no', 'on', 'off'] }
pub fn increment_toggle_string(boolean &string) string {
	lower := boolean.to_lower()
	target := match lower { 'true' { 'false' } 'false' { 'true' } 'yes' { 'no' } 'no' { 'yes' } 'on' { 'off' } 'off' { 'on' } else { boolean.clone() } }
	// Upper case
	if boolean.len > 0 && *boolean == boolean.to_upper() { return target.to_upper() }
	// Title case
	if boolean.len > 0 && (*boolean)[0] >= `A` && (*boolean)[0] <= `Z` && target.len > 0 { return target[..1].to_upper() + target[1..] }
	return target.clone()
}

fn rune_byte_len(ch rune) int { return if ch < 0x80 { 1 } else if ch < 0x800 { 2 } else if ch < 0x10000 { 3 } else { 4 } }
