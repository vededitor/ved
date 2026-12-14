module dapadapterregistry

import sync.arc
import modules.tasks.taskdebugformat
import json2

fn dropped_name() arc.Weak[string] {
	text := arc.new('adapter'.to_owned())
	weak := text.downgrade()
	name := name_from_shared(text)
	copy := name.clone()
	assert arc.ptr_eq(name.borrow_shared(), copy.borrow_shared())
	shared := into_shared(copy)
	assert *shared.get() == 'adapter'
	return weak
}

fn test_adapter_name_sharing_conversion_and_final_drop() {
	weak := dropped_name()
	assert weak.upgrade() == none
	name := name_from_string('lldb'.to_owned())
	assert *name.deref() == 'lldb'
	assert *name.as_ref() == 'lldb'
	assert *name.borrow() == 'lldb'
	assert name.to_json() == '"lldb"'
}

fn test_request_kind_only_validates_request_discriminant() {
	adapter := new_adapter(name_from_string('mock'), AdapterHooks{})
	for text in ['{"request":"launch","garbage":false}', '{"request":"attach"}'] {
		kind := adapter.request_kind(&text) or { panic(err) }
		assert kind.kind in [.launch, .attach]
	}
	for text in ['{}', '{"request":false}', '{"request":"other"}', 'null', '[]'] {
		if _ := adapter.request_kind(&text) {
			assert false
		} else {
			assert err.msg().contains('missing or invalid')
		}
	}
	assert adapter.adapter_language_name() == none
	assert !adapter.compact_child_session()
	assert !adapter.prefer_thread_name()
	if _ := adapter.dap_schema() {
		assert false
	} else {
		assert err.msg().contains('not connected')
	}
}

fn test_tcp_requires_host_and_port_and_preserves_zero_timeout() {
	tcp := tcp_from_proto(taskdebugformat.ProtoTcpHost{ host: '::1', port: u32(0), timeout: u64(0) }) or { panic(err) }
	assert tcp.port == 0
	assert (tcp.timeout or { panic('timeout') }) == 0
	assert tcp.stdio_proxy == none
	wire := tcp.to_proto()
	assert (wire.host or { panic('host') }) == '::1'
	assert (wire.port or { panic('port') }) == 0
	encoded := json2.encode(tcp)
	assert !encoded.contains('stdio_proxy')
	if _ := tcp_from_proto(taskdebugformat.ProtoTcpHost{ port: u32(1) }) {
		assert false
	} else {
		assert err.msg() == 'missing host'
	}
	if _ := tcp_from_proto(taskdebugformat.ProtoTcpHost{ host: '127.0.0.1' }) {
		assert false
	} else {
		assert err.msg() == 'missing port'
	}
	if _ := tcp_from_proto(taskdebugformat.ProtoTcpHost{ host: 'invalid', port: u32(1) }) {
		assert false
	} else {
		assert err.msg().len > 0
	}
}

fn test_task_and_binary_proto_roundtrips() {
	task := task_from_proto(ProtoDebugTaskDefinition{ label: 'Debug', adapter: 'mock', config: '{"request":"launch","data":null}', tcp_connection: taskdebugformat.ProtoTcpHost{ port: u32(0) } }) or { panic(err) }
	scenario := task.to_scenario()
	assert scenario.build == none
	assert scenario.label == 'Debug'
	assert scenario.config_json.contains('null')
	assert task.to_proto().adapter == 'mock'
	for launch_type in [0, 1, 99] {
		binary := binary_from_proto(ProtoDebugAdapterBinary{
			command:       ''
			cwd:           ''
			arguments:     ['x']
			envs:          [
				EnvEntry{ key: 'A', value: 'old' },
				EnvEntry{ key: 'A', value: 'new' },
			]
			configuration: '{"x":[null,0,false]}'
			launch_type:   launch_type
		}) or { panic(err) }
		assert (binary.command or { panic('empty') }) == ''
		assert binary.envs['A'] == 'new'
		assert binary.request_args.request.kind == if launch_type == 1 {
			RequestKind.launch
		} else {
			RequestKind.attach
		}
		wire := binary.to_proto()
		assert wire.launch_type == if launch_type == 1 { 1 } else { 0 }
		assert wire.configuration.contains('[null,0,false]')
	}
	if _ := task_from_proto(ProtoDebugTaskDefinition{ config: '{broken' }) {
		assert false
	} else {
		assert err.msg().len > 0
	}
}

