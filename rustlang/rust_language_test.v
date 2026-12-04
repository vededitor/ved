// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module rustlang

import os

fn scripted_parent(state &string, request &Request) !Reply {
	if *state == 'windows-paths' {
		return match request.path {
			'C:\\work', 'C:\\mod.rs' { Reply{ present: true, text: 'C:\\' } }
			'\\\\server\\share\\folder' {
				Reply{ present: true, text: '\\\\server\\share\\' }
			}
			'C:\\', '\\\\server\\share\\' { Reply{} }
			else { return error('unexpected Windows parent request: ' + request.path) }
		}
	}
	if request.path.len == 0 { return Reply{} }
	parent := os.dir(request.path)
	if parent == request.path { return Reply{} }
	if parent == '.' && !request.path.contains('/') { return Reply{ present: true } }
	return Reply{ present: true, text: parent.clone() }
}

fn scripted_file_name(state &string, request &Request) !Reply {
	filename := os.file_name(request.path)
	if *state == 'windows-paths' {
		assert request.path in ['C:\\', '\\\\server\\share\\']
		return Reply{}
	}
	return Reply{ present: filename !in ['', '/', '.'], text: filename.clone() }
}

fn host_reply(state &string, request &Request) !Reply {
	match request.op {
		.path_parent { return scripted_parent(state, request) }
		.path_join {
			if *state == 'windows-paths' {
				return Reply{ text: request.path.trim_right('\\') + '\\' + request.text }
			}
			return Reply{ text: os.join_path(request.path, request.text) }
		}
		.path_strip_prefix {
			path := request.path.split('/').filter(it.len > 0 && it != '.')
			ancestor := request.text.split('/').filter(it.len > 0 && it != '.')
			if request.path.starts_with('/') != request.text.starts_with('/') || ancestor.len > path.len {
				return Reply{}
			}
			for i, component in ancestor { if path[i] != component { return Reply{} } }
			return Reply{ present: true, component_count: path.len - ancestor.len }
		}
		.path_equal { return Reply{ success: request.path == request.text } }
		.path_file_name { return scripted_file_name(state, request) }
		.log { return Reply{} }
		.highlight {
			if *state == 'no-grammar' { return Reply{} }
			return Reply{ present: true, runs: [HighlightRun{Range{0, request.range.end - request.range.start}, 'syntax'}] }
		}
		.highlight_id {
			if *state == 'no-grammar' { return Reply{} }
			return Reply{ present: true, text: request.text.clone() }
		}
		.parse_snippet {
			if request.text == 'nested' {
				return Reply{
					present: true
					snippet: Snippet{
						text:     'abc'
						tabstops: [Tabstop{[Range{0, 3}]}, Tabstop{[Range{1, 1}]},
							Tabstop{[Range{3, 3}]}]
					}
				}
			}
			return error('invalid snippet')
		}
		.shell_env {
			return Reply{
				env: {
					'SOURCE': 'shell'
				}
			}
		}
		.resolve_relative_path { return Reply{ text: '/work/' + request.path } }
		.worktree_root { return Reply{ text: '/work' } }
		.metadata {
			if *state == 'windows-paths' {
				if request.path == 'Cargo.toml' { return Reply{ metadata_status: .found } }
				assert request.path in ['C:\\work\\Cargo.toml', 'C:\\Cargo.toml',
					'\\\\server\\share\\folder\\Cargo.toml', '\\\\server\\share\\Cargo.toml']
				return Reply{ metadata_status: .not_found }
			}
			if *state == 'permission' { return error('permission denied') }
			if *state == 'override' && request.path == '/work/rust-toolchain.toml' {
				return Reply{ metadata_status: .found }
			}
			return Reply{
				metadata_status: if request.path == '/work/Cargo.toml' {
					MetadataStatus.found
				} else {
					MetadataStatus.not_found
				}
			}
		}
		.canonicalize { return Reply{ text: request.path.clone() } }
		.which {
			if *state == 'missing' { return Reply{} }
			return Reply{ present: true, text: '/bin/' + request.path }
		}
		.try_exec {
			if *state == 'broken' { return error('not executable') }
			assert request.args == ['--help'] || request.args == ['--version']
			return Reply{ success: true }
		}
		.exec {
			if request.path == 'cargo' {
				if request.args[0] == 'pkgid' {
					return Reply{ success: false, text: 'path+file:///work#custom@1.0' }
				}
				return Reply{ success: true, text: '{"packages":[{"id":"path+file:///work#custom@1.0","manifest_path":"/work/Cargo.toml","targets":[{"name":"main-bin","kind":["lib","bin"],"src_path":"/work/src/main.rs","required-features":["one","two"]}]}]}' }
			}
			if request.args == ['--print-config-schema'] {
				return Reply{ success: true, text: '[{"properties":{"rust-analyzer.cargo.features":{"type":"array"}}}]' }
			}
			return Reply{ success: true, text: ' /toolchain/rust-analyzer\n' }
		}
		.read_dir {
			return Reply{ paths: ['/cache/z', '/cache/z.metadata', '/cache/a', '/cache/b.metadata'] }
		}
		.read_binary_metadata {
			if *state in ['download', 'fail-executable'] {
				return Reply{ present: true, digest: Text{true, 'old'} }
			}
			return Reply{ present: true, digest: Text{true, 'expected'} }
		}
		.download {
			if *state == 'cache-valid' { return error('valid cache was downloaded again') }
			assert request.digest.value == 'expected'
			assert request.asset_kind == .gz
			return Reply{ success: true }
		}
		.make_executable {
			if *state == 'fail-executable' { return error('chmod failed') }
			return Reply{ success: true }
		}
		.remove_matching {
			assert request.path == '/cache'
			assert request.text == '/cache/rust-analyzer-v1'
			return Reply{ success: true }
		}
		.write_binary_metadata {
			assert request.path == '/cache/rust-analyzer-v1.metadata'
			assert request.digest.value == 'expected'
			return Reply{ success: true }
		}
		.language_server_command {
			assert request.allow_path_lookup && !request.allow_binary_download && !request.pre_release
			return Reply{ present: true, binary: Binary{ path: '/bin/ra' } }
		}
		.latest_release {
			assert request.require_assets
			return Reply{
				release: Release{
					tag_name: 'v1'
					assets:   [
						ReleaseAsset{ name: 'rust-analyzer-x86_64-unknown-linux-gnu.gz', url: 'https://example/ra', digest: Text{true, 'expected'} },
					]
				}
			}
		}
		.manifest_exists {
			return Reply{ present: request.path in ['a/Cargo.toml', 'a/b/Cargo.toml'] }
		}
		.runnable_task {
			return Reply{ present: true, task: TaskTemplate{ label: 'run', args: ['run'] } }
		}
		.semantic_rules { return Reply{ present: true, value: Json{ raw: '[]' } } }
	}
}

