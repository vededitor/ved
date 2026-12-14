// SPDX-License-Identifier: GPL-3.0-or-later
module terminalcore

import encoding.utf8

pub fn is_default_background_color(c Color) bool { return c.kind == .named && c.index == 257 }

pub fn is_app_chosen_exact_color(c Color) bool {
	return c.kind == .rgb || (c.kind == .indexed && c.index >= 16 && c.index <= 255)
}

pub struct StyledAnsiTextHandler {
pub mut:
	text                           string
	foreground_spans               []AnsiSpan
	background_spans               []AnsiSpan
	current_foreground_range_start int
	current_background_range_start int
	current_foreground_color       ?Color
	current_background_color       ?Color
}

pub fn (source StyledAnsiTextHandler) finish() ParsedAnsiText {
	mut h := source
	if h.current_foreground_range_start < h.text.len {
		h.foreground_spans << AnsiSpan{ start: h.current_foreground_range_start, end: h.text.len, color: h.current_foreground_color }
	}
	if h.current_background_range_start < h.text.len {
		h.background_spans << AnsiSpan{ start: h.current_background_range_start, end: h.text.len, color: h.current_background_color }
	}
	return ParsedAnsiText{ text: h.text, foreground_spans: h.foreground_spans, background_spans: h.background_spans }
}

pub fn (mut h StyledAnsiTextHandler) break_foreground_span(c ?Color) {
	h.foreground_spans << AnsiSpan{ start: h.current_foreground_range_start, end: h.text.len, color: h.current_foreground_color }
	h.current_foreground_color = c
	h.current_foreground_range_start = h.text.len
}

pub fn (mut h StyledAnsiTextHandler) break_background_span(c ?Color) {
	h.background_spans << AnsiSpan{ start: h.current_background_range_start, end: h.text.len, color: h.current_background_color }
	h.current_background_color = c
	h.current_background_range_start = h.text.len
}

pub fn (mut h StyledAnsiTextHandler) input(c rune) { h.text += c.str() }

pub fn (mut h StyledAnsiTextHandler) linefeed() { h.text += '\n' }

pub fn (mut h StyledAnsiTextHandler) put_tab(count int) { h.text += '\t'.repeat(count) }

pub enum AttributeKind {
	foreground
	background
	reset
	other
}

pub struct TerminalAttribute {
pub:
	kind  AttributeKind
	color Color
}

pub fn (mut h StyledAnsiTextHandler) terminal_attribute(a TerminalAttribute) {
	match a.kind {
		.foreground { h.break_foreground_span(a.color) }
		.background { h.break_background_span(a.color) }
		.reset {
			h.break_foreground_span(none)
			h.break_background_span(none)
		}
		.other {}
	}
}

pub struct PlainAnsiTextHandler {
pub mut:
	text       string
	line_start int
}

pub fn (mut h PlainAnsiTextHandler) input(c rune) { h.text += c.str() }

pub fn (mut h PlainAnsiTextHandler) linefeed() {
	h.text += '\n'
	h.line_start = h.text.len
}

pub fn (mut h PlainAnsiTextHandler) carriage_return() { h.text = h.text[..h.line_start] }

pub fn (mut h PlainAnsiTextHandler) put_tab(count int) { h.text += '\t'.repeat(count) }

// Processor is a typed dependency boundary for vte::ansi::Processor. The
// default below decodes control sequences used by these text-only Handlers;
// native grid parsing remains the Alacritty parse_output adapter.
pub enum AnsiTokenKind {
	input
	linefeed
	carriage_return
	tab
	attribute
}

pub struct AnsiToken {
pub:
	kind      AnsiTokenKind
	character rune
	count     int
	attribute TerminalAttribute
}

pub fn parse_ansi_text(input &[]u8) ParsedAnsiText {
	mut h := StyledAnsiTextHandler{}
	tokens := ansi_tokens(input)
	for token in tokens {
		match token.kind {
			.input { h.input(token.character) }
			.linefeed { h.linefeed() }
			.tab { h.put_tab(token.count) }
			.attribute { h.terminal_attribute(token.attribute) }
			.carriage_return {}
		}
	}
	return h.finish()
}

pub fn strip_ansi_text(input &[]u8) string {
	mut h := PlainAnsiTextHandler{}
	tokens := ansi_tokens(input)
	for token in tokens {
		match token.kind {
			.input { h.input(token.character) }
			.linefeed { h.linefeed() }
			.tab { h.put_tab(token.count) }
			.carriage_return { h.carriage_return() }
			.attribute {}
		}
	}
	return h.text.clone()
}