fn adapter_directory() !string { return '/adapters' }

fn cached(path &string) !bool { return path.ends_with('mock_v1') }

fn test_cached_download_skips_external_services() {
	delegate := new_delegate('/work'.to_owned(), Fs{ adapters_dir: adapter_directory, exists: cached }, HttpClient{}, DelegateHooks{ worktree: 4, headless: true })
	path := download_adapter_from_github(name_from_string('mock'), AdapterVersion{ tag_name: 'v1', url: 'unused' }, DownloadedFileType{ kind: .zip }, &delegate) or { panic(err) }
	assert path == '/adapters/mock/mock_v1'
	assert delegate.worktree_id() == 4
	assert *delegate.worktree_root_path() == '/work'
	assert delegate.is_headless()
}

fn absent(_ &string) !bool { return false }

fn create(path &string) ! {
	assert *path == '/adapters/mock'
}

fn console(message string) ! {
	assert message in ['Downloading from download...', 'Download complete']
}

fn fetch(url &string, redirect bool) !HttpResponse {
	assert *url == 'download'
	assert redirect
	return HttpResponse{ status: 200, body: [u8(1), 2] }
}

fn gzip(destination &string, bytes &[]u8) ! {
	assert *destination == '/adapters/mock/mock_v1'
	assert *bytes == [u8(1), 2]
}

fn write_zip(path &string, bytes &[]u8) ! {
	assert *path == '/adapters/mock/mock_v1.zip'
	assert bytes.len == 2
}

fn extract_bad_zip(destination &string, archive &string) ! {
	assert destination.ends_with('mock_v1')
	assert archive.ends_with('.zip')
	return error('Illegal byte sequence')
}

fn warn(message string) {
	assert message == 'ZIP extraction error: Illegal byte sequence. Ignoring...'
}

fn fixture_entries(_ &string) ![]string {
	return ['/adapters/mock/mock_v0', '/adapters/mock/mock_v1', '/adapters/mock/temporary.zip']
}

fn remove(path &string) ! {
	assert *path in ['/adapters/mock/mock_v0', '/adapters/mock/temporary.zip']
}

fn test_download_archive_branches_and_best_effort_cleanup() {
	for kind in [DownloadedFileKind.gzip_tar, .zip, .vsix] {
		delegate := new_delegate('/work', Fs{ adapters_dir: adapter_directory, exists: absent, create_dir: create, write_file: write_zip, extract_gzip_tar: gzip, extract_zip: extract_bad_zip, list_entries: fixture_entries, remove_entry: remove }, HttpClient{ get: fetch }, DelegateHooks{ console: console, warn: warn })
		path := download_adapter_from_github(name_from_string('mock'), AdapterVersion{ tag_name: 'v1', url: 'download' }, DownloadedFileType{ kind: kind }, &delegate) or { panic(err) }
		assert path.ends_with('mock_v1')
	}
}

fn released_task_name() arc.Weak[string] {
	label := arc.new('Debug'.to_owned())
	weak := label.downgrade()
	task := DebugTaskDefinition{ label: label, adapter: name_from_string('adapter'.to_owned()), config_json: '{}'.to_owned() }
	task_copy := task.clone()
	assert *task_copy.label.get() == 'Debug'
	return weak
}

fn test_task_clone_and_final_label_cleanup() {
	weak := released_task_name()
	assert weak.upgrade() == none
}
