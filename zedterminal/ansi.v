// SPDX-License-Identifier: GPL-3.0-or-later
module zedterminal

pub struct StyledAnsiTextHandler implements Owned {
pub mut:
	text string
	foreground_spans []AnsiSpan
	background_spans []AnsiSpan
	current_foreground_range_start int
	current_background_range_start int
	current_foreground_color ?Color
	current_background_color ?Color
}
pub fn (mut h StyledAnsiTextHandler) input(c rune) { h.text += c.str() }
pub fn (mut h StyledAnsiTextHandler) linefeed() { h.text += '\n' }
pub fn (mut h StyledAnsiTextHandler) put_tab(count int) { h.text += '\t'.repeat(count) }
pub fn (mut h StyledAnsiTextHandler) break_foreground_span(color ?Color) {
	h.foreground_spans << AnsiSpan{start: h.current_foreground_range_start, end: h.text.len, color: h.current_foreground_color}
	h.current_foreground_color = color
	h.current_foreground_range_start = h.text.len
}
pub fn (mut h StyledAnsiTextHandler) break_background_span(color ?Color) {
	h.background_spans << AnsiSpan{start: h.current_background_range_start, end: h.text.len, color: h.current_background_color}
	h.current_background_color = color
	h.current_background_range_start = h.text.len
}
pub fn (mut h StyledAnsiTextHandler) terminal_attribute(event AnsiEvent) {
	match event.kind {
		.foreground { h.break_foreground_span(event.color) }
		.background { h.break_background_span(event.color) }
		.reset { h.break_foreground_span(none); h.break_background_span(none) }
		else {}
	}
}
pub fn finish_styled(mut h StyledAnsiTextHandler) ParsedAnsiText {
	if h.current_foreground_range_start < h.text.len {
		h.foreground_spans << AnsiSpan{start: h.current_foreground_range_start, end: h.text.len, color: h.current_foreground_color}
	}
	if h.current_background_range_start < h.text.len {
		h.background_spans << AnsiSpan{start: h.current_background_range_start, end: h.text.len, color: h.current_background_color}
	}
	return ParsedAnsiText{text: h.text.clone(), foreground_spans: h.foreground_spans.clone(), background_spans: h.background_spans.clone()}
}
pub struct PlainAnsiTextHandler implements Owned {
pub mut:
	text string
	line_start int
}
pub fn (mut h PlainAnsiTextHandler) input(c rune) { h.text += c.str() }
pub fn (mut h PlainAnsiTextHandler) linefeed() { h.text += '\n'; h.line_start = h.text.len }
pub fn (mut h PlainAnsiTextHandler) carriage_return() { h.text = h.text[..h.line_start].clone() }
pub fn (mut h PlainAnsiTextHandler) put_tab(count int) { h.text += '\t'.repeat(count) }

pub fn parse_ansi_text(input &[]u8, host &Host) !ParsedAnsiText {
	// VTE is an external parser. Its adapter emits the complete Handler event stream.
	reply := host.call(NativeCall{kind: .parse_ansi, bytes: input.clone()})!
	mut handler := StyledAnsiTextHandler{}
	for event in reply.ansi {
		match event.kind {
			.input { handler.input(event.character) }
			.linefeed { handler.linefeed() }
			.tab { handler.put_tab(event.count) }
			else { handler.terminal_attribute(event) }
		}
	}
	return finish_styled(mut handler)
}
pub fn strip_ansi_text(input &[]u8, host &Host) !string {
	reply := host.call(NativeCall{kind: .parse_ansi, bytes: input.clone()})!
	mut handler := PlainAnsiTextHandler{}
	for event in reply.ansi {
		match event.kind {
			.input { handler.input(event.character) }
			.linefeed { handler.linefeed() }
			.carriage_return { handler.carriage_return() }
			.tab { handler.put_tab(event.count) }
			else {}
		}
	}
	return handler.text.clone()
}
