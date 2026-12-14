module vscodethemeconverter

import unicode as unicode_props

// Supporting adapter for vscode/syntax.rs at the same pinned Rust revision.
// This supplies its 39-token order, exact matching weights and fallback table.
struct SyntaxToken {
	name      string
	scopes    []string
	fallbacks []string
}

fn syntax_catalog() []SyntaxToken {
	return [
		SyntaxToken{ name: 'attribute', scopes: ['entity.other.attribute-name'], fallbacks: []string{} },
		SyntaxToken{ name: 'boolean', scopes: ['constant.language'], fallbacks: []string{} },
		SyntaxToken{ name: 'comment', scopes: ['comment'], fallbacks: []string{} },
		SyntaxToken{ name: 'comment.doc', scopes: ['comment.block.documentation'], fallbacks: ['comment'] },
		SyntaxToken{ name: 'constant', scopes: ['constant', 'constant.language', 'constant.character'], fallbacks: []string{} },
		SyntaxToken{ name: 'constructor', scopes: ['entity.name.tag',
			'entity.name.function.definition.special.constructor'], fallbacks: []string{} },
		SyntaxToken{ name: 'embedded', scopes: ['meta.embedded'], fallbacks: []string{} },
		SyntaxToken{ name: 'emphasis', scopes: ['markup.italic'], fallbacks: []string{} },
		SyntaxToken{ name: 'emphasis.strong', scopes: ['markup.bold', 'markup.italic markup.bold',
			'markup.bold markup.italic'], fallbacks: []string{} },
		SyntaxToken{ name: 'enum', scopes: ['support.type.enum'], fallbacks: []string{} },
		SyntaxToken{ name: 'function', scopes: ['entity.function', 'entity.name.function',
			'variable.function'], fallbacks: []string{} },
		SyntaxToken{ name: 'hint', scopes: []string{}, fallbacks: []string{} },
		SyntaxToken{ name: 'keyword', scopes: ['keyword', 'keyword.other.fn.rust', 'keyword.control',
			'keyword.control.fun', 'keyword.control.class', 'punctuation.accessor', 'entity.name.tag'], fallbacks: []string{} },
		SyntaxToken{ name: 'label', scopes: ['label', 'entity.name', 'entity.name.import',
			'entity.name.package'], fallbacks: []string{} },
		SyntaxToken{ name: 'link_text', scopes: ['markup.underline.link', 'string.other.link'], fallbacks: []string{} },
		SyntaxToken{ name: 'link_uri', scopes: ['markup.underline.link', 'string.other.link'], fallbacks: []string{} },
		SyntaxToken{ name: 'number', scopes: ['constant.numeric', 'number'], fallbacks: ['constant'] },
		SyntaxToken{ name: 'operator', scopes: ['operator', 'keyword.operator'], fallbacks: []string{} },
		SyntaxToken{ name: 'predictive', scopes: []string{}, fallbacks: []string{} },
		SyntaxToken{ name: 'preproc', scopes: ['preproc', 'meta.preprocessor',
			'punctuation.definition.preprocessor'], fallbacks: []string{} },
		SyntaxToken{ name: 'primary', scopes: []string{}, fallbacks: []string{} },
		SyntaxToken{ name: 'property', scopes: ['variable.member', 'support.type.property-name',
			'variable.object.property', 'variable.other.field'], fallbacks: []string{} },
		SyntaxToken{ name: 'punctuation', scopes: ['punctuation', 'punctuation.section',
			'punctuation.accessor', 'punctuation.separator', 'punctuation.definition.tag'], fallbacks: []string{} },
		SyntaxToken{ name: 'punctuation.bracket', scopes: ['punctuation.bracket',
			'punctuation.definition.tag.begin', 'punctuation.definition.tag.end'], fallbacks: ['punctuation'] },
		SyntaxToken{ name: 'punctuation.delimiter', scopes: ['punctuation.delimiter',
			'punctuation.separator', 'punctuation.terminator'], fallbacks: ['punctuation'] },
		SyntaxToken{ name: 'punctuation.list_marker', scopes: ['markup.list punctuation.definition.list.begin'], fallbacks: ['punctuation'] },
		SyntaxToken{ name: 'punctuation.special', scopes: ['punctuation.special'], fallbacks: ['punctuation'] },
		SyntaxToken{ name: 'string', scopes: ['string'], fallbacks: []string{} },
		SyntaxToken{ name: 'string.escape', scopes: ['string.escape', 'constant.character',
			'constant.other'], fallbacks: ['string'] },
		SyntaxToken{ name: 'string.regex', scopes: ['string.regex'], fallbacks: ['string'] },
		SyntaxToken{ name: 'string.special', scopes: ['string.special', 'constant.other.symbol'], fallbacks: ['string'] },
		SyntaxToken{ name: 'string.special.symbol', scopes: ['string.special.symbol',
			'constant.other.symbol'], fallbacks: ['string'] },
		SyntaxToken{ name: 'tag', scopes: ['tag', 'entity.name.tag', 'meta.tag.sgml'], fallbacks: []string{} },
		SyntaxToken{ name: 'text.literal', scopes: ['text.literal', 'string'], fallbacks: []string{} },
		SyntaxToken{ name: 'title', scopes: ['title', 'entity.name'], fallbacks: []string{} },
		SyntaxToken{ name: 'type', scopes: ['entity.name.type', 'entity.name.type.primitive',
			'entity.name.type.numeric', 'keyword.type', 'support.type', 'support.type.primitive',
			'support.class'], fallbacks: []string{} },
		SyntaxToken{ name: 'variable', scopes: ['variable', 'variable.language', 'variable.member',
			'variable.parameter', 'variable.parameter.function-call'], fallbacks: []string{} },
		SyntaxToken{ name: 'variable.special', scopes: ['variable.special', 'variable.member',
			'variable.annotation', 'variable.language'], fallbacks: ['variable'] },
		SyntaxToken{ name: 'variant', scopes: ['variant'], fallbacks: []string{} },
	]
}

