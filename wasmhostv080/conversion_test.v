// vtest vflags: -ownership
module wasmhostv080

import sync.arc

struct TestJsonCodec {
mut:
	parsed   []string
	rendered []string
	accepted map[string]string
	errors   []Failure
	contexts []string
}

fn (mut codec TestJsonCodec) parse_json(text &string) !JsonValue {
	codec.parsed << text.clone()
	if codec.errors.len > 0 { return codec.errors.pop() }
	if *text !in codec.accepted { return error('json rejected: ${*text}') }
	return JsonValue{ encoded: codec.accepted[*text].clone() }
}

fn (mut codec TestJsonCodec) stringify_json(value &JsonValue) string {
	codec.rendered << value.encoded.clone()
	return value.encoded.clone()
}

fn (mut codec TestJsonCodec) with_error_context(error Failure, context string) Failure {
	codec.contexts << context.clone()
	contextual := conversion_context_error(&error, &context)
	drop_owned(error)
	drop_owned(context)
	return contextual
}

fn conversion_context_error(error &Failure, context &string) Failure {
	mut owners := []Handle{cap: error.native_errors.len}
	for i in 0 .. error.native_errors.len { owners << error.native_errors[i].clone() }
	return Failure{
		display:       context.clone()
		debug:         context.clone() + '\n\nCaused by:\n    ' + error.debug.clone()
		native_errors: owners
	}
}

fn json_codec() TestJsonCodec {
	return TestJsonCodec{
		accepted: {
			' { "launch": true } ': '{"launch":true}'
			'null':                 'null'
			'{}':                   '{}'
			'[]':                   '[]'
			'{"type":"object"}':    '{"type":"object"}'
		}
	}
}

fn test_api_versions_ranges_and_command_environment_order() {
	assert min_version == ApiVersion{ major: 0, minor: 8, patch: 0 } && max_version == min_version
	range := range_to_native(Range{ start: 4294967295, end: 0 })
	assert range.start == 4294967295 && range.end == 0
	command := command_to_native(Command{
		command: 'a\\b/bin'
		args:    ['--one', 'two words']
		env:     [
			EnvVar{ key: 'X', value: 'first' },
			EnvVar{ key: 'X', value: 'last' },
		]
	})
	assert command.command.to_string_lossy() == 'a\\b/bin'
	assert command.args == (['--one', 'two words'])
	assert command.env.len == 2 && command.env[0].value == 'first' && command.env[1].value == 'last'
}

fn test_ip_address_families_and_optional_tcp_fields() {
	ipv4 := IpAddress{ family: .ipv4, ipv4: [u8(127), 0, 0, 1]! }
	ipv6 := IpAddress{ family: .ipv6, ipv6: [u16(0x2001), 0x0db8, 0, 0, 1, 2, 3, 0xffff]! }
	assert ip_from_native(ip_to_native(ipv4)) == ipv4 && ip_from_native(ip_to_native(ipv6)) == ipv6
	native := tcp_arguments_to_native(TcpArguments{ host: ipv6, port: 65535, timeout: u64(0xffffffffffffffff) })
	assert native.port == 65535 && native.timeout or { panic('missing') } == u64(0xffffffffffffffff)
	assert native.stdio_proxy == none
	tcp := tcp_arguments_from_native(native)
	assert tcp.host == ipv6 && tcp.port == 65535
	absent := tcp_template_from_native(NativeTcpArgumentsTemplate{})
	assert absent.host == none && absent.port == none && absent.timeout == none
	template := TcpArgumentsTemplate{ host: ipv4, port: u16(0), timeout: u64(0) }
	assert tcp_template_from_native(tcp_template_to_native(template)) == template
}

