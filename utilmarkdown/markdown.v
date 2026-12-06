module utilmarkdown

import encoding.utf8
import strings

// Generates a URL-friendly slug from heading text. The caller retains text;
// the returned slug owns its allocation, just as Rust's String does.
pub fn generate_heading_slug(text &string) string {
	characters := text.runes()
	mut first := 0
	mut last := characters.len
	for first < last && utf8.is_space(characters[first]) {
		first++
	}
	for last > first && utf8.is_space(characters[last - 1]) {
		last--
	}
	mut out := strings.new_builder(text.len)
	for i in first .. last {
		c := characters[i]
		if is_unicode_alphanumeric(c) || c == `-` || c == `_` {
			out.write_rune(first_lowercase(c))
		} else if c == ` ` {
			out.write_u8(`-`)
		}
	}
	return out.str()
}

// RFC 3986 permits an ASCII letter first, then letters, digits, '+', '-' or '.'.
pub fn has_uri_scheme(url &string) bool {
	if url.len == 0 || !((*url)[0].is_letter()) {
		return false
	}
	for c in (*url)[1..] {
		if c == `:` {
			return true
		}
		if !(c.is_alnum() || c == `+` || c == `-` || c == `.`) {
			return false
		}
	}
	return false
}

// The split owns one source snapshot. Current V cannot reject all escaped
// string-reference fields, so retained Rust string slices use owned storage.
pub struct LocalUrlFragment {
	source         string
	path_end       int
	fragment_start int = -1
}

pub fn split_local_url_fragment(url &string) LocalUrlFragment {
	if !has_uri_scheme(url) {
		if pos := url.index('#') {
			return LocalUrlFragment{
				source:         url.clone()
				path_end:       pos
				fragment_start: if pos + 1 < url.len { pos + 1 } else { -1 }
			}
		}
	}
	return LocalUrlFragment{ source: url.clone(), path_end: url.len }
}

pub fn (parts &LocalUrlFragment) path() string {
	return parts.source[..parts.path_end].clone()
}

pub fn (parts &LocalUrlFragment) fragment() ?string {
	if parts.fragment_start < 0 {
		return none
	}
	return parts.source[parts.fragment_start..].clone()
}

pub struct SourcePosition {
pub:
	line   u32
	column u32
}

// Rust's u32 parser accepts a leading plus but rejects empty, nondecimal and
// overflowing numbers. Invalid columns fall back to zero; invalid lines fail.
fn parse_u32(text &string) ?u32 {
	mut start := 0
	if text.len > 0 && (*text)[0] == `+` {
		start = 1
	}
	if start == text.len {
		return none
	}
	mut value := u64(0)
	for i in start .. text.len {
		if (*text)[i] < `0` || (*text)[i] > `9` {
			return none
		}
		value = value * 10 + u64((*text)[i] - `0`)
		if value > u64(0xffffffff) {
			return none
		}
	}
	return u32(value)
}

pub fn source_position_from_fragment(fragment &string) ?SourcePosition {
	mut start := 0
	if fragment.len > 0 && (*fragment)[0] == `L` {
		start = 1
	}
	mut end := fragment.len
	mut separator := -1
	for i in start .. fragment.len {
		if (*fragment)[i] == `-` {
			end = i
			break
		}
		if separator < 0 && (*fragment)[i] in [`,`, `:`, `C`] {
			separator = i
		}
	}
	line_text := (*fragment)[start..if separator < 0 { end } else { separator }]
	line := parse_u32(&line_text) or { return none }
	if line == 0 {
		return none
	}
	mut column := u32(0)
	if separator >= 0 {
		column_text := (*fragment)[separator + 1..end]
		if one_based := parse_u32(&column_text) {
			if one_based > 0 {
				column = one_based - 1
			}
		}
	}
	return SourcePosition{ line: line - 1, column: column }
}

// Indicates that the wrapped String is markdown text; construction consumes it.
pub struct MarkdownString implements IClone {
pub:
	text string
}

pub fn (markdown &MarkdownString) str() string {
	return markdown.text.clone()
}

// Display wrappers own their immutable input snapshot. Constructors borrow
// caller strings and copy once; str() borrows the wrapper and returns an owner.
pub struct MarkdownEscaped {
pub:
	text string
}

pub struct MarkdownInlineCode {
pub:
	text string
}

pub struct MarkdownCodeBlock {
pub:
	tag  string
	text string
}

pub fn (markdown &MarkdownEscaped) str() string {
	mut out := strings.new_builder(markdown.text.len)
	for c in markdown.text.runes() {
		match c {
			`\\`, `\``, `*`, `_`, `[`, `^`, `$`, `~`, `&`, `#`, `+`, `=`, `-` {
				out.write_u8(`\\`)
				out.write_rune(c)
			}
			`<` { out.write_string('&lt;') }
			`>` { out.write_string('&gt;') }
			else { out.write_rune(c) }
		}
	}
	return out.str()
}

pub fn (markdown &MarkdownInlineCode) str() string {
	mut all_whitespace := true
	mut normalized := strings.new_builder(markdown.text.len)
	for c in markdown.text.runes() {
		if utf8.is_space(c) {
			normalized.write_u8(` `)
		} else {
			all_whitespace = false
			normalized.write_rune(c)
		}
	}
	text := normalized.str()
	if all_whitespace {
		return '`' + text + '`'
	}
	backticks := '`'.repeat(count_max_consecutive_chars(&text, `\``) + 1)
	space := if text[0] == `\`` || text[text.len - 1] == `\``
		|| (text.len >= 2 && text[0] == ` ` && text[text.len - 1] == ` `) {
		' '
	} else {
		''
	}
	return backticks + space + text + space + backticks
}

pub fn (markdown &MarkdownCodeBlock) str() string {
	count := count_max_consecutive_chars(&markdown.text, `\``) + 1
	backticks := '`'.repeat(if count > 3 { count } else { 3 })
	return backticks + markdown.tag + '\n' + markdown.text + '\n' + backticks + '\n'
}

pub fn count_max_consecutive_chars(text &string, search rune) int {
	mut maximum := 0
	mut current := 0
	for c in text.runes() {
		if c == search {
			current++
		} else {
			if current > maximum {
				maximum = current
			}
			current = 0
		}
	}
	return if current > maximum { current } else { maximum }
}

// Constructors copy borrowed input so the formatting owner can safely outlive it.
pub fn new_escaped(text &string) MarkdownEscaped {
	return MarkdownEscaped{text: text.clone()}
}

pub fn new_inline_code(text &string) MarkdownInlineCode {
	return MarkdownInlineCode{text: text.clone()}
}

pub fn new_code_block(tag &string, text &string) MarkdownCodeBlock {
	return MarkdownCodeBlock{tag: tag.clone(), text: text.clone()}
}