pub fn ansi_tokens(input &[]u8) []AnsiToken {
	text := input.bytestr()
	mut tokens := []AnsiToken{}
	mut i := 0
	for i < text.len {
		b := text[i]
		if b == 0x1b {
			i++
			if i >= text.len { break }
			if text[i] == `[` {
				i++
				start := i
				for i < text.len && !(text[i] >= 0x40 && text[i] <= 0x7e) { i++ }
				if i >= text.len { break }
				final := text[i]
				params := text[start..i]
				if final == `m` { tokens << sgr_tokens(&params) }
				if final == `I` {
					tokens << AnsiToken{
						kind:  .tab
						count: if params.int() > 0 {
							params.int()
						} else {
							1
						}
					}
				}
				i++
				continue
			}
			if text[i] in [u8(`]`), `P`, `X`, `^`, `_`] {
				osc := text[i] == `]`
				i++
				for i < text.len {
					if (osc && text[i] == 7) || text[i] == 0x18 || text[i] == 0x1a {
						i++
						break
					}
					if text[i] == 0x1b && i + 1 < text.len && text[i + 1] == `\\` {
						i += 2
						break
					}
					i++
				}
				continue
			}
			for i < text.len && text[i] >= 0x20 && text[i] <= 0x2f { i++ }
			if i < text.len {
				if text[i] == `D` || text[i] == `E` { tokens << AnsiToken{ kind: .linefeed } }
				i++
			}
			continue
		}
		if b == `\n` || b == 0x0b || b == 0x0c {
			tokens << AnsiToken{ kind: .linefeed }
			i++
			continue
		}
		if b == `\r` {
			tokens << AnsiToken{ kind: .carriage_return }
			i++
			continue
		}
		if b == `\t` {
			tokens << AnsiToken{ kind: .tab, count: 1 }
			i++
			continue
		}
		if b < 0x20 || b == 0x7f {
			i++
			continue
		}
		r, n := utf8.decode_rune_at(text, i)
		tokens << AnsiToken{ kind: .input, character: r }
		i += if n > 0 { n } else { 1 }
	}
	return tokens
}

fn sgr_tokens(params &string) []AnsiToken {
	mut output := []AnsiToken{}
	groups := params.split(';')
	mut i := 0
	for i < groups.len {
		field := groups[i].split(':')
		n := field[0].int()
		mut attribute := TerminalAttribute{ kind: .other }
		if n == 0 {
			attribute = TerminalAttribute{ kind: .reset }
		} else if n >= 30 && n <= 37 {
			attribute = TerminalAttribute{ kind: .foreground, color: Color{ kind: .named, index: n - 30 } }
		} else if n >= 40 && n <= 47 {
			attribute = TerminalAttribute{ kind: .background, color: Color{ kind: .named, index: n - 40 } }
		} else if n >= 90 && n <= 97 {
			attribute = TerminalAttribute{ kind: .foreground, color: Color{ kind: .named, index: n - 90 + 8 } }
		} else if n >= 100 && n <= 107 {
			attribute = TerminalAttribute{ kind: .background, color: Color{ kind: .named, index: n - 100 + 8 } }
		} else if n == 39 {
			attribute = TerminalAttribute{ kind: .foreground, color: Color{ kind: .named, index: 256 } }
		} else if n == 49 {
			attribute = TerminalAttribute{ kind: .background, color: Color{ kind: .named, index: 257 } }
		} else if n == 38 || n == 48 {
			kind := if n == 38 { AttributeKind.foreground } else { AttributeKind.background }
			if field.len > 2 && field[1] == '5' {
				attribute = TerminalAttribute{ kind: kind, color: Color{ kind: .indexed, index: field[2].int() } }
			} else if field.len >= 5 && field[1] == '2' {
				j := field.len - 3
				attribute = TerminalAttribute{ kind: kind, color: Color{ kind: .rgb, rgb: Rgb{ r: u8(field[j].int()), g: u8(field[j + 1].int()), b: u8(field[j + 2].int()) } } }
			} else if i + 2 < groups.len && groups[i + 1] == '5' {
				i += 2
				attribute = TerminalAttribute{ kind: kind, color: Color{ kind: .indexed, index: groups[i].int() } }
			} else if i + 4 < groups.len && groups[i + 1] == '2' {
				attribute = TerminalAttribute{ kind: kind, color: Color{ kind: .rgb, rgb: Rgb{ r: u8(groups[i + 2].int()), g: u8(groups[i + 3].int()), b: u8(groups[i + 4].int()) } } }
				i += 4
			}
		}
		if attribute.kind != .other {
			output << AnsiToken{ kind: .attribute, attribute: attribute }
		}
		i++
	}
	return output
}