fn adapter_for(mode string) Adapter {
	return new_adapter(new_host(mode, host_reply), .linux, 'x86_64', false)
}

fn test_package_name_ownership_and_spec_variants() {
	original := ' \npath+file:///root/custom-package?rev=abc#custom-name@1.0 '.to_owned()
	name := package_name_from_pkgid(&original) or { panic('package missing') }
	assert name == 'custom-name'
	assert original.starts_with(' \n')
	url := 'path+file:///root/my-package?rev=abc#0.1.0'.to_owned()
	normal := package_name_from_pkgid(&url) or { panic('package missing') }
	assert normal == 'my-package'
	bad := 'not-a-package'.to_owned()
	assert package_name_from_pkgid(&bad) == none
}

fn test_json_schema_conversion_and_non_array() {
	raw := Json{ raw: '[{"properties":{"rust-analyzer.cargo.features":{"type":"array"},"check.command":{"default":"check"},"rust-analyzer":{"ignored":true}}}]' }
	result := convert_rust_analyzer_schema(&raw)
	root := json_fields(&result)
	props := child_fields(&root, 'properties')
	cargo := child_fields(&props, 'cargo')
	cargo_props := child_fields(&cargo, 'properties')
	features := child_fields(&cargo_props, 'features')
	assert string_field(&features, 'type').value == 'array'
	assert 'rust-analyzer' !in props.values
	scalar := Json{ raw: '42' }
	assert convert_rust_analyzer_schema(&scalar).raw == '42'
}

