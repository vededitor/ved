// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearch

// Rust str::trim uses Unicode White_Space. V string.trim_space only recognizes
// ASCII spacing, so use the exact Unicode 18 property at scalar boundaries.
pub fn trim_unicode_whitespace(text string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && unicode_whitespace(runes[start]) { start++ }
	for end > start && unicode_whitespace(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

fn unicode_whitespace(value rune) bool {
	return (value >= 0x0009 && value <= 0x000d) || value == 0x0020 || value == 0x0085
		|| value == 0x00a0 || value == 0x1680 || (value >= 0x2000 && value <= 0x200a)
		|| value == 0x2028 || value == 0x2029 || value == 0x202f || value == 0x205f || value == 0x3000
}
