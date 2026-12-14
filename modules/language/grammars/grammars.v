// Zed crates/grammars/src/grammars.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module grammars

import modules.language.languageconfig
import modules.language.languagegrammar
import encoding.utf8.validate

// Dev builds read the checkout's query files at runtime instead of embedding
// them; see the assets crate for the rationale.
// The missing asset host selects checkout or embedded data, excludes *.rs,
// and resolves paths relative to crates/grammars/src.
pub interface GrammarDir {
	get(path &string) ?[]u8
	paths() []string
}

// Native tree-sitter functions are provided by the linked grammar library.
// Each returned Language owns a shared native lease.
pub interface NativeGrammarHost {
	language(symbol &string) !languagegrammar.Language
}

pub struct NativeGrammar {
pub:
	name string
	language languagegrammar.Language
}

// Register all built-in native tree-sitter grammars with the provided registration function.
// Each grammar is registered as a (name, tree-sitter LanguageFn) pair.
// This must be called before loading language configs/queries.
// Call only when the load-grammars feature is enabled.
pub fn native_grammars(host &NativeGrammarHost) ![]NativeGrammar {
	names := ['bash', 'c', 'cpp', 'css', 'diff', 'go', 'gomod', 'gowork',
		'jsdoc', 'json', 'jsonc', 'markdown', 'markdown-inline', 'python',
		'regex', 'rust', 'tsx', 'typescript', 'yaml', 'gitcommit']
	symbols := ['tree_sitter_bash', 'tree_sitter_c', 'tree_sitter_cpp',
		'tree_sitter_css', 'tree_sitter_diff', 'tree_sitter_go',
		'tree_sitter_go_mod', 'tree_sitter_gowork', 'tree_sitter_jsdoc',
		'tree_sitter_json', 'tree_sitter_json', 'tree_sitter_markdown',
		'tree_sitter_markdown_inline', 'tree_sitter_python', 'tree_sitter_regex',
		'tree_sitter_rust', 'tree_sitter_tsx', 'tree_sitter_typescript',
		'tree_sitter_yaml', 'tree_sitter_gitcommit']
	mut result := []NativeGrammar{cap: names.len}
	for i in 0 .. names.len {
		language := host.language(&symbols[i])!
		result << NativeGrammar{name: names[i].clone(), language: language}
	}
	return result
}

// Load and parse the config.toml for a given language name.
pub fn load_config(name &string, assets &GrammarDir, decode languageconfig.TomlDecoder) languageconfig.LanguageConfig {
	path := '${*name}/config.toml'
	bytes := assets.get(&path) or { panic('missing config for language "${*name}"') }
	config_toml := bytes.bytestr()
	if !validate.utf8_data(config_toml.str, config_toml.len) {
		panic('stream did not contain valid UTF-8')
	}
	return languageconfig.from_toml(&config_toml, decode) or {
		panic('failed to load config.toml for language "${*name}": ${err.msg()}')
	}
}

// Load and parse the config.toml for a given language name, stripping fields
// that require grammar support when grammars are not loaded.
pub fn load_config_for_feature(name &string, grammars_loaded bool, assets &GrammarDir, decode languageconfig.TomlDecoder) languageconfig.LanguageConfig {
	config := load_config(name, assets, decode)
	if grammars_loaded { return config }
	return languageconfig.LanguageConfig{
		name: config.name
		matcher: config.matcher
		jsx_tag_auto_close: config.jsx_tag_auto_close
	}
}

// Get a raw embedded file by path (relative to src/).
// Returns the file data as bytes, or none if the file does not exist.
pub fn get_file(path &string, assets &GrammarDir) ?[]u8 { return assets.get(path) }

fn query_value(values &map[string]string, key string) ?string {
	value := values[key] or { return none }
	return value.clone()
}

// Load all Tree-sitter query files for a given language name.
// Owned strings replace both borrowed and owned Cow variants; no temporary
// file buffer or native asset reference escapes this function.
pub fn load_queries(name &string, assets &GrammarDir) languagegrammar.LanguageQueries {
	prefix := '${*name}/'
	paths := assets.paths()
	mut values := map[string]string{}
	for i in 0 .. paths.len {
		if !paths[i].starts_with(prefix) { continue }
		file_name := paths[i][prefix.len..]
		if file_name !in ['highlights.scm', 'brackets.scm', 'indents.scm', 'outline.scm',
			'injections.scm', 'overrides.scm', 'redactions.scm', 'runnables.scm',
			'textobjects.scm', 'debugger.scm'] { continue }
		bytes := assets.get(&paths[i]) or { continue }
		contents := bytes.bytestr()
		if !validate.utf8_data(contents.str, contents.len) { continue }
		values[file_name.clone()] = contents
	}
	return languagegrammar.LanguageQueries{
		highlights: query_value(&values, 'highlights.scm')
		brackets: query_value(&values, 'brackets.scm')
		indents: query_value(&values, 'indents.scm')
		outline: query_value(&values, 'outline.scm')
		injections: query_value(&values, 'injections.scm')
		overrides: query_value(&values, 'overrides.scm')
		redactions: query_value(&values, 'redactions.scm')
		runnables: query_value(&values, 'runnables.scm')
		text_objects: query_value(&values, 'textobjects.scm')
		debugger: query_value(&values, 'debugger.scm')
	}
}
