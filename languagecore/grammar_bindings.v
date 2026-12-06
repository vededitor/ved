// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

// These are the imported language_core::Grammar construction methods.
// Implementations must consume the old native grammar on both success and error.
pub interface GrammarBindings {
	new_grammar(language NativeLanguage) Grammar
	with_queries(grammar Grammar, queries LanguageQueries, mut config LanguageConfig) !Grammar
	with_override_query(grammar Grammar, source &string, name &LanguageName, overrides &map[string]LanguageConfigOverride, mut brackets BracketsConfig, servers &[]string) !Grammar
	with_highlights_query(grammar Grammar, source &string) !Grammar
	with_runnable_query(grammar Grammar, source &string) !Grammar
	with_outline_query(grammar Grammar, source &string, name &LanguageName) !Grammar
	with_text_object_query(grammar Grammar, source &string, name &LanguageName) !Grammar
	with_debug_variables_query(grammar Grammar, source &string, name &LanguageName) !Grammar
	with_brackets_query(grammar Grammar, source &string, name &LanguageName) !Grammar
	with_indents_query(grammar Grammar, source &string, name &LanguageName) !Grammar
	with_injection_query(grammar Grammar, source &string, name &LanguageName) !Grammar
	with_redaction_query(grammar Grammar, source &string, name &LanguageName) !Grammar
}

struct HighlightsBuild['a] {
	source   &'a string
	bindings &'a GrammarBindings
}

fn (build &HighlightsBuild['a]) apply['a](grammar Grammar) !Grammar {
	return build.bindings.with_highlights_query(grammar, build.source)
}

pub fn (language Language) with_highlights_query['a](source &'a string, bindings &'a GrammarBindings) !Language {
	return language.with_grammar_query(HighlightsBuild['a]{ source: source, bindings: bindings })
}

struct RunnableBuild['a] {
	source   &'a string
	bindings &'a GrammarBindings
}

fn (build &RunnableBuild['a]) apply['a](grammar Grammar) !Grammar {
	return build.bindings.with_runnable_query(grammar, build.source)
}

pub fn (language Language) with_runnable_query['a](source &'a string, bindings &'a GrammarBindings) !Language {
	return language.with_grammar_query(RunnableBuild['a]{ source: source, bindings: bindings })
}

struct OutlineBuild['a] {
	source   &'a string
	bindings &'a GrammarBindings
}

fn (build &OutlineBuild['a]) apply['a](grammar Grammar, name &LanguageName) !Grammar {
	return build.bindings.with_outline_query(grammar, build.source, name)
}

pub fn (language Language) with_outline_query['a](source &'a string, bindings &'a GrammarBindings) !Language {
	return language.with_grammar_query_and_name(OutlineBuild['a]{ source: source, bindings: bindings })
}

struct TextObjectBuild['a] {
	source   &'a string
	bindings &'a GrammarBindings
}

fn (build &TextObjectBuild['a]) apply['a](grammar Grammar, name &LanguageName) !Grammar {
	return build.bindings.with_text_object_query(grammar, build.source, name)
}

pub fn (language Language) with_text_object_query['a](source &'a string, bindings &'a GrammarBindings) !Language {
	return language.with_grammar_query_and_name(TextObjectBuild['a]{ source: source, bindings: bindings })
}

struct DebugVariablesBuild['a] {
	source   &'a string
	bindings &'a GrammarBindings
}

fn (build &DebugVariablesBuild['a]) apply['a](grammar Grammar, name &LanguageName) !Grammar {
	return build.bindings.with_debug_variables_query(grammar, build.source, name)
}

pub fn (language Language) with_debug_variables_query['a](source &'a string, bindings &'a GrammarBindings) !Language {
	return language.with_grammar_query_and_name(DebugVariablesBuild['a]{ source: source, bindings: bindings })
}

struct BracketsBuild['a] {
	source   &'a string
	bindings &'a GrammarBindings
}

fn (build &BracketsBuild['a]) apply['a](grammar Grammar, name &LanguageName) !Grammar {
	return build.bindings.with_brackets_query(grammar, build.source, name)
}

pub fn (language Language) with_brackets_query['a](source &'a string, bindings &'a GrammarBindings) !Language {
	return language.with_grammar_query_and_name(BracketsBuild['a]{ source: source, bindings: bindings })
}

struct IndentsBuild['a] {
	source   &'a string
	bindings &'a GrammarBindings
}

fn (build &IndentsBuild['a]) apply['a](grammar Grammar, name &LanguageName) !Grammar {
	return build.bindings.with_indents_query(grammar, build.source, name)
}

pub fn (language Language) with_indents_query['a](source &'a string, bindings &'a GrammarBindings) !Language {
	return language.with_grammar_query_and_name(IndentsBuild['a]{ source: source, bindings: bindings })
}

struct InjectionBuild['a] {
	source   &'a string
	bindings &'a GrammarBindings
}

fn (build &InjectionBuild['a]) apply['a](grammar Grammar, name &LanguageName) !Grammar {
	return build.bindings.with_injection_query(grammar, build.source, name)
}

pub fn (language Language) with_injection_query['a](source &'a string, bindings &'a GrammarBindings) !Language {
	return language.with_grammar_query_and_name(InjectionBuild['a]{ source: source, bindings: bindings })
}

struct RedactionBuild['a] {
	source   &'a string
	bindings &'a GrammarBindings
}

fn (build &RedactionBuild['a]) apply['a](grammar Grammar, name &LanguageName) !Grammar {
	return build.bindings.with_redaction_query(grammar, build.source, name)
}

pub fn (language Language) with_redaction_query['a](source &'a string, bindings &'a GrammarBindings) !Language {
	return language.with_grammar_query_and_name(RedactionBuild['a]{ source: source, bindings: bindings })
}
