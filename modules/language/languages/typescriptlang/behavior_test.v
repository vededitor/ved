// vtest vflags: -ownership
module typescriptlang

fn fixture(state &string, request &Request) !Reply {
	match request.op {
		.metadata { return Reply{ present: request.path == '/project/package.json', mtime: 100 } }
		.load {
			return Reply{ text: '{"scripts":{"test":"jest","build":"tsc"},"devDependencies":{"jest":"1","@types/node":"1"},"packageManager":"pnpm@9"}' }
		}
		.is_file {
			return Reply{ present: request.path.ends_with('tsserver.js') || request.path.ends_with('pnpm-lock.yaml') }
		}
		.exists { return Reply{ present: request.path.ends_with('cli.js') } }
		.read_text { return Reply{ present: *state == 'yarn' } }
		.node_binary { return Reply{ text: '/bin/node' } }
		.npm_latest {
			return Reply{
				text: if request.package == 'typescript' {
					'6.0.0'
				} else {
					'4.0.0'
				}
			}
		}
		.should_install {
			assert request.package != 'typescript' || request.pin
			return Reply{ present: *state == 'install' }
		}
		.npm_install {
			assert request.packages['typescript'] == '6.0.0'
			assert request.packages['typescript-language-server'] == 'latest'
			return Reply{}
		}
		.highlight_id { return Reply{ present: true, text: request.path.clone() } }
		else { return Reply{} }
	}
}

fn test_parameter_replacement() {
	cases := {
		'adds %i and $value':   'adds (.+?) and (.+?)'
		'costs $':              'costs \\$'
		'literal (a) and 10%%': 'literal \\(a\\) and 10(.+?)'
		'nested $user.name %s': 'nested (.+?) (.+?)'
		'value %# $#$':         'value (.+?) (.+?)\\$'
	}
	for source, expected in cases {
		assert replace_test_name_parameters(&source) == expected
	}
}

fn test_context_cache_and_templates() {
	provider := new_context_provider(new_host('fixture', fixture))
	root := '/project'
	relative := 'src/file.ts'
	data := provider.combined_package_json_data(&root, &relative)
	assert data.package_manager.value == 'pnpm'
	assert data.paths['jest'] == '/project/package.json'
	directory := '/project'
	again := provider.package_json_data(&directory) or { panic(err) }
	assert again.scripts.len == 2
	location := ContextLocation{ worktree_root: Text{ present: true, value: root.clone() }, relative_path: Text{ present: true, value: relative.clone() } }
	vars := {
		'ZED_SYMBOL': 'adds %s'
	}
	context := provider.build_context(&vars, &location) or { panic(err) }
	assert context['TYPESCRIPT_RUNNER'] == 'pnpm'
	assert context['TYPESCRIPT_JEST_TEST_NAME'] == 'adds (.+?)'
	assert context['TYPESCRIPT_JEST_PACKAGE_PATH'] == '/project'
	tasks := provider.associated_tasks(&location) or { panic('tasks') }
	assert tasks.len == 7
	assert tasks[0].command == 'node'
	assert tasks[2].args == ['exec', '--', 'jest', '--runInBand', '--testNamePattern',
		'"$ZED_CUSTOM_TYPESCRIPT_JEST_TEST_NAME"', '$ZED_FILE']
	assert tasks[3].tags == ['ts-test', 'js-test', 'tsx-test']
}

fn test_package_merge_and_framework_tasks() {
	path := '/root/pkg/package.json'
	raw := '{/* package metadata */"devEngines":{"packageManager":[{"name":"unknown"},{"name":"bun@1"}]},"dependencies":{"vitest":"1","mocha":"1","jasmine":"1","@types/bun":"1"},"scripts":{"test":"ok",},}'
	data := package_data(&path, &raw) or { panic(err) }
	assert data.package_manager.value == 'bun'
	mut tasks := []TaskTemplate{}
	data.fill_task_templates(mut tasks)
	assert tasks.len == 9
	assert tasks[0].label == 'vitest file test'
	assert tasks[2].args == ['exec', '--', 'mocha', '$ZED_FILE']
	assert tasks[5].args == ['exec', '--', 'jasmine', '--filter=$ZED_SYMBOL', '$ZED_FILE']
	assert tasks[6].command == 'bun'
	fallback := PackageData{}
	root := '/root'
	host := new_host('fixture', fixture)
	assert detect_package_manager(&root, &host, &fallback) or { panic(err) } == 'pnpm'
}

fn test_lsp_installers() {
	adapter := new_adapter(new_host('yarn', fixture))
	root := '/project'
	assert adapter.tsdk_path(&root) or { panic('sdk') } == '.yarn/sdks/typescript/lib'
	versions := adapter.fetch_latest_server_version() or { panic(err) }
	assert versions.typescript_version == '6.0.0'
	directory := '/cache'
	check := adapter.check_if_version_installed(&versions, &directory)
	assert adapter.host.native.strong_count() == 2
	checked := check.run() or { panic(err) }
	assert checked.present
	assert checked.binary.arguments == [
		'/cache/node_modules/typescript-language-server/lib/cli.mjs',
		'--stdio',
	]
	task := adapter.fetch_server_binary(versions, '/cache')
	installed := task.run() or { panic(err) }
	assert installed.present
	assert installed.binary.path == '/bin/node'
	cached := adapter.cached_server_binary('/cache') or { panic('cached') }
	assert cached.arguments == [
		'/cache/node_modules/typescript-language-server/lib/cli.js',
		'--stdio',
	]
	assert adapter.initialization_options(&root).raw.contains('"provideFormatter":true')
}

fn test_lsp_labels() {
	adapter := new_adapter(new_host('fixture', fixture))
	item := Completion{ label: 'Thing', kind: .class, detail: Text{ present: true, value: 'ignored' }, description: Text{ present: true, value: 'preferred' }, filter_text: Text{ present: true, value: 'Thing' } }
	label := adapter.label_for_completion(&item) or { panic('label') }
	assert label.text == 'Thing preferred'
	assert label.runs[0].id == 'type'
	assert label.filter_range == Range{ end: 5 }
	assert adapter.code_action_kinds() == ['quickfix', 'refactor', 'refactor.extract', 'source']
	language := 'TSX'
	assert adapter.is_opt_in_for(&language)
	assert adapter.language_ids()['TSX'] == 'typescriptreact'
}
