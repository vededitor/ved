// vtest vflags: -ownership
module vscodethemeconverter

fn test_rank_match_preserves_missing_scope_and_weight_order() {
	constant_name := 'constant'
	syntax := syntax_by_name(&constant_name) or { panic('missing constant token') }
	unscoped := TokenColor{}
	assert rank_match(&syntax, &unscoped) == none
	one := TokenColor{scope: TokenScope{values: ['constant.character, constant']}}
	assert rank_match(&syntax, &one)? == 6
	many := TokenColor{scope: TokenScope{many: true, values: ['constant', 'constant, constant.language']}}
	assert rank_match(&syntax, &many)? == 7
	unknown := TokenColor{scope: TokenScope{values: ['constant.unknown']}}
	assert rank_match(&syntax, &unknown)? == 0
}

fn test_rank_match_filters_foreground_and_keeps_last_tie() {
	comment_name := 'comment'
	syntax := syntax_by_name(&comment_name) or { panic('missing comment token') }
	tokens := [
		TokenColor{scope: TokenScope{values: ['comment']}, settings: TokenSettings{foreground: '#111'}},
		TokenColor{scope: TokenScope{values: ['comment']}},
		TokenColor{scope: TokenScope{values: ['comment']}, settings: TokenSettings{foreground: '#333'}},
	]
	assert find_best_token_color_match(&syntax, &tokens) == 2
	assert tokens[2].settings.foreground? == '#333'
}

fn test_rank_match_trims_unicode_whitespace_and_preserves_internal_spaces() {
	name := 'emphasis.strong'
	syntax := syntax_by_name(&name) or { panic('missing emphasis token') }
	token := TokenColor{scope: TokenScope{values: [
		'\u00a0markup.bold\u2003,\u3000markup.italic markup.bold\u0085,markup.bold  markup.italic',
	]}}
	assert rank_match(&syntax, &token)? == 7
}
