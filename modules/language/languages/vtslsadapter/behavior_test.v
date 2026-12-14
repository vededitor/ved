module vtslsadapter

import sync.arc
import json2

const install_calls = arc.new_atomic(0)

fn fixture_node() arc.Arc[NodeRuntime] {
	return arc.new(NodeRuntime{
		latest_version: fn (package &string) !Version {
			assert *package == package_name
			return Version{ value: '1.2.3' }
		}
		install_latest: fn (dir &string, packages &[]string) ! {
			assert *dir == 'container'
			assert (*packages)[0] == package_name
			install_calls.add(1)
		}
		binary_path:    fn () !string { return '/usr/bin/node'.to_owned() }
		should_install: fn (_ &string, _ &string, _ &string, _ &Version) bool { return false }
	})
}

fn fixture_fs() arc.Arc[FileSystem] {
	return arc.new(FileSystem{
		is_dir:  fn (path &string) bool { return path.ends_with(typescript_yarn_tsdk_path) }
		is_file: fn (path &string) bool {
			return path.ends_with('.yarn/sdks/typescript/lib/tsserver.js')
		}
		exists:  fn (_ &string) bool { return true }
	})
}

fn test_diagnostic_regex_equivalence() {
	examples := {
		'The expected type comes from the return type of this signature.':                                                                                                                           'The expected type comes from the return type of this signature.'
		"Property 'baz' is missing in type '{ foo: string; bar: string; }' but required in type 'User'.":                                                                                            'Property `baz` is missing in type \n```typescript\n{ foo: string; bar: string; }\n```\n but required in type `User`.'
		"Type '() => { foo: string; bar: string; }' is not assignable to type 'GetUserFunction'.\n  Property 'baz' is missing in type '{ foo: string; bar: string; }' but required in type 'User'.": 'Type \n```typescript\n() => { foo: string; bar: string; }\n```\n is not assignable to type `GetUserFunction`.\n  Property `baz` is missing in type \n```typescript\n{ foo: string; bar: string; }\n```\n but required in type `User`.'
		"'' and 'x'":                                                                                                                                                                                '`` and `x`'
		"' x'":                                                                                                                                                                                      "' x'"
		"'  x'":                                                                                                                                                                                     '\n```typescript\n  x\n```\n'
		"'a\u00a0b'":                                                                                                                                                                                '\n```typescript\na\u00a0b\n```\n'
	}
	for input, expected in examples {
		assert (enhance_diagnostic_message(&input) or { panic('message') }) == expected
	}
}

fn test_tsdk_yarn_priority_and_typescript_seven() {
	adapter := new_adapter(fixture_node(), fixture_fs())
	delegate := Delegate{ root: '/project' }
	assert (adapter.tsdk_path(&delegate) or { panic('tsdk') }) == typescript_yarn_tsdk_path
	no_server := new_adapter(fixture_node(), arc.new(FileSystem{ is_dir: fn (_ &string) bool {
		return false
	}, is_file: fn (_ &string) bool { return false } }))
	assert no_server.tsdk_path(&delegate) == none
}

fn test_binary_jobs_env_and_cache() {
	install_calls.store(0)
	adapter := new_adapter(fixture_node(), fixture_fs())
	version := adapter.fetch_latest_server_version() or { panic(err) }
	assert version.value == '1.2.3'
	delegate := Delegate{ installed_binary: '/custom/vtsls', environment: {
		'PATH': '/custom'
	} }
	user := adapter.check_if_user_installed(&delegate) or { panic('user') }
	assert user.path == '/custom/vtsls'
	assert user.arguments == ['/custom/vtsls', '--stdio']
	env := (user.env or { panic('env') }).clone()
	assert env['PATH'] == '/custom'
	task := adapter.fetch_server_binary(Version{ value: 'ignored' }, 'container')
	binary := task.run() or { panic(err) }
	assert install_calls.load() == 1
	assert binary.path == '/usr/bin/node'
	assert binary.arguments == ['container/' + server_path, '--stdio']
	container := 'container'
	check := adapter.check_if_version_installed(&version, &container)
	assert (check.run() or { panic('installed') }).path == '/usr/bin/node'
	assert (adapter.cached_server_binary('container') or { panic('cached') }).path == '/usr/bin/node'
}

fn test_completion_label_description_precedes_detail() {
	adapter := new_adapter(fixture_node(), fixture_fs())
	item := CompletionItem{ label: 'Widget', kind: .class, description: 'type', detail: 'detail', filter_text: 'Wid' }
	grammar := Grammar{ highlights: {
		'type': 17
	} }
	rendered := adapter.label_for_completion(&item, grammar) or { panic('completion') }
	assert rendered.text == 'Widget type'
	assert rendered.label_length == 6
	assert rendered.highlights == [Highlight{ start: 0, end: 6, id: 17 }]
	assert (rendered.filter_text or { panic('filter') }) == 'Wid'
	assert adapter.label_for_completion(&item, none) == none
	kinds := adapter.code_action_kinds() or { panic('kinds') }
	assert kinds == ['quickfix', 'refactor', 'refactor.extract', 'source']
	assert adapter.language_ids()['TSX'] == 'typescriptreact'
}

fn test_workspace_config_deep_overrides_and_defaults() {
	adapter := arc.new(new_adapter(fixture_node(), fixture_fs()))
	overrides := json2.decode[json2.Any]('{"typescript":{"suggest":{"completeFunctionCalls":false}},"vtsls":{"experimental":{"completion":{"entriesLimit":10}}}}') or { panic(err) }
	task := workspace_configuration(adapter, Delegate{ root: '/project', override_options: overrides })
	config := task.run() or { panic(err) }
	text := json2.encode(config)
	assert text.contains('"entriesLimit":10')
	assert text.contains('"maxTsServerMemory":8192')
	assert text.contains('"completeFunctionCalls":false')
	assert text.contains('"completeFunctionCalls":true')
	assert text.contains('"tsdk":".yarn/sdks/typescript/lib"')
	assert text.contains('"enumMemberValues":{"enabled":true}')
}

fn test_prompt_response_merge_and_ignored_actions() {
	adapter := new_adapter(fixture_node(), fixture_fs())
	ignored := PromptResponseContext{ selected_title: 'Once', message: 'Update imports for foo' }
	assert adapter.process_prompt_response(&ignored) == none
	unrelated := PromptResponseContext{ selected_title: 'Always', message: 'Other question' }
	assert adapter.process_prompt_response(&unrelated) == none
	context := PromptResponseContext{ selected_title: 'Never', message: 'Update imports for renamed file' }
	update := adapter.process_prompt_response(&context) or { panic('update') }
	existing := json2.decode[json2.Any]('{"typescript":{"other":true,"updateImportsOnFileMove":{"enabled":"always"}},"other":17}') or { panic(err) }
	merged := update.merge_settings(&existing)
	text := json2.encode(merged)
	assert text.contains('"other":17')
	assert text.contains('"other":true')
	assert text.count('"enabled":"never"') == 2
	assert !text.contains('always')
}

fn test_missing_runtime_is_explicit() {
	adapter := new_adapter(arc.new(NodeRuntime{}), arc.new(FileSystem{}))
	adapter.fetch_latest_server_version() or {
		assert err.msg().contains('adapter unavailable')
		return
	}
	assert false
}