fn syntax_by_name(name &string) ?SyntaxToken {
	for token in syntax_catalog() {
		if token.name == *name { return token }
	}
	return none
}

// Rust str::trim recognizes Unicode whitespace on both edges.
fn trimmed_scope(part &string) string {
	if part.is_pure_ascii() { return part.trim_space() }
	chars := part.runes()
	mut start := 0
	mut end := chars.len
	for start < end && unicode_props.is_space(chars[start]) { start++ }
	for end > start && unicode_props.is_space(chars[end - 1]) { end-- }
	return chars[start..end].string()
}

// Match the comma-separated scopes after trimming whitespace. A scope-less
// entry is not a candidate; an empty or unmatched scope has rank zero.
fn rank_match(syntax &SyntaxToken, token &TokenColor) ?int {
	scope := token.scope or { return none }
	mut candidates := map[string]bool{}
	for candidate in scope.values {
		for part in candidate.split(',') {
			candidates[trimmed_scope(&part)] = true
		}
	}
	mut rank := 0
	for scope_index in 0 .. syntax.scopes.len {
		// Assign each entry a weight that is inversely proportional to its
		// position in the list.
		//
		// Entries towards the front are weighted higher than those towards the end.
		weight := syntax.scopes.len - scope_index
		if syntax.scopes[scope_index] in candidates { rank += 1 + weight }
	}
	return rank
}

// The winning index is tied to the caller's array. The converter borrows the
// entry using that index rather than returning a pointer to a temporary clone.
fn find_best_token_color_match(syntax &SyntaxToken, tokens &[]TokenColor) int {
	mut best_index := -1
	mut best_rank := 0
	for index in 0 .. tokens.len {
		token := &(*tokens)[index]
		if token.settings.foreground == none { continue }
		rank := rank_match(syntax, token) or { continue }
		// Rust max_by_key selects the last entry when ranks tie.
		if rank > 0 && rank >= best_rank {
			best_rank = rank
			best_index = index
		}
	}
	return best_index
}