fn test_launch_attach_requests_preserve_options_and_collect_last_environment_value() {
	launch := launch_request_to_native(LaunchRequest{
		program: 'program'
		cwd:     'x\\y'
		args:    ['arg']
		envs:    [
			EnvVar{ key: 'A', value: '1' },
			EnvVar{ key: 'A', value: '2' },
			EnvVar{ key: 'B', value: '' },
		]
	})
	assert launch.env['A'] == '2' && launch.env['B'] == ''
	back := launch_request_from_native(launch)
	assert back.program == 'program' && back.cwd or { panic('missing') } == 'x\\y'
	assert back.args == (['arg'])
	assert back.envs.len == 2
	missing := attach_request_to_native(AttachRequest{})
	assert attach_request_from_native(missing).process_id == none
	present := attach_request_from_native(NativeAttachRequest{ process_id: u32(4294967295) })
	assert present.process_id or { panic('missing') } == u32(4294967295)
	request := debug_request_to_native(DebugRequest(AttachRequest{ process_id: u32(9) }))
	converted := debug_request_from_native(request)
	match converted {
		AttachRequest {
			assert converted.process_id or { panic('missing') } == 9
		}
		LaunchRequest {
			assert false
		}
	}
	request2 := debug_request_from_native(NativeDebugRequest(NativeLaunchRequest{
		program: 'launch'
		env:     {
			'LANG': 'C'
		}
	}))
	match request2 {
		LaunchRequest {
			assert request2.program == 'launch' && request2.envs.len == 1
		}
		AttachRequest {
			assert false
		}
	}
	config := debug_config_from_native(ZedDebugConfig{ label: 'label', adapter: 'adapter', request: NativeDebugRequest(NativeAttachRequest{}), stop_on_entry: false })
	assert config.label == 'label' && config.adapter == 'adapter' && config.stop_on_entry or { panic('missing') } == false
}

fn test_debug_json_arguments_and_adapter_binary_conversion_errors() {
	mut codec := json_codec()
	assert start_debug_request_to_native(.launch) == .launch && start_debug_request_to_native(.attach) == .attach
	args := start_debug_arguments_to_native(StartDebuggingRequestArguments{ configuration: ' { "launch": true } ', request: .launch }, mut codec) or { panic(err.msg()) }
	assert args.configuration.encoded == '{"launch":true}' && args.request == .launch
	if _ := start_debug_arguments_to_native(StartDebuggingRequestArguments{ configuration: 'bad' }, mut codec) {
		assert false
	} else {
		assert err.msg() == 'json rejected: bad'
	}
	adapter := debug_adapter_binary_to_native(DebugAdapterBinary{
		command:      'debugger'
		arguments:    ['--dap']
		envs:         [
			EnvVar{ key: 'K', value: 'old' },
			EnvVar{ key: 'K', value: 'new' },
		]
		cwd:          'dir'
		connection:   TcpArguments{
			host: IpAddress{
				family: .ipv4
				ipv4:   [
					u8(1),
					2,
					3,
					4,
				]!
			}
			port: 42
		}
		request_args: StartDebuggingRequestArguments{ configuration: 'null', request: .attach }
	}, mut codec) or { panic(err.msg()) }
	assert adapter.command or { panic('missing') } == 'debugger'
	assert adapter.arguments == (['--dap'])
	assert adapter.envs['K'] == 'new' && adapter.request_args.request == .attach && adapter.request_args.configuration.encoded == 'null'
	connection := adapter.connection or { panic('missing') }
	assert connection.port == 42 && connection.stdio_proxy == none
	path := adapter.cwd or { panic('missing') }
	assert path.to_string_lossy() == 'dir'
	if _ := debug_adapter_binary_to_native(DebugAdapterBinary{ request_args: StartDebuggingRequestArguments{ configuration: 'invalid' } }, mut codec) {
		assert false
	} else {
		assert err.msg() == 'json rejected: invalid'
	}
}

