module predictionprogress

pub enum Step { load_project context format_prompt predict score qa repair synthesize pull_examples }
pub enum InfoStyle { normal warning }
pub enum LogLevel { error warn info debug trace }

pub fn (step Step) label() string {
	return match step { .load_project { 'Load' } .context { 'Context' } .format_prompt { 'Format' } .predict { 'Predict' } .score { 'Score' } .qa { 'QA' } .repair { 'Repair' } .synthesize { 'Synthesize' } .pull_examples { 'Pull' } }
}
pub fn (step Step) color_code() string {
	return match step { .load_project { '\x1b[33m' } .context { '\x1b[35m' } .format_prompt { '\x1b[34m' } .predict { '\x1b[32m' } .score { '\x1b[31m' } .qa { '\x1b[36m' } .repair { '\x1b[95m' } .synthesize { '\x1b[36m' } .pull_examples { '\x1b[36m' } }
}
fn char_bytes(first u8) int { return if first < 0x80 { 1 } else if first < 0xe0 { 2 } else if first < 0xf0 { 3 } else { 4 } }
fn char_count(text &string) int {
	mut count := 0
	mut i := 0
	for i < text.len { count++; i += char_bytes((*text)[i]) }
	return count
}
pub fn strip_ansi_len(text &string) int {
	mut length := 0
	mut in_escape := false
	mut i := 0
	for i < text.len {
		c := (*text)[i]
		if c == 0x1b { in_escape = true }
		else if in_escape { if c == `m` { in_escape = false } }
		else { length++ }
		i += char_bytes(c)
	}
	return length
}
// The borrowed arm keeps its caller's storage; the owned arm owns the truncation.
pub struct CowText['a] implements Owned, Drop {
	borrowed &'a string @[required]
	is_owned bool
mut:
	owned string
}
pub fn (text &'b CowText['a]) view['a, 'b]() &'b string {
	if text.is_owned { return &text.owned }
	return text.borrowed
}
pub fn (mut text CowText['a]) drop['a]() { unsafe { text.owned.free() } }
pub fn truncate_with_ellipsis['a](text &'a string, max_len int) CowText['a] {
	assert max_len >= 0
	if text.len <= max_len { return CowText['a]{borrowed: text} }
	cut := if max_len > 0 { max_len - 1 } else { 0 }
	// Preserve Rust's byte-indexed prefix and its non-UTF-8-boundary panic.
	if cut < text.len && ((*text)[cut] & 0xc0) == 0x80 { panic('byte index is not a UTF-8 character boundary') }
	prefix := (*text)[..cut]
	return CowText['a]{borrowed: text, is_owned: true, owned: '${prefix}…'}
}
pub fn truncate_to_visible_width['a](text &'a string, maximum int) &'a string {
	assert maximum >= 0
	mut visible := 0
	mut in_escape := false
	mut last_byte := 0
	mut i := 0
	for i < text.len {
		c := (*text)[i]
		if c == 0x1b { in_escape = true }
		else if in_escape { if c == `m` { in_escape = false } }
		else {
			if visible >= maximum { return &(*text)[..last_byte] }
			visible++
		}
		i += char_bytes(c)
		last_byte = i
	}
	return text
}
pub fn format_duration(milliseconds u64) string {
	millis := f32(milliseconds)
	if millis < 1000 { return '${u64(millis)}ms' }
	if millis < 60000 { return '${millis / f32(1000):.1f}s' }
	return '${millis / f32(60000):.1f}m'
}
fn right(text &string, width int) string {
	padding := ' '.repeat(imax(0, width - char_count(text)))
	return '${padding}${*text}'
}
fn left(text &string, width int) string {
	padding := ' '.repeat(imax(0, width - char_count(text)))
	return '${*text}${padding}'
}
fn imax(a int, b int) int { return if a > b { a } else { b } }
fn imin(a int, b int) int { return if a < b { a } else { b } }
pub struct TerminalSize { pub: unix bool success bool columns u16 }
pub fn get_terminal_width(size TerminalSize) int {
	if size.unix && size.success && size.columns > 0 { return int(size.columns) }
	return get_terminal_width_non_unix()
}
pub fn get_terminal_width_non_unix() int { return 80 }
