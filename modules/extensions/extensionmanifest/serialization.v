// SPDX-License-Identifier: GPL-3.0-or-later
module extensionmanifest

import json2
import encoding.utf8
import modules.foundation.relpath
import strconv
import toml

// TOML's general query method consumes its receiver in ownership mode. These
// direct-field lookups borrow the parse tree and return independent value storage.
fn clone_toml(value &toml.Any) toml.Any {
	match value {
		string { return value.clone() }
		[]toml.Any {
			mut result := []toml.Any{}
			for item in value { result << clone_toml(&item) }
			return result
		}
		map[string]toml.Any {
			mut result := map[string]toml.Any{}
			for key, item in value { result[key.clone()] = clone_toml(&item) }
			return result
		}
		else { return *value }
	}
}

fn field(value &toml.Any, key string) toml.Any {
	if value is map[string]toml.Any {
		for name, item in value { if name == key { return clone_toml(&item) } }
	}
	return toml.Null{}
}

pub struct ProcessRule implements Owned {
pub:
	command string
	args    []string
}

// Typed sibling capability adapter, retaining the pinned wildcard rules.
pub fn (rule &ProcessRule) allows(command &string, args &[]string) bool {
	if rule.command != *command && rule.command != '*' { return false }
	for index in 0 .. rule.args.len {
		arg := &rule.args[index]
		if *arg == '**' { return true }
		if index >= args.len { return false }
		if *arg != '*' && *arg != (*args)[index] { return false }
	}
	return rule.args.len >= args.len
}

fn required_string(value &toml.Any, key string) !string {
	item := field(value, key.clone())
	if item is string { return item.clone() }
	return error('expected string field `${key}`')
}

struct OptionalString {
	value ?string
}

fn optional_string(value &toml.Any, key string) !OptionalString {
	item := field(value, key.clone())
	if item is toml.Null { return OptionalString{} }
	if item is string { return OptionalString{item.clone()} }
	return error('expected optional string field `${key}`')
}

fn string_array(value &toml.Any, key string) ![]string {
	items := field(value, key.clone())
	if items is toml.Null { return []string{} }
	if items is []toml.Any {
		mut result := []string{}
		for item in items {
			if item is string {
				result << item.clone()
			} else {
				return error('expected string array field `${key}`')
			}
		}
		return result
	}
	return error('expected array field `${key}`')
}

fn table(value &toml.Any, key string) !map[string]toml.Any {
	item := field(value, key.clone())
	if item is toml.Null { return map[string]toml.Any{} }
	if item is map[string]toml.Any { return item.clone() }
	return error('expected table field `${key}`')
}

fn require_table(value &toml.Any, description string) ! {
	if value !is map[string]toml.Any { return error('expected table for ${description}') }
}

// Rust semver::Version uses strict SemVer 2 grammar and unsigned 64-bit core
// numbers. V's general semver parser is intentionally more permissive.
fn validate_version(value &string) ! {
	mut core_and_pre := value.clone()
	if plus := core_and_pre.index('+') {
		build := core_and_pre[plus + 1..]
		validate_version_identifiers(&build, false)!
		core_and_pre = core_and_pre[..plus]
	}
	mut core := core_and_pre.clone()
	if dash := core.index('-') {
		prerelease := core[dash + 1..]
		validate_version_identifiers(&prerelease, true)!
		core = core[..dash]
	}
	parts := core.split('.')
	if parts.len != 3 { return error('semantic version must have major.minor.patch') }
	for part in parts {
		if part.len == 0 || (part.len > 1 && part[0] == `0`) {
			return error('invalid semantic version core number')
		}
		for byte in part {
			if byte < `0` || byte > `9` { return error('invalid semantic version core number') }
		}
		strconv.parse_uint(part, 10, 64)!
	}
}