fn test_initialize_params_merge_and_task_commands() {
	original := InitializeParams{ has_experimental: true, experimental: Json{ raw: '{"custom":true,"commands":{"existing":42}}' }, extra: Json{ raw: '{"unchanged":1}' } }
	result := prepare_initialize_params(original, true)
	root := json_fields(&result.experimental)
	commands := child_fields(&root, 'commands')
	assert commands.values['existing'] == '42'
	assert root.values['custom'] == 'true'
	assert root.values['runnables'] == '{"kinds":["cargo","shell"]}'
	assert commands.values['commands'].contains('rust-analyzer.runSingle')
	assert result.extra.raw == '{"unchanged":1}'
}

fn test_diagnostics_and_markdown() {
	mut values := [
		Diagnostic{ message: 'bad `value\n`', related_messages: ['related `name\n`'] },
		Diagnostic{ message: 'markup `value\n`', is_markup: true },
	]
	process_diagnostics(mut values)
	assert values[0].message == 'bad `value`'
	assert values[0].related_messages == ['related `name`']
	assert values[1].message == 'markup `value\n`'
	text := 'a\n   b\n\tc'
	assert diagnostic_message_to_markdown(&text) == 'a\n\nb\n\n\tc'
}

fn test_completion_and_symbol_labels() {
	adapter := adapter_for('')
	field := Completion{ label: 'field', kind: .field, detail: Text{true, ' u64 '}, filter_text: Text{true, 'u64'}, label_detail: Text{true, 'alias'} }
	label := adapter.label_for_completion(&field) or { panic('missing field label') }
	assert label.text == 'field: u64 (alias)'
	assert label.filter_range == Range{7, 10}
	function := Completion{ label: 'run(…)', kind: .function, detail: Text{true, 'async fn(i32) -> bool'} }
	fn_label := adapter.label_for_completion(&function) or { panic('missing function label') }
	assert fn_label.text == 'run(i32) -> bool'
	assert fn_label.filter_range == Range{0, 3}
	symbol := Symbol{ name: 'Name', kind: .struct_ }
	symbol_label := adapter.label_for_symbol(&symbol) or { panic('missing symbol label') }
	assert symbol_label.text == 'struct Name'
	assert symbol_label.filter_range == Range{7, 11}
	no_grammar := adapter_for('no-grammar')
	unhighlighted_field := no_grammar.label_for_completion(&field) or { panic('field label lost without grammar') }
	assert unhighlighted_field.text == 'field: u64 (alias)'
	assert unhighlighted_field.runs.len == 0
	unhighlighted_fn := no_grammar.label_for_completion(&function) or { panic('function label lost without grammar') }
	assert unhighlighted_fn.text == 'run(i32) -> bool'
	assert unhighlighted_fn.runs.len == 0
	unhighlighted_symbol := no_grammar.label_for_symbol(&symbol) or { panic('symbol label lost without grammar') }
	assert unhighlighted_symbol.text == 'struct Name'
	assert unhighlighted_symbol.runs.len == 0
	keyword := Completion{ label: 'if', kind: .keyword }
	assert no_grammar.label_for_completion(&keyword) == none
}

