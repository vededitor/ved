// SPDX-License-Identifier: GPL-3.0-or-later
module shellcommandparser

pub fn validate_terminal_command(command &string, host &ParserHost) TerminalCommandValidation {
	program := host.parse_program(command) or { return .unsupported }
	return program_validation(&program, host)
}

fn program_validation(program &Program, host &ParserHost) TerminalCommandValidation {
	mut values := []TerminalCommandValidation{}
	for list in program.complete_commands { values << compound_list_validation(&list, host) }
	return combine_validations(values)
}

fn compound_list_validation(list &CompoundList, host &ParserHost) TerminalCommandValidation {
	mut values := []TerminalCommandValidation{}
	for item in list.items { values << and_or_list_validation(&item, host) }
	return combine_validations(values)
}

fn and_or_list_validation(list &AndOrList, host &ParserHost) TerminalCommandValidation {
	mut values := [pipeline_validation(&list.first, host)]
	for pipeline in list.additional { values << pipeline_validation(&pipeline, host) }
	return combine_validations(values)
}

fn pipeline_validation(pipeline &Pipeline, host &ParserHost) TerminalCommandValidation {
	mut values := []TerminalCommandValidation{}
	for command in pipeline.commands { values << command_validation(&command, host) }
	return combine_validations(values)
}

fn command_validation(command &Command, host &ParserHost) TerminalCommandValidation {
	return match command.kind {
		.simple { simple_command_validation(&command.simple, host) }
		.compound {
			combine_validations([compound_command_validation(&command.compound, host),
				redirect_list_validation(&command.redirects, host)])
		}
		.function { function_body_validation(&command.function_body, host) }
		.extended_test { extended_test_expr_validation(&command.test_expr, host) }
	}
}

fn simple_command_validation(command &SimpleCommand, host &ParserHost) TerminalCommandValidation {
	mut values := [command_prefix_validation(&command.prefix, host)]
	if word := command.word { values << word_validation(&word, host) }
	values << command_suffix_validation(&command.suffix, host)
	return combine_validations(values)
}

fn command_prefix_validation(prefix &[]AstItem, host &ParserHost) TerminalCommandValidation {
	mut values := []TerminalCommandValidation{}
	for item in *prefix { values << prefix_or_suffix_item_validation(&item, host) }
	return combine_validations(values)
}

fn command_suffix_validation(suffix &[]AstItem, host &ParserHost) TerminalCommandValidation {
	mut values := []TerminalCommandValidation{}
	for item in *suffix { values << prefix_or_suffix_item_validation(&item, host) }
	return combine_validations(values)
}

fn prefix_or_suffix_item_validation(item &AstItem, host &ParserHost) TerminalCommandValidation {
	return match item.kind {
		.redirect { io_redirect_validation(&item.redirect, host) }
		.word { word_validation(&item.word, host) }
		.assignment {
			combine_validations([assignment_validation(&item.assignment, host),
				word_validation(&item.word, host)])
		}
		.process_substitution { TerminalCommandValidation.unsafe }
	}
}

fn io_redirect_validation(redirect &IoRedirect, host &ParserHost) TerminalCommandValidation {
	match redirect.kind {
		.file {
			return match redirect.target {
				.filename { word_validation(&redirect.word, host) }
				.process_substitution { TerminalCommandValidation.unsafe }
				else { TerminalCommandValidation.safe }
			}
		}
		.here_document {
			if redirect.requires_expansion { return word_validation(&redirect.word, host) }
			return .safe
		}
		.here_string, .output_and_error { return word_validation(&redirect.word, host) }
	}
}

fn assignment_validation(assignment &Assignment, host &ParserHost) TerminalCommandValidation {
	if !assignment.is_array { return word_validation(&assignment.value, host) }
	mut values := []TerminalCommandValidation{}
	for entry in assignment.words {
		if key := entry.key { values << word_validation(&key, host) }
		values << word_validation(&entry.value, host)
	}
	return combine_validations(values)
}

