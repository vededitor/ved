// SPDX-License-Identifier: GPL-3.0-or-later
// Focused V regressions for the translated local algorithms and adapter order.
module pythonlang

import os

__global (
	test_requests       []string
	test_settings       string
	test_releases       int
	test_metadata       bool
	test_digest         string
	test_probe_count    int
	test_environments   []PythonEnvironment
	test_workspace_dirs []string
)

fn record_release(_ u64) { test_releases++ }

fn mock_parent(path &string) Reply {
	if *path in ['', '/'] { return Reply{} }
	mut parent := ''.clone()
	if index := path.last_index('/') { parent = (*path)[..index] }
	if parent.len == 0 && path.starts_with('/') { return Reply{ present: true, text: '/' } }
	return Reply{ present: true, text: parent.clone() }
}

fn mocked_request(id u64, request &Request) !Reply {
	test_requests << request.op.str() + ':' + request.path + ':' + request.text
	match request.op {
		.log { return Reply{} }
		.path_join { return Reply{ text: os.join_path(request.path, request.other_path) } }
		.path_parent { return mock_parent(&request.path) }
		.path_filename { return Reply{ present: true, text: os.file_name(request.path) } }
		.path_extension {
			return Reply{ present: os.file_name(request.path).contains('.'), text: os.file_name(request.path).all_after_last('.') }
		}
		.path_with_extension {
			return Reply{ text: request.path.all_before_last('.') + '.' + request.text }
		}
		.path_display, .path_to_utf8, .norm_case {
			return Reply{ present: true, text: request.path.clone() }
		}
		.relative_path {
			if request.path.starts_with('/') || request.path.split('/').contains('..') {
				return Reply{}
			}
			return Reply{ present: true, text: request.path.replace('\\', '/') }
		}
		.path_to_uri { return Reply{ present: true, text: 'file://' + request.path } }
		.path_strip_prefix {
			if request.path == request.other_path { return Reply{ present: true } }
			prefix := request.other_path.trim_right('/') + '/'
			if request.path.starts_with(prefix) {
				return Reply{ present: true, text: request.path[prefix.len..] }
			}
			return Reply{}
		}
		.path_starts_with {
			return Reply{ success: request.path == request.other_path || request.path.starts_with(request.other_path.trim_right('/') + '/') }
		}
		.path_components {
			mut count := 0
			for part in request.path.split('/') { if part.len > 0 && part != '.' { count++ } }
			return Reply{ number: count }
		}
		.path_compare {
			return Reply{
				number: if request.path == request.other_path {
					0
				} else if request.path < request.other_path {
					-1
				} else {
					1
				}
			}
		}
		.split_paths { return Reply{ strings: request.text.split(':') } }
		.user_home { return Reply{ present: true, text: '/fallback-home' } }
		.env_var {
			if request.text == 'PATH' {
				return Reply{ present: true, text: '/global/bin:/missing' }
			}
			if request.text == 'CONDA_PREFIX' {
				return Reply{ present: true, text: '/conda/active' }
			}
			return Reply{}
		}
		.global_locations { return Reply{ strings: ['/global/bin', '/extra/bin'] } }
		.exists {
			if request.has_directory {
				return Reply{
					success: request.path in ['workspace/app/pyproject.toml', 'workspace/pyproject.toml',
						'workspace/uv.lock']
				}
			}
			return Reply{ success: request.path != '/missing' }
		}
		.is_file {
			return Reply{ success: request.path.ends_with('/activate') || request.path.ends_with('/activate.fish') }
		}
		.is_virtualenv { return Reply{ success: request.path.contains('.venv') } }
		.read_first_line {
			return Reply{ present: true, text: '\u00a0chosen\u3000' }
		}
		.settings {
			return Reply{
				present: test_settings.len > 0
				value:   Json{
					raw: if test_settings.len > 0 {
						test_settings.clone()
					} else {
						'null'
					}
				}
			}
		}
		.terminal_settings { return Reply{ present: true, conda_manager: .conda } }
		.task_settings {
			return Reply{
				env: {
					'TEST_RUNNER': if id == 10 { 'unittest' } else { 'pytest' }
				}
			}
		}
		.active_toolchain {
			return Reply{ toolchain: Toolchain{ present: true, path: '/project/.venv/bin/python' } }
		}
		.decode_environment {
			fields := json_fields(&request.value)
			if !fields.is_object || 'invalid' in fields.values { return Reply{} }
			kind_name := string_field(&fields, 'kind')
			kind := match kind_name.value {
				'Conda' { EnvironmentKind.conda }
				'Pyenv' { .pyenv }
				'Uv' { .uv }
				else { .venv }
			}
			return Reply{ present: true, environment: PythonEnvironment{ kind: KindOption{ present: kind_name.present, value: kind }, name: string_field(&fields, 'name'), executable: string_field(&fields, 'executable'), prefix: string_field(&fields, 'prefix'), version: string_field(&fields, 'version'), manager: string_field(&fields, 'manager'), extra: request.value.clone() } }
		}
		.encode_environment {
			mut fields := object_or_empty(&request.environment.extra)
			fields.values['executable'] = if request.environment.executable.present {
				json_string(&request.environment.executable.value)
			} else {
				'null'
			}
			return Reply{ present: true, value: json_object(&fields.values) }
		}
		.shell_quote {
			if request.text.contains('\n') { return Reply{} }
			return Reply{ present: true, text: "'" + request.text.replace("'", "'\\''") + "'" }
		}
		.shell_activate { return Reply{ text: 'source' } }
		.which {
			if id == 98 { return Reply{} }
			if id == 20 && request.path == 'pyright-langserver' { return Reply{} }
			if request.path == 'python3' { return Reply{ present: true, text: '/shim/python3' } }
			if request.path == 'python' { return Reply{ present: true, text: '/real/python' } }
			return Reply{ present: true, text: '/resolved/' + request.path }
		}
		.shell_env {
			return Reply{
				env: {
					'PATH': '/known/bin'
				}
			}
		}
		.process {
			if id == 50 {
				assert test_releases == 1
			}
			if request.args == ['-c', 'print(1 + 2)'] {
				test_probe_count++
				return Reply{
					success: true
					text:    if request.path == '/shim/python3' {
						'not Python'
					} else {
						' 3\n'
					}
				}
			}
			if request.args == ['config', '--output-format', 'json'] {
				return Reply{ success: true, text: '{"lint.enable":{"value_type":"bool","default":true}}' }
			}
			return Reply{ success: id != 99 }
		}
		.download_dir { return Reply{ present: true, text: '/downloads' } }
		.npm_installed { return Reply{ present: true, text: '/node_modules' } }
		.node_binary { return Reply{ text: '/node' } }
		.npm_latest { return Reply{ text: '1.2.3' } }
		.npm_should_install { return Reply{ success: id == 21 } }
		.npm_install, .make_dirs, .download, .make_executable, .remove_except, .write_metadata {
			return Reply{ success: true }
		}
		.try_exec {
			if id == 31 { return error('cannot execute cached binary') }
			return Reply{}
		}
		.read_metadata {
			return Reply{ metadata: Metadata{ present: test_metadata, digest: Text{ present: test_digest.len > 0, value: test_digest.clone() } } }
		}
		.read_dir {
			return Reply{ strings: ['/cache/ty-a', '/cache/ty-a.metadata', '/cache/ty-b'] }
		}
		.latest_release {
			assert request.require_assets && !request.pre_release
			return Reply{ release: Release{ tag_name: 'v1', assets: [Asset{ name: 'ty-x86_64-unknown-linux-gnu.tar.gz', url: 'https://example/ty', digest: Text{ present: true, value: 'sha256:known' } }] } }
		}
		.filtered_label {
			return Reply{ label: Label{ present: true, text: request.text.clone(), filter_range: Range{ end: request.depth }, highlights: request.highlights.clone() } }
		}
		.highlight { return Reply{ highlights: [HighlightRun{ range: request.range, id: 7 }] } }
		.semantic_rules { return Reply{ present: true, value: Json{ raw: '{}' } } }
		.language_server_command { return Reply{ binary: Binary{ present: true, path: '/ruff' } } }
		.pet_discover {
			test_workspace_dirs = request.args.clone()
			return Reply{ environments: test_environments.clone() }
		}
		.pet_resolve { return Reply{} }
	}
}

