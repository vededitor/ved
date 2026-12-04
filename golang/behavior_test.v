// vtest vflags: -ownership
module golang

fn fixture(state &string, request &Request) !Reply {
	match request.op {
		.which {
			return Reply{
				present: *state != 'missing'
				text:    if request.path == 'go' {
					'/bin/go'
				} else {
					'/bin/gopls'
				}
			}
		}
		.latest_release { return Reply{ text: 'gopls/v0.20.0' } }
		.command {
			if request.args == ['version'] {
				return Reply{
					success: true
					text:    if request.path.contains('gopls') {
						'golang.org/x/tools/gopls v0.20.0'
					} else {
						'go version go1.24.2 linux/amd64'
					}
				}
			}
			return Reply{ success: true }
		}
		.is_file { return Reply{ present: request.path == '/repo/go.mod' } }
		.read_dir {
			return Reply{
				entries: [Entry{ path: '/cache/gopls_old', is_file: true },
					Entry{ path: '/cache/gobin' }, Entry{ path: '/cache/gopls_new', is_file: true }]
			}
		}
		.initialization_settings {
			return Reply{ present: true, text: '{"hints":{"parameterNames":false},"usePlaceholders":true}' }
		}
		.workspace_settings { return Reply{} }
		.highlight {
			return Reply{ runs: [Run{ range: Range{ end: request.range.end - request.range.start }, id: 'syntax' }] }
		}
		.semantic_rules { return Reply{ text: '[]' } }
		else { return Reply{} }
	}
}

fn test_go_installer_and_shared_owner() {
	adapter := new_adapter(new_host('fixture', fixture), false)
	state := notification_state()
	version := adapter.fetch_latest_server_version(&state) or { panic(err) }
	assert version.value == '0.20.0'
	task := adapter.fetch_server_binary(version.clone(), '/cache')
	assert adapter.host.native.strong_count() == 2
	binary := task.run() or { panic(err) }
	assert binary.path == '/cache/gopls_0.20.0_go_1.24.2'
	assert binary.arguments == ['-mode=stdio']
	cached := adapter.cached_server_binary('/cache') or { panic('cache missing') }
	assert cached.path == '/cache/gopls_new'
	assert adapter.check_if_user_installed() or { panic('missing user') } == Binary{ path: '/bin/gopls', arguments: ['-mode=stdio'] }
	config := adapter.initialization_options(true) or { panic(err) }
	assert config.raw.contains('"parameterNames":false')
	assert config.raw.contains('"constantValues":true')
	assert config.raw.contains('"semanticTokens":true')
}

fn test_go_versions_labels_and_tasks() {
	output := 'go version go1.24.2 linux'
	assert parse_version_output(&output) or { panic(err) } == '1.24.2'
	bad := 'no version'
	if _ := parse_version_output(&bad) {
		assert false
	}
	adapter := new_adapter(new_host('fixture', fixture), false)
	completion := Completion{ label: 'foo.Bar', kind: .function, detail: Text{ present: true, value: 'func(x int) string' } }
	label := adapter.label_for_completion(&completion) or { panic('label') }
	assert label.text == 'foo.Bar(x int) string'
	assert label.filter_range == Range{ end: 7 }
	assert label.runs[0].range.start == 3
	source := 'first\n  second\n\t\u2003third'
	assert adapter.diagnostic_message_to_markdown(&source) == 'first\n\nsecond\n\nthird'
	arg := Json{ raw: '{"Tests":["TestA","TestB",42],"Benchmarks":["BenchX"],"URI":"file:///home/example/hello%20world/file_test.go"}' }
	task := go_test_task_template(&arg, .posix) or { panic('task') }
	assert task.args == ['test', '-test.fullpath=true', '-timeout', '30s', '-run', '^(TestA|TestB)$',
		'-bench', '^BenchX$', '.']
	assert task.cwd.value == '/home/example/hello world'
	windows := Json{ raw: '{"Tests":["TestA"],"URI":"file:///C:/repo/file.go"}' }
	wt := go_test_task_template(&windows, .windows) or { panic('windows') }
	assert wt.cwd.value == 'C:\\repo'
}

fn test_go_runnables_and_context() {
	resolver := RunnableResolver{}
	buffer := 'name label "one" "two" label'
	local := [Capture{ name: '_field_name', range: Range{ end: 4 } },
		Capture{ is_run: true, range: Range{ start: 11, end: 16 } },
		Capture{ name: '_field_name', range: Range{ start: 5, end: 10 } },
		Capture{ is_run: true, range: Range{ start: 17, end: 22 } }]
	shared := [Capture{ name: '_field_check', range: Range{ start: 23, end: 28 } }]
	resolved := resolver.resolve(&local, &shared, &buffer) or { panic('resolver') }
	assert resolved.extra_captures['_table_test_case_name'] == '"two"'
	provider := ContextProvider{ host: new_host('fixture', fixture) }
	vars := {
		'ZED_WORKTREE_ROOT': '/repo'
		'_subtest_name':     '"a b.(x)"'
	}
	location := Text{ present: true, value: '/repo/pkg/file.go' }
	context := provider.build_context(&vars, &location) or { panic(err) }
	assert context['GO_PACKAGE'] == './pkg'
	assert context['GO_MODULE_ROOT'] == '/repo'
	assert context['GO_SUBTEST_NAME'] == 'a_b\\.\\(x\\)'
	assert provider.associated_tasks().len == 13
}