fn test_build_task_conversion_applies_rust_default_not_serde_defaults() {
	template := build_template_to_native(BuildTaskTemplate{
		label:   'build'
		command: 'make'
		args:    ['all']
		env:     [
			EnvVar{ key: 'K', value: '1' },
			EnvVar{ key: 'K', value: '2' },
		]
		cwd:     ''
	})
	assert template.label == 'build' && template.command == 'make' && template.env['K'] == '2'
	assert !template.use_new_terminal && !template.allow_concurrent_runs && template.reveal == .always && template.reveal_target == .dock && template.hide == .never
	assert template.tags.len == 0 && template.shell.kind == .system && template.save == .none && template.hooks.len == 0
	assert !template.show_summary && !template.show_command
	back := build_template_from_native(template)
	assert back.cwd or { panic('missing') } == ''
	named := build_definition_from_native(build_definition_to_native(BuildTaskDefinition(BuildTaskByName{ name: 'named' })))
	match named {
		BuildTaskByName {
			assert named.name == 'named'
		}
		BuildTaskTemplatePayload {
			assert false
		}
	}
	configured := build_definition_from_native(build_definition_to_native(BuildTaskDefinition(BuildTaskTemplatePayload{ template: BuildTaskTemplate{ label: 'x', command: 'cc' }, locator_name: '' })))
	match configured {
		BuildTaskTemplatePayload {
			assert configured.template.command == 'cc' && configured.locator_name or { panic('missing') } == ''
		}
		BuildTaskByName {
			assert false
		}
	}
}

fn test_debug_scenarios_and_task_definitions_preserve_json_and_optional_build() {
	mut codec := json_codec()
	source := DebugScenario{ adapter: 'A', label: 'L', build: BuildTaskDefinition(BuildTaskByName{ name: 'prebuild' }), config: '{}', tcp_connection: TcpArgumentsTemplate{ port: u16(5000) } }
	converted := debug_scenario_to_native(source, mut codec) or { panic(err.msg()) }
	assert converted.config.encoded == '{}' && converted.build != none
	back := debug_scenario_from_native(converted, mut codec)
	assert back.adapter == 'A' && back.label == 'L' && back.config == '{}' && back.build != none
	tcp := back.tcp_connection or { panic('missing') }
	assert tcp.port or { panic('missing') } == 5000
	absent := debug_scenario_to_native(DebugScenario{ config: '[]' }, mut codec) or { panic(err.msg()) }
	assert absent.build == none && absent.tcp_connection == none
	if _ := debug_scenario_to_native(DebugScenario{ config: 'not json' }, mut codec) {
		assert false
	} else {
		assert err.msg() == 'json rejected: not json'
	}
	definition := debug_task_definition_from_native(NativeDebugTaskDefinition{ label: 'D', adapter: 'Adapter', config: JsonValue{ encoded: '{"native":1}' }, tcp_connection: NativeTcpArgumentsTemplate{ timeout: u64(500) } }, mut codec) or { panic(err.msg()) }
	assert definition.label == 'D' && definition.adapter == 'Adapter' && definition.config == '{"native":1}'
	assert codec.rendered == (['{}', '{"native":1}'])
}

fn test_resolved_tasks_preserve_empty_commands_and_platform_path_policy() {
	if _ := resolved_task_from_native(SpawnInTerminal{}) {
		assert false
	} else {
		assert err.msg() == 'missing command'
	}
	empty := resolved_task_from_native(SpawnInTerminal{ command: '' }) or { panic(err.msg()) }
	assert empty.command == '' && empty.cwd == none
	task := resolved_task_from_native(SpawnInTerminal{
		label:   'task'
		command: 'run'
		args:    ['x']
		env:     {
			'K': 'V'
		}
		cwd:     native_path('a\\b/c')
	}) or { panic(err.msg()) }
	path := task.cwd or { panic('missing') }
	$if windows {
		assert path == 'a/b/c'
	} $else {
		assert path == 'a\\b/c'
	}
	assert task.env.len == 1 && task.env[0].key == 'K' && task.env[0].value == 'V'
}

