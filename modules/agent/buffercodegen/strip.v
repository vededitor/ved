// SPDX-License-Identifier: GPL-3.0-or-later
module buffercodegen

pub fn new_strip_invalid_spans() StripInvalidSpans { return StripInvalidSpans{} }

pub fn (mut filter StripInvalidSpans) push(chunk string) {
	filter.queue << TextPoll{ kind: .item, text: chunk }
}

pub fn (mut filter StripInvalidSpans) push_error(message string) {
	filter.queue << TextPoll{ kind: .item, error: text(message) }
}

pub fn (mut filter StripInvalidSpans) finish() { filter.queue << TextPoll{ kind: .done } }

// Every poll consumes queued input until it can yield text, the input is pending,
// or the stream ends. Partial cursor markers and fences stay owned by the filter.
pub fn (mut filter StripInvalidSpans) poll_next() TextPoll {
	for {
		if !filter.stream_done {
			if filter.queue.len == 0 { return TextPoll{ kind: .pending } }
			item := filter.queue.pop_left()
			if item.error.present { return item.clone() }
			if item.kind == .done {
				filter.stream_done = true
			} else {
				filter.buffer += item.text
			}
		}
		mut chunk := ''
		mut consumed := 0
		if filter.buffer.len > 0 {
			lines := filter.buffer.split('\n')
			for line_index, line in lines {
				more := line_index + 1 < lines.len
				if line_index > 0 { filter.first_line = false }
				if filter.first_line {
					trimmed := trim_rust_whitespace(&line)
					if more {
						if trimmed.starts_with('```') {
							consumed += line.len + 1
							filter.starts_with_code_block = true
							continue
						}
					} else if trimmed.len == 0 || starts_with_prefix(&trimmed, '```') {
						break
					}
				}
				line_without_cursor := line.replace('<|CURSOR|>', '')
				if more {
					if filter.line_end { chunk += '\n' }
					chunk += line_without_cursor
					filter.line_end = true
					consumed += line.len + 1
				} else if filter.stream_done {
					if !filter.starts_with_code_block || !trim_rust_whitespace(&line_without_cursor).ends_with('```') {
						if filter.line_end { chunk += '\n' }
						// Preserve the upstream EOF rule: the original final line is
						// emitted here, while the cursor-free line tests the fence.
						chunk += line
					}
					consumed += line.len
				} else {
					trimmed := trim_rust_whitespace(&line)
					if trimmed.len == 0 || ends_with_prefix(&trimmed, '<|CURSOR|>') || ends_with_prefix(&trimmed, '```') {
						break
					}
					if filter.line_end {
						chunk += '\n'
						filter.line_end = false
					}
					chunk += line_without_cursor
					consumed += line.len
				}
			}
		}
		filter.buffer = filter.buffer[consumed..].clone()
		if chunk.len > 0 { return TextPoll{ kind: .item, text: chunk } }
		if filter.stream_done { return TextPoll{ kind: .done } }
	}
	return TextPoll{ kind: .done }
}

pub fn prefixes(value &string) []string {
	mut result := []string{}
	for index in 1 .. value.len { result << (*value)[..index].clone() }
	return result
}

fn starts_with_prefix(value &string, delimiter string) bool {
	for prefix in prefixes(&delimiter) { if value.starts_with(prefix) { return true } }
	return false
}

fn ends_with_prefix(value &string, delimiter string) bool {
	for prefix in prefixes(&delimiter) { if value.ends_with(prefix) { return true } }
	return false
}
