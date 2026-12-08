module wasmhostv010

import sync.arc

struct MockNativeHost {
	status   int = 200
	releases arc.Atomic[int]
mut:
	offset      int
	extractions []DownloadedFileType
	writes      int
	last_status StatusKind
	sends       int
	locations   []string
}

fn (mut h MockNativeHost) validate_resource(resource u32, _ &string) ! {
	if resource == 999 { return error('missing resource') }
}

fn (mut h MockNativeHost) kv_insert(_ u32, key &string, value &string) ! {
	if *key == 'fail' { return error('store failed') }
	assert value.len > 0
}

fn (mut h MockNativeHost) worktree_id(resource u32) !u64 { return u64(resource) }

fn (mut h MockNativeHost) worktree_root(_ u32) !string { return '/project' }

fn (mut h MockNativeHost) worktree_read(_ u32, path &string) !string {
	return 'contents of ' + *path
}

fn (mut h MockNativeHost) worktree_environment(_ u32) !map[string]string {
	return {
		'A': 'B'
	}
}

fn (mut h MockNativeHost) worktree_which(_ u32, name &string) !Maybe[string] {
	return Maybe[string]{ value: '/bin/' + *name }
}

fn validate_mock_request(request &NativeRequest) ! {
	if request.url.len == 0 || request.url.contains_any(' \r\n') || request.url == 'http://[' {
		return error('invalid request URI')
	}
}

fn (mut h MockNativeHost) request_validator() RequestValidator { return validate_mock_request }

fn (mut h MockNativeHost) send(request &NativeRequest) !NativeResponse {
	h.sends++
	assert request.method.len > 0
	counter := h.releases.clone()
	return NativeResponse{
		status:  h.status
		headers: [
			Header{ name: 'x-name', value: 'value' },
			Header{ name: 'x-binary', value: 'not text', value_is_text: false },
		]
		stream:  arc.new(HttpHandle{ id: 1, release: fn [counter] (_ u64) { counter.add(1) } })
	}
}

fn (mut h MockNativeHost) read_all(_ u64) ![]u8 { return 'abcdef'.bytes() }

fn (mut h MockNativeHost) read_chunk(_ u64, capacity int) ![]u8 {
	assert capacity == 8192
	data := 'abcdef'.bytes()
	if h.offset >= data.len { return []u8{} }
	start := h.offset
	h.offset = if h.offset + 3 < data.len { h.offset + 3 } else { data.len }
	return data[start..h.offset].clone()
}

fn (mut h MockNativeHost) language_settings(location ?SettingsLocation, _ ?string) !u32 {
	if selected := location {
		assert !selected.path.starts_with('/')
		h.locations << '${selected.worktree_id}:${selected.path}'
	} else {
		h.locations << '<none>'
	}
	return 4
}

fn (mut h MockNativeHost) lsp_settings(_ ?SettingsLocation, _ ?string) !LspSettings {
	return LspSettings{ binary: BinarySettings{ path: '/bin/server', arguments: ['--stdio'] }, settings: '{"enabled":true}' }
}

fn (mut h MockNativeHost) update_status(_ u64, _ &string, status &LatestInstallationStatus) {
	h.last_status = status.kind
}

fn (mut h MockNativeHost) create_dir(_ &string) ! {}

fn (mut h MockNativeHost) writable_path(_ &string, path &string) !string {
	if path.contains('..') { return error('outside extension') }
	return '/safe/' + *path
}

fn (mut h MockNativeHost) write_file(_ &string, bytes &[]u8) ! {
	assert bytes.len == 6
	h.writes++
}

fn (mut h MockNativeHost) extract(_ &string, kind DownloadedFileType, bytes &[]u8) ! {
	assert bytes.len == 6
	h.extractions << kind
}

fn (mut h MockNativeHost) make_executable(_ &string) ! {}

fn new_test_state(status int, counter &arc.Atomic[int]) State {
	return State{ extension_id: 'extension', work_dir: '/work', host: MockNativeHost{ status: status, releases: counter.clone() } }
}

fn test_owned_conversions_preserve_unknown_enums_and_legacy_settings_workaround() {
	command := command_from(Command{
		command: 'server'
		args:    ['--stdio']
		env:     {
			'A': 'B'
		}
	})
	assert command.command == 'server' && command.args == ['--stdio'] && command.env['A'] == 'B'
	location := settings_location_from(SettingsLocation{ worktree_id: 8, path: '/absolute/worktree' })
	assert location.worktree_id == 8 && location.path == ''
	assert completion_kind_from(LatestCompletionKind{ tag: .other, other_value: 63 }).other_value == 63
	assert symbol_kind_from(LatestSymbolKind{ tag: .other, other_value: -4 }).other_value == -4
	assert insert_text_format_from(LatestInsertTextFormat{ tag: .other, other_value: 7 }).other_value == 7
	label := code_label_from(CodeLabel{
		code:         'hello'
		spans:        [
			Span(Range{ start: 0, end: 2 }),
			Span(Literal{ text: 'literal', highlight_name: 'type' }),
		]
		filter_range: Range{ start: 0, end: 5 }
	})
	assert label.spans.len == 2 && label.filter_range.end == 5
}

fn test_request_borrows_body_headers_and_fails_invalid_header() {
	request := HttpRequest{ method: .post, url: 'https://example.com', headers: [Header{ name: 'x-key', value: 'value' }], body: 'body'.bytes(), redirect_policy: RedirectPolicy{ kind: .follow_limit, limit: 4 } }
	converted := convert_request(&request, validate_mock_request) or { panic(err) }
	assert converted.method == 'POST' && converted.body.bytestr() == 'body'
	assert converted.redirect_policy.limit == 4
	assert (request.body or { panic('body') }).bytestr() == 'body'
	convert_request(&HttpRequest{ url: 'https://example.com', headers: [Header{ name: 'x-key', value: 'bad\r\nvalue' }] }, validate_mock_request) or {
		assert err.msg() == 'invalid HTTP header'
		return
	}
	assert false
}

