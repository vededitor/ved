// vtest vflags: -ownership
module extensionmanifest

import os
import modules.foundation.relpath

struct FakeFs {
	files        map[string]string
	directories  map[string][]string
	entry_errors map[string]string
}

fn (fs &FakeFs) is_file(path &string) bool { return *path in fs.files }

fn (fs &FakeFs) is_dir(path &string) bool { return *path in fs.directories }

fn (fs &FakeFs) load(path &string) !string {
	value := fs.files[*path] or { return error('file not found') }
	return value.clone()
}

fn (fs &FakeFs) read_dir(path &string) ![]DirectoryEntry {
	value := fs.directories[*path] or { return error('directory not found') }
	mut entries := []DirectoryEntry{}
	for name in value {
		if failure := fs.entry_errors[name] {
			entries << DirectoryEntry{ path_value: name.clone(), error_message: failure.clone() }
		} else {
			entries << DirectoryEntry{ path_value: name.clone() }
		}
	}
	return entries
}

fn basic_manifest(schema int) ExtensionManifest {
	return ExtensionManifest{ id: shared_text('test'), name: 'Test', version: shared_text('1.0.0'), schema_version: SchemaVersion{schema} }
}

fn test_manifest_decoding_features_and_language_preferences() {
	source := 'id="test"\nname="Test"\nversion="1.0.0"\nschema_version=1\nlanguages=["languages/python"]\nthemes=["themes/dark.json"]\nsnippets=["one.json", "two.json"]\n[language_servers.py]\nlanguage="Legacy"\nlanguages=["Python", "JSON"]\nopt_in_languages=["JSON", "JSON"]\n[debug_adapters.py]\n[language_model_providers.demo]\nname="Demo"\nicon="icons/demo.svg"'
	manifest := parse_manifest(&source)!
	assert manifest.name == 'Test' && manifest.schema_version.str() == '1'
	assert manifest.provides() == [ExtensionProvides.languages, .themes, .language_servers,
		.debug_adapters, .snippets]
	assert manifest.allow_remote_load()
	remote := manifest.remote_load()?
	assert remote.language_dependencies() == ['Python', 'JSON']
	server := manifest.language_servers['py'] or { panic('missing language server') }
	assert server.languages() == ['Python', 'JSON']
	assert server.opt_in_languages().len == 1
	language := 'JSON'
	assert server.is_opt_in_for(&language)
	if manifest.snippets != none {
		assert manifest.snippets.paths().len == 2 && !manifest.snippets.single
	}
	assert manifest.snippets != none
}

fn test_deprecated_language_and_remote_load_conditions() {
	entry := LanguageServerManifestEntry{ language: 'Legacy' }
	assert entry.languages() == ['Legacy']
	manifest := basic_manifest(1)
	assert !manifest.allow_remote_load() && manifest.remote_load() == none
	debug := ExtensionManifest{
		id:             shared_text('test')
		version:        shared_text('1')
		debug_locators: {
			'debug': DebugLocatorManifestEntry{}
		}
	}
	assert debug.allow_remote_load()
	assert debug.remote_load()?.language_dependencies().len == 0
}

fn test_capability_dispatch_and_wildcards() {
	source := 'id="test"\nname="Test"\nversion="1.0.0"\nschema_version=1\n[[capabilities]]\nkind="process:exec"\ncommand="cargo"\nargs=["test", "**"]'
	manifest := parse_manifest(&source)!
	command := 'cargo'
	args := ['test', '--all']
	manifest.allow_exec(&command, &args)!
	wrong_args := ['build']
	if _ := manifest.allow_exec(&command, &wrong_args) {
		assert false
	}
	wrong_command := 'sh'
	if _ := manifest.allow_exec(&wrong_command, &args) {
		assert false
	}
	rule := ProcessRule{ command: '*', args: ['*'] }
	one := ['one']
	assert rule.allows(&wrong_command, &one)
	assert !rule.allows(&wrong_command, &args)
}

