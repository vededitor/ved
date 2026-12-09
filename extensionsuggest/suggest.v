// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/extension_suggest/src/extension_suggest.rs.
module extensionsuggest

import sync.arc

// The Rust OnceLock is an explicit immutable registry in this port. A host
// constructs it once and shares a borrowed registry for lookups. Each suffix
// for one extension shares the same Arc allocation, exactly as in the source.
pub struct Registry implements Owned {
	suggestions map[string]arc.Arc[string]
}
pub fn suggested_extensions() Registry {
	mut suggestions := map[string]arc.Arc[string]{}
	groups := suffix_groups()
	for group in groups {
		name := arc.new(group.extension_id.clone())
		for suffix in group.suffixes { suggestions[suffix.clone()] = name.clone() }
	}
	return Registry{suggestions: suggestions}
}
pub struct SuggestedExtension implements Owned {
pub:
	extension_id arc.Arc[string]
	file_name_or_extension arc.Arc[string]
}
pub fn (suggestion &SuggestedExtension) clone() SuggestedExtension {
	return SuggestedExtension{extension_id: suggestion.extension_id.clone(), file_name_or_extension: suggestion.file_name_or_extension.clone()}
}
fn file_name(path &string) ?string {
	if path.len == 0 { return none }
	// RelPath uses slash-separated, normalized relative paths, including on Windows.
	mut end := path.len
	for end > 0 && (*path)[end - 1] == `/` { end-- }
	if end == 0 { return none }
	mut start := end
	for start > 0 && (*path)[start - 1] != `/` { start-- }
	name := (*path)[start..end]
	if name == '.' || name == '..' { return none }
	return name
}
/// Returns the suggested extension for a normalized relative path.
pub fn (registry &Registry) suggest_extension(path &string) ?SuggestedExtension {
	name := file_name(path) or { return none }
	// We suggest against file names first: these matches are more specific than
	// suggestions based on a file extension.
	if suggestion := registry.suggestions[name] {
		return SuggestedExtension{extension_id: suggestion.clone(), file_name_or_extension: arc.new(name.clone())}
	}
	if dot := name.last_index('.') {
		// A leading dot alone denotes a dotfile, not a filename extension.
		if dot == 0 { return none }
		extension := name[dot + 1..]
		if suggestion := registry.suggestions[extension] {
			return SuggestedExtension{extension_id: suggestion.clone(), file_name_or_extension: arc.new(extension)}
		}
	}
	return none
}
pub struct LanguageAdditionSuggestion implements IClone {
pub:
	extension_id string
	languages []string
	title string
	description string
	docs_url string
	install_message string
}
pub fn additional_suggestion_for_language(language_name &string) ?LanguageAdditionSuggestion {
	languages := ['Angular', 'Blade', 'CSS', 'Django', 'ERB', 'Elixir', 'HEEx', 'HTML', 'HTML+ERB', 'JavaScript', 'Jinja2', 'LESS', 'Liquid', 'Nunjucks', 'PHP', 'SCSS', 'Statamic Antlers', 'TSX', 'Twig', 'Vue.js']
	if *language_name !in languages { return none }
	return LanguageAdditionSuggestion{
		extension_id: 'emmet'
		languages: languages
		title: 'Emmet is available for this file'
		description: 'Emmet expands abbreviations such as `ul>li*3` into HTML and `m10` into CSS.'
		docs_url: 'https://zed.dev/docs/languages/emmet'
		install_message: 'Install Emmet'
	}
}