fn test_native_paths_replace_invalid_sequences_without_losing_valid_bytes() {
	valid := native_path('é/東京/😀')
	assert valid.to_string_lossy() == 'é/東京/😀'
	assert NativePath{ bytes: [u8(0x61), 0xff, 0x62] }.to_string_lossy() == 'a�b'
	assert NativePath{ bytes: [u8(0xe2), 0x82] }.to_string_lossy() == '�'
	assert NativePath{ bytes: [u8(0xe2), 0x82, 0x41] }.to_string_lossy() == '�A'
	assert NativePath{ bytes: [u8(0xe0), 0x80, 0x80] }.to_string_lossy() == '���'
	assert NativePath{ bytes: [u8(0xf4), 0x90, 0x80, 0x80] }.to_string_lossy() == '����'
	surrogate := NativePath{ bytes: [u8(0xed), 0xa0, 0x80] }.to_string_lossy()
	$if windows {
		assert surrogate == '�'
	} $else {
		assert surrogate == '���'
	}
	embedded_nul := NativePath{ bytes: [u8(0), 65] }.to_string_lossy()
	assert embedded_nul.len == 2 && embedded_nul[0] == 0 && embedded_nul[1] == 65
}

fn test_code_labels_preserve_span_order_and_unsigned_ranges() {
	label := code_label_to_native(CodeLabel{
		code:         'fn hello'
		spans:        [
			CodeLabelSpan(CodeRangeSpan{ range: Range{ start: 4, end: 1 } }),
			CodeLabelSpan(CodeLabelSpanLiteral{ text: 'literal', highlight_name: 'keyword' }),
			CodeLabelSpan(CodeLabelSpanLiteral{ text: 'plain' }),
		]
		filter_range: Range{ start: 0, end: 4294967295 }
	})
	assert label.code == 'fn hello' && label.spans.len == 3 && label.filter_range.end == 4294967295
	match label.spans[0] {
		NativeCodeRangeSpan {
			assert label.spans[0].range.start == 4 && label.spans[0].range.end == 1
		}
		NativeCodeLabelSpanLiteral {
			assert false
		}
	}
	match label.spans[1] {
		NativeCodeLabelSpanLiteral {
			assert label.spans[1].text == 'literal' && label.spans[1].highlight_name or { panic('missing') } == 'keyword'
		}
		NativeCodeRangeSpan {
			assert false
		}
	}
	match label.spans[2] {
		NativeCodeLabelSpanLiteral {
			assert label.spans[2].highlight_name == none
		}
		NativeCodeRangeSpan {
			assert false
		}
	}
}

fn test_every_completion_symbol_and_insert_text_variant_is_mapped() {
	completions := [NativeCompletionTag.text, .method, .function_, .constructor, .field, .variable,
		.class_, .interface_, .module_, .property, .unit, .value, .enum_, .keyword, .snippet, .color,
		.file, .reference, .folder, .enum_member, .constant, .struct_, .event, .operator_,
		.type_parameter, .other]
	assert completions.len == 26
	for tag in completions {
		value := completion_kind_from_native(NativeCompletionKind{ tag: tag, other: -23 })
		assert value.tag.str() == tag.str()
		assert value.other == if tag == .other { -23 } else { 0 }
	}
	symbols := [NativeSymbolTag.file, .module_, .namespace, .package_, .class_, .method, .property,
		.field, .constructor, .enum_, .interface_, .function_, .variable, .constant, .string_,
		.number, .boolean, .array, .object, .key, .null_, .enum_member, .struct_, .event, .operator_,
		.type_parameter, .other]
	assert symbols.len == 27
	for tag in symbols {
		value := symbol_kind_from_native(NativeSymbolKind{ tag: tag, other: -2147483647 - 1 })
		assert value.tag.str() == tag.str()
		assert value.other == if tag == .other { -2147483647 - 1 } else { 0 }
	}
	assert insert_text_format_from_native(NativeInsertTextFormat{ tag: .plain_text }).tag == .plain_text
	assert insert_text_format_from_native(NativeInsertTextFormat{ tag: .snippet }).tag == .snippet
	assert insert_text_format_from_native(NativeInsertTextFormat{ tag: .other, other: -9 }).other == -9
}

