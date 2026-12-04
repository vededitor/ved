// SPDX-License-Identifier: GPL-3.0-or-later
module shellcommandparser

pub fn extract_commands(command &string, host &ParserHost) ?[]string {
	program := host.parse_program(command) or { return none }
	mut commands := []string{}
	extract_commands_from_program(&program, mut commands, host)?
	return commands
}

fn extract_commands_from_program(program &Program, mut commands []string, host &ParserHost) ? {
	for list in program.complete_commands {
		extract_commands_from_compound_list(&list, mut commands, host)?
	}
}

fn extract_commands_from_compound_list(list &CompoundList, mut commands []string, host &ParserHost) ? {
	for item in list.items { extract_commands_from_and_or_list(&item, mut commands, host)? }
}

fn extract_commands_from_and_or_list(list &AndOrList, mut commands []string, host &ParserHost) ? {
	extract_commands_from_pipeline(&list.first, mut commands, host)?
	for pipeline in list.additional {
		extract_commands_from_pipeline(&pipeline, mut commands, host)?
	}
}

fn extract_commands_from_pipeline(pipeline &Pipeline, mut commands []string, host &ParserHost) ? {
	for command in pipeline.commands {
		extract_commands_from_command(&command, mut commands, host)?
	}
}

fn append_compound_redirects(redirects &[]IoRedirect, body_start int, mut commands []string, host &ParserHost) ? {
	mut normalized := []string{}
	for redirect in *redirects {
		item := normalize_io_redirect(&redirect, host)?
		if !item.skipped { normalized << item.text.clone() }
	}
	if normalized.len > 0 {
		if body_start >= commands.len { return none }
		commands << normalized
	}
	for redirect in *redirects { extract_commands_from_io_redirect(&redirect, mut commands, host)? }
}

fn extract_commands_from_command(command &Command, mut commands []string, host &ParserHost) ? {
	match command.kind {
		.simple { extract_commands_from_simple_command(&command.simple, mut commands, host)? }
		.compound {
			body_start := extract_commands_from_compound_command(&command.compound, mut commands, host)?
			append_compound_redirects(&command.redirects, body_start, mut commands, host)?
		}
		.function {
			extract_commands_from_function_body(&command.function_body, mut commands, host)?
		}
		.extended_test {
			extract_commands_from_extended_test_expr(&command.test_expr, mut commands, host)?
		}
	}
}

fn normalized_items(items &[]AstItem, is_prefix bool, mut words []string, mut redirects []string, host &ParserHost) ? {
	for item in *items {
		match item.kind {
			.redirect {
				normalized := normalize_io_redirect(&item.redirect, host)?
				if !normalized.skipped { redirects << normalized.text.clone() }
			}
			.assignment {
				normalized := normalize_assignment_for_command_prefix(&item.assignment, &item.word, host)?
				if !normalized.skipped { words << normalized.text.clone() }
			}
			.word { words << normalize_word(&item.word, host)? }
			.process_substitution {
				if is_prefix { return none }
			}
		}
	}
}

fn extract_commands_from_simple_command(command &SimpleCommand, mut commands []string, host &ParserHost) ? {
	// Normalize individual shell words and strip quoting so security patterns
	// match both rm -rf '/' and rm -rf /. Any normalization failure propagates
	// none, making the caller fall back to raw matching with always_allow off.
	mut words := []string{}
	mut redirects := []string{}
	normalized_items(&command.prefix, true, mut words, mut redirects, host)?
	if word := command.word { words << normalize_word(&word, host)? }
	normalized_items(&command.suffix, false, mut words, mut redirects, host)?
	if words.len == 0 && redirects.len > 0 { return none }
	text := words.join(' ')
	if text.len > 0 { commands << text }
	commands << redirects
	// Extract nested command/process substitutions after the normalized parent.
	extract_commands_from_command_prefix(&command.prefix, mut commands, host)?
	if word := command.word { extract_commands_from_word(&word, mut commands, host)? }
	extract_commands_from_command_suffix(&command.suffix, mut commands, host)?
}

