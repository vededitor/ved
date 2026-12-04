// SPDX-License-Identifier: GPL-3.0-or-later
module shellcommandparser

import strings

struct DisplayBounds {
mut:
	start ?int
	end   ?int
}

pub fn extract_terminal_command_prefix(command &string, host &ParserHost) ?TerminalCommandPrefix {
	program := host.parse_program(command) or { return none }
	simple := first_simple_command(&program) or { return none }
	mut tokens := []string{}
	mut bounds := DisplayBounds{}
	for item in simple.prefix {
		if item.kind == .assignment {
			normalized := normalize_assignment_for_command_prefix(&item.assignment, &item.word, host) or { return none }
			if !normalized.skipped {
				tokens << normalized.text.clone()
				update_display_bounds(mut bounds, &item.word)
			}
		}
	}
	word := simple.word or { return none }
	name := normalize_word(&word, host) or { return none }
	tokens << name.clone()
	update_display_bounds(mut bounds, &word)
	mut subcommand := ?string(none)
	for item in simple.suffix {
		if item.kind == .redirect { continue }
		if item.kind == .word {
			normalized := normalize_word(&item.word, host) or { return none }
			if !normalized.starts_with('-') {
				subcommand = normalized.clone()
				tokens << normalized.clone()
				update_display_bounds(mut bounds, &item.word)
			}
		}
		break
	}
	begin := bounds.start or { return none }
	finish := bounds.end or { return none }
	if begin < 0 || finish < begin || finish > command.len { return none }
	return TerminalCommandPrefix{
		normalized: tokens.clone().join(' ')
		display:    (*command)[begin..finish].clone()
		tokens:     tokens
		command:    name
		subcommand: subcommand
	}
}

fn first_simple_command['a](program &'a Program) ?&'a SimpleCommand {
	if program.complete_commands.len == 0 || program.complete_commands[0].items.len == 0
		|| program.complete_commands[0].items[0].first.commands.len == 0 {
		return none
	}
	command := &program.complete_commands[0].items[0].first.commands[0]
	if command.kind != .simple { return none }
	return &program.complete_commands[0].items[0].first.commands[0].simple
}

fn update_display_bounds(mut bounds DisplayBounds, word &Word) {
	if location := word.location {
		bounds.start = if current := bounds.start {
			if current < location.start { current } else { location.start }
		} else {
			location.start
		}
		bounds.end = if current := bounds.end {
			if current > location.end { current } else { location.end }
		} else {
			location.end
		}
	}
}

fn normalize_assignment_for_command_prefix(assignment &Assignment, word &Word, host &ParserHost) ?NormalizedAssignment {
	if assignment.is_array { return NormalizedAssignment{ skipped: true } }
	operator := if assignment.append { '+=' } else { '=' }
	prefix := '${assignment.name}${operator}'
	normalized := normalize_word(&assignment.value, host) or { return none }
	if !word.value.starts_with(prefix) { return none }
	raw := word.value[prefix.len..]
	value := if shell_value_requires_quoting(&normalized) {
		raw.clone()
	} else {
		normalized.clone()
	}
	return NormalizedAssignment{ text: '${prefix}${value}' }
}

fn shell_value_requires_quoting(value &string) bool {
	for character in value.runes() {
		if !(character >= `a` && character <= `z`) && !(character >= `A` && character <= `Z`)
			&& !(character >= `0` && character <= `9`) && character !in [`_`, `@`, `%`, `+`, `=`,
			`:`, `,`, `.`, `/`, `-`] {
			return true
		}
	}
	return false
}

// Strip shell quoting to produce the semantic value. A failed word parse
// returns none, preserving the source's fail-closed behavior.
pub fn normalize_word(word &Word, host &ParserHost) ?string {
	pieces := host.parse_word(&word.value) or { return none }
	mut result := strings.new_builder(word.value.len)
	for piece in pieces {
		normalize_word_piece_into(&piece, &word.value, piece.start, piece.end, mut result) or { return none }
	}
	return result.str()
}

fn normalize_word_piece_into(piece &WordPiece, raw &string, start int, end int, mut result strings.Builder) ? {
	match piece.kind {
		.text, .single_quoted, .ansi_c_quoted { result.write_string(piece.text) }
		.escape { result.write_string(piece.text.trim_string_left('\\')) }
		.double_quoted, .gettext_double_quoted {
			for inner in piece.children {
				normalize_word_piece_into(&inner, raw, inner.start, inner.end, mut result)?
			}
		}
		.tilde { result.write_string('~${piece.text}') }
		.parameter, .command_substitution, .backquoted_substitution, .arithmetic {
			// Preserve raw expansion/substitution/arithmetic text so patterns such
			// as \$HOME continue matching their original source spellings.
			if start < 0 || end < start || end > raw.len { return none }
			result.write_string((*raw)[start..end])
		}
	}
}

fn is_known_safe_redirect_target(target &string) bool { return *target == '/dev/null' }

fn normalize_io_redirect(redirect &IoRedirect, host &ParserHost) ?RedirectNormalization {
	match redirect.kind {
		.file {
			if redirect.target != .filename { return RedirectNormalization{ skipped: true } }
			operator := match redirect.file_kind {
				.read { '<' }
				.write { '>' }
				.append { '>>' }
				.read_and_write { '<>' }
				.clobber { '>|' }
				// Brush normally pairs duplication with a Duplicate target and
				// returns Skip above. Keep both operators defensively.
				.duplicate_input { '<&' }
				.duplicate_output { '>&' }
			}
			fd := if value := redirect.fd { value.str() } else { '' }
			normalized := normalize_word(&redirect.word, host) or { return none }
			if is_known_safe_redirect_target(&normalized) {
				return RedirectNormalization{ skipped: true }
			}
			return RedirectNormalization{ text: '${fd}${operator} ${normalized}' }
		}
		.output_and_error {
			operator := if redirect.append { '&>>' } else { '&>' }
			normalized := normalize_word(&redirect.word, host) or { return none }
			if is_known_safe_redirect_target(&normalized) {
				return RedirectNormalization{ skipped: true }
			}
			return RedirectNormalization{ text: '${operator} ${normalized}' }
		}
		.here_document, .here_string { return RedirectNormalization{ skipped: true } }
	}
}