fn test_completion_and_symbol_records_preserve_some_empty_fields() {
	completion := completion_from_native(NativeCompletion{ label: 'label', label_details: NativeCompletionLabelDetails{ detail: '', description: 'description' }, detail: '', kind: NativeCompletionKind{ tag: .other, other: 42 }, insert_text_format: NativeInsertTextFormat{ tag: .snippet } })
	assert completion.label == 'label' && completion.detail or { panic('missing') } == ''
	assert_completion_details(&completion)
	kind := completion.kind or { panic('missing') }
	assert kind.tag == .other && kind.other == 42
	absent := completion_from_native(NativeCompletion{ label: 'bare' })
	assert absent.label_details == none && absent.detail == none && absent.kind == none && absent.insert_text_format == none
	symbol := symbol_from_native(NativeSymbol{ kind: NativeSymbolKind{ tag: .class_ }, name: 'Name', container_name: '' })
	assert symbol.name == 'Name' && symbol.kind.tag == .class_ && symbol.container_name or { panic('missing') } == ''
}

fn assert_completion_details(value &Completion) {
	assert_completion_detail_fields(&(value.label_details or { panic('missing') }))
}

fn assert_completion_detail_fields(details &CompletionLabelDetails) {
	assert details.detail or { panic('missing') } == ''
	assert details.description or { panic('missing') } == 'description'
}

fn test_slash_commands_outputs_and_argument_completions_preserve_all_fields() {
	command := slash_command_from_native(NativeSlashCommand{ name: 'cmd', description: 'desc', tooltip_text: 'tip', requires_argument: true })
	assert command.name == 'cmd' && command.description == 'desc' && command.tooltip_text == 'tip' && command.requires_argument
	output := slash_output_to_native(SlashCommandOutput{
		text:     'abc'
		sections: [
			SlashCommandOutputSection{ range: Range{ start: 0, end: 2 }, label: 'one' },
			SlashCommandOutputSection{ range: Range{ start: 2, end: 3 }, label: 'two' },
		]
	})
	assert output.text == 'abc' && output.sections.len == 2 && output.sections[0].label == 'one' && output.sections[1].range.start == 2
	argument := slash_argument_to_native(SlashCommandArgumentCompletion{ label: 'completion', new_text: '  command  ', run_command: true })
	assert argument.label == 'completion' && argument.new_text == '  command  ' && argument.run_command
}

fn test_context_server_json_error_keeps_context_and_forwards_other_strings() {
	mut codec := json_codec()
	value := context_server_configuration_to_native(ContextServerConfiguration{ installation_instructions: 'install\nsteps', default_settings: 'not parsed here', settings_schema: '{"type":"object"}' }, mut codec) or { panic(err.msg()) }
	assert value.installation_instructions == 'install\nsteps' && value.default_settings == 'not parsed here' && value.settings_schema.encoded == '{"type":"object"}'
	if _ := context_server_configuration_to_native(ContextServerConfiguration{ settings_schema: 'broken' }, mut codec) {
		assert false
	} else {
		assert_conversion_json_error(failure_from(err))
	}
	assert codec.parsed == (['{"type":"object"}', 'broken'])
	assert codec.contexts == ['Failed to parse settings_schema']
}

fn assert_conversion_json_error(problem Failure) {
	assert problem.display == 'Failed to parse settings_schema'
	assert problem.debug == 'Failed to parse settings_schema\n\nCaused by:\n    json rejected: broken'
}

struct ConversionNativeError {
mut:
	released  arc.Atomic[int]
	backtrace []u8
}