fn test_deserialization_rejects_wrong_nodes_duplicate_aliases_and_invalid_versions() {
	prefix := 'id="test"\nname="Test"\nversion="1"\nschema_version=1\n'
	for suffix in ['lib=1', '[language_servers]\nserver=1', '[context_servers]\nserver=1',
		'[debug_adapters]\nadapter=1', '[debug_locators]\nlocator=1',
		'[grammars.test]\nrepository="url"\nrev="one"\ncommit="two"'] {
		text := prefix + suffix
		if _ := parse_manifest(&text) {
			assert false, suffix
		}
	}
	for value in ['01.2.3', '1.2.3-', '1.2.3+', '1.2.3-a..b', '1.2.3-01', '18446744073709551616.0.0',
		'1.2', '1.2.3+not valid'] {
		text := prefix + '[lib]\nversion="${value}"'
		if _ := parse_manifest(&text) {
			assert false, value
		}
	}
	for value in ['0.0.0', '18446744073709551615.0.0', '1.2.3-alpha.1+build.01'] {
		text := prefix + '[lib]\nversion="${value}"'
		parsed := parse_manifest(&text)!
		assert (parsed.lib.version or { panic('missing version') }) == value
	}
	for text in ['{"name":null,"version":"1"}', '{"name":"n","version":1}',
		'{"name":"n","version":"1","authors":null}', '{"name":"n","version":"1","authors":[1]}',
		'{"name":"n","version":"1","themes":null}', '{"name":"n","version":"1","languages":{"x":1}}',
		r'{"name":"\uD800","version":"1"}', r'{"name":"n","version":"1","authors":["\uDFFF"]}',
		'{"name":"first","name":"last","version":"1"}',
		'{"name":"n","version":"1","description":null,"description":"duplicate"}'] {
		if _ := parse_old_manifest(&text) {
			assert false, text
		}
	}
	optional_null := '{"name":"n","version":"1","description":null,"repository":null}'
	old := parse_old_manifest(&optional_null)!
	assert old.description == none && old.repository == none
}

fn test_native_path_component_normalization() {
	directory := '/extensions/demo/.'
	assert (native_file_name(&directory) or { panic('missing name') }) == 'demo'
	adapter := 'adapter/./'
	assert build_debug_adapter_schema_path(&adapter, &DebugAdapterManifestEntry{})!.text() == 'debug_adapter_schemas/adapter.json'
	root := '/extensions//demo/./'
	path := '/extensions/demo/themes/a.json'
	assert relative_path(&path, &root)!.text() == 'themes/a.json'
	parent := '/extensions/demo/..'
	assert native_file_name(&parent) == none
	hidden := '/extensions/demo/themes/.json'
	assert native_extension(&hidden) == none
	normal_hidden := '/extensions/demo/themes/.dark.json'
	assert (native_extension(&normal_hidden) or { panic('missing extension') }) == 'json'
	assert (native_file_stem(&normal_hidden) or { panic('missing stem') }) == '.dark'
}

fn test_legacy_migration_sorts_deduplicates_and_preserves_metadata() {
	source := '{"name":"Legacy","version":"0.1","authors":["Ada"],"themes":{"one":"themes/b.json","two":"themes/a.json","three":"themes/a.json"},"languages":{"python":"languages/python"},"grammars":{"python":"grammars/python.toml"}}'
	old := parse_old_manifest(&source)!
	version_owner := old.version.clone()
	id := 'legacy-id'
	{
		manifest := manifest_from_old_manifest(old, &id)
		assert manifest.id.text() == id && manifest.version.text() == '0.1'
		assert version_owner.owner.strong_count() == 2
		assert manifest.schema_version.is_v0()
		assert manifest.themes.len == 2
		assert manifest.themes[0].text() == 'themes/a.json'
		assert manifest.themes[1].text() == 'themes/b.json'
		assert manifest.languages.len == 1 && manifest.authors == ['Ada']
		assert 'python' in manifest.grammars
	}
	assert version_owner.owner.strong_count() == 1
}

fn test_load_prefers_toml_and_retains_filesystem_and_path_in_task() {
	path := '/extensions/demo'
	content := 'id="demo"\nname="Demo"\nversion="1"\nschema_version=1'
	fs := filesystem(FakeFs{
		files: {
			'/extensions/demo/extension.toml': content
			'/extensions/demo/extension.json': '{}'
		}
	})
	filesystem_owner := fs.clone()
	task := load_task(fs, &path)
	assert filesystem_owner.state.strong_count() == 2
	manifest := task.run()!
	assert filesystem_owner.state.strong_count() == 1
	assert manifest.name == 'Demo' && manifest.id.text() == 'demo'
	missing := '/extensions/missing'
	empty_fs := filesystem(FakeFs{})
	empty_owner := empty_fs.clone()
	if _ := load(empty_fs, &missing) {
		assert false
	} else {
		assert err.msg() == 'No extension manifest found for extension missing'
	}
	assert empty_owner.state.strong_count() == 1
	legacy := filesystem(FakeFs{
		files: {
			'/extensions/demo/extension.json': '{"name":"Old","version":"1"}'
		}
	})
	old := load(legacy, &path)!
	assert old.id.text() == 'demo' && old.schema_version.is_v0()
}