fn extract_commands_from_command_prefix(prefix &[]AstItem, mut commands []string, host &ParserHost) ? {
	for item in *prefix { extract_commands_from_prefix_or_suffix_item(&item, mut commands, host)? }
}

fn extract_commands_from_command_suffix(suffix &[]AstItem, mut commands []string, host &ParserHost) ? {
	for item in *suffix { extract_commands_from_prefix_or_suffix_item(&item, mut commands, host)? }
}

fn extract_commands_from_prefix_or_suffix_item(item &AstItem, mut commands []string, host &ParserHost) ? {
	match item.kind {
		.redirect { extract_commands_from_io_redirect(&item.redirect, mut commands, host)? }
		.assignment { extract_commands_from_assignment(&item.assignment, mut commands, host)? }
		.word { extract_commands_from_word(&item.word, mut commands, host)? }
		.process_substitution {
			extract_commands_from_compound_list(&item.subshell, mut commands, host)?
		}
	}
}

fn extract_commands_from_io_redirect(redirect &IoRedirect, mut commands []string, host &ParserHost) ? {
	match redirect.kind {
		.file {
			match redirect.target {
				.process_substitution {
					extract_commands_from_compound_list(&redirect.subshell, mut commands, host)?
				}
				.filename { extract_commands_from_word(&redirect.word, mut commands, host)? }
				else {}
			}
		}
		.here_document {
			if redirect.requires_expansion {
				extract_commands_from_word(&redirect.word, mut commands, host)?
			}
		}
		.here_string, .output_and_error {
			extract_commands_from_word(&redirect.word, mut commands, host)?
		}
	}
}

fn extract_commands_from_assignment(assignment &Assignment, mut commands []string, host &ParserHost) ? {
	if !assignment.is_array {
		extract_commands_from_word(&assignment.value, mut commands, host)?
		return
	}
	for entry in assignment.words {
		if key := entry.key { extract_commands_from_word(&key, mut commands, host)? }
		extract_commands_from_word(&entry.value, mut commands, host)?
	}
}

fn extract_commands_from_word(word &Word, mut commands []string, host &ParserHost) ? {
	pieces := host.parse_word(&word.value) or { return none }
	for piece in pieces { extract_commands_from_word_piece(&piece, mut commands, host)? }
}

fn extract_commands_from_word_piece(piece &WordPiece, mut commands []string, host &ParserHost) ? {
	match piece.kind {
		.command_substitution, .backquoted_substitution {
			nested := extract_commands(&piece.text, host)?
			commands << nested
		}
		.double_quoted, .gettext_double_quoted {
			for child in piece.children {
				extract_commands_from_word_piece(&child, mut commands, host)?
			}
		}
		.arithmetic {
			// Bash evaluates command/parameter substitutions inside arithmetic.
			// Reparse those fields and propagate every failure; never silently
			// drop commands hidden inside text the adapter cannot tokenize.
			extract_commands_from_word_string(&piece.text, mut commands, host)?
		}
		.parameter { extract_commands_from_parameter_expr(&piece.parameter, mut commands, host)? }
		.escape, .single_quoted, .text, .ansi_c_quoted, .tilde {}
	}
}

// Reparse a bash word and recurse into nested substitutions. An unrecognized
// word returns none, so allowlist decisions about the input remain untrusted.
fn extract_commands_from_word_string(text &string, mut commands []string, host &ParserHost) ? {
	pieces := host.parse_word(text) or { return none }
	for piece in pieces { extract_commands_from_word_piece(&piece, mut commands, host)? }
}

