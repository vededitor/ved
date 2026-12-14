// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

import sync
import sync.stdatomic

__global next_language_identity u64 = 0
__global next_highlight_generation u64 = 1

pub fn to_settings_soft_wrap(value SoftWrap) SettingsSoftWrap {
	return match value {
		.none { .none }
		.prefer_line { .prefer_line }
		.editor_width { .editor_width }
		.bounded { .bounded }
	}
}

pub fn new_language(config LanguageConfig, native ?NativeLanguage, bindings &GrammarBindings) Language {
	return language_with_id(LanguageId{ value: stdatomic.fetch_add_u64(&next_language_identity, 1) }, config, native, bindings)
}

pub fn text_language(config LanguageConfig) Language {
	return Language{ identity: LanguageId{ value: stdatomic.fetch_add_u64(&next_language_identity, 1) }, configuration: config }
}

pub fn language_with_id(id LanguageId, config LanguageConfig, native ?NativeLanguage, bindings &GrammarBindings) Language {
	mut result := Language{ identity: id, configuration: config }
	if value := native { result.grammars << share_grammar(bindings.new_grammar(value)) }
	return result
}

pub fn (language &Language) id() LanguageId { return language.identity }

pub fn (language Language) with_context_provider(provider ?Shared[ContextProvider]) Language {
	mut result := language
	result.context_providers = []Shared[ContextProvider]{}
	if value := provider { result.context_providers << value }
	return result
}

pub fn (language Language) with_toolchain_lister(provider ?Shared[ToolchainLister]) Language {
	mut result := language
	result.toolchains = []Shared[ToolchainLister]{}
	if value := provider { result.toolchains << value }
	return result
}

pub fn (language Language) with_manifest(name ?ManifestName) Language {
	mut result := language
	result.manifest_name = OptionalValue[ManifestName]{}
	if value := name { result.manifest_name = some_value(value) }
	return result
}

pub fn (language Language) with_queries(queries LanguageQueries, bindings &GrammarBindings) !Language {
	mut result := language
	if result.grammars.len > 0 {
		owner := result.grammars.pop()
		value := owner.take() or {
			result.drop()
			release_owned(queries)
			return err
		}
		updated := bindings.with_queries(value, queries, mut result.configuration) or {
			result.drop()
			return err
		}
		result.grammars << share_grammar(updated)
	} else {
		release_owned(queries)
	}
	return result
}

fn (language Language) with_grammar_query[B](build B) !Language {
	mut result := language
	defer { release_owned[B](build) }
	if result.grammars.len > 0 {
		owner := result.grammars.pop()
		value := owner.take() or {
			result.drop()
			return err
		}
		updated := build.apply(value) or {
			result.drop()
			return err
		}
		result.grammars << share_grammar(updated)
	}
	return result
}

fn (language Language) with_grammar_query_and_name[B](build B) !Language {
	mut result := language
	defer { release_owned[B](build) }
	if result.grammars.len > 0 {
		owner := result.grammars.pop()
		value := owner.take() or {
			result.drop()
			return err
		}
		updated := build.apply(value, &result.configuration.name) or {
			result.drop()
			return err
		}
		result.grammars << share_grammar(updated)
	}
	return result
}

pub fn (language Language) with_override_query(source &string, bindings &GrammarBindings) !Language {
	mut result := language
	if result.grammars.len > 0 {
		owner := result.grammars.pop()
		value := owner.take() or {
			result.drop()
			return err
		}
		updated := bindings.with_override_query(value, source, &result.configuration.name,
			&result.configuration.overrides, mut result.configuration.brackets,
			&result.configuration.scope_opt_in_language_servers) or {
			result.drop()
			return err
		}
		result.grammars << share_grammar(updated)
	}
	return result
}

pub fn (language &Language) name() LanguageName { return language.configuration.name.clone() }

pub fn (language &'a Language) manifest['a]() ?&'a ManifestName {
	return language.manifest_name.get()
}

pub fn (language &Language) code_fence_block_name() Shared[string] {
	if name := language.configuration.code_fence_block_name { return shared(name.clone()) }
	return shared(language.configuration.name.text.to_lower())
}

