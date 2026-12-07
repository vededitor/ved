module clangdadapter

import os
import json2

struct FakeInstaller {
mut:
	metadata  ?BinaryMetadata
	fail_exec bool
	execs     int
	downloads int
	written   bool
	removed   bool
}

fn (mut d FakeInstaller) latest_github_release(repository &string, require_assets bool, pre_release bool) !Release {
	assert *repository == 'clangd/clangd' && require_assets
	return Release{ tag_name: '19', assets: [Asset{ name: 'clangd-linux-19.zip', url: 'https://example.invalid/19', digest: 'hash' }] }
}

fn (mut d FakeInstaller) which(name &string) ?string { return '/usr/bin/' + *name }

fn (mut d FakeInstaller) read_metadata(path &string) ?BinaryMetadata { return d.metadata }

fn (mut d FakeInstaller) try_exec(binary LanguageServerBinary) ! {
	d.execs++
	assert binary.arguments == ['--version']
	if d.fail_exec { return error('broken') }
}

fn (mut d FakeInstaller) download_server_binary(url &string, digest ?string, container &string, kind &string) ! {
	assert *kind == 'zip'
	d.downloads++
}

fn (mut d FakeInstaller) remove_matching(container &string, keep &string) { d.removed = true }

fn (mut d FakeInstaller) write_metadata(metadata &BinaryMetadata, path &string) ! {
	assert metadata.metadata_version == 1
	d.written = true
}

struct FakeLanguage {}

fn (language &FakeLanguage) highlight_text(source &string, range TextRange) []HighlightRun {
	return [HighlightRun{ range: range, id: source.len }]
}

fn (language &FakeLanguage) highlight_id_for_name(name &string) ?int {
	if *name == 'type' { return 7 }
	return none
}

fn test_release_selection_and_architecture() {
	adapter := CLspAdapter{ platform: 'linux', arch: 'x86_64' }
	mut delegate := FakeInstaller{}
	version := adapter.fetch_latest_server_version(mut delegate, false) or { panic(err) }
	assert version.name == '19' && version.digest or { '' } == 'hash'
	installed := adapter.check_if_user_installed(mut delegate) or { panic('missing') }
	assert installed.path == '/usr/bin/clangd'
	bad := CLspAdapter{ platform: 'linux', arch: 'aarch64' }
	if _ := bad.fetch_latest_server_version(mut delegate, false) {
		assert false
	}
}

fn test_cached_digest_and_exec_decisions() {
	adapter := CLspAdapter{ platform: 'linux', arch: 'x86_64' }
	mut good := FakeInstaller{ metadata: BinaryMetadata{ digest: 'hash' } }
	binary := adapter.fetch_server_binary(BinaryVersion{ name: '19', url: 'url', digest: 'hash' }, '/cache', mut good) or { panic(err) }
	assert binary.path == '/cache/clangd_19/bin/clangd'
	assert good.execs == 1 && good.downloads == 0
	mut mismatch := FakeInstaller{ metadata: BinaryMetadata{ digest: 'old' } }
	_ := adapter.fetch_server_binary(BinaryVersion{ name: '19', url: 'url', digest: 'new' }, '/cache', mut mismatch) or { panic(err) }
	assert mismatch.execs == 0 && mismatch.downloads == 1 && mismatch.written && mismatch.removed
	mut broken := FakeInstaller{ metadata: BinaryMetadata{}, fail_exec: true }
	_ := adapter.fetch_server_binary(BinaryVersion{ name: '19', url: 'url' }, '/cache', mut broken) or { panic(err) }
	assert broken.execs == 1 && broken.downloads == 1
}

fn test_completion_labels_and_ranges() {
	adapter := CLspAdapter{}
	language := FakeLanguage{}
	completion := Completion{ label: '• foo', label_detail: ' (int) ', kind: .function, detail: 'void' }
	label := adapter.label_for_completion(&completion, &language) or { panic('missing') }
	assert label.text == 'void foo(int)' && label.filter_range == TextRange{ start: 5, end: 8 }
	field := Completion{ label: 'count', kind: .field, detail: 'int', filter_text: 'count' }
	field_label := adapter.label_for_completion(&field, &language) or { panic('missing') }
	assert field_label.text == 'int count' && field_label.filter_range == TextRange{ start: 4, end: 9 }
	assert field_label.runs[0].range == TextRange{ start: 11, end: 20 }
	plain := Completion{ label: 'value', kind: .variable }
	assert adapter.label_for_completion(&plain, &language) or { panic('missing') }.text == 'value'
	type_completion := Completion{ label: 'Thing', kind: .structure }
	assert adapter.label_for_completion(&type_completion, &language) or { panic('missing') }.runs[0].id == 7
}

fn test_symbol_labels_and_diagnostic_filters() {
	adapter := CLspAdapter{}
	language := FakeLanguage{}
	function := Symbol{ name: 'run', kind: .function }
	label := adapter.label_for_symbol(&function, &language) or { panic('missing') }
	assert label.text == 'run' && label.filter_range == TextRange{ end: 3 }
	structure := Symbol{ name: 'Item', kind: .structure }
	struct_label := adapter.label_for_symbol(&structure, &language) or { panic('missing') }
	assert struct_label.text == 'struct Item' && struct_label.filter_range == TextRange{ start: 7, end: 11 }
	diagnostic := Diagnostic{ inactive_region: true }
	assert adapter.retain_old_diagnostic(&diagnostic) && !adapter.underline_diagnostic(&diagnostic)
}

fn test_initialization_merges_nested_capabilities() {
	adapter := CLspAdapter{}
	value := json2.decode[json2.Any]('{"textDocument":{"completion":{"existing":17}},"other":true}') or { panic(err) }
	params := InitializeParams{ experimental: value }
	updated := adapter.prepare_initialize_params(params) or { panic(err) }
	wire := json2.encode(updated.experimental)
	assert wire.contains('"existing":17') && wire.contains('"other":true')
	assert wire.contains('"editsNearCursor":true') && wire.contains('"inactiveRegions":true')
}

fn test_real_cached_binary_discovery() {
	adapter := CLspAdapter{ platform: 'linux' }
	root := os.join_path(os.getenv('TMPDIR'), 'clangd_cache_${os.getpid()}')
	bin := os.join_path(root, 'clangd_19', 'bin')
	os.mkdir_all(bin) or { panic(err) }
	defer { os.rmdir_all(root) or {} }
	os.write_file(os.join_path(bin, 'clangd'), 'binary') or { panic(err) }
	server := adapter.cached_server_binary(root.clone()) or { panic('missing') }
	assert server.path == os.join_path(bin, 'clangd')
	os.rm(server.path) or { panic(err) }
	assert adapter.cached_server_binary(root.clone()) == none
}

fn test_unicode_completion_whitespace_matches_rust() {
	adapter := CLspAdapter{}
	language := FakeLanguage{}
	completion := Completion{ label: '•\u00a0name\u2003', label_detail: '\u0085(int)\u3000', kind: .function, detail: 'void' }
	label := adapter.label_for_completion(&completion, &language) or { panic('missing label') }
	assert label.text == 'void name(int)'
	assert label.filter_range == TextRange{ start: 5, end: 9 }
}