// Recurse into every string field subject to command substitution. Adding a
// parameter variant requires extending this match to avoid allowlist bypasses
// such as ${V:-$(curl evil)}, ${V/pat/$(curl evil)}, or ${V:$(($(curl))):1}.
fn extract_commands_from_parameter_expr(expr &ParameterExpr, mut commands []string, host &ParserHost) ? {
	match expr.kind {
		.parameter, .parameter_length, .transform, .variable_names, .member_keys {}
		.use_default_values, .assign_default_values, .indicate_error, .use_alternative_value,
		.remove_smallest_suffix, .remove_largest_suffix, .remove_smallest_prefix,
		.remove_largest_prefix,
		.uppercase_first_char, .uppercase_pattern, .lowercase_first_char, .lowercase_pattern {
			if value := expr.value {
				extract_commands_from_word_string(&value, mut commands, host)?
			}
		}
		.substring {
			extract_commands_from_word_string(&expr.offset, mut commands, host)?
			if length := expr.length {
				extract_commands_from_word_string(&length, mut commands, host)?
			}
		}
		.replace_substring {
			extract_commands_from_word_string(&expr.pattern, mut commands, host)?
			if replacement := expr.replacement {
				extract_commands_from_word_string(&replacement, mut commands, host)?
			}
		}
	}
}

fn extract_commands_from_compound_command(command &CompoundCommand, mut commands []string, host &ParserHost) ?int {
	match command.kind {
		.brace_group, .subshell {
			start := commands.len
			extract_commands_from_compound_list(&command.list, mut commands, host)?
			return start
		}
		.for_clause {
			for word in command.values { extract_commands_from_word(&word, mut commands, host)? }
			start := commands.len
			extract_commands_from_do_group(&command.body, mut commands, host)?
			return start
		}
		.case_clause {
			extract_commands_from_word(&command.value, mut commands, host)?
			start := commands.len
			for entry in command.cases {
				if body := entry.body {
					extract_commands_from_compound_list(&body, mut commands, host)?
				}
			}
			return start
		}
		.if_clause {
			extract_commands_from_compound_list(&command.condition, mut commands, host)?
			start := commands.len
			extract_commands_from_compound_list(&command.body, mut commands, host)?
			for entry in command.elses {
				if condition := entry.condition {
					extract_commands_from_compound_list(&condition, mut commands, host)?
				}
				extract_commands_from_compound_list(&entry.body, mut commands, host)?
			}
			return start
		}
		.while_clause, .until_clause {
			extract_commands_from_compound_list(&command.condition, mut commands, host)?
			start := commands.len
			extract_commands_from_do_group(&command.body, mut commands, host)?
			return start
		}
		.arithmetic_for_clause {
			start := commands.len
			extract_commands_from_do_group(&command.body, mut commands, host)?
			return start
		}
		.arithmetic { return commands.len }
	}
}

fn extract_commands_from_do_group(group &CompoundList, mut commands []string, host &ParserHost) ? {
	extract_commands_from_compound_list(group, mut commands, host)?
}

fn extract_commands_from_function_body(body &FunctionBody, mut commands []string, host &ParserHost) ? {
	start := extract_commands_from_compound_command(&body.compound, mut commands, host)?
	append_compound_redirects(&body.redirects, start, mut commands, host)?
}

fn extract_commands_from_extended_test_expr(expr &ExtendedTestExpr, mut commands []string, host &ParserHost) ? {
	extract_commands_from_extended_test_expr_inner(expr, mut commands, host)?
}

fn extract_commands_from_extended_test_expr_inner(expr &ExtendedTestExpr, mut commands []string, host &ParserHost) ? {
	match expr.kind {
		.not_expr, .parenthesized {
			if expr.children.len != 1 { return none }
			extract_commands_from_extended_test_expr_inner(&expr.children[0], mut commands, host)?
		}
		.and_expr, .or_expr {
			if expr.children.len != 2 { return none }
			extract_commands_from_extended_test_expr_inner(&expr.children[0], mut commands, host)?
			extract_commands_from_extended_test_expr_inner(&expr.children[1], mut commands, host)?
		}
		.unary { extract_commands_from_word(&expr.left, mut commands, host)? }
		.binary {
			extract_commands_from_word(&expr.left, mut commands, host)?
			extract_commands_from_word(&expr.right, mut commands, host)?
		}
	}
}
