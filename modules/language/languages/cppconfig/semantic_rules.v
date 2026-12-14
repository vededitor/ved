module cppconfig

import encoding.utf8

// External grammars/settings boundaries. The caller supplies the asset loader
// and JSON-with-comments parser; absent integrations fail explicitly.
pub struct Host {
pub:
	get_file fn (&string) ?GrammarFile = unavailable_file
	parse_json_with_comments fn (&string) !SemanticTokenRules = unavailable_parser
}

pub struct GrammarFile implements IClone {
pub:
	data []u8
}

pub struct Rgba {
pub:
	r f32
	g f32
	b f32
	a f32
}

pub type SemanticTokenColorOverride = Rgba | bool

pub enum SemanticTokenFontWeight {
	normal
	bold
}

pub enum SemanticTokenFontStyle {
	normal
	italic
}

pub struct SemanticTokenRule implements IClone {
pub:
	token_type ?string
	token_modifiers []string
	style []string
	foreground_color ?Rgba
	background_color ?Rgba
	underline ?SemanticTokenColorOverride
	strikethrough ?SemanticTokenColorOverride
	font_weight ?SemanticTokenFontWeight
	font_style ?SemanticTokenFontStyle
}

pub struct SemanticTokenRules implements IClone {
pub:
	rules []SemanticTokenRule
}

fn unavailable_file(_ &string) ?GrammarFile {
	return none
}

fn unavailable_parser(_ &string) !SemanticTokenRules {
	return error('settings JSON-with-comments parser is not installed')
}

// The fallible boundary exposes the three distinct expect failures for hosts
// that report configuration errors. semantic_token_rules retains Rust's panic.
pub fn try_semantic_token_rules(host &Host) !SemanticTokenRules {
	path := 'cpp/semantic_token_rules.json'
	content := host.get_file(&path) or {
		return error('missing cpp/semantic_token_rules.json')
	}
	view := utf8.view(&content.data) or {
		return error('invalid utf-8 in semantic_token_rules')
	}
	json := view.str()
	return host.parse_json_with_comments(&json) or {
		return error('failed to parse cpp semantic_token_rules.json: ${err.msg()}')
	}
}

pub fn semantic_token_rules(host &Host) SemanticTokenRules {
	return try_semantic_token_rules(host) or { panic(err.msg()) }
}