fn word_validation(word &Word, host &ParserHost) TerminalCommandValidation {
	pieces := host.parse_word(&word.value) or { return .unsupported }
	mut values := []TerminalCommandValidation{}
	for piece in pieces { values << word_piece_validation(&piece, host) }
	return combine_validations(values)
}

fn word_piece_validation(piece &WordPiece, host &ParserHost) TerminalCommandValidation {
	match piece.kind {
		.text, .single_quoted, .ansi_c_quoted, .escape, .tilde { return .safe }
		.double_quoted, .gettext_double_quoted {
			mut values := []TerminalCommandValidation{}
			for child in piece.children { values << word_piece_validation(&child, host) }
			return combine_validations(values)
		}
		.parameter, .arithmetic { return .unsafe }
		.command_substitution, .backquoted_substitution {
			_ := host.parse_program(&piece.text) or { return .unsupported }
			return .unsafe
		}
	}
}

fn compound_command_validation(command &CompoundCommand, host &ParserHost) TerminalCommandValidation {
	mut values := []TerminalCommandValidation{}
	match command.kind {
		.brace_group, .subshell { return compound_list_validation(&command.list, host) }
		.for_clause {
			for word in command.values { values << word_validation(&word, host) }
			values << do_group_validation(&command.body, host)
		}
		.case_clause {
			values << word_validation(&command.value, host)
			for entry in command.cases {
				if body := entry.body { values << compound_list_validation(&body, host) }
			}
			for entry in command.cases {
				for pattern in entry.patterns { values << word_validation(&pattern, host) }
			}
		}
		.if_clause {
			values << compound_list_validation(&command.condition, host)
			values << compound_list_validation(&command.body, host)
			for entry in command.elses {
				if condition := entry.condition {
					values << compound_list_validation(&condition, host)
				}
				values << compound_list_validation(&entry.body, host)
			}
		}
		.while_clause, .until_clause {
			values << compound_list_validation(&command.condition, host)
			values << do_group_validation(&command.body, host)
		}
		.arithmetic_for_clause, .arithmetic { return .unsafe }
	}
	return combine_validations(values)
}

fn do_group_validation(group &CompoundList, host &ParserHost) TerminalCommandValidation {
	return compound_list_validation(group, host)
}

fn function_body_validation(body &FunctionBody, host &ParserHost) TerminalCommandValidation {
	return combine_validations([compound_command_validation(&body.compound, host),
		redirect_list_validation(&body.redirects, host)])
}

fn redirect_list_validation(redirects &[]IoRedirect, host &ParserHost) TerminalCommandValidation {
	mut values := []TerminalCommandValidation{}
	for redirect in *redirects { values << io_redirect_validation(&redirect, host) }
	return combine_validations(values)
}

fn extended_test_expr_validation(expr &ExtendedTestExpr, host &ParserHost) TerminalCommandValidation {
	return extended_test_expr_inner_validation(expr, host)
}

fn extended_test_expr_inner_validation(expr &ExtendedTestExpr, host &ParserHost) TerminalCommandValidation {
	match expr.kind {
		.not_expr, .parenthesized {
			if expr.children.len != 1 { return .unsupported }
			return extended_test_expr_inner_validation(&expr.children[0], host)
		}
		.and_expr, .or_expr {
			if expr.children.len != 2 { return .unsupported }
			return combine_validations([
				extended_test_expr_inner_validation(&expr.children[0], host),
				extended_test_expr_inner_validation(&expr.children[1], host),
			])
		}
		.unary { return word_validation(&expr.left, host) }
		.binary {
			return combine_validations([word_validation(&expr.left, host),
				word_validation(&expr.right, host)])
		}
	}
}

fn combine_validations(validations []TerminalCommandValidation) TerminalCommandValidation {
	mut saw_unsafe := false
	mut saw_unsupported := false
	for validation in validations {
		match validation {
			.unsafe { saw_unsafe = true }
			.unsupported { saw_unsupported = true }
			.safe {}
		}
	}
	if saw_unsafe { return .unsafe }
	if saw_unsupported { return .unsupported }
	return .safe
}
