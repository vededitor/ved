// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

const empty_prefixes = []string{}

pub fn (scope &'a LanguageScope) path_suffixes['a]() &'a []string {
	return scope.language.get().path_suffixes()
}

pub fn (scope &LanguageScope) language_name() LanguageName { return scope.language.get().name() }

pub fn (scope &'a LanguageScope) collapsed_placeholder['a]() &'a string {
	return &scope.language.get().configuration.collapsed_placeholder
}

pub fn (scope &'a LanguageScope) line_comment_prefixes['a]() &'a []string {
	fallback := &scope.language.get().configuration.line_comments
	if config := scope.config_override() {
		return config.line_comments.as_option(fallback) or { &empty_prefixes }
	}
	return fallback
}

pub fn (scope &'a LanguageScope) block_comment['a]() ?&'a BlockCommentConfig {
	fallback := scope.language.get().configuration.block_comment.get()
	if config := scope.config_override() { return config.block_comment.as_option(fallback) }
	return fallback
}

pub fn (scope &'a LanguageScope) documentation_comment['a]() ?&'a BlockCommentConfig {
	return scope.language.get().configuration.documentation_comment.get()
}

pub fn (scope &'a LanguageScope) unordered_list['a]() &'a []string {
	return &scope.language.get().configuration.unordered_list
}

pub fn (scope &'a LanguageScope) ordered_list['a]() &'a []OrderedListConfig {
	return &scope.language.get().configuration.ordered_list
}

pub fn (scope &'a LanguageScope) task_list['a]() ?&'a TaskListConfig {
	return scope.language.get().configuration.task_list.get()
}

pub fn (scope &'a LanguageScope) rewrap_prefixes['a]() &'a []RegexPattern {
	return &scope.language.get().configuration.rewrap_prefixes
}

pub fn (scope &'a LanguageScope) word_characters['a]() ?&'a []rune {
	fallback := &scope.language.get().configuration.word_characters
	if config := scope.config_override() { return config.word_characters.as_option(fallback) }
	return fallback
}

pub fn (scope &'a LanguageScope) completion_query_characters['a]() ?&'a []rune {
	fallback := &scope.language.get().configuration.completion_query_characters
	if config := scope.config_override() {
		return config.completion_query_characters.as_option(fallback)
	}
	return fallback
}

pub fn (scope &'a LanguageScope) linked_edit_characters['a]() ?&'a []rune {
	fallback := &scope.language.get().configuration.linked_edit_characters
	if config := scope.config_override() {
		return config.linked_edit_characters.as_option(fallback)
	}
	return fallback
}

pub fn (scope &LanguageScope) prefers_label_for_snippet_in_completion() bool {
	if config := scope.config_override() { return config.prefer_label_for_snippet or { false } }
	return false
}

pub fn (scope &'a LanguageScope) brackets['a]() []ScopedBracket['a] {
	mut disabled := []u32{}
	if config := scope.config_override() { disabled = config.disabled_bracket_ixs.clone() }
	defer { release_owned(disabled) }
	mut next_disabled := 0
	pairs := &scope.language.get().configuration.brackets.pairs
	mut result := []ScopedBracket['a]{cap: pairs.len}
	for index in 0 .. pairs.len {
		mut enabled := true
		if next_disabled < disabled.len && index == int(disabled[next_disabled]) {
			next_disabled++
			enabled = false
		}
		result << ScopedBracket['a]{ bracket: &(*pairs)[index], enabled: enabled }
	}
	return result
}

pub fn (scope &LanguageScope) should_autoclose_before(character rune) bool {
	return scope.language.get().should_autoclose_before(character)
}

pub fn (scope &LanguageScope) language_allowed(name &LanguageServerName) bool {
	config := &scope.language.get().configuration
	if config.scope_opt_in_language_servers.contains(name.text) {
		if selected := scope.config_override() {
			return selected.opt_into_language_servers.contains(name.text)
		}
		return false
	}
	return true
}

pub fn (scope &'a LanguageScope) override_name['a]() ?&'a string {
	id := scope.override_id or { return none }
	grammar := scope.language.get().grammar() or { return none }
	if grammar.get().overrides.len == 0 { return none }
	values := &grammar.get().overrides[0].values
	if id !in *values { return none }
	// The language/config is immutable for this entire shared borrow.
	return unsafe { &(*values)[id].name }
}

fn (scope &'a LanguageScope) config_override['a]() ?&'a LanguageConfigOverride {
	id := scope.override_id or { return none }
	grammar := scope.language.get().grammar() or { return none }
	if grammar.get().overrides.len == 0 { return none }
	values := &grammar.get().overrides[0].values
	if id !in *values { return none }
	return unsafe { &(*values)[id].value }
}