fn conversion_native_error(released &arc.Atomic[int]) Handle {
	pointer := unsafe { vcalloc(int(sizeof(ConversionNativeError))) }
	unsafe {
		*(&ConversionNativeError(pointer)) = ConversionNativeError{
			released:  released.clone()
			backtrace: 'native parse cause and backtrace'.bytes()
		}
	}
	return handle(u64(pointer), .native_error, conversion_native_error_release)
}

fn conversion_native_error_release(id u64) {
	mut native := unsafe { &ConversionNativeError(voidptr(id)) }
	native.released.add(1)
	native.backtrace = []u8{}
	native.released.drop()
	unsafe { free(native) }
}

fn conversion_native_error_alive(weak &WeakHandle) bool {
	if mut value := weak.upgrade() {
		value.drop()
		return true
	}
	return false
}

fn consume_conversion_context_error(problem Failure, original_id u64) {
	assert problem.display == 'Failed to parse settings_schema'
	assert problem.debug == 'Failed to parse settings_schema\n\nCaused by:\n    native parse debug [backtrace]'
	assert problem.native_errors.len == 1
	assert problem.native_errors[0].id() == original_id
	assert problem.native_errors[0].owner.strong_count() == 1
	native := unsafe { &ConversionNativeError(voidptr(problem.native_errors[0].id())) }
	assert native.backtrace.bytestr() == 'native parse cause and backtrace'
}

fn conversion_context_error_scope(released &arc.Atomic[int]) WeakHandle {
	mut codec := json_codec()
	native := conversion_native_error(released)
	original_id := native.id()
	weak := native.downgrade()
	codec.errors << Failure{
		display:       'native parse display'.clone()
		debug:         'native parse debug [backtrace]'.clone()
		native_errors: [native]
	}
	if _ := context_server_configuration_to_native(ContextServerConfiguration{ settings_schema: 'broken' }, mut codec) {
		assert false
	} else {
		assert conversion_native_error_alive(&weak)
		assert released.load() == 0
		consume_conversion_context_error(failure_from(err), original_id)
	}
	assert codec.errors.len == 0
	assert codec.contexts == ['Failed to parse settings_schema']
	assert !conversion_native_error_alive(&weak)
	return weak
}

fn test_context_schema_error_preserves_native_cause_backtrace_and_releases_last_owner() {
	released := arc.new_atomic(0)
	weak := conversion_context_error_scope(&released)
	assert released.load() == 1
	assert !conversion_native_error_alive(&weak)
}

fn test_http_github_release_and_binary_process_output_conversions() {
	methods := [HttpMethod.get, .post, .put, .delete, .head, .options, .patch]
	expected := ['GET', 'POST', 'PUT', 'DELETE', 'HEAD', 'OPTIONS', 'PATCH']
	for i in 0 .. methods.len {
		assert method_name(methods[i]) == expected[i]
	}
	release := github_release_from_native(NativeGithubRelease{
		tag_name: 'v1.2.3'
		assets:   [
			NativeGithubReleaseAsset{ name: 'first', browser_download_url: 'https://example.test/first', digest: 'sha256:x' },
			NativeGithubReleaseAsset{ name: 'second', browser_download_url: 'url' },
		]
	})
	assert release.version == 'v1.2.3' && release.assets.len == 2 && release.assets[0].download_url == 'https://example.test/first'
	assert release.assets[0].digest or { panic('missing') } == 'sha256:x'
	assert release.assets[1].name == 'second' && release.assets[1].digest == none
	success := process_output_from_native(NativeProcessOutput{
		status: i32(0)
		stdout: [
			u8(0),
			255,
			1,
		]
		stderr: [u8(2)]
	})
	assert success.status or { panic('missing') } == 0
	assert success.stdout == ([u8(0), 255, 1]) && success.stderr == ([u8(2)])
	signaled := process_output_from_native(NativeProcessOutput{})
	assert signaled.status == none
}
