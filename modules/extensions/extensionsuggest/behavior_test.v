// vtest vflags: -ownership
module extensionsuggest

import sync.arc

fn test_all_suffixes_and_table_uniqueness() {
	registry := suggested_extensions()
	groups := suffix_groups()
	mut seen := map[string]bool{}
	mut previous := ''
	mut count := 0
	for group in groups {
		assert previous < group.extension_id
		previous = group.extension_id.clone()
		for suffix in group.suffixes {
			assert suffix !in seen
			seen[suffix.clone()] = true
			path := 'dir/${suffix}'
			value := registry.suggest_extension(&path) or { panic(suffix) }
			assert *value.extension_id.get() == group.extension_id
			count++
		}
	}
	assert count == 251 && groups.len == 69
}
fn test_filename_precedence_and_shared_extension_owner() {
	registry := suggested_extensions()
	first_path := 'Cargo.lock'
	second_path := 'some/file.toml'
	first := registry.suggest_extension(&first_path) or { panic('Cargo.lock') }
	second := registry.suggest_extension(&second_path) or { panic('toml') }
	assert *first.file_name_or_extension.get() == 'Cargo.lock'
	assert *second.file_name_or_extension.get() == 'toml'
	assert arc.ptr_eq(&first.extension_id, &second.extension_id)
	copy := first.clone()
	assert arc.ptr_eq(&first.extension_id, &copy.extension_id)
	unknown := '.unknown'
	assert registry.suggest_extension(&unknown) == none
	case_sensitive := 'file.TOML'
	assert registry.suggest_extension(&case_sensitive) == none
	compose := 'docker-compose.yml'
	assert *(registry.suggest_extension(&compose) or { panic('compose') }).extension_id.get() == 'dockerfile'
}
fn test_additional_language_suggestion_exact_match() {
	language := 'HTML'
	value := additional_suggestion_for_language(&language) or { panic('HTML') }
	assert value.extension_id == 'emmet' && value.languages.len == 20
	assert value.docs_url == 'https://zed.dev/docs/languages/emmet'
	unknown := 'html'
	assert additional_suggestion_for_language(&unknown) == none
}