fn test_full_function_signature_and_fallbacks() {
	adapter := adapter_for('')
	completion := Completion{ label: 'run()', kind: .method, detail: Text{true, 'pub fn run(&self)'} }
	label := adapter.label_for_completion(&completion) or { panic('missing label') }
	assert label.text == 'pub fn run(&self)'
	assert label.filter_range == Range{7, 10}
	unknown := Completion{ label: 'plain' }
	assert adapter.label_for_completion(&unknown) == none
	macro_ := Completion{ label: 'foo!', kind: .function, detail: Text{true, 'macro_rules! foo'} }
	macro_label := adapter.label_for_completion(&macro_) or { panic('macro missing') }
	assert macro_label.text == 'foo!'
}

fn test_nested_snippet_label_and_detail_suppression() {
	adapter := adapter_for('')
	completion := Completion{ label: 'snippet', kind: .snippet, is_snippet: true, text_edit: Text{true, 'nested'}, label_detail: Text{true, 'nested'} }
	label := adapter.label_for_completion(&completion) or { panic('snippet missing') }
	assert label.text == 'a…bc'
	assert label.runs[0].range == Range{0, 6}
	assert label.runs[0].id == 'tabstop_replace'
	assert label.runs[1].range == Range{1, 4}
	assert label.runs[1].id == 'tabstop_insert'
}

fn test_asset_and_binary_discovery() {
	adapter := adapter_for('')
	assert adapter.build_asset_name() == 'rust-analyzer-x86_64-unknown-linux-gnu.gz'
	assert build_arch_server_name_linux(true) == 'unknown-linux-musl'
	binary := adapter.check_if_user_installed() or { panic('binary missing') }
	assert binary.path == '/bin/rust-analyzer'
	assert binary.env['SOURCE'] == 'shell'
	override := adapter_for('override')
	overridden := override.check_if_user_installed() or { panic('override binary missing') }
	assert overridden.path == '/toolchain/rust-analyzer'
	broken := adapter_for('broken')
	assert broken.check_if_user_installed() == none
	version := adapter.fetch_latest_server_version(true) or { panic(err) }
	assert version.name == 'v1' && version.digest.value == 'expected'
}

fn test_cached_binary_order_and_download() {
	adapter := adapter_for('download')
	dir := '/cache'.to_owned()
	cached := get_cached_server_binary(&adapter.host, &dir, .zip) or { panic('cache missing') }
	assert cached.path == '/cache/a/rust-analyzer.exe'
	binary := adapter.fetch_server_binary(BinaryVersion{ name: 'v1', url: 'https://example/ra', digest: Text{true, 'expected'} }, '/cache') or { panic(err) }
	assert binary.path == '/cache/rust-analyzer-v1'
	trailing_dot := '/cache/rust-analyzer-v1.'
	assert metadata_path(&trailing_dot) == '/cache/rust-analyzer-v1.metadata'
	valid := adapter_for('cache-valid')
	reused := valid.fetch_server_binary(BinaryVersion{ name: 'v1', digest: Text{true, 'expected'} }, '/cache') or { panic(err) }
	assert reused.path == '/cache/rust-analyzer-v1'
	failed := adapter_for('fail-executable')
	if _ := failed.fetch_server_binary(BinaryVersion{ name: 'v1', digest: Text{true, 'expected'} }, '/cache') {
		assert false
	} else {
		assert err.msg() == 'chmod failed'
	}
}

fn test_manifest_search_and_permission_errors() {
	host := new_host('', host_reply)
	path := 'a/b/c'.to_owned()
	assert manifest_search(&host, &path, 3) or { panic('manifest missing') } == 'a'
	assert manifest_search(&host, &path, 1) == none
	windows := new_host('windows-paths', host_reply)
	drive_directory := 'C:\\work'
	unc_directory := '\\\\server\\share\\folder'
	assert !has_cargo_manifest(&windows, &drive_directory) or { panic(err) }
	assert !has_cargo_manifest(&windows, &unc_directory) or { panic(err) }
	root_file := 'C:\\mod.rs'
	stem := 'mod'
	empty := map[string]string{}
	assert test_fragment(&windows, &empty, &root_file, &stem) == '--'
	work_src := '/work/src'
	work_root := '/work'
	assert has_cargo_manifest(&host, &work_src) or { panic(err) }
	bad := new_host('permission', host_reply)
	if _ := has_cargo_manifest(&bad, &work_root) {
		assert false
	} else {
		assert err.msg() == 'permission denied'
	}
}