fn host(id u64) Host {
	return Host{ static_context: true, context_id: id, request: mocked_request }
}

fn reset_requests() { test_requests = []string{} }

fn request_count(op string) int {
	mut count := 0
	for item in test_requests { if item.starts_with(op + ':') { count++ } }
	return count
}

fn test_completion_priorities_and_server_differences() {
	println('test_completion_priorities_and_server_differences')
	mut items := [Completion{ label: '__private', has_kind: true, kind: .variable },
		Completion{ label: 'arg=', has_kind: true, kind: .variable, detail: Text{ present: true, value: 'Auto-import' } },
		Completion{ label: '__dunder__', has_kind: true, kind: .method }]
	process_pyright_completions(mut items)
	assert items[0].sort_text.value == '1024__private'
	assert items[1].sort_text.value == '0104arg='
	assert items[2].sort_text.value == '1036__dunder__'
	pylsp := new_pylsp(host(0))!
	pylsp.process_completions(mut items)
	assert items[1].sort_text.value == '00104arg='
	pyrefly := new_pyrefly(host(0))!
	pyrefly.process_completions(mut items)
	assert items[1].sort_text.value == '00104arg='
}

fn test_normalization_nested_wins_and_scalar_sections_survive() {
	println('test_normalization_nested_wins_and_scalar_sections_survive')
	mut config := Json{ raw: '{"python":{"analysis":{"mode":"nested"},"keep":1},"python.analysis":{"mode":"flat","other":true}}' }
	normalize_pyright_analysis_configuration(mut config, 'python')
	root := json_fields(&config)
	python := child_fields(&root, 'python')
	nested := child_fields(&python, 'analysis')
	flat := child_fields(&root, 'python.analysis')
	assert nested.values == flat.values
	assert nested.values['mode'] == '"nested"'
	assert nested.values['other'] == 'true'
	mut scalar := Json{ raw: '{"python":3,"python.analysis":{"x":true}}' }
	before := scalar.raw.clone()
	normalize_pyright_analysis_configuration(mut scalar, 'python')
	assert scalar.raw == before
}