fn test_populate_defaults_v0_layout_and_repeated_population() {
	path := '/extensions/demo'
	fs := filesystem(FakeFs{
		files:       {
			'/extensions/demo/languages/python/config.toml': ''
			'/extensions/demo/snippets.json':                '{}'
			'/extensions/demo/grammars/python.toml':         'repository="https://example.test/python"\ncommit="abcdef"'
		}
		directories: {
			'/extensions/demo/languages':   ['/extensions/demo/languages/python',
				'/extensions/demo/languages/ignored']
			'/extensions/demo/themes':      ['/extensions/demo/themes/a.json',
				'/extensions/demo/themes/readme.txt']
			'/extensions/demo/icon_themes': ['/extensions/demo/icon_themes/icons.json']
			'/extensions/demo/grammars':    ['/extensions/demo/grammars/python.toml']
		}
	})
	mut manifest := basic_manifest(0)
	stale := 'stale'
	manifest.languages << relpath.buffer_from_str(&stale)!
	manifest.populate_defaults(&path, fs.clone())!
	assert fs.state.strong_count() == 1
	assert manifest.languages.len == 1 && manifest.languages[0].text() == 'languages/python'
	assert manifest.themes.len == 1 && manifest.icon_themes.len == 1
	assert manifest.snippets != none
	assert manifest.grammars['python'].rev == 'abcdef'
	filesystem_owner := fs.clone()
	manifest.populate_defaults(&path, fs)!
	assert filesystem_owner.state.strong_count() == 1
	assert manifest.languages.len == 1 && manifest.icon_themes.len == 1 && manifest.snippets != none
}

fn test_schema_path_overrides_and_library_detection() {
	adapter := 'debugger.exe'
	assert build_debug_adapter_schema_path(&adapter, &DebugAdapterManifestEntry{})!.text() == 'debug_adapter_schemas/debugger.json'
	custom := 'schemas/custom.json'
	metadata := DebugAdapterManifestEntry{ schema_path: relpath.buffer_from_str(&custom)! }
	assert build_debug_adapter_schema_path(&adapter, &metadata)!.text() == custom
	assert build_debug_adapter_schema_path(&adapter, &metadata)!.text() == custom
	assert metadata.schema_path != none
	root_adapter := '/'
	if _ := build_debug_adapter_schema_path(&root_adapter, &DebugAdapterManifestEntry{}) {
		assert false
	}
	parent_adapter := '../custom'
	assert build_debug_adapter_schema_path(&parent_adapter, &DebugAdapterManifestEntry{})!.text() == 'custom.json'
	root := 'build/source_setup/extensionmanifest_native_fixture'
	os.mkdir_all(root)!
	defer { os.rmdir_all(root) or {} }
	os.write_file(os.join_path(root, 'Cargo.toml'), '[package]')!
	mut manifest := basic_manifest(1)
	manifest.populate_defaults(&root, filesystem(NativeFs{}))!
	assert manifest.lib.kind? == .rust
}

fn test_parse_errors_required_fields_and_lib_versions() {
	for source in ['id="x"', 'id="x"\nname="X"\nversion="1"\nschema_version="one"',
		'id="x"\nname="X"\nversion="1"\nschema_version=1\nlanguages=["../escape"]',
		'id="x"\nname="X"\nversion="1"\nschema_version=1\n[lib]\nkind="Unknown"'] {
		if _ := parse_manifest(&source) {
			assert false
		}
	}
	source := 'id="x"\nname="X"\nversion="1"\nschema_version=1\n[lib]\nkind="Rust"\nversion="1.2.3"'
	manifest := parse_manifest(&source)!
	assert manifest.lib.version? == '1.2.3'
}

fn test_directory_entry_error_preserves_prior_updates() {
	path := '/extensions/demo'
	fs := filesystem(FakeFs{
		files:        {
			'/extensions/demo/languages/first/config.toml': ''
		}
		directories:  {
			'/extensions/demo/languages': ['/extensions/demo/languages/first',
				'/extensions/demo/languages/failure']
		}
		entry_errors: {
			'/extensions/demo/languages/failure': 'permission denied'
		}
	})
	filesystem_owner := fs.clone()
	mut manifest := basic_manifest(1)
	manifest.populate_defaults(&path, fs) or {
		assert filesystem_owner.state.strong_count() == 1
		assert err.msg() == 'permission denied'
		assert manifest.languages.len == 1
		assert manifest.languages[0].text() == 'languages/first'
		return
	}
	assert false
}
