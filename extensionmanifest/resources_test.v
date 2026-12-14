// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module extensionmanifest

import os

const minimal = 'id="demo"\nname="Demo"\nversion="1.2.3"\nschema_version=1\n'

fn test_resources_native_copy() {
	root := os.join_path(os.temp_dir(), 'extension-resources-' + os.getpid().str())
	os.mkdir(root)!
	defer { os.rmdir_all(root) or {} }
	output := os.join_path(root, 'out')
	source := minimal + '
themes=["styles/theme.json"]
icon_themes=["styles/icons.json"]
languages=["src/demo"]
snippets=["snippets.json","nested/snips/v.json"]
[grammars."demo.old"]
repository="https://example.com"
rev="main"
[debug_adapters.demo]
[debug_adapters.more]
schema_path="custom/more.json"
'
	mut manifest := parse_manifest(&source)!
	manifest.lib.kind = .rust
	manifest.lib.version = '0.2.0'
	files := {
		'extension.wasm': 'extension.wasm'
		'grammars/demo.wasm': 'grammars/demo.wasm'
		'styles/theme.json': 'themes/theme.json'
		'styles/icons.json': 'icon_themes/icons.json'
		'icons/nested/item.svg': 'icons/nested/item.svg'
		'src/demo/config.toml': 'languages/demo/config.toml'
		'src/demo/queries/highlights.scm': 'languages/demo/queries/highlights.scm'
		'debug_adapter_schemas/demo.json': 'debug_adapter_schemas/demo.json'
		'custom/more.json': 'custom/more.json'
		'snippets.json': 'snippets.json'
		'nested/snips/v.json': 'nested/snips/v.json'
	}
	for file, _ in files {
		path := os.join_path(root, file)
		os.mkdir_all(os.dir(path))!
		os.write_file(path, file + '\x00binary')!
	}
	fs := NativeFs{}
	copy_extension_resources(&manifest, &root, &output, &fs)!
	for file, dest in files {
		assert os.read_file(os.join_path(output, dest))! == file + '\x00binary'
	}
	packaged := load(filesystem(NativeFs{}), &output)!
	assert packaged.lib.version? == '0.2.0'
	assert packaged.snippets?.paths_list.len == 2
	assert packaged.grammars['demo.old'].rev == 'main'
	os.write_file(os.join_path(root, 'extension.wasm'), 'new')!
	os.write_file(os.join_path(root, 'icons/nested/item.svg'), 'changed')!
	copy_extension_resources(&manifest, &root, &output, &fs)!
	assert os.read_file(os.join_path(output, 'extension.wasm'))! == 'new'
	assert os.read_file(os.join_path(output, 'icons/nested/item.svg'))! == 'changed'
}

fn test_manifest_roundtrip() {
	source := minimal + '
description="line\\nbreak"
authors=["A", "B"]
repository="https://example.com"
snippets="snips.json"
capabilities=[{kind="process:exec",command="cargo",args=["test"]},{kind="npm:install",package="demo"}]
[language_servers."demo.server"]
languages=["V"]
opt_in_languages=["V"]
code_action_kinds=["fix"]
language_ids.V="v"
[context_servers.test]
[slash_commands.demo]
description="demo"
requires_argument=true
[debug_locators.debug]
[language_model_providers.provider]
name="Demo"
icon="star"
'
	manifest := parse_manifest(&source)!
	text := manifest.to_toml()!
	parsed := parse_manifest(&text)!
	assert parsed.description? == 'line\nbreak'
	assert parsed.snippets?.single
	assert parsed.capabilities.len == 2
	assert parsed.language_servers['demo.server'].language_ids['V'] == 'v'
	assert parsed.slash_commands['demo'].requires_argument
	assert parsed.language_model_providers['provider'].icon? == 'star'
	assert parsed.to_toml()! == text
}

fn test_empty_resources_and_context() {
	root := os.join_path(os.temp_dir(), 'empty-extension-' + os.getpid().str())
	os.mkdir(root)!
	defer { os.rmdir_all(root) or {} }
	output := os.join_path(root, 'out')
	mut manifest := parse_manifest(&minimal)!
	fs := NativeFs{}
	copy_extension_resources(&manifest, &root, &output, &fs)!
	assert os.ls(output)! == ['extension.toml']
	manifest.lib.kind = .rust
	copy_extension_resources(&manifest, &root, &output, &fs) or {
		assert err.msg().contains('copying') && err.msg().contains('extension.wasm')
		return
	}
	assert false
}