fn validate_version_identifiers(value &string, prerelease bool) ! {
	for part in value.split('.') {
		if part.len == 0 { return error('empty semantic version identifier') }
		mut numeric := true
		for byte in part {
			if byte >= `0` && byte <= `9` { continue }
			numeric = false
			if (byte >= `A` && byte <= `Z`) || (byte >= `a` && byte <= `z`) || byte == `-` {
				continue
			}
			return error('invalid semantic version identifier')
		}
		if prerelease && numeric && part.len > 1 && part[0] == `0` {
			return error('numeric prerelease identifier has a leading zero')
		}
	}
}

fn local_relpath(value &string) !relpath.RelPathBuf {
	$if windows {
		return relpath.new_path(value, .windows)!.into_owned()
	} $else {
		return relpath.new_path(value, .unix)!.into_owned()
	}
}

fn path_array(value &toml.Any, key string) ![]relpath.RelPathBuf {
	items := string_array(value, key)!
	mut result := []relpath.RelPathBuf{}
	for item in items { result << local_relpath(&item)! }
	return result
}

fn language_server(value &toml.Any) !LanguageServerManifestEntry {
	require_table(value, 'language server')!
	language := optional_string(value, 'language')!.value
	languages := string_array(value, 'languages')!
	mut opt_in := string_array(value, 'opt_in_languages')!
	opt_in.sort()
	mut unique := []string{}
	for index in 0 .. opt_in.len {
		if index == 0 || opt_in[index] != opt_in[index - 1] { unique << opt_in[index].clone() }
	}
	mut ids := map[string]string{}
	for key, item in table(value, 'language_ids')! {
		if item is string {
			ids[key.clone()] = item.clone()
		} else {
			return error('expected language ID string')
		}
	}
	code_action_value := field(value, 'code_action_kinds')
	mut code_actions := ?[]string(none)
	if code_action_value !is toml.Null { code_actions = string_array(value, 'code_action_kinds')! }
	return LanguageServerManifestEntry{
		language:          language
		languages_list:    languages
		language_ids:      ids
		code_action_kinds: code_actions
		opt_in_values:     unique
	}
}

fn grammar_entry(value &toml.Any, legacy bool) !GrammarManifestEntry {
	require_table(value, 'grammar')!
	repository := required_string(value, 'repository')!
	mut revision := ''
	if legacy {
		revision = required_string(value, 'commit')!
	} else {
		rev_field := field(value, 'rev')
		commit_field := field(value, 'commit')
		if rev_field !is toml.Null && commit_field !is toml.Null {
			return error('duplicate grammar revision field: rev and commit')
		}
		if rev := optional_string(value, 'rev')!.value {
			revision = rev
		} else {
			revision = required_string(value, 'commit')!
		}
	}
	return GrammarManifestEntry{repository, revision, optional_string(value, 'path')!.value}
}

pub fn parse_grammar_config(source &string) !GrammarManifestEntry {
	document := toml.parse_text(source.clone())!
	value := document.to_any()
	return grammar_entry(&value, true)
}

