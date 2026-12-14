module codelldbadapter

import json2

struct FakeDelegate {
mut:
	fail_release bool
	cache        []string
	downloads    int
	removed      []string
	messages     []string
}

fn (mut delegate FakeDelegate) worktree_root_path() string { return '/work'.to_owned() }

fn (mut delegate FakeDelegate) debug_adapters_dir() string { return '/adapters'.to_owned() }

fn (mut delegate FakeDelegate) latest_github_release(repo &string, require_assets bool, prerelease bool) !Release {
	assert *repo == 'vadimcn/codelldb' && require_assets && !prerelease
	if delegate.fail_release { return error('offline') }
	return Release{ tag_name: 'v1', assets: [
		ReleaseAsset{ name: 'codelldb-linux-x64.vsix', url: 'https://example.invalid/adapter' },
		ReleaseAsset{ name: 'codelldb-darwin-arm64.vsix', url: 'https://example.invalid/arm' },
	] }
}

fn (mut delegate FakeDelegate) download_adapter(name &string, version &AdapterVersion, file_type &string) ! {
	assert *name == 'CodeLLDB' && *file_type == 'vsix' && version.tag_name == 'v1'
	delegate.downloads++
}

fn (mut delegate FakeDelegate) remove_matching(directory &string, keep &string) {
	delegate.removed << keep.clone()
}

fn (mut delegate FakeDelegate) read_dir(directory &string) ![]string {
	return delegate.cache.clone()
}

fn (mut delegate FakeDelegate) output_to_console(message &string) {
	delegate.messages << message.clone()
}

fn (mut delegate FakeDelegate) request_kind(configuration &json2.Any) !string {
	obj := configuration.as_map()
	return (obj['request'] or { return error('missing request') }).str()
}

fn parse_config(input string) json2.Any { return json2.decode[json2.Any](input) or { panic(err) } }

fn test_configuration_conversion_and_schema() {
	adapter := CodeLldbDebugAdapter{}
	scenario := ZedDebugConfig{ adapter: 'CodeLLDB', label: 'run', kind: .launch, stop_on_entry: true, launch: LaunchConfig{ program: '/a', args: ['one'], env: {
		'MODE': 'dev'
	}, cwd: '/work' } }
	converted := adapter.config_from_zed_format(scenario) or { panic(err) }
	assert lookup(&converted.config, 'request').str() == 'launch' && lookup(&converted.config, 'program').str() == '/a'
	assert lookup(&converted.config, 'stopOnEntry').bool() && lookup(&converted.config, 'name').str() == 'run'
	attached := adapter.config_from_zed_format(ZedDebugConfig{ adapter: 'CodeLLDB', label: 'attach', kind: .attach, process_id: 42 }) or { panic(err) }
	assert lookup(&attached.config, 'pid').int() == 42
	props := schema_properties(&adapter)
	assert property_count(&props) == 25
	assert enum_length(&props) == 2
}

fn test_request_defaults_preserve_existing_values() {
	adapter := CodeLldbDebugAdapter{}
	mut delegate := FakeDelegate{}
	label := 'name'
	request := adapter.request_args(mut delegate, parse_config('{"request":"launch","cwd":"/chosen","name":"chosen"}'), &label) or { panic(err) }
	assert lookup(&request.configuration, 'cwd').str() == '/chosen'
	assert lookup(&request.configuration, 'name').str() == 'chosen'
	if _ := adapter.request_args(mut delegate, parse_config('[]'), &label) {
		assert false
	}
}

fn test_latest_architecture_and_platform_validation() {
	mut delegate := FakeDelegate{}
	adapter := CodeLldbDebugAdapter{ platform: 'macos', arch: 'aarch64' }
	version := adapter.fetch_latest_adapter_version(mut delegate) or { panic(err) }
	assert version.url.ends_with('/arm')
	bad := CodeLldbDebugAdapter{ platform: 'linux', arch: 'riscv64' }
	if _ := bad.fetch_latest_adapter_version(mut delegate) {
		assert false
	}
}

fn test_binary_download_rust_settings_and_cache() {
	mut adapter := CodeLldbDebugAdapter{ platform: 'linux', arch: 'x86_64' }
	mut delegate := FakeDelegate{}
	config := DebugTaskDefinition{ label: 'run', config: parse_config(r'{"request":"launch","program":"C:\\work\\target\\debug\\app"}') }
	binary := adapter.get_binary(mut delegate, &config, none, none, none) or { panic(err) }
	assert binary.command or { '' } == '/adapters/CodeLLDB/CodeLLDB_v1/extension/adapter/codelldb'
	assert binary.arguments[0] == '--settings' && binary.arguments[1].contains('rust')
	assert !has_key(&binary.request_args.configuration, 'sourceLanguages')
	assert lookup(&binary.request_args.configuration, 'cwd').str() == '/work'
	assert delegate.downloads == 1 && delegate.removed.len == 1
	assert lookup(&config.config, 'program').str().contains('target')
	second := adapter.get_binary(mut delegate, &config, none, none, none) or { panic(err) }
	assert second.command or { '' } == binary.command or { '' }
	assert delegate.downloads == 1
}

fn test_offline_fallback_and_user_overrides() {
	mut adapter := CodeLldbDebugAdapter{ platform: 'windows', arch: 'x86_64' }
	mut delegate := FakeDelegate{ fail_release: true, cache: ['/cache/first', '/cache/second'] }
	config := DebugTaskDefinition{ label: 'attach', config: parse_config('{"request":"attach","sourceLanguages":["rust"]}') }
	fallback := adapter.get_binary(mut delegate, &config, none, none, none) or { panic(err) }
	assert (fallback.command or { '' }).ends_with('/cache/first/extension/adapter/codelldb.exe')
	custom := adapter.get_binary(mut delegate, &config, '/chosen/adapter', ['--custom'], {
		'X': 'yes'
	}) or { panic(err) }
	assert custom.command or { '' } == '/chosen/adapter'
	assert custom.arguments == ['--custom'] && custom.envs['X'] == 'yes'
	assert has_key(&custom.request_args.configuration, 'sourceLanguages')
}

fn lookup(value &json2.Any, key string) json2.Any {
	obj := value.as_map()
	entry := obj[key] or { panic('missing ${key}') }
	return clone_json(&entry)
}

fn has_key(value &json2.Any, key string) bool { return key in value.as_map() }

fn schema_properties(adapter &CodeLldbDebugAdapter) json2.Any {
	schema := adapter.dap_schema()
	return lookup(&schema, 'properties')
}

fn enum_length(properties &json2.Any) int {
	mode := lookup(properties, 'breakpointMode')
	values := lookup(&mode, 'enum')
	return values.as_array().len
}

fn property_count(properties &json2.Any) int { return properties.as_map().len }
