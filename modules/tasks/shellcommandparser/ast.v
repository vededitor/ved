// SPDX-License-Identifier: GPL-3.0-or-later
// Typed brush_parser boundary used by the source-local traversal translation.
module shellcommandparser

pub struct TerminalCommandPrefix implements IClone {
pub:
	normalized string
	display    string
	tokens     []string
	command    string
	subcommand ?string
}

pub enum TerminalCommandValidation {
	safe
	unsafe
	unsupported
}

// The brush parser is not yet ported. Adapters must return owned ASTs and word
// pieces. Missing services return errors, causing public decisions to fail
// closed as Unsupported/none, exactly like a Rust parser failure.
pub struct ParserHost {
pub:
	parse_program fn (&string) !Program     = missing_program_parser
	parse_word    fn (&string) ![]WordPiece = missing_word_parser
}

fn missing_program_parser(_ &string) !Program {
	return error('missing brush_parser::Parser::parse_program adapter')
}

fn missing_word_parser(_ &string) ![]WordPiece {
	return error('missing brush_parser::word::parse adapter')
}

pub struct Word implements IClone {
pub:
	value    string
	location ?SourceLocation
}

pub struct SourceLocation {
pub:
	start int
	end   int
}

pub enum PieceKind {
	text
	single_quoted
	ansi_c_quoted
	escape
	double_quoted
	gettext_double_quoted
	tilde
	parameter
	command_substitution
	backquoted_substitution
	arithmetic
}

pub struct WordPiece implements IClone {
pub:
	kind      PieceKind
	text      string
	start     int
	end       int
	children  []WordPiece
	parameter ParameterExpr
}

pub enum ParameterKind {
	parameter
	parameter_length
	transform
	variable_names
	member_keys
	use_default_values
	assign_default_values
	indicate_error
	use_alternative_value
	remove_smallest_suffix
	remove_largest_suffix
	remove_smallest_prefix
	remove_largest_prefix
	uppercase_first_char
	uppercase_pattern
	lowercase_first_char
	lowercase_pattern
	substring
	replace_substring
}

pub struct ParameterExpr implements IClone {
pub:
	kind        ParameterKind
	value       ?string
	offset      string
	length      ?string
	pattern     string
	replacement ?string
}

pub struct Program implements IClone {
pub:
	complete_commands []CompoundList
}

pub struct CompoundList implements IClone {
pub:
	items []AndOrList
}

pub struct AndOrList implements IClone {
pub:
	first      Pipeline
	additional []Pipeline
}

pub struct Pipeline implements IClone {
pub:
	commands []Command
}

pub enum CommandKind {
	simple
	compound
	function
	extended_test
}

pub struct Command implements IClone {
pub:
	kind          CommandKind
	simple        SimpleCommand
	compound      CompoundCommand
	redirects     []IoRedirect
	function_body FunctionBody
	test_expr     ExtendedTestExpr
}

pub struct SimpleCommand implements IClone {
pub:
	prefix []AstItem
	word   ?Word
	suffix []AstItem
}

pub enum ItemKind {
	redirect
	word
	assignment
	process_substitution
}

pub struct AstItem implements IClone {
pub:
	kind       ItemKind
	word       Word
	redirect   IoRedirect
	assignment Assignment
	subshell   CompoundList
}

pub struct Assignment implements IClone {
pub:
	name     string
	append   bool
	is_array bool
	value    Word
	words    []ArrayAssignment
}

pub struct ArrayAssignment implements IClone {
pub:
	key   ?Word
	value Word
}

pub enum RedirectKind {
	file
	here_document
	here_string
	output_and_error
}

pub enum FileRedirectKind {
	read
	write
	append
	read_and_write
	clobber
	duplicate_input
	duplicate_output
}

pub enum RedirectTarget {
	filename
	process_substitution
	duplicate
	other
}

pub struct IoRedirect implements IClone {
pub:
	kind               RedirectKind
	fd                 ?int
	file_kind          FileRedirectKind
	target             RedirectTarget
	word               Word
	subshell           CompoundList
	requires_expansion bool
	append             bool
}

pub enum CompoundKind {
	brace_group
	subshell
	for_clause
	case_clause
	if_clause
	while_clause
	until_clause
	arithmetic_for_clause
	arithmetic
}

pub struct CompoundCommand implements IClone {
pub:
	kind      CompoundKind
	list      CompoundList
	condition CompoundList
	body      CompoundList
	values    []Word
	value     Word
	cases     []CaseItem
	elses     []ElseItem
}

pub struct CaseItem implements IClone {
pub:
	body     ?CompoundList
	patterns []Word
}

pub struct ElseItem implements IClone {
pub:
	condition ?CompoundList
	body      CompoundList
}

pub struct FunctionBody implements IClone {
pub:
	compound  CompoundCommand
	redirects []IoRedirect
}

pub enum TestExprKind {
	not_expr
	parenthesized
	and_expr
	or_expr
	unary
	binary
}

pub struct ExtendedTestExpr implements IClone {
pub:
	kind TestExprKind
	// Not/parenthesized have one child, and/or have two. A malformed adapter
	// tree is rejected rather than indexed unchecked.
	children []ExtendedTestExpr
	left     Word
	right    Word
}

struct NormalizedAssignment {
	text    string
	skipped bool
}

struct RedirectNormalization {
	text    string
	skipped bool
}