fn test_workspace_configuration_precedence() {
	println('test_workspace_configuration_precedence')
	test_settings = '{"python":{"pythonPath":"manual"}}'
	pyright := new_pyright(host(0))!
	toolchain := Toolchain{ present: true, path: '/auto/python', as_json: Json{ raw: '{}' } }
	configured := pyright.workspace_configuration(&toolchain)!
	root := json_fields(&configured)
	python := child_fields(&root, 'python')
	assert python.values['pythonPath'] == '"manual"'
	test_settings = '{"python":5}'
	replaced := pyright.workspace_configuration(&toolchain)!
	replaced_root := json_fields(&replaced)
	replaced_python := child_fields(&replaced_root, 'python')
	assert replaced_python.values['pythonPath'] == '"/auto/python"'
	based := new_basedpyright(host(0))!
	preserved := based.workspace_configuration(&toolchain)!
	preserved_root := json_fields(&preserved)
	assert preserved_root.values['python'] == '5'
	analysis := child_fields(&preserved_root, 'basedpyright.analysis')
	assert analysis.values['typeCheckingMode'] == '"standard"'
	test_settings = ''
}

fn test_ruff_schema_nested_properties_and_enum() {
	println('test_ruff_schema_nested_properties_and_enum')
	raw := Json{ raw: r'{"lint.mode":{"doc":"Mode","value_type":"\"one\" | \"two\"","default":"one"},"lint.items":{"value_type":"list[int]"},"mapping":{"value_type":"dict[str,int]"}}' }
	converted := convert_ruff_schema(&raw)
	root := json_fields(&converted)
	props := child_fields(&root, 'properties')
	lint := child_fields(&props, 'lint')
	lint_props := child_fields(&lint, 'properties')
	mode := child_fields(&lint_props, 'mode')
	assert mode.values['enum'] == '["one","two"]'
	assert mode.values['markdownDescription'] == '"Mode"'
	items := child_fields(&lint_props, 'items')
	assert items.values['items'] == '{"type":"integer"}'
}

fn test_manifest_outer_workspace_and_task_targets() {
	println('test_manifest_outer_workspace_and_task_targets')
	h := host(10)

	found := manifest_search('workspace/app/deep', 4, &h)!

	assert found.present && found.value == 'workspace'
	vars := {
		'RELATIVE_FILE':         'pkg/test_sample.py'
		'_unittest_class_name':  'Test'
		'_unittest_method_name': 'case'
		'_pytest_method_name':   'case'
	}

	assert build_unittest_target(&vars, &h)!.value == 'pkg.test_sample.Test.case'

	assert build_pytest_target(&vars).value == 'pkg/test_sample.py::case'

	tasks := associated_tasks(.pytest)

	assert tasks.len == 5
	assert tasks[0].args[1] == '"\$ZED_SELECTED_TEXT"'
	assert tasks[4].args[2] == '"\$ZED_CUSTOM_PYTHON_TEST_TARGET"'

	context := build_context(&vars, &ContextLocation{ has_file: true, worktree_id: 5, relative_path: 'pkg/test_sample.py' }, &h)!

	assert context[python_active_toolchain] == '/project/.venv/bin/python'
}