fn test_metadata_selection_preserves_source_comparator() {
	host := new_host('', host_reply)
	raw := Json{ raw: '{"packages":[{"id":"path+file:///work/inner#inner@1","manifest_path":"/work/inner/Cargo.toml","targets":[]},{"id":"path+file:///work#outer@1","manifest_path":"/work/Cargo.toml","targets":[]}]}' }
	metadata := parse_cargo_metadata(&raw) or { panic(err) }
	path := '/work/inner/src/lib.rs'.to_owned()
	matched := target_info_from_metadata(&host, metadata, &path) or { panic('manifest missing') }
	assert matched.manifest_dir == '/work'
	assert !matched.has_target
	with_target := Json{ raw: '{"packages":[{"id":"path+file:///work#outer@1","manifest_path":"/work/Cargo.toml","targets":[]},{"id":"path+file:///work/inner#inner@1","manifest_path":"/work/inner/Cargo.toml","targets":[{"name":"bin","kind":["bin"],"src_path":"/work/inner/src/lib.rs"}]}]}' }
	metadata_with_target := parse_cargo_metadata(&with_target) or { panic(err) }
	selected := target_info_from_metadata(&host, metadata_with_target, &path) or { panic('target missing') }
	assert selected.has_target
	assert selected.target.package_name == 'inner'
	assert selected.manifest_dir == '/work'
}

fn test_context_order_and_required_features() {
	host := new_host('', host_reply)
	vars := {
		'STEM':           'main'
		'_test_name':     'example_test'
		'_doc_test_name': 'doc'
	}
	path := Text{true, '/work/src/main.rs'}
	env := map[string]string{}
	result := build_context(&host, &vars, &path, &env, false) or { panic(err) }
	assert result[rust_test_fragment] == '--'
	assert result[rust_package] == 'custom'
	assert result[rust_bin_name] == 'main-bin'
	assert result[rust_bin_kind] == 'bin'
	assert result[rust_bin_required_features_flag] == '--features'
	assert result[rust_bin_required_features] == 'one,two'
	assert result[rust_manifest_dirname] == '/work'
	assert result[rust_test_name] == 'example_test'
}

fn test_task_templates_and_fragments() {
	host := new_host('', host_reply)
	settings := {
		'RUST_DEFAULT_PACKAGE_RUN': 'zed'
		'RUST_TARGET_DIR':          '/target'
	}
	tasks := associated_tasks(&settings)
	assert tasks.len == 9
	for task in tasks {
		assert task.args[1] == '--target-dir'
		assert task.args[2] == '/target'
	}
	assert tasks[7].args == ['run', '--target-dir', '/target', '-p', 'zed']
	vars := {
		rust_bin_name: 'zed'
		rust_bin_kind: 'example'
	}
	file_path := '/work/src/file.rs'
	main_stem := 'main'
	mod_stem := 'mod'
	lib_stem := 'lib'
	assert test_fragment(&host, &vars, &file_path, &main_stem) == '--example=zed'
	assert test_fragment(&host, &vars, &file_path, &mod_stem) == 'src'
	assert test_fragment(&host, &vars, &file_path, &lib_stem) == '--lib'
}

fn test_schema_command_and_client_runnable() {
	adapter := adapter_for('')
	schema := adapter.initialization_options_schema() or { panic('schema missing') }
	assert schema.raw.contains('"cargo"')
	args := [Json{ raw: '{"label":"run"}' }]
	run_command := 'rust-analyzer.runSingle'
	unknown_command := 'unknown'
	command := adapter.client_command(&run_command, &args) or { panic('command missing') }
	assert command.kind == .schedule_task
	assert command.task.args == ['run']
	assert adapter.client_command(&unknown_command, &args) == none
	assert semantic_token_rules(&adapter.host).raw == '[]'
}
