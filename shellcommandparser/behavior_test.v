// vtest vflags: -ownership
module shellcommandparser

// The fixture parser only supplies trees; all traversal, security decisions,
// normalization and fail-closed behavior below are production code.
fn fixture_word(input &string) ![]WordPiece {
	if input.starts_with('broken') { return error('fixture parse failure') }
	if input.starts_with("'") && input.ends_with("'") {
		return [WordPiece{ kind: .single_quoted, text: (*input)[1..input.len - 1].clone(), end: input.len }]
	}
	if input.starts_with('$(') && input.ends_with(')') {
		return [WordPiece{ kind: .command_substitution, text: (*input)[2..input.len - 1].clone(), end: input.len }]
	}
	if input.starts_with('$') {
		return [WordPiece{ kind: .parameter, text: input.clone(), end: input.len }]
	}
	return [WordPiece{ text: input.clone(), end: input.len }]
}

fn fixture_program(input &string) !Program {
	if *input == 'broken' { return error('fixture program failure') }
	parts := input.split(' ')
	mut suffix := []AstItem{}
	mut offset := parts[0].len + 1
	for part in parts[1..] {
		suffix << AstItem{ kind: .word, word: Word{ value: part.clone(), location: SourceLocation{offset, offset + part.len} } }
		offset += part.len + 1
	}
	return Program{
		complete_commands: [CompoundList{
			items: [AndOrList{
				first: Pipeline{
					commands: [
						Command{ kind: .simple, simple: SimpleCommand{ word: Word{ value: parts[0].clone(), location: SourceLocation{0, parts[0].len} }, suffix: suffix } },
					]
				}
			}]
		}]
	}
}

fn fixture_host() ParserHost {
	return ParserHost{ parse_program: fixture_program, parse_word: fixture_word }
}

fn test_missing_parser_fails_closed() {
	host := ParserHost{}
	input := 'rm -rf /'
	assert extract_commands(&input, &host) == none
	assert extract_terminal_command_prefix(&input, &host) == none
	assert validate_terminal_command(&input, &host) == .unsupported
}

fn test_normalized_commands_and_display_prefix() {
	host := fixture_host()
	input := "rm -rf '/'"
	commands := extract_commands(&input, &host) or { panic('extraction') }
	assert commands == ['rm -rf /']
	assert validate_terminal_command(&input, &host) == .safe
	git := 'git status --short'
	prefix := extract_terminal_command_prefix(&git, &host) or { panic('prefix') }
	assert prefix.normalized == 'git status'
	assert prefix.display == 'git status'
	assert prefix.command == 'git'
	assert prefix.subcommand or { '' } == 'status'
	assert prefix.tokens == ['git', 'status']
}

fn test_assignments_redirects_and_empty_bodies() {
	host := fixture_host()
	assignment := Assignment{ name: 'VALUE', value: Word{ value: "'two words'" } }
	raw := Word{ value: "VALUE='two words'" }
	normalized := normalize_assignment_for_command_prefix(&assignment, &raw, &host) or { panic('assignment') }
	assert normalized.text == "VALUE='two words'"
	redirect := IoRedirect{ kind: .file, fd: 2, file_kind: .append, word: Word{ value: "'out file'" } }
	output := normalize_io_redirect(&redirect, &host) or { panic('redirect') }
	assert output.text == '2>> out file'
	null_redirect := IoRedirect{ kind: .file, file_kind: .write, word: Word{ value: '/dev/null' } }
	assert (normalize_io_redirect(&null_redirect, &host) or { panic('null') }).skipped
	mut commands := []string{}
	redirects := [redirect.clone()]
	if _ := append_compound_redirects(&redirects, 0, mut commands, &host) {
		panic('empty redirect body accepted')
	}
}

fn test_nested_substitutions_and_validation_precedence() {
	host := fixture_host()
	word := Word{ value: '$(ls)' }
	mut commands := []string{}
	extract_commands_from_word(&word, mut commands, &host) or { panic('nested extraction') }
	assert commands == ['ls']
	assert word_validation(&word, &host) == .unsafe
	broken := Word{ value: '$(broken)' }
	assert word_validation(&broken, &host) == .unsupported
	assert combine_validations([.unsupported, .safe, .unsafe]) == .unsafe
	assert combine_validations([.unsupported, .safe]) == .unsupported
	assert combine_validations([]) == .safe
}

fn test_parameter_fields_and_arithmetic_failures() {
	host := fixture_host()
	for kind in [ParameterKind.use_default_values, .assign_default_values, .indicate_error,
		.use_alternative_value, .remove_smallest_suffix, .remove_largest_suffix,
		.remove_smallest_prefix, .remove_largest_prefix, .uppercase_first_char, .uppercase_pattern,
		.lowercase_first_char, .lowercase_pattern] {
		expr := ParameterExpr{ kind: kind, value: '$(ls)' }
		mut commands := []string{}
		extract_commands_from_parameter_expr(&expr, mut commands, &host) or { panic('parameter') }
		assert commands == ['ls']
	}
	expr := ParameterExpr{ kind: .replace_substring, pattern: '$(ls)', replacement: '$(echo)' }
	mut commands := []string{}
	extract_commands_from_parameter_expr(&expr, mut commands, &host) or { panic('replace') }
	assert commands == ['ls', 'echo']
	arithmetic := WordPiece{ kind: .arithmetic, text: 'broken arithmetic' }
	if _ := extract_commands_from_word_piece(&arithmetic, mut commands, &host) {
		panic('failed-open arithmetic')
	}
}

fn test_compound_body_order_and_extended_tests() {
	host := fixture_host()
	echo := 'echo'
	ls := 'ls'
	condition := fixture_program(&echo) or { panic(err) }
	body := fixture_program(&ls) or { panic(err) }
	compound := CompoundCommand{
		kind:      .while_clause
		condition: condition.complete_commands[0].clone()
		body:      body.complete_commands[0].clone()
	}
	mut commands := []string{}
	start := extract_commands_from_compound_command(&compound, mut commands, &host) or { panic('compound') }
	assert start == 1
	assert commands == ['echo', 'ls']
	assert compound_command_validation(&compound, &host) == .safe
	expr := ExtendedTestExpr{ kind: .binary, left: Word{ value: '$(echo)' }, right: Word{ value: '$HOME' } }
	assert extended_test_expr_validation(&expr, &host) == .unsafe
	mut nested := []string{}
	extract_commands_from_extended_test_expr(&expr, mut nested, &host) or { panic('test expression') }
	assert nested == ['echo']
}