fn test_environment_priority_distance_and_borrowed_api() {
	println('test_environment_priority_distance_and_borrowed_api')
	h := host(0)
	assert env_priority(KindOption{ present: true, value: .uv_workspace }) == 0
	assert env_priority(KindOption{ present: true, value: .hatch }) == 13
	assert env_priority(KindOption{}) == 14
	near := wr_distance('/work', 'sub', &Text{ present: true, value: '/work/sub/deep' }, &h)!
	assert near.category == 0 && near.components == 1
	far := wr_distance('/work', 'sub', &Text{ present: true, value: '/work/other' }, &h)!
	assert far.category == 1
	assert distance_compare(near, far) == -1
	env := {
		'HOME': '/project-home'
	}
	mut api := environment_from_env(&env, &h)!
	assert api.get_user_home(&env, &h)!.value == '/project-home'
	assert api.get_root().present == false
	assert api.get_know_global_search_locations(&env, &h)! == ['/global/bin', '/extra/bin']
	assert env['HOME'] == '/project-home'
}

fn test_conda_activation_never_falls_back_to_base() {
	println('test_conda_activation_never_falls_back_to_base')
	provider := new_toolchain_provider(host(0))!
	no_name := Toolchain{ present: true, as_json: Json{ raw: '{"kind":"Conda","manager":"/bin/micromamba"}' } }
	commands := provider.activation_script_with_manager(&no_name, .powershell, .auto)!
	assert commands == ['(& micromamba shell hook --shell powershell) | Out-String | Invoke-Expression']
	named := Toolchain{ present: true, as_json: Json{ raw: '{"kind":"Conda","manager":"/bin/conda","name":"a; echo b"}' } }
	quoted := provider.activation_script_with_manager(&named, .posix, .conda)!
	assert quoted == ["conda activate 'a; echo b'"]
	invalid := Toolchain{ present: true, as_json: Json{ raw: '{"kind":"Conda","manager":"/bin/conda","name":"a\\nb"}' } }
	assert provider.activation_script_with_manager(&invalid, .posix, .conda)!.len == 0
}

fn test_download_cache_digest_and_cleanup_order() {
	println('test_download_cache_digest_and_cleanup_order')
	adapter := new_ty(host(0))!
	latest := adapter.fetch_latest_server_version()!
	assert latest.url == 'https://example/ty'
	version := BinaryVersion{ name: 'v1', url: 'https://example/ty', digest: Text{ present: true, value: 'same' } }
	test_metadata = true
	test_digest = 'same'
	reset_requests()
	binary := adapter.fetch_server_binary(&version, '/cache')!
	assert binary.arguments == ['server']
	assert request_count('try_exec') == 1 && request_count('download') == 0
	test_digest = 'different'
	reset_requests()
	_ = adapter.fetch_server_binary(&version, '/cache')!
	assert request_count('try_exec') == 0 && request_count('download') == 1
	mut operations := []string{}
	for item in test_requests {
		if item.starts_with('download:') || item.starts_with('make_executable:') || item.starts_with('remove_except:') || item.starts_with('write_metadata:') {
			operations << item.all_before(':')
		}
	}
	assert operations == ['download', 'make_executable', 'remove_except', 'write_metadata']
	test_metadata = false
}

fn test_npm_fallback_and_python_probe_cache() {
	println('test_npm_fallback_and_python_probe_cache')
	adapter := new_pyright(host(20))!
	binary := adapter.check_if_user_installed(&Toolchain{})!
	assert binary.path == '/resolved/node'
	assert binary.arguments == ['/node_modules/pyright/langserver.index.js', '--stdio']
	mut pylsp := new_pylsp(host(0))!
	test_probe_count = 0
	assert pylsp.base_venv()! == '/downloads/pylsp-venv'
	assert pylsp.base_venv()! == '/downloads/pylsp-venv'
	assert test_probe_count == 2
}

fn test_labels_keep_supported_missing_highlight_distinction() {
	println('test_labels_keep_supported_missing_highlight_distinction')
	grammar := Grammar{ present: true }
	item := Completion{ label: 'value', has_kind: true, kind: .variable, label_description: Text{ present: true, value: 'description' } }
	pyright := new_pyright(host(0))!
	label := pyright.label_for_completion(&item, &grammar)!
	assert label.present && label.text == 'value description' && label.highlights.len == 0
	pylsp := new_pylsp(host(0))!
	assert !pylsp.label_for_completion(&item, &grammar)!.present
}

fn test_arc_context_lifetime_and_missing_adapter() {
	println('test_arc_context_lifetime_and_missing_adapter')
	test_releases = 0
	{
		owner := new_native(5, record_release)
		assert native_count(&owner) == 1
		{
			other := owner.clone()
			assert native_count(&owner) == 2
			consume_native(other)
		}
		assert native_count(&owner) == 1
	}
	assert test_releases == 1
	missing := new_ty(Host{ static_context: true })!
	missing.fetch_latest_server_version() or {
		assert err.msg().contains('missing Python native/sibling adapter')
		return
	}
	assert false
}