pub fn (language &Language) matches_kernel_language(name &string) bool {
	lower := name.to_lower()
	mut fence := language.code_fence_block_name()
	defer {
		fence.drop()
		release_owned(lower)
	}
	if fence.get().to_lower() == lower { return true }
	if language.configuration.name.text.to_lower() == lower { return true }
	for alias in language.configuration.kernel_language_names {
		if alias.to_lower() == lower { return true }
	}
	return false
}

pub fn (language &Language) context_provider() ?Shared[ContextProvider] {
	if language.context_providers.len == 0 { return none }
	return language.context_providers[0].clone()
}

pub fn (language &Language) toolchain_lister() ?Shared[ToolchainLister] {
	if language.toolchains.len == 0 { return none }
	return language.toolchains[0].clone()
}

pub fn (language &'a Language) path_suffixes['a]() &'a []string {
	return &language.configuration.matcher.path_suffixes
}

pub fn (language &Language) should_autoclose_before(character rune) bool {
	return rune_is_whitespace(character) || language.configuration.autoclose_before.runes().contains(character)
}

fn rune_is_whitespace(character rune) bool {
	return character in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (character >= 0x2000 && character <= 0x200a)
}

pub fn (language &Language) set_theme(theme &SyntaxTheme) {
	if language.grammars.len == 0 { return }
	grammar := language.grammars[0].get()
	if grammar.highlights.len == 0 { return }
	mut guard := grammar.highlight_map.lock()
	defer { guard.drop() }
	guard.replace(build_highlight_map(&grammar.highlights[0].query.get().capture_names, theme))
}

pub fn (language &'a Language) grammar['a]() ?&'a SharedGrammar {
	if language.grammars.len == 0 { return none }
	return &language.grammars[0]
}

pub fn default_scope(language &Shared[Language]) LanguageScope {
	return LanguageScope{ language: language.clone() }
}

pub fn (language &Language) lsp_id() string { return language.configuration.name.lsp_id() }

pub fn (language &Language) snippet_scope_id() string {
	return language.configuration.name.snippet_scope_id()
}

pub fn (language &'a Language) prettier_parser_name['a]() ?&'a string {
	return language.configuration.prettier_parser_name.get()
}

pub fn (language &'a Language) config['a]() &'a LanguageConfig { return &language.configuration }

pub interface LanguageHasher {
mut:
	write_u64(value u64)
}

pub fn (language &Language) hash(mut state LanguageHasher) {
	state.write_u64(language.identity.value)
}

pub fn (language &Language) equals(other &Language) bool {
	return language.identity.value == other.identity.value
}

pub fn (language &Language) str() string {
	return 'Language { name: "${language.configuration.name.text}" }'
}

pub fn build_highlight_map(names &[]string, theme &SyntaxTheme) HighlightMap {
	mut ids := map[u32]u32{}
	for index, name in names { if id := theme.highlight_id(name) { ids[u32(index)] = id } }
	return HighlightMap{ ids: ids, generation: stdatomic.fetch_add_u64(&next_highlight_generation, 1) }
}

// Reusable plain text grammar/configuration. The shared singleton is lazily
// initialized under a native mutex, matching LazyLock's one-time publication.
__global plain_text_mutex sync.Mutex
__global plain_text_language []Shared[Language]

fn init() { plain_text_mutex.init() }

pub fn plain_text() Shared[Language] {
	plain_text_mutex.lock()
	defer { plain_text_mutex.unlock() }
	if plain_text_language.len == 0 {
		mut pairs := []BracketPair{}
		for pair in [['(', ')'], ['[', ']'], ['{', '}'], ['"', '"'], ["'", "'"]] {
			pairs << BracketPair{ start: pair[0].clone(), end: pair[1].clone(), close: true, surround: true }
		}
		plain_text_language << shared(Language{
			identity:      LanguageId{ value: stdatomic.fetch_add_u64(&next_language_identity, 1) }
			configuration: LanguageConfig{
				name:             LanguageName{ text: 'Plain Text' }
				soft_wrap:        .editor_width
				autoclose_before: ')]}'
				matcher:          LanguageMatcher{ path_suffixes: ['txt'], modeline_aliases: [
					'text',
					'txt',
				] }
				brackets:         BracketsConfig{ pairs: pairs }
			}
		})
	}
	return plain_text_language[0].clone()
}