pub fn parse_manifest(source &string) !ExtensionManifest {
	document := toml.parse_text(source.clone())!
	root := document.to_any()
	id := required_string(&root, 'id')!
	name := required_string(&root, 'name')!
	version := required_string(&root, 'version')!
	schema := field(&root, 'schema_version')
	if schema !is int && schema !is i64 { return error('expected integer schema_version') }
	schema_number := schema.i64()
	if schema_number < -2147483648 || schema_number > 2147483647 {
		return error('schema_version is outside i32 range')
	}
	mut lib := LibManifestEntry{}
	lib_value := field(&root, 'lib')
	if lib_value !is toml.Null {
		require_table(&lib_value, 'library')!
		if kind := optional_string(&lib_value, 'kind')!.value {
			if kind != 'Rust' { return error('unknown extension library kind: ${kind}') }
			lib.kind = .rust
		}
		if library_version := optional_string(&lib_value, 'version')!.value {
			validate_version(&library_version)!
			lib.version = library_version.clone()
		}
	}
	mut grammars := map[string]GrammarManifestEntry{}
	for key, item in table(&root, 'grammars')! {
		grammars[key.clone()] = grammar_entry(&item, false)!
	}
	mut language_servers := map[string]LanguageServerManifestEntry{}
	for key, item in table(&root, 'language_servers')! {
		language_servers[key.clone()] = language_server(&item)!
	}
	mut context_servers := map[string]ContextServerManifestEntry{}
	for key, item in table(&root, 'context_servers')! {
		require_table(&item, 'context server')!
		context_servers[key.clone()] = ContextServerManifestEntry{}
	}
	mut slash_commands := map[string]SlashCommandManifestEntry{}
	for key, item in table(&root, 'slash_commands')! {
		require_table(&item, 'slash command')!
		requires := field(&item, 'requires_argument')
		if requires !is bool { return error('expected requires_argument boolean') }
		slash_commands[key.clone()] = SlashCommandManifestEntry{required_string(&item, 'description')!, requires.bool()}
	}
	mut debug_adapters := map[string]DebugAdapterManifestEntry{}
	for key, item in table(&root, 'debug_adapters')! {
		require_table(&item, 'debug adapter')!
		mut path := ?relpath.RelPathBuf(none)
		if text := optional_string(&item, 'schema_path')!.value { path = local_relpath(&text)! }
		debug_adapters[key.clone()] = DebugAdapterManifestEntry{path}
	}
	mut debug_locators := map[string]DebugLocatorManifestEntry{}
	for key, item in table(&root, 'debug_locators')! {
		require_table(&item, 'debug locator')!
		debug_locators[key.clone()] = DebugLocatorManifestEntry{}
	}
	mut providers := map[string]LanguageModelProviderManifestEntry{}
	for key, item in table(&root, 'language_model_providers')! {
		require_table(&item, 'language model provider')!
		providers[key.clone()] = LanguageModelProviderManifestEntry{required_string(&item, 'name')!, optional_string(&item, 'icon')!.value}
	}
	mut snippets := ?ExtensionSnippets(none)
	snippet_value := field(&root, 'snippets')
	if snippet_value is string {
		snippets = snippets_from_str(&snippet_value)
	} else if snippet_value is []toml.Any {
		snippets = ExtensionSnippets{false, string_array(&root, 'snippets')!}
	} else if snippet_value !is toml.Null {
		return error('snippets must be a path or array of paths')
	}
	mut capabilities := []ExtensionCapability{}
	capability_values := field(&root, 'capabilities')
	if capability_values is []toml.Any {
		for item in capability_values {
			kind := required_string(&item, 'kind')!
			match kind {
				'process:exec' {
					capabilities << ProcessExec{ProcessRule{required_string(&item, 'command')!, string_array(&item, 'args')!}}
				}
				'download_file', 'npm:install' {
					capabilities << OtherCapability{kind.clone(), item.to_toml()}
				}
				else { return error('unknown extension capability `${kind}`') }
			}
		}
	} else if capability_values !is toml.Null {
		return error('capabilities must be an array')
	}
	return ExtensionManifest{
		id:                       shared_text(id)
		name:                     name
		version:                  shared_text(version)
		schema_version:           SchemaVersion{int(schema_number)}
		description:              optional_string(&root, 'description')!.value
		repository:               optional_string(&root, 'repository')!.value
		authors:                  string_array(&root, 'authors')!
		lib:                      lib
		themes:                   path_array(&root, 'themes')!
		icon_themes:              path_array(&root, 'icon_themes')!
		languages:                path_array(&root, 'languages')!
		grammars:                 grammars
		language_servers:         language_servers
		context_servers:          context_servers
		slash_commands:           slash_commands
		snippets:                 snippets
		capabilities:             capabilities
		debug_adapters:           debug_adapters
		debug_locators:           debug_locators
		language_model_providers: providers
	}
}