fn test_unicode_trim_follows_rust_whitespace() {
	println('test_unicode_trim_follows_rust_whitespace')
	h := host(0)
	raw := Json{ raw: '{"mode":{"value_type":"\\u00a0\\\"one\\\"\\u3000|\\u00a0\\\"two\\\"\\u3000"}}' }
	result := convert_ruff_schema(&raw)
	root := json_fields(&result)
	props := child_fields(&root, 'properties')
	mode := child_fields(&props, 'mode')
	assert mode.values['enum'] == '["one","two"]'
	assert get_worktree_venv_declaration('/work', &h)!.value == 'chosen'
}

fn test_basedpyright_ignores_wrapper_only_activation_map() {
	test_settings = ''
	toolchain := Toolchain{ present: true, path: '/picked/python', as_json: Json{ raw: '{"activation_scripts":5}' } }
	pyright := new_pyright(host(0))!
	left := pyright.workspace_configuration(&toolchain)!
	left_fields := json_fields(&left)
	assert 'python' !in left_fields.values
	based := new_basedpyright(host(0))!
	right := based.workspace_configuration(&toolchain)!
	right_fields := json_fields(&right)
	python := child_fields(&right_fields, 'python')
	assert python.values['pythonPath'] == '"/picked/python"'
}

fn test_ruff_guard_is_consumed_before_schema_process() {
	test_releases = 0
	adapter := new_ruff(host(50))!
	guard := new_cached_binary_guard(new_native(30, record_release))
	result := adapter.initialization_options_schema(guard)!
	assert result.present
	assert test_releases == 1
}

fn test_task_defaults_and_global_activation_setting() {
	tasks := associated_tasks(.unittest)
	assert tasks[0].reveal == 'always' && tasks[0].reveal_target == 'dock'
	assert tasks[0].shell == 'system' && tasks[0].save == 'none'
	assert !tasks[0].show_summary && !tasks[0].show_command
	provider := new_toolchain_provider(host(0))!
	toolchain := Toolchain{ present: true, as_json: Json{ raw: '{"kind":"Conda","manager":"/bin/micromamba","name":"chosen"}' } }
	assert provider.activation_script(&toolchain, .posix)! == ["conda activate 'chosen'"]
}

fn test_pylsp_failure_is_cached() {
	reset_requests()
	mut adapter := new_pylsp(host(98))!
	adapter.base_venv() or {
		assert err.msg().contains('Could not find Python installation')
		''
	}
	count := request_count('which')
	adapter.base_venv() or {
		assert err.msg().contains('Could not find Python installation')
		''
	}
	assert count == 2 && request_count('which') == 2
}

fn test_discovery_sort_priorities_and_workspace_ancestors() {
	test_environments = [
		PythonEnvironment{ kind: KindOption{ present: true, value: .uv }, executable: Text{ present: true, value: '/b/bin/python' }, project: Text{ present: true, value: '/work/other' } },
		PythonEnvironment{ kind: KindOption{ present: true, value: .homebrew }, name: Text{ present: true, value: 'chosen' }, executable: Text{ present: true, value: '/z/bin/python' } },
		PythonEnvironment{ kind: KindOption{ present: true, value: .conda }, executable: Text{ present: true, value: '/a/bin/python' }, project: Text{ present: true, value: '/work/sub/deep' } },
	]
	provider := new_toolchain_provider(host(0))!
	variables := map[string]string{}
	result := provider.list('/work', 'sub', &variables)!
	assert result.toolchains.len == 3
	assert result.toolchains[0].path == '/z/bin/python'
	assert result.toolchains[1].path == '/a/bin/python'
	assert result.toolchains[2].path == '/b/bin/python'
	assert test_workspace_dirs == ['/work/sub', '/work']
	test_environments = []PythonEnvironment{}
}

fn test_toolchain_equality_uses_user_visible_identity() {
	lhs := Toolchain{ present: true, name: 'Python', path: '/python', as_json: Json{ raw: '{"metadata":1}' } }
	rhs := Toolchain{ present: true, name: 'Python', path: '/python', as_json: Json{ raw: '{"metadata":"entirely different"}' } }
	assert toolchain_equal(&lhs, &rhs)
	other := Toolchain{ present: true, name: 'Python', path: '/other/python', as_json: lhs.as_json.clone() }
	assert !toolchain_equal(&lhs, &other)
}
