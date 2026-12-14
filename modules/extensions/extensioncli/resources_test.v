// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module extensioncli

import modules.extensions.extensionmanifest as em
import os

fn test_native_packaging_uses_compiled_library_version_and_defaults() {
	root := os.join_path(os.temp_dir(), 'cli-resources-' + os.getpid().str())
	os.mkdir(root)!
	defer { os.rmdir_all(root) or {} }
	os.write_file(os.join_path(root, 'extension.toml'), 'id="demo"\nname="Demo"\nversion="1.0.0"\nschema_version=1')!
	os.write_file(os.join_path(root, 'extension.wasm'), 'wasm')!
	os.write_file(os.join_path(root, 'custom.json'), '{}')!
	archive := os.join_path(root, 'archive')
	host := Host{}
	compiled := Manifest{ wasm_api_version: '0.2.1', snippets: ['custom.json'] }
	host.copy_resources(&compiled, &root, &archive)!
	packaged := em.load(em.filesystem(em.NativeFs{}), &archive)!
	assert packaged.lib.version? == '0.2.1'
	assert packaged.snippets?.single
	assert os.read_file(os.join_path(archive, 'extension.wasm'))! == 'wasm'
	assert os.read_file(os.join_path(archive, 'custom.json'))! == '{}'
}
