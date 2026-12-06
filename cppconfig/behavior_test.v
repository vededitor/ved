module cppconfig

fn fixture_file(path &string) ?GrammarFile {
	assert *path == 'cpp/semantic_token_rules.json'
	return GrammarFile{data: '[/* rules */ {"token_type":"type"}]'.bytes()}
}

fn fixture_parser(text &string) !SemanticTokenRules {
	assert *text == '[/* rules */ {"token_type":"type"}]'
	return SemanticTokenRules{rules: [SemanticTokenRule{
		token_type: 'type'.to_owned()
		token_modifiers: ['declaration'.to_owned()]
		style: ['type'.to_owned()]
	}]}
}

fn invalid_utf8_file(_ &string) ?GrammarFile {
	return GrammarFile{data: [u8(0xff)]}
}

fn invalid_json(_ &string) !SemanticTokenRules {
	return error('expected array')
}

fn test_semantic_token_rules_borrows_valid_utf8_and_moves_parsed_rules() {
	host := Host{get_file: fixture_file, parse_json_with_comments: fixture_parser}
	rules := semantic_token_rules(&host)
	assert rules.rules.len == 1
	assert rules.rules[0].token_type or { '' } == 'type'
	assert rules.rules[0].token_modifiers == ['declaration']
	assert rules.rules[0].style == ['type']
	copy := rules.clone()
	assert copy.rules.len == rules.rules.len
}

fn test_missing_asset_utf8_and_parser_errors_are_distinct() {
	if _ := try_semantic_token_rules(&Host{}) {
		assert false
	} else {
		assert err.msg() == 'missing cpp/semantic_token_rules.json'
	}
	if _ := try_semantic_token_rules(&Host{get_file: invalid_utf8_file}) {
		assert false
	} else {
		assert err.msg() == 'invalid utf-8 in semantic_token_rules'
	}
	if _ := try_semantic_token_rules(&Host{get_file: fixture_file, parse_json_with_comments: invalid_json}) {
		assert false
	} else {
		assert err.msg() == 'failed to parse cpp semantic_token_rules.json: expected array'
	}
}