fn test_fetch_checks_errors_but_stream_keeps_response_even_on_error_status() {
	counter := arc.new_atomic(0)
	mut state := new_test_state(404, &counter)
	fetched := state.fetch(HttpRequest{ url: 'https://example.com' })
	assert (fetched.error_message or { '' }).contains('status code 404')
	assert counter.load() == 1
	streamed := state.fetch_stream(HttpRequest{ url: 'https://example.com' }) or { panic(err) }
	resource := streamed.value or { panic('resource') }
	assert counter.load() == 1
	first := state.next_chunk(resource) or { panic(err) }
	second := state.next_chunk(resource) or { panic(err) }
	last := state.next_chunk(resource) or { panic(err) }
	assert (first.value or { panic('chunk') }).bytestr() == 'abc'
	assert (second.value or { panic('chunk') }).bytestr() == 'def'
	assert last.value == none
	state.drop_http_stream(resource)
	assert counter.load() == 1
}

fn retained_stream_drops(counter &arc.Atomic[int]) {
	mut state := new_test_state(200, counter)
	streamed := state.fetch_stream(HttpRequest{ url: 'https://example.com' }) or { panic(err) }
	resource := streamed.value or { panic('resource') }
	assert state.streams[resource].strong_count() == 1
	for _ in 0 .. 3 {
		state.next_chunk(resource) or { panic(err) }
		assert state.streams[resource].strong_count() == 1
	}
}

fn test_table_releases_last_native_stream_owner_and_non_text_headers_are_empty() {
	counter := arc.new_atomic(0)
	retained_stream_drops(&counter)
	assert counter.load() == 1
	mut state := new_test_state(200, &counter)
	result := state.fetch(HttpRequest{ url: 'https://example.com' })
	response := result.value or { panic('response') }
	assert response.body.bytestr() == 'abcdef'
	assert response.headers[1].value == ''
	assert counter.load() == 2
}

fn test_settings_categories_download_types_and_resource_error_layers() {
	counter := arc.new_atomic(0)
	mut state := new_test_state(200, &counter)
	language := state.get_settings(SettingsLocation{ worktree_id: 1, path: '/absolute' }, 'language', none)
	assert (language.value or { panic('settings') }) == '{"tab_size":4}'
	lsp := state.get_settings(none, 'lsp', 'server')
	assert (lsp.value or { panic('settings') }).contains('"enabled":true')
	assert state.get_settings(none, 'unknown', none).error_message != none
	for kind in [DownloadedFileType.uncompressed, .gzip, .gzip_tar, .zip] {
		result := state.download_file('https://example.com/release', 'release', kind)
		assert result.error_message == none
	}
	state.make_file_executable('../outside') or { assert err.msg() == 'outside extension' }
	state.insert(999, 'key', 'value') or {
		assert err.msg() == 'missing resource'
		return
	}
	assert false
}

struct MockLinker {
	releases arc.Atomic[int]
mut:
	calls int
}

fn (mut h MockLinker) build_linker() !LinkerHandle {
	h.calls++
	counter := h.releases.clone()
	return LinkerHandle{ id: u64(h.calls), release: fn [counter] (_ u64) { counter.add(1) } }
}

fn retained_linker_drops(counter &arc.Atomic[int]) {
	mut cache := LinkerCache{}
	mut host := MockLinker{ releases: counter.clone() }
	a := linker(mut cache, mut host) or { panic(err) }
	b := linker(mut cache, mut host) or { panic(err) }
	assert host.calls == 1
	assert arc.ptr_eq(&a, &b)
	assert a.strong_count() == 3
}

fn test_linker_cache_initializes_once_and_retains_borrowed_native_owner() {
	counter := arc.new_atomic(0)
	retained_linker_drops(&counter)
	assert counter.load() == 1
}

fn (state &State) captured_locations() []string {
	if state.host is MockNativeHost { return state.host.locations.clone() }
	panic('expected test host')
}

fn test_settings_locations_use_unix_relative_path_normalization() {
	counter := arc.new_atomic(0)
	mut state := new_test_state(200, &counter)
	for path in ['a/../b', './a//b/', 'a\\b', '../outside', '/absolute'] {
		result := state.get_settings(SettingsLocation{ worktree_id: 9, path: path.clone() }, 'language', none)
		assert result.error_message == none
	}
	assert state.captured_locations() == ['9:b', '9:a/b', '9:a\\b', '<none>', '<none>']
}

fn (state &State) send_count() int {
	if state.host is MockNativeHost { return state.host.sends }
	panic('expected test host')
}

fn test_http_builder_validation_precedes_send_and_preserves_trap_boundary() {
	for header in [
		Header{ name: 'bad(name', value: 'value' },
		Header{ name: 'bad\tname', value: 'value' },
		Header{ name: 'bad\x00name', value: 'value' },
		Header{ name: 'valid', value: 'bad\x00value' },
		Header{ name: 'valid', value: 'bad\x7fvalue' },
	] {
		request := HttpRequest{ url: 'https://example.com', headers: [header.clone()] }
		if _ := convert_request(&request, validate_mock_request) {
			assert false
		}
	}
	counter := arc.new_atomic(0)
	mut state := new_test_state(200, &counter)
	result := state.fetch(HttpRequest{ url: 'http://[' })
	assert (result.error_message or { '' }) == 'invalid request URI'
	state.fetch_stream(HttpRequest{ url: 'http://[' }) or {
		assert err.msg() == 'invalid request URI'
		assert state.send_count() == 0
		return
	}
	assert false
}
