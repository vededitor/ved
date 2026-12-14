// SPDX-License-Identifier: GPL-3.0-or-later
module unifieddiff

// The parser borrows its immutable input for its full lifetime. Hunk/event
// payloads own their strings, so yielded events do not depend on parser mutation.
pub struct DiffParser['a] implements Owned {
	diff &'a string
mut:
	read_offset          int
	current_line         string
	has_current_line     bool
	has_file             bool
	old_path             string
	new_path             string
	hunk                 Hunk
	pending_start_line   ?u32
	processed_no_newline bool
	last_diff_op         LineKind = .garbage
}

pub fn new_diff_parser['a](diff &'a string) DiffParser['a] {
	mut end := 0
	for end < diff.len && (*diff)[end] != `\n` { end++ }
	next := if end < diff.len { end + 1 } else { end }
	content_end := if end < diff.len && end > 0 && (*diff)[end - 1] == `\r` { end - 1 } else { end }
	return DiffParser['a]{ diff: diff, read_offset: next, current_line: diff[..content_end], has_current_line: diff.len > 0 }
}

fn (mut parser DiffParser['a]) advance_line['a]() {
	if parser.read_offset >= parser.diff.len {
		parser.has_current_line = false
		parser.current_line = ''
		return
	}
	start := parser.read_offset
	mut end := start
	for end < parser.diff.len && (*parser.diff)[end] != `\n` { end++ }
	parser.read_offset = if end < parser.diff.len { end + 1 } else { end }
	// Rust lines strips a CR only when immediately before a consumed LF.
	content_end := if end < parser.diff.len && end > start && (*parser.diff)[end - 1] == `\r` {
		end - 1
	} else {
		end
	}
	parser.current_line = parser.diff[start..content_end]
	parser.has_current_line = true
}

pub fn (mut parser DiffParser['a]) next['a]() !ParserStep {
	for {
		parsed := if parser.has_current_line {
			parse_diff_line(&parser.current_line)
		} else {
			DiffLine{ kind: .garbage }
		}
		hunk_done := parsed.kind in [.old_path, .garbage, .hunk_header]
		file_done := parsed.kind in [.old_path, .garbage]
		if hunk_done && parser.has_file && !parser.hunk.is_empty() {
			status := if parser.old_path == '/dev/null' {
				FileStatus.created
			} else if parser.new_path == '/dev/null' {
				FileStatus.deleted
			} else {
				FileStatus.modified
			}
			path := if status == .created {
				parser.new_path.clone()
			} else {
				parser.old_path.clone()
			}
			mut hunk := parser.hunk.clone()
			hunk.start_line = parser.pending_start_line
			parser.hunk = Hunk{}
			parser.pending_start_line = none
			parser.processed_no_newline = false
			parser.last_diff_op = .garbage
			return ParserStep{ event: DiffEvent{ kind: .hunk, path: path, hunk: hunk, status: status } }
		}
		if file_done && parser.has_file {
			renamed := if parser.old_path != parser.new_path && parser.old_path != '/dev/null' {
				?string(parser.new_path.clone())
			} else {
				?string(none)
			}
			parser.has_file = false
			parser.old_path = ''
			parser.new_path = ''
			return ParserStep{ event: DiffEvent{ kind: .file_end, renamed_to: renamed } }
		}
		if !parser.has_current_line { return ParserStep{} }
		match parsed.kind {
			.old_path {
				parser.has_file = true
				parser.old_path = parsed.text.clone()
				parser.new_path = ''
			}
			.new_path {
				if parser.has_file { parser.new_path = parsed.text.clone() }
			}
			.hunk_header {
				if location := parsed.location {
					parser.pending_start_line = location.start_line_old
				}
			}
			.context {
				if parser.has_file {
					parser.hunk.context += '${parsed.text}\n'
					parser.last_diff_op = .context
				}
			}
			.deletion {
				if parser.has_file {
					start := parser.hunk.context.len
					end := start + parsed.text.len + 1
					count := parser.hunk.edits.len
					if count > 0 && parser.hunk.edits[count - 1].range.end == start {
						parser.hunk.edits[count - 1].range.end = end
					} else {
						parser.hunk.edits << Edit{ range: Range{ start: start, end: end } }
					}
					parser.hunk.context += '${parsed.text}\n'
					parser.last_diff_op = .deletion
				}
			}
			.addition {
				if parser.has_file {
					start := parser.hunk.context.len
					count := parser.hunk.edits.len
					if count > 0 && parser.hunk.edits[count - 1].range.end == start {
						parser.hunk.edits[count - 1].text += '${parsed.text}\n'
					} else {
						parser.hunk.edits << Edit{ range: Range{ start: start, end: start }, text: '${parsed.text}\n' }
					}
					parser.last_diff_op = .addition
				}
			}
			.no_newline {
				if !parser.processed_no_newline {
					parser.processed_no_newline = true
					count := parser.hunk.edits.len
					match parser.last_diff_op {
						.addition {
							if count > 0 {
								parser.hunk.edits[count - 1].text = without_last_rune(&parser.hunk.edits[count - 1].text)
							}
						}
						.deletion {
							parser.hunk.context = without_last_rune(&parser.hunk.context)
							if count > 0 { parser.hunk.edits[count - 1].range.end-- }
						}
						else { parser.hunk.context = without_last_rune(&parser.hunk.context) }
					}
				}
			}
			.garbage {}
		}
		parser.advance_line()
	}
	return ParserStep{}
}

fn without_last_rune(text &string) string {
	if text.len == 0 { return '' }
	mut end := text.len - 1
	for end > 0 && (*text)[end] & 0xc0 == 0x80 { end-- }
	return text[..end]
}
