// SPDX-License-Identifier: GPL-3.0-or-later
module migrator

pub struct Host {
pub:
	patterns          fn (&MigrationType) !MigrationPatterns       = missing_patterns
	compile_query     fn (&QueryDefinition, &string) !NativeHandle = missing_compile_query
	new_parser        fn () !NativeHandle                                                    = missing_new_parser
	set_json_language fn (&NativeHandle) !                                                   = missing_set_json_language
	parse_tree        fn (&NativeHandle, &string) !ParsedTree                                = missing_parse_tree
	query_matches     fn (&NativeHandle, &NativeHandle, &string) !MatchBatch                 = missing_query_matches
	pattern_edit      fn (&string, &QueryMatch, &NativeHandle, &MigrationPattern) !EditBatch = missing_pattern_edit
	infer_indent      fn (&string) int                                    = missing_infer_indent
	parse_json        fn (&string) !JsonDocument                          = missing_parse_json
	apply_json        fn (&MigrationType, mut JsonDocument) !             = missing_apply_json
	update_json       fn (mut JsonUpdate, &JsonDocument, &JsonDocument) ! = missing_update_json
	log_unchanged     fn (&EditBatch) = log_unchanged_edits
}

fn missing_patterns(_ &MigrationType) !MigrationPatterns {
	return error('missing migrator::migrations pattern-table adapter')
}

fn missing_compile_query(_ &QueryDefinition, _ &string) !NativeHandle {
	return error('missing tree_sitter::Query::new adapter')
}

fn missing_new_parser() !NativeHandle { return error('missing tree_sitter::Parser::new adapter') }

fn missing_set_json_language(_ &NativeHandle) ! {
	return error('missing tree-sitter JSON language adapter')
}

fn missing_parse_tree(_ &NativeHandle, _ &string) !ParsedTree {
	return error('missing tree_sitter::Parser::parse adapter')
}

fn missing_query_matches(_ &NativeHandle, _ &NativeHandle, _ &string) !MatchBatch {
	return error('missing tree_sitter::QueryCursor adapter')
}

fn missing_pattern_edit(_ &string, _ &QueryMatch, _ &NativeHandle, _ &MigrationPattern) !EditBatch {
	return error('missing sibling tree migration callback adapter')
}

fn missing_infer_indent(_ &string) int {
	panic('missing settings_json::infer_json_indent_size adapter')
}

fn missing_parse_json(_ &string) !JsonDocument {
	return error('missing settings_json::parse_json_with_comments adapter')
}

fn missing_apply_json(_ &MigrationType, mut _ JsonDocument) ! {
	return error('missing sibling JSON migration callback adapter')
}

fn missing_update_json(mut _ JsonUpdate, _ &JsonDocument, _ &JsonDocument) ! {
	return error('missing settings_json::update_value_in_json_text adapter')
}

fn log_unchanged_edits(edits &EditBatch) {
	eprintln('Edits computed for configuration migration do not cause a change: ${edits.values}')
}