struct OldManifestWire {
	name        string
	version     string
	description ?string
	repository  ?string
	authors     []string
	themes      map[string]string
	languages   map[string]string
	grammars    map[string]string
}

// A dynamic JSON map discards repeated keys, while Serde's struct decoder
// rejects repeated known fields (including optional fields whose first value
// was null). Inspect the already-validated root object's original key tokens.
fn reject_duplicate_manifest_fields(source &string) ! {
	mut seen := map[string]bool{}
	mut depth := 0
	mut in_string := false
	mut escaped := false
	mut expecting_key := true
	mut key_start := -1
	for index in 0 .. source.len {
		byte := (*source)[index]
		if in_string {
			if escaped {
				escaped = false
				continue
			}
			if byte == `\\` {
				escaped = true
				continue
			}
			if byte != `"` { continue }
			in_string = false
			if key_start >= 0 {
				key := json2.decode[string]((*source)[key_start..index + 1].clone())!
				if key in ['name', 'version', 'description', 'repository', 'authors', 'themes',
					'languages', 'grammars'] {
					if key in seen { return error('duplicate field `${key}`') }
					seen[key.clone()] = true
				}
				key_start = -1
			}
			continue
		}
		match byte {
			`"` {
				in_string = true
				if depth == 1 && expecting_key { key_start = index }
			}
			`{`, `[` { depth++ }
			`}`, `]` { depth-- }
			`:` {
				if depth == 1 { expecting_key = false }
			}
			`,` {
				if depth == 1 { expecting_key = true }
			}
			else {}
		}
	}
}

pub fn parse_old_manifest(source &string) !OldExtensionManifest {
	root := json2.decode[json2.Any](source.clone())!
	if root !is map[string]json2.Any { return error('expected extension manifest object') }
	reject_duplicate_manifest_fields(source)!
	if root is map[string]json2.Any {
		if 'name' !in root || 'version' !in root { return error('missing name or version') }
		for key, value in root {
			if !utf8.validate_str(key) { return error('invalid unicode in manifest key') }
			match key {
				'name', 'version' {
					if value !is string { return error('expected string field ${key}') }
					if value is string {
						if !utf8.validate_str(value) { return error('invalid unicode in ${key}') }
					}
				}
				'description', 'repository' {
					if value !is string && value !is json2.Null {
						return error('expected optional string field ${key}')
					}
					if value is string {
						if !utf8.validate_str(value) { return error('invalid unicode in ${key}') }
					}
				}
				'authors' {
					if value !is []json2.Any { return error('expected authors array') }
					if value is []json2.Any {
						for author in value {
							if author !is string { return error('expected author string') }
							if author is string {
								if !utf8.validate_str(author) {
									return error('invalid unicode in author')
								}
							}
						}
					}
				}
				'themes', 'languages', 'grammars' {
					if value !is map[string]json2.Any { return error('expected ${key} table') }
					if value is map[string]json2.Any {
						for path_key, path in value {
							if !utf8.validate_str(path_key) {
								return error('invalid unicode in ${key} key')
							}
							if path !is string { return error('expected ${key} path string') }
						}
					}
				}
				else {}
			}
		}
	}
	wire := json2.decode[OldManifestWire](source.clone(), strict: true)!
	mut themes := map[string]relpath.RelPathBuf{}
	for key, value in wire.themes { themes[key.clone()] = local_relpath(&value)! }
	mut languages := map[string]relpath.RelPathBuf{}
	for key, value in wire.languages { languages[key.clone()] = local_relpath(&value)! }
	mut grammars := map[string]relpath.RelPathBuf{}
	for key, value in wire.grammars { grammars[key.clone()] = local_relpath(&value)! }
	return OldExtensionManifest{
		name:        wire.name
		version:     shared_text(wire.version)
		description: wire.description
		repository:  wire.repository
		authors:     wire.authors
		themes:      themes
		languages:   languages
		grammars:    grammars
	}
}
